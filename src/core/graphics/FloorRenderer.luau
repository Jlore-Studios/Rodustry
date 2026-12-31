--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/FloorRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a chunk's layer is a draw list, where upstream has a mesh, and a host can have those drawn that are seen.

-- general implementation:
--
-- caching: for each chunk, cache each layer into a draw list of its own.
-- rendering: iterate through visible chunks, and tell the frame's draw list to draw theirs.
--
-- A frame draws a cached list with the step { name = "list", list, bounds } (DrawList.CALL): its sprites, in world
-- units, go where the step is. The step is the ChunkMesh itself, the same table each frame until its tiles change, so a
-- host can bake one the first time it sees it and keep the result by the table. disposed says that no later frame draws
-- it: the one it happens in still may, before its tiles are cached anew. Its spot, chunk and layer (DrawList) say which
-- one it takes the place of.
--
-- The translation:
--   - What only Gl needs is left out: the shader, vertex packing and with it the size of a chunk's buffer, and
--     getVertexBuffer(). beginDraw() only flushes.
--   - Upstream checks that a region is on the atlas's page for the environment, and draws an error in place of one that
--     isn't. A sprite here is a texture of its own, and Texture.page says which page upstream has it on.
--   - recacheTile(x, y) and recacheTile(tile) are one method.
--   - underwaterBlend.apply() and its kin are the host's: a draw's blending says it.
--   - dynamic is a host's to set, where upstream has a constant. With it, a world has only those chunks that somebody saw: reload
--     draws what the camera sees, and from then on cacheAhead has one chunk a frame of those in view, or a part of one just
--     outside: as many of its columns as the host has time for, if it spreads work over frames (Spread). What the map editor asks for
--     (drawFloor and reload with arguments) is there at once, as upstream's.
--   - jumps is a host's to set too: where the camera was put to a place whose middle isn't there yet, cacheAhead has all of those in
--     view in one frame.
--   - stays is one more: the camera only ever goes to another place at once, so nothing outside of its view is made ahead.
local Batch = require("../arc/graphics/g2d/Batch")
local Blending = require("../arc/graphics/Blending")
local CacheLayer = require("./CacheLayer")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local IntSeq = require("../arc/struct/IntSeq")
local IntSet = require("../arc/struct/IntSet")
local Lod = require("./Lod")
local Log = require("../arc/util/Log")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Spread = require("./Spread")
local Threads = require("../arc/util/Threads")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")

local f32, idiv, toInt = Num.f32, Num.idiv, Num.toInt

-- Vars holds the renderer: it is required on first use (CLAUDE.md, rule 3).
local vars: any

local function Vars(): any
	if vars == nil then
		vars = (require :: any)("../Vars")
	end
	return vars
end

local tilesize = 8
local chunksize = 30 -- todo 32?
local chunkunits = chunksize * tilesize
local pad = tilesize / 2
-- How many chunks around the view are there before they are seen, and how many columns of a layer's tiles a frame draws for them.
local AHEAD, COLUMNS = 1, 6

local FloorRenderer = {}
FloorRenderer.__index = FloorRenderer

-- if true, chunks are rendered on-demand; this causes small lag spikes and is generally not needed for most maps
FloorRenderer.dynamic = false
FloorRenderer.jumps = false
FloorRenderer.stays = false

FloorRenderer.growSprites = true

-- A chunk's layer: what it draws, and where.
local ChunkMesh = {}
ChunkMesh.__index = ChunkMesh

function ChunkMesh.new(
	list: any,
	chunk: any,
	cx: number,
	cy: number,
	layer: any,
	minX: number,
	minY: number,
	maxX: number,
	maxY: number
): any
	return setmetatable({
		name = "list",
		list = list,
		spot = `floor {layer.id} {cx} {cy}`,
		chunk = chunk,
		x = cx,
		y = cy,
		layer = layer,
		bounds = Rect.new(minX, minY, maxX - minX, maxY - minY),
		disposed = false,
	}, ChunkMesh)
end

function ChunkMesh.dispose(self: any)
	self.disposed = true
end

local GROWN = f32(0.04)

-- What a chunk draws into: list is the chunk's.
local FloorRenderBatch = setmetatable({}, Batch)
FloorRenderBatch.__index = FloorRenderBatch

function FloorRenderBatch.new(): any
	local self: any = setmetatable({}, FloorRenderBatch)
	Batch.construct(self)
	self.list = nil
	self.texture = nil
	self.error = nil
	return self
end

function FloorRenderBatch.draw(
	self: any,
	region: any,
	x: number,
	y: number,
	originX: number,
	originY: number,
	width: number,
	height: number,
	rotation: number
)
	-- substitute invalid regions with error
	local texture, base = region.texture, self.texture
	if texture ~= base and region ~= self.error and (texture.page == nil or texture.page ~= base.page) then
		self:draw(self.error, x, y, originX, originY, width, height, rotation)
		return
	end

	-- fixes graphical artifacting due to low precision positions/UVs. TODO: test for issues
	local grow = if FloorRenderer.growSprites then GROWN else 0
	local list = self.list
	list.colorPacked = self.colorPacked
	list:draw(region, x - grow, y - grow, originX + grow, originY + grow, width + grow * 2, height + grow * 2, rotation)
end

function FloorRenderBatch.flush(_self: any) end

function FloorRenderBatch.setShader(_self: any, _shader: any, _apply: boolean?)
	error("IllegalArgumentException: cache shader unsupported", 2)
end

function FloorRenderBatch.drawVertices(self: any, texture: any, vertices: { number }, offset: number, _count: number)
	if #vertices ~= 20 then
		error(
			"IllegalArgumentException: cached vertices must be in non-mixcolor format (20 per sprite, 5 per vertex)",
			2
		)
	end
	self.list:drawVertices(texture, vertices, offset, 20)
end

-- alpha value of pixels cannot exceed the alpha of the surface they're being drawn on
local GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_DST_ALPHA = 0x0302, 0x0303, 0x0304
FloorRenderer.underwaterBlend = Blending.new(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA, GL_DST_ALPHA, GL_ONE_MINUS_SRC_ALPHA)

-- A chunk that is being made, by its place among the chunks, and what makes it.
type Ahead = { x: number, y: number, draws: thread }

type Fields = {
	batch: any,
	texture: any,
	error: any,
	-- By chunk x and y, from 1: each layer's ChunkMesh by its id from 1, or false. Empty if it isn't cached.
	cache: { { { any } } }?,
	-- What all chunks' lists share (Batch.newStamps), once there is one.
	stamps: any,
	-- The list that the next chunk's layer is drawn into.
	drawing: any,
	dirty: { { boolean } },
	drawnLayerSet: IntSet.IntSet,
	drawnLayers: IntSeq.IntSeq,
	used: { [any]: boolean },
	-- The chunk around the view that cacheAhead is at.
	ahead: Ahead?,
	underwaterDraw: Seq.Seq,
}

export type FloorRenderer = typeof(setmetatable({} :: Fields, FloorRenderer))

function FloorRenderer.new(): FloorRenderer
	local self = setmetatable(
		{
			batch = FloorRenderBatch.new(),
			texture = nil,
			error = nil,
			cache = nil,
			stamps = nil,
			drawing = nil,
			dirty = {},
			drawnLayerSet = IntSet.new(),
			drawnLayers = IntSeq.new(),
			used = {},
			ahead = nil,
			underwaterDraw = Seq.new(),
		} :: Fields,
		FloorRenderer
	)
	Events.on(EventType.WorldLoadEvent, function()
		self:reload()
	end)
	return self
end

-- Queues up a cache change for a tile. Only runs in render loop. recacheTile(tile) or recacheTile(x, y).
function FloorRenderer.recacheTile(self: FloorRenderer, a: any, b: number?)
	local x: number, y: number
	if b == nil then
		x, y = a.x, a.y
	else
		x, y = a, b
	end
	if self.cache == nil then
		return
	end
	local dirty = self.dirty
	local cx, cy = idiv(x, chunksize), idiv(y, chunksize)
	if cx >= 0 and cy >= 0 and cx < #dirty and cy < #dirty[1] then
		dirty[cx + 1][cy + 1] = true
	end
end

-- Where an edge of the screen is, in chunks: a float, rounded at each step as Java's is, since a cast follows.
local function edge(center: number, half: number, margin: number): number
	return f32(f32(f32(center + half) + margin) / chunkunits)
end

-- The chunks on screen, from 0: minx, miny, maxx, maxy. The last ones may be past the end of the cache.
local function range(self: FloorRenderer): (number, number, number, number)
	local camera, cache = Core.camera, self.cache :: any
	local x, y = camera.position.x, camera.position.y
	local width, height = f32(camera.width / 2 + camera.margin), f32(camera.height / 2 + camera.margin)
	local detail = camera.detail
	if detail ~= nil then
		if detail.width <= 0 then
			return 0, 0, -1, -1
		end
		x, y, width, height =
			detail.x + detail.width / 2, detail.y + detail.height / 2, detail.width / 2, detail.height / 2
	end
	return math.max(toInt(edge(x, -width, -pad)), 0),
		math.max(toInt(edge(y, -height, -pad)), 0),
		math.min(Mathf.ceil(edge(x, width, pad)), #cache),
		math.min(Mathf.ceil(edge(y, height, pad)), #cache[1])
end

-- Those of them that can be seen: Java's go one past the last.
local function seen(self: FloorRenderer): (number, number, number, number)
	local minx, miny, maxx, maxy = range(self)
	return minx, miny, maxx - 1, maxy - 1
end

local function inBounds(x: number, y: number, cache: any): boolean
	return x >= 0 and y >= 0 and x < #cache and y < #cache[1]
end

-- Not upstream's: a host that has one image of each chunk (dynamic) shows of it what is inside of the chunk. So a chunk's list also has what tiles
-- around it draw into it: a vent is one sprite of three by three tiles, and a tree is wider than its tile (drawOut).
local function drawOut(layer: any, ignoreWalls: boolean, fromX: number, toX: number, fromY: number, toY: number)
	local world = Vars().world
	for tilex = fromX, toX do
		for tiley = fromY, toY do
			local tile = world:tile(tilex, tiley)
			if tile == nil then
				continue
			end
			local block = tile:block()
			if layer == CacheLayer.walls then
				if block.drawOut ~= nil and not (tile:isDarkened() and tile.data >= 5) then
					block:drawOut(tile)
				end
			else
				local floor = tile:floor()
				if
					floor.drawOut ~= nil
					and floor.cacheLayer == layer
					and (
						ignoreWalls
						or block.cacheLayer ~= CacheLayer.walls
						or not block.fillsTile
						or world:isAccessible(tile.x, tile.y)
					)
				then
					floor:drawOut(tile)
				end
			end
		end
	end
end

-- A chunk's layer, drawn into a list of its own. waits: what it calls before each column of tiles, if it may take more than one of
-- the screen's frames.
local function cacheChunkLayer(
	self: FloorRenderer,
	cx: number,
	cy: number,
	layer: any,
	ignoreWalls: boolean,
	waits: (() -> ())?
): any
	local world = Vars().world
	local current = Core.batch
	local list = self.drawing or current:newList()
	self.drawing = nil

	local ok, why = pcall(function()
		if layer == CacheLayer.walls then
			FloorRenderer.growSprites = true
		end
		self.batch.list = list
		Core.batch = self.batch

		local left, bottom = cx * chunksize, cy * chunksize
		local right, top = left + chunksize, bottom + chunksize
		if FloorRenderer.dynamic then
			-- Of the chunks that are drawn before it. What reaches that far is a tree.
			if layer == CacheLayer.walls then
				drawOut(layer, ignoreWalls, left - 1, left - 1, bottom - 1, top)
				drawOut(layer, ignoreWalls, left, right - 1, bottom - 1, bottom - 1)
			end
		end

		for tilex = left, right - 1 do
			if waits ~= nil then
				-- Whoever draws meanwhile has the frame's own batch, and may draw another chunk with this one's.
				local grow = FloorRenderer.growSprites
				Core.batch, FloorRenderer.growSprites = current, false
				waits()
				current = Core.batch
				Core.batch, FloorRenderer.growSprites = self.batch, grow
				self.batch.list = list
			end
			for tiley = bottom, top - 1 do
				local tile = world:tile(tilex, tiley)
				if tile == nil then
					continue
				end
				local floor, block = tile:floor(), tile:block()

				if
					block.cacheLayer == layer
					and layer == CacheLayer.walls
					and not (tile:isDarkened() and tile.data >= 5)
				then
					block:drawBase(tile)
				elseif
					floor.cacheLayer == layer
					and (
						ignoreWalls
						or block.cacheLayer ~= CacheLayer.walls
						or not block.fillsTile
						or world:isAccessible(tile.x, tile.y)
					)
				then
					floor:drawBase(tile)
				elseif floor.cacheLayer ~= layer and layer ~= CacheLayer.walls then
					floor:drawNonLayer(tile, layer)
				end
			end
		end

		if FloorRenderer.dynamic then
			-- And of those that are drawn after it. A vent is drawn by its tile at the top right.
			local far = if layer == CacheLayer.walls then 0 else 1
			drawOut(layer, ignoreWalls, left, right - 1, top, top + far)
			drawOut(layer, ignoreWalls, right, right + far, bottom - 1, top + far)
		end
	end)
	Core.batch = current
	FloorRenderer.growSprites = false
	if not ok then
		error(why, 0)
	end

	if self.stamps == nil then
		self.stamps = current:newStamps()
	end
	local kept = list:pack(self.stamps)
	-- With stamps, pack empties what it is given.
	self.drawing = if self.stamps ~= nil then list else nil
	return ChunkMesh.new(
		kept,
		(self.cache :: any)[cx + 1][cy + 1],
		cx,
		cy,
		layer,
		cx * tilesize * chunksize - tilesize / 2,
		cy * tilesize * chunksize - tilesize / 2,
		(cx + 1) * tilesize * chunksize + tilesize / 2,
		(cy + 1) * tilesize * chunksize + tilesize / 2
	)
end

local function cacheChunk(self: FloorRenderer, cx: number, cy: number, ignoreWalls: boolean, waits: (() -> ())?)
	-- Another chunk may be looked through while this one waits.
	local world, used = Vars().world, if waits ~= nil then {} else self.used
	table.clear(used)

	for tilex = math.max(cx * chunksize - 1, 0), math.min((cx + 1) * chunksize, world:width() - 1) do
		if waits ~= nil and Spread.on() then
			waits()
		end
		for tiley = math.max(cy * chunksize - 1, 0), math.min((cy + 1) * chunksize, world:height() - 1) do
			local tile = world:rawTile(tilex, tiley)
			local cacheLayer = tile:block().cacheLayer
			local wall = not ignoreWalls and cacheLayer ~= CacheLayer.normal

			if wall then
				used[cacheLayer] = true
			end

			if not wall or world:isAccessible(tilex, tiley) then
				used[tile:floor().cacheLayer] = true
			end
		end
	end

	-- Upstream goes through the set of used layers in no order that lasts; each layer's list is its own. Another chunk may be drawn
	-- before this one is whole, so it is in its place only then.
	local drawn: { any } = {}
	for i, layer in CacheLayer.all do
		drawn[i] = used[layer] or false
	end
	for i, layer in CacheLayer.all do
		if drawn[i] then
			drawn[i] = cacheChunkLayer(self, cx, cy, layer, ignoreWalls, waits)
		end
	end

	local meshes = (self.cache :: any)[cx + 1][cy + 1]
	for i, mesh in drawn do
		if meshes[i] then
			meshes[i]:dispose()
		end
		meshes[i] = mesh
	end
end

-- Where a chunk that is seen can wait: for the next slice of a game that is played, or for a frame while a world loads.
local function pause()
	Threads.slice()
	Threads.rest()
end

-- Not upstream's: with dynamic, has the chunk that is needed next and isn't there yet. The nearest to the camera's middle comes
-- first. One in view is there after the call, and one of those around it after some calls, so once a frame. onlySeen: only those in view, as
-- something that is seen waits for the frame's time. Returns whether it made one of those.
function FloorRenderer.cacheAhead(self: FloorRenderer, onlySeen: boolean?): boolean
	local cache = self.cache
	if not FloorRenderer.dynamic or cache == nil or Lod.disable then
		return false
	end
	local minx, miny, maxx, maxy = seen(self)
	local position = Core.camera.position
	local middlex, middley = position.x / chunkunits - 0.5, position.y / chunkunits - 0.5
	local nearest, cx, cy = math.huge, -1, -1
	for x = minx - AHEAD, maxx + AHEAD do
		for y = miny - AHEAD, maxy + AHEAD do
			if inBounds(x, y, cache) and #cache[x + 1][y + 1] == 0 then
				local away = (x - middlex) ^ 2 + (y - middley) ^ 2
				if x < minx or x > maxx or y < miny or y > maxy then
					away += 1e6
				end
				if away < nearest then
					nearest, cx, cy = away, x, y
				end
			end
		end
	end
	if cx < 0 then
		self.ahead = nil
		return false
	elseif nearest < 1e6 then
		self.dirty[cx + 1][cy + 1] = false
		cacheChunk(self, cx, cy, false, pause)
		if
			FloorRenderer.jumps
			and cx == math.floor((position.x + pad) / chunkunits)
			and cy == math.floor((position.y + pad) / chunkunits)
		then
			for x = minx, maxx do
				for y = miny, maxy do
					if inBounds(x, y, cache) and #cache[x + 1][y + 1] == 0 then
						self.dirty[x + 1][y + 1] = false
						cacheChunk(self, x, y, false, pause)
					end
				end
			end
		end
		return true
	elseif onlySeen or FloorRenderer.stays then
		return false
	end

	-- One that was begun is finished, if nobody made it meanwhile and it is still near.
	local ahead = self.ahead
	if
		ahead == nil
		or #cache[ahead.x + 1][ahead.y + 1] > 0
		or ahead.x < minx - AHEAD
		or ahead.x > maxx + AHEAD
		or ahead.y < miny - AHEAD
		or ahead.y > maxy + AHEAD
	then
		-- Who changes a tile of it from here on marks it, and it is drawn anew when it is seen.
		self.dirty[cx + 1][cy + 1] = false
		ahead = { x = cx, y = cy, draws = coroutine.create(cacheChunk) }
		self.ahead = ahead
	end
	local begun = ahead :: Ahead
	local left = COLUMNS
	local function waits()
		if Spread.on() then
			coroutine.yield()
			return
		end
		left -= 1
		if left < 0 then
			coroutine.yield()
			left = COLUMNS - 1
		end
	end
	local ok: boolean, why: any = true, nil
	local function draw(): boolean
		ok, why = coroutine.resume(begun.draws, self, begun.x, begun.y, false, waits)
		return ok and coroutine.status(begun.draws) ~= "dead"
	end
	if Spread.on() then
		Spread.each(draw)
	else
		draw()
	end
	if not ok then
		self.ahead = nil
		error(why, 0)
	elseif coroutine.status(begun.draws) == "dead" then
		self.ahead = nil
	end
	return false
end

function FloorRenderer.drawFloor(self: FloorRenderer, processChanges: boolean?, cacheIgnoreWalls: boolean?)
	local process = processChanges ~= false
	-- The game's own frames get what isn't there yet from cacheAhead. A picture of the whole map (Renderer.takeMapScreenshot) is one frame.
	local ahead = FloorRenderer.dynamic and processChanges == nil and not Lod.disable
	local cache = self.cache
	if cache == nil then
		return
	end

	local minx, miny, maxx, maxy = range(self)
	local layers = #CacheLayer.all
	local drawnLayers, drawnLayerSet, dirty = self.drawnLayers, self.drawnLayerSet, self.dirty

	drawnLayers:clear()
	drawnLayerSet:clear()

	local bounds = Core.camera:bounds(Tmp.r3)

	-- preliminary layer check
	for x = minx, maxx do
		for y = miny, maxy do
			if not inBounds(x, y, cache) then
				continue
			end

			local none = #cache[x + 1][y + 1] == 0
			if none and ahead then
				continue
			elseif none or (dirty[x + 1][y + 1] and process) then
				dirty[x + 1][y + 1] = false
				-- A fill of the map editor's changes them all.
				Threads.rest()
				cacheChunk(self, x, y, cacheIgnoreWalls == true)
			end

			local chunk = cache[x + 1][y + 1]

			-- loop through all layers, and add layer index if it exists
			for i = 0, layers - 1 do
				local mesh = chunk[i + 1]
				if mesh and i ~= CacheLayer.walls.id and mesh.bounds:overlaps(bounds) then
					drawnLayerSet:add(i)
				end
			end
		end
	end

	drawnLayerSet:each(function(i: number)
		drawnLayers:add(i)
	end)

	drawnLayers:sort()

	self:beginDraw()

	for i = 0, drawnLayers.size - 1 do
		self:drawLayer(CacheLayer.all[drawnLayers:get(i) + 1])
	end

	self.underwaterDraw:clear()
end

function FloorRenderer.drawUnderwater(self: FloorRenderer, run: () -> ())
	self.underwaterDraw:add(run)
end

function FloorRenderer.beginDraw(self: FloorRenderer)
	if self.cache == nil then
		return
	end

	Draw.flush()
end

function FloorRenderer.drawLayer(self: FloorRenderer, layer: any, checkChanges: boolean?)
	local cache = self.cache
	if cache == nil then
		return
	end

	local minx, miny, maxx, maxy = range(self)
	local dirty = self.dirty

	layer:begin()

	local bounds = Core.camera:bounds(Tmp.r3)

	for x = minx, maxx do
		for y = miny, maxy do
			if not inBounds(x, y, cache) or #cache[x + 1][y + 1] == 0 then
				continue
			end

			if dirty[x + 1][y + 1] and checkChanges then
				dirty[x + 1][y + 1] = false
				Threads.rest()
				cacheChunk(self, x, y, false)
			end

			local mesh = cache[x + 1][y + 1][layer.id + 1]

			if mesh and mesh.bounds:overlaps(bounds) then
				Core.batch:call(mesh)
			end
		end
	end

	-- every underwater object needs to be drawn once per cache layer, which sucks.
	if layer.liquid and self.underwaterDraw.size > 0 then
		Draw.blend(FloorRenderer.underwaterBlend)

		for _, run in self.underwaterDraw do
			run()
		end

		Draw.flush()
		Draw.blend(Blending.normal)
		self:beginDraw()
	end

	layer:end_()
end

function FloorRenderer.reload(self: FloorRenderer, ignoreWalls: boolean?)
	Threads.rest()
	-- dispose all old meshes
	if self.cache ~= nil then
		for _, x in self.cache do
			for _, y in x do
				for _, mesh in y do
					if mesh then
						mesh:dispose()
					end
				end
			end
		end
	end

	self.ahead = nil
	local dynamic = FloorRenderer.dynamic and ignoreWalls == nil
	local world = Vars().world
	local chunksx, chunksy = Mathf.ceil(world:width() / chunksize), Mathf.ceil(world:height() / chunksize)
	local cache, dirty = table.create(chunksx), table.create(chunksx)
	for x = 1, chunksx do
		cache[x] = table.create(chunksy)
		dirty[x] = table.create(chunksy, false)
		for y = 1, chunksy do
			cache[x][y] = if dynamic then {} else table.create(#CacheLayer.all, false)
		end
	end
	self.cache, self.dirty, self.stamps, self.drawing = cache, dirty, nil, nil

	self.texture = Core.atlas:find("grass1").texture
	self.error = Core.atlas:find("env-error")
	self.batch.texture, self.batch.error = self.texture, self.error

	-- pre-cache chunks
	if not dynamic then
		Time.mark()

		for x = 0, chunksx - 1 do
			for y = 0, chunksy - 1 do
				Threads.rest()
				cacheChunk(self, x, y, ignoreWalls == true)
			end
		end

		Log.debug("Generated world mesh: @ms", { Time.elapsed() })
	else
		local minx, miny, maxx, maxy = seen(self)
		for x = minx, maxx do
			for y = miny, maxy do
				cacheChunk(self, x, y, false, Threads.rest)
			end
		end
	end
end

return FloorRenderer
