--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/BlockRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a chunk of cached blocks is a draw list of its own, and the set of tiles whose darkness changed isn't gone through while it is empty and lets go of a large table.

-- Draws the world's blocks, with their shadows, the darkness in walls, and their lights.
--
-- Blocks that only change when something happens to them are cached: a chunk of 30 by 30 tiles is, for each
-- BuildingCacheLayer, a draw list that the frame's list says to draw, as a chunk of the floor is (FloorRenderer's header
-- has the step). The shadows and the darkness are frame buffers of a pixel to a tile.
--
-- The translation:
--   - Upstream puts the chunks of a layer in SpriteCaches, three chunks to a cache, to make few draw calls. Here a
--     CacheChunk holds its list, and queuedCacheDraws holds the chunks to draw. A chunk still has the index of the
--     SpriteCache upstream gives it, since a frame draws them cache by cache. Once a chunk of the last one is cached
--     anew, that one has no more room, whatever is left: SpriteCache.getSpriteCapacity() is the limit of its buffer,
--     which endCache() then sets to what is used.
--   - A quadtree's items are tiles, and its hitbox is the subclass's, as upstream's. newQuadtree makes the four.
--   - blockDrawCountDebug, which counts the SpriteBatch's draws, is left out.
--   - With BlockRenderer.later, the trees get what is near the camera, and the rest as it comes near (Waiting). What reaches further than FAR
--     is in them at once, wherever it is, so that a query finds what upstream's does.
--   - What processBlocks asks of a block in sight changes only with the block, but for its team and its power's links. So the trees of blocks and of
--     their lights keep the answers (TileTree.gather), and as the camera moves only those are asked that weren't in sight yet. A building is in a tree
--     once, so procLights isn't needed.
--   - Where a host spreads work over frames (Spread), updateDarkness leaves the darkness as it is, and drawDarkness then draws it anew from
--     the old area's edge outward (Sweep). A world just loaded has all of it at once, and what is there at the end is the same.
--   - removeFloorIndex and its kin, invalidateTile and recordIndex take a tile. processShadows' arguments are optional.
local BuildingCacheLayer = require("./BuildingCacheLayer")
local CacheBatch = require("../arc/graphics/g2d/CacheBatch")
local CacheLayer = require("./CacheLayer")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local EventType = require("../game/EventType")
local Events = require("../arc/Events")
local Fill = require("../arc/graphics/g2d/Fill")
local FloorRenderer = require("./FloorRenderer")
local FrameBuffer = require("../arc/graphics/gl/FrameBuffer")
local Idle = require("../entities/Idle")
local IntSeq = require("../arc/struct/IntSeq")
local IntSet = require("../arc/struct/IntSet")
local Layer = require("./Layer")
local Lines = require("../arc/graphics/g2d/Lines")
local Lod = require("./Lod")
local Long = require("../java/Long")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Point2 = require("../arc/math/geom/Point2")
local QuadTree = require("../arc/math/geom/QuadTree")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")
local Shaders = require("./Shaders")
local Spread = require("./Spread")
local Sweep = require("./Sweep")
local Texture = require("../arc/graphics/Texture")
local Threads = require("../arc/util/Threads")
local Time = require("../arc/util/Time")
local TileTree = require("./TileTree")
local Tmp = require("../arc/util/Tmp")
local Waiting = require("./Waiting")

local f32, idiv, toInt = Num.f32, Num.idiv, Num.toInt

local tilesize = 8
-- How many shadows to draw between two calls of Threads.rest: a fill of the map editor's has one for each tile.
local REST = 2048
-- How many blocks to draw between two places to wait for the screen's next frame.
local SLICE = 16
-- A block whose hitbox in a tree is wider than this many tiles is there wherever the camera is.
local FAR = 16
-- How many tiles around what the camera sees are made ready ahead, a square a frame.
local AHEAD = 16
-- How many squares of what waits come in one call of cacheAhead: with buildings on them that is as much as a chunk of the floor.
local SQUARES = 8
-- How far from the edge of the area that can be played a tile is dark for it at most (World.edgeDarkness), and one more.
local EDGE = 3
-- For how many tiles whose darkness changed their set keeps its room: a wall in a map changes 81, and a fill thousands.
local DARK = 200

local BlockRenderer = {}
BlockRenderer.__index = BlockRenderer

-- TODO cracks take up far to much space, so I had to limit it to 7. this means larger blocks won't have cracks - draw
-- tiling mirrored stuff instead?
BlockRenderer.crackRegions = 8
BlockRenderer.maxCrackSize = 7
BlockRenderer.chunkSize = 30
BlockRenderer.maxSpritesPerCacheTile = 6
BlockRenderer.drawQuadtreeDebug = false
-- Not upstream's: whether the shadows and the darkness of a world just loaded are drawn with fewer rectangles, for a host
-- to say. The pixels are the same.
BlockRenderer.joins = false
-- Nor this: whether the trees of a world just loaded get only what is near the camera, and the rest as the camera comes near it. The same
-- is drawn, but what lies in one layer comes in another order.
BlockRenderer.later = false

BlockRenderer.shadowColor = Color.new(0, 0, 0, f32(0.71))
BlockRenderer.blendShadowColor = Color.white:cpy():lerp(Color.black, BlockRenderer.shadowColor.a)

local chunkSize = BlockRenderer.chunkSize
local amount = BuildingCacheLayer.amount
-- How many chunks a SpriteCache of 16382 sprites has room for.
local chunksPerCache = 16382 // (chunkSize * chunkSize * BlockRenderer.maxSpritesPerCacheTile)

-- Vars and what uses blocks are required on first use: the blocks require this module (CLAUDE.md, rule 3).
local vars: any
local PowerNode: any
local Blocks: any

local function Vars(): any
	if vars == nil then
		vars = (require :: any)("../Vars")
	end
	return vars
end

-- For a global of Vars that the host hasn't made.
local function missing(what: string): never
	error(`BlockRenderer: {what} isn't set`, 3)
end

local function air(): any
	if Blocks == nil then
		Blocks = (require :: any)("../content/Blocks")
	end
	return Blocks.air or Vars().content:block("air")
end

local function Floor(): any
	return (require :: any)("../world/blocks/environment/Floor")
end

local function playerTeam(): any
	local player = Vars().player
	if player == nil then
		return missing("Vars.player")
	end
	return player.team
end

-- A chunk of cached blocks. By layer, from 1: caches is the step that draws the layer's list, or false.
type CacheChunk = { caches: { any }, dirty: { boolean }, spriteCacheIndices: { number }, lastSeenTeam: any }

local function newCacheChunk(): CacheChunk
	return {
		caches = table.create(amount, false) :: { any },
		dirty = table.create(amount, true),
		spriteCacheIndices = table.create(amount, 0),
		lastSeenTeam = nil,
	}
end

-- A QuadTree<Tile> whose hitbox is size(tile) wide around where the tile is, or off the tile by its block's offset.
local function quadtree(size: (any) -> number, offset: boolean): any
	-- A tile leaves the tree before what is on it changes.
	local class: any = setmetatable({}, TileTree)
	class.__index = class

	function class.new(bounds: Rect.Rect): any
		return setmetatable(TileTree.new(bounds), class)
	end

	function class.hitbox(_self: any, tile: any)
		local width = size(tile)
		local off = if offset then tile:block().offset else 0
		QuadTree.tmp:setCentered(tile:worldx() + off, tile:worldy() + off, width, width)
	end

	function class.newChild(_self: any, rect: Rect.Rect): any
		return class.new(rect)
	end

	return class
end

local BlockQuadtree = quadtree(function(tile: any): number
	return tile:block().clipSize
end, true)
local BlockLightQuadtree = quadtree(function(tile: any): number
	return tile:block().lightClipSize
end, true)
local OverlayQuadtree = quadtree(function(tile: any): number
	return tile:overlay().lightClipSize
end, false)
local FloorQuadtree = quadtree(function(tile: any): number
	return tile:floor().lightClipSize
end, false)

export type BlockRenderer = any

-- Some buildings take from the random source only while they are seen: one that rests is asked again (Idle.luau).
local function setVisible(build: any, visible: boolean)
	if build.wasVisible ~= visible then
		build.wasVisible = visible
		Idle.wake(build)
	end
end

-- Whether a block's hitbox reaches further than what waits near the camera is looked for.
local function isFar(block: any): boolean
	return math.max(block.clipSize, block.lightClipSize) > FAR * tilesize
end

-- How far from the camera's bounds a tile can be that reaches into them, and isn't far: in tiles, and one more for a block's offset.
local function reach(): number
	local widest = FAR * tilesize
	for _, block in Vars().content:blocks() do
		if block.emitLight and Floor().instanceOf(block) then
			widest = math.max(widest, block.lightClipSize)
		end
	end
	return Mathf.ceil(widest / 2 / tilesize) + 1
end

-- Whether the tile comes to the trees with its square, as it is then. Until then nothing of it is in one.
local function waits(self: BlockRenderer, tile: any): boolean
	return self.waiting.count > 0 and self.waiting:has(tile.x, tile.y) and not isFar(tile:block())
end

-- Has all in the trees that reaches into these tiles, or, of what is there, `most` squares. Returns how many it put there.
local function fetch(self: BlockRenderer, x1: number, y1: number, x2: number, y2: number, most: number): number
	local waiting = self.waiting
	if waiting.count == 0 then
		return 0
	end
	local reaches = self.reach
	return waiting:take(
		Vars().world.tiles,
		x1 - reaches,
		y1 - reaches,
		x2 + reaches,
		y2 + reaches,
		most,
		function(tile: any)
			if not isFar(tile:block()) then
				self:recordIndex(tile)
			end
		end
	)
end

function BlockRenderer.new(): BlockRenderer
	local self: any = setmetatable({}, BlockRenderer)

	self.floor = FloorRenderer.new()
	-- By size and crack, from 1.
	self.cracks = nil

	self.chunksToDraw = IntSeq.new()
	self.chunksToDrawSet = IntSet.new()
	self.tileview = Seq.new(false)
	self.tileExtraCachedView = Seq.new(false)
	self.tileWithConsumerView = Seq.new(false)
	self.lightview = Seq.new(false)
	-- TODO I don't like this system
	self.updateFloors = Seq.new()

	self.hadMapLimit = false
	self.lastCamX, self.lastCamY, self.lastRangeX, self.lastRangeY = 0, 0, 0, 0
	self.lastTeam = nil
	self.brokenFade = 0
	self.shadows = FrameBuffer.new()
	self.dark = FrameBuffer.new()
	-- The world whose darkness is there, the area it is of, and what draws it anew over some frames, if anything does.
	self.darkTiles, self.darkArea = nil, nil
	self.sweep = nil
	self.outArray2 = Seq.new()
	-- A tile, or false for one that isn't in the world, which upstream's holds as null.
	self.shadowEvents = Seq.new()
	self.darkEvents = IntSet.new()
	-- Where recacheWall was last asked for, in which tiles, and how often the minimap had been emptied then.
	self.wallX, self.wallY, self.wallTiles, self.wallEmptied = math.huge, math.huge, nil, nil
	self.procLinks = IntSet.new()

	self.blockTree = BlockQuadtree.new(Rect.new(0, 0, 1, 1))
	self.blockCachedTree = BlockQuadtree.new(Rect.new(0, 0, 1, 1))
	self.blockLightTree = BlockLightQuadtree.new(Rect.new(0, 0, 1, 1))
	self.overlayTree = OverlayQuadtree.new(Rect.new(0, 0, 1, 1))
	self.floorTree = FloorQuadtree.new(Rect.new(0, 0, 1, 1))
	-- What isn't in the trees yet, how many tiles from where it is looked for it can be, and whether some may be ahead of the camera.
	self.waiting, self.reach, self.ahead = Waiting.new(1, 1), 0, false

	-- By chunk x and y, from 1: a CacheChunk or false.
	self.cacheChunks = nil
	self.cbatch = CacheBatch.new(nil)
	-- What the chunks' sprites have the same of, once there is one.
	self.stamps = nil

	-- By layer, from 1: how many SpriteCaches there are, and how many more chunks the last has room for; the indices of
	-- those the frame draws from; and by such an index, from 1, the chunks it draws.
	self.spriteCaches, self.spriteCacheRoom = table.create(amount, 0), table.create(amount, 0)
	self.queuedCacheIndices = {}
	self.queuedCacheDraws = {}
	for i = 1, amount do
		self.queuedCacheIndices[i] = {}
		self.queuedCacheDraws[i] = {}
	end
	self.dirtyChunks = IntSet.new()

	Events.on(EventType.ClientLoadEvent, function()
		self.cracks = table.create(BlockRenderer.maxCrackSize)
		for size = 1, BlockRenderer.maxCrackSize do
			self.cracks[size] = table.create(BlockRenderer.crackRegions)
			for i = 0, BlockRenderer.crackRegions - 1 do
				self.cracks[size][i + 1] = Core.atlas:find(`cracks-{size}-{i}`)
			end
		end
	end)

	Events.on(EventType.WorldLoadEvent, function()
		self:reload()
	end)

	-- sometimes darkness gets disabled.
	Events.run(EventType.Trigger.newGame, function()
		if self.hadMapLimit and not Vars().state.rules.limitMapArea then
			self:updateDarkness()
			Vars().renderer.minimap:updateAll()
		end
	end)

	Events.on(EventType.TilePreChangeEvent, function(event: any)
		local tile = event.tile
		if tile:block().drawCached then
			self:recacheBuilding(tile:block().buildingCacheLayer, tile)
		end

		if self:indexBlock(tile) then
			self.blockTree:remove(tile)
			self.blockLightTree:remove(tile)
		end
		if self:indexBlockCached(tile) then
			self.blockCachedTree:remove(tile)
		end
		if self:indexFloor(tile) then
			self.floorTree:remove(tile)
		end
		if self:indexOverlay(tile) then
			self.overlayTree:remove(tile)
		end
	end)

	Events.on(EventType.TileChangeEvent, function(event: any)
		local tile = event.tile
		local visible = tile.build == nil or not tile.build:inFogTo(playerTeam())
		if tile.build ~= nil then
			setVisible(tile.build, visible)
		end

		if tile:block().drawCached then
			self:recacheBuilding(tile:block().buildingCacheLayer, tile)
		end

		if visible then
			self.shadowEvents:add(tile)
		end

		local camera = Core.camera
		local avgx, avgy = toInt(f32(camera.position.x / tilesize)), toInt(f32(camera.position.y / tilesize))
		local rangex = toInt(f32(camera.width / tilesize / 2)) + 2
		local rangey = toInt(f32(camera.height / tilesize / 2)) + 2

		if math.abs(avgx - tile.x) <= rangex and math.abs(avgy - tile.y) <= rangey then
			self.lastCamX, self.lastCamY = -99, -99 -- invalidate camera position so blocks get updated
		end

		self:invalidateTile(tile)
		if not waits(self, tile) then
			self:recordIndex(tile)
		end
	end)

	return self
end

function BlockRenderer.recacheBuilding(self: BlockRenderer, layer: any, tile: any)
	local cacheChunks = self.cacheChunks
	if cacheChunks == nil then
		return
	end

	local cx, cy = idiv(tile.x, chunkSize), idiv(tile.y, chunkSize)

	if cx < 0 or cy < 0 or cx >= #cacheChunks or cy >= #cacheChunks[1] then
		return
	end

	local chunk = cacheChunks[cx + 1][cy + 1]

	if not chunk then
		return
	end

	chunk.dirty[layer.ordinal + 1] = true
	local packed = Point2.pack(cx, cy)
	-- don't re-cache the chunk unless it was in view
	if self.chunksToDrawSet:contains(packed) then
		self.dirtyChunks:add(packed)
	end
end

-- layer is a BuildingCacheLayer's ordinal.
function BlockRenderer.cacheChunk(self: BlockRenderer, layer: number, cx: number, cy: number)
	local chunk = self.cacheChunks[cx + 1][cy + 1]
	if not chunk then
		chunk = newCacheChunk()
		self.cacheChunks[cx + 1][cy + 1] = chunk
	end

	local lastBatch = Core.batch
	local cache = lastBatch:newList()
	local cbatch = self.cbatch
	cbatch.cache = cache

	Draw.flush()
	local pteam = playerTeam()
	Core.batch = cbatch
	local ok, why = pcall(function()
		chunk.lastSeenTeam = pteam
		local x1, y1 = cx * chunkSize, cy * chunkSize
		local x2, y2 = x1 + chunkSize, y1 + chunkSize
		local size = chunkSize * tilesize
		fetch(self, x1, y1, x2, y2, math.huge)

		self.blockCachedTree:intersect(x1 * tilesize, y1 * tilesize, size, size, function(tile: any)
			local block, build = tile:block(), tile.build
			-- only draw blocks strictly inside the chunk
			if
				not (tile.x >= x1 and tile.x < x2 and tile.y >= y1 and tile.y < y2)
				or not block.drawCached
				or block.buildingCacheLayer.ordinal ~= layer
			then
				return
			end

			local visible = build == nil or not build:inFogTo(pteam)

			if visible or build.wasVisible then
				block:drawBaseCached(tile)
				Draw.reset()
				Draw.z(Layer.block)

				if build ~= nil and build.team ~= pteam and build.block.drawTeamOverlay then
					build:drawTeam()
					Draw.z(Layer.block)
				end
				Draw.reset()
			end
		end)
	end)
	Core.batch = lastBatch
	if not ok then
		error(why, 0)
	end

	chunk.dirty[layer + 1] = false
	local old = chunk.caches[layer + 1]
	if old then
		old.disposed = true
		if chunk.spriteCacheIndices[layer + 1] == self.spriteCaches[layer + 1] - 1 then
			self.spriteCacheRoom[layer + 1] = 0
		end
	else
		if self.spriteCacheRoom[layer + 1] == 0 then
			self.spriteCaches[layer + 1] += 1
			self.spriteCacheRoom[layer + 1] = chunksPerCache
		end
		self.spriteCacheRoom[layer + 1] -= 1
		local index = self.spriteCaches[layer + 1] - 1
		chunk.spriteCacheIndices[layer + 1] = index
		self.queuedCacheDraws[layer + 1][index + 1] = self.queuedCacheDraws[layer + 1][index + 1] or {}
	end
	if self.stamps == nil then
		self.stamps = lastBatch:newStamps()
	end
	chunk.caches[layer + 1] = {
		name = "list",
		-- As FloorRenderer's: a base has tens of thousands of the same few sprites.
		list = cache:pack(self.stamps),
		spot = `blocks {layer} {cx} {cy}`,
		layer = BuildingCacheLayer.all[layer + 1],
		disposed = false,
	}
end

-- Fills in what the shadow buffer shows of a tile, a pixel.
local function pixel(tile: any)
	Fill.rect(tile.x + 0.5, tile.y + 0.5, 1, 1)
end

-- The pixels of a whole world, given row by row. With BlockRenderer.joins, neighbors of one color are one rectangle, where
-- upstream draws each. A map has tens of thousands. `color` is anything that differs when the color does, and `use` makes it Draw's.
local function rows(use: ((color: number) -> ())?): ((x: number, y: number, color: number) -> (), () -> ())
	local fromX, toX, atY, last = 0, 0, -1, 0
	local joins = BlockRenderer.joins
	local function finish()
		if atY >= 0 then
			if use ~= nil then
				use(last)
			end
			Fill.rect((fromX + toX) / 2, atY + 0.5, toX - fromX, 1)
			atY = -1
		end
	end
	return function(x: number, y: number, color: number)
		if joins and y == atY and x == toX and color == last then
			toX = x + 1
			return
		end
		finish()
		fromX, toX, atY, last = x, x + 1, y, color
	end,
		finish
end

-- For a pass over a whole world: whether tiles of a kind can be in one of the trees or be drawn each frame. Most can't be, and
-- needn't be asked one by one. known: what is known of the blocks, or of the floors.
local function indexes(known: { [any]: boolean }, block: any): boolean
	-- Air, and a wall that the floor's lists have (indexBlock, indexBlockCached).
	local can = (block ~= air() and block.cacheLayer == CacheLayer.normal) or block.drawCached == true
	known[block] = can
	return can
end

local function indexesFloor(known: { [any]: boolean }, floor: any): boolean
	-- indexOverlay, indexFloor
	local can = floor.emitLight == true or floor.updateRender ~= Floor().updateRender
	known[floor] = can
	return can
end

function BlockRenderer.reload(self: BlockRenderer)
	Threads.rest()
	local world, state = Vars().world, Vars().state
	local pteam = playerTeam()
	local width, height = world:unitWidth(), world:unitHeight()
	self.blockTree = BlockQuadtree.new(Rect.new(0, 0, width, height))
	self.blockCachedTree = BlockQuadtree.new(Rect.new(0, 0, width, height))
	self.blockLightTree = BlockLightQuadtree.new(Rect.new(0, 0, width, height))
	self.overlayTree = OverlayQuadtree.new(Rect.new(0, 0, width, height))
	self.floorTree = FloorQuadtree.new(Rect.new(0, 0, width, height))
	local waiting = Waiting.new(world:width(), world:height())
	self.waiting, self.reach, self.ahead = waiting, reach(), true

	if self.cacheChunks ~= nil then
		for _, column in self.cacheChunks do
			for _, chunk in column do
				if chunk then
					for _, cache in chunk.caches do
						if cache then
							cache.disposed = true
						end
					end
				end
			end
		end
	end
	self.spriteCaches, self.spriteCacheRoom = table.create(amount, 0), table.create(amount, 0)
	local chunksx, chunksy = Mathf.ceil(world:width() / chunkSize), Mathf.ceil(world:height() / chunkSize)
	self.stamps = nil
	self.cacheChunks = table.create(chunksx)
	for x = 1, chunksx do
		self.cacheChunks[x] = table.create(chunksy, false)
	end

	self.shadowEvents:clear()
	self.updateFloors:clear()
	self.lastCamX, self.lastCamY = -99, -99 -- invalidate camera position so blocks get updated
	self.hadMapLimit = state.rules.limitMapArea

	local shadows = self.shadows
	shadows:getTexture():setFilter(Texture.TextureFilter.linear, Texture.TextureFilter.linear)
	shadows:resize(world:width(), world:height())
	shadows:begin(Color.white)
	Draw.proj(0, 0, shadows:getWidth(), shadows:getHeight())

	Draw.color(BlockRenderer.blendShadowColor)

	local UpdateRenderState = Floor().UpdateRenderState
	local flagHi, flagLo = Long.shl(0, 1, pteam.id % 64) -- as Java shifts
	local add, finish = rows()
	local blocks: { [any]: boolean }, floors: { [any]: boolean } = {}, {}
	for _, tile in world.tiles do
		if tile.x == 0 then
			Threads.rest()
		end
		local block, floor, overlay = tile:block(), tile:floor(), tile:overlay()
		local inBlocks, inFloors, inOverlays = blocks[block], floors[floor], floors[overlay]
		if inBlocks == nil then
			inBlocks = indexes(blocks, block)
		end
		if inFloors == nil then
			inFloors = indexesFloor(floors, floor)
		end
		if inOverlays == nil then
			inOverlays = indexesFloor(floors, overlay)
		end
		if inBlocks or inFloors or inOverlays then
			if not BlockRenderer.later or isFar(block) then
				self:recordIndex(tile)
			else
				waiting:add(tile.x, tile.y)
			end

			if floor:updateRender(tile) then
				self.updateFloors:add(UpdateRenderState.new(tile, floor))
			end

			if overlay:updateRender(tile) then
				self.updateFloors:add(UpdateRenderState.new(tile, overlay))
			end
		end

		local build = tile.build
		if build ~= nil then
			local seenHi, seenLo = Long.band(build.visibleFlagsHi, build.visibleFlagsLo, flagHi, flagLo)
			if tile:team() == pteam or not state.rules.fog or seenHi ~= 0 or seenLo ~= 0 then
				setVisible(build, true)
			end
		end

		if block:displayShadow(tile) and (build == nil or build.wasVisible) then
			add(tile.x, tile.y, 0)
		end
	end

	finish()
	Draw.flush()
	Draw.color()
	shadows:end_()

	Threads.rest()
	self.darkTiles = nil
	self:updateDarkness()
end

function BlockRenderer.updateShadows(self: BlockRenderer, ignoreBuildings: boolean, ignoreTerrain: boolean)
	local world, shadows = Vars().world, self.shadows
	shadows:getTexture():setFilter(Texture.TextureFilter.linear, Texture.TextureFilter.linear)
	shadows:resize(world:width(), world:height())
	shadows:begin(Color.white)
	Draw.proj(0, 0, shadows:getWidth(), shadows:getHeight())

	Draw.color(BlockRenderer.blendShadowColor)

	local add, finish = rows()
	for _, tile in world.tiles do
		if tile.x == 0 then
			Threads.rest()
		end
		local block = tile:block()
		if
			block:displayShadow(tile)
			and (tile.build == nil or tile.build.wasVisible)
			and not (ignoreBuildings and not block:isStatic())
			and not (ignoreTerrain and block:isStatic())
		then
			add(tile.x, tile.y, 0)
		end
	end

	finish()
	Draw.flush()
	Draw.color()
	shadows:end_()
end

-- The brightness of a tile in the dark.
local function brightness(darkness: number): number
	return f32(1 - math.min(f32(f32(darkness + 0.5) / 4), 1))
end

-- The tiles that aren't dark for the map's limits: left, bottom, right and top.
local function areaOf(world: any, rules: any): Sweep.Box
	if rules.limitMapArea then
		return {
			rules.limitX,
			rules.limitY,
			rules.limitX + rules.limitWidth - 1,
			rules.limitY + rules.limitHeight - 1,
		}
	end
	return { 0, 0, world:width() - 1, world:height() - 1 }
end

-- What both boxes have, without so many tiles at its edges.
local function common(a: Sweep.Box, b: Sweep.Box, edge: number): Sweep.Box
	return {
		math.max(a[1], b[1]) + edge,
		math.max(a[2], b[2]) + edge,
		math.min(a[3], b[3]) - edge,
		math.min(a[4], b[4]) - edge,
	}
end

-- Has drawDarkness draw it anew, a part in each frame.
local function sweep(self: BlockRenderer)
	local world, rules = Vars().world, Vars().state.rules
	local area = areaOf(world, rules)
	local from = common(self.darkArea, area, EDGE)
	-- While one goes on, what is between its area and the one before is only partly there.
	local under = self.sweep
	if under ~= nil then
		from = common(from, under.from, 0)
	end
	self.darkArea = area
	self.sweep = { from = from, area = area, edge = world:edgeDarkness(), rows = nil }
end

-- Draws the next part of that, into the buffer.
local function sweepOn(self: BlockRenderer)
	local tiles = Vars().world.tiles
	local width, height = tiles.width, tiles.height
	local under = self.sweep
	local area, edge = under.area, under.edge
	if under.rows == nil then
		local bounds = Core.camera:bounds(Tmp.r3)
		under.rows = Sweep.new(
			width,
			height,
			under.from,
			common({ 0, 0, width - 1, height - 1 }, {
				bounds.x // tilesize - 1,
				bounds.y // tilesize - 1,
				(bounds.x + bounds.width) // tilesize + 2,
				(bounds.y + bounds.height) // tilesize + 2,
			}, 0)
		)
	end
	local array = tiles.array
	local function fill(x: number, x2: number, y: number, light: number)
		if x <= x2 then
			Draw.colorl(light)
			Fill.rect((x + x2 + 1) / 2, y + 0.5, x2 - x + 1, 1)
		end
	end
	local function draw(x: number, x2: number, y: number)
		if y < area[2] or y > area[4] then
			fill(x, x2, y, 0)
			return
		end
		local first, last = math.max(x, area[1]), math.min(x2, area[3])
		if first > last then
			fill(x, x2, y, 0)
			return
		end
		fill(x, first - 1, y, 0)
		local start, before = first, -1
		for at = first, last do
			local tile = array[y * width + at + 1]
			-- As in updateDarkness.
			local darkness = edge(at, y)
			if tile:isDarkened() then
				darkness = math.max(darkness, tile.data)
			end
			if darkness ~= before then
				if before >= 0 then
					fill(start, at - 1, y, if before > 0 then brightness(before) else 1)
				end
				start, before = at, darkness
			end
		end
		fill(start, last, y, if before > 0 then brightness(before) else 1)
		fill(last + 1, x2, y, 0)
	end
	local order = under.rows
	local more = Spread.each(function(): boolean
		return order:step(draw)
	end)
	if not more then
		self.sweep = nil
	end
end

function BlockRenderer.updateDarkness(self: BlockRenderer)
	local world, rules, dark = Vars().world, Vars().state.rules, self.dark
	self.darkEvents:clear(DARK)
	if Spread.on() and self.darkTiles == world.tiles then
		sweep(self)
		return
	end
	self.darkTiles, self.darkArea, self.sweep = world.tiles, areaOf(world, rules), nil
	dark:getTexture():setFilter(Texture.TextureFilter.linear)
	dark:resize(world:width(), world:height())
	-- fill darkness with black when map area is limited
	dark:begin(if rules.limitMapArea then Color.black else Color.white)

	Draw.proj(0, 0, dark:getWidth(), dark:getHeight())

	-- clear out initial starting area
	if rules.limitMapArea then
		Draw.color(Color.white)
		Fill.crect(rules.limitX, rules.limitY, rules.limitWidth, rules.limitHeight)
	end

	local add, finish = rows(function(darkness: number)
		Draw.colorl(brightness(darkness))
	end)
	local edge = world:edgeDarkness()
	for _, tile in world.tiles do
		if tile.x == 0 then
			Threads.rest()
		end
		-- skip lighting outside rect
		if
			rules.limitMapArea
			and not Rect.contains(
				rules.limitX,
				rules.limitY,
				rules.limitWidth - 1,
				rules.limitHeight - 1,
				tile.x,
				tile.y
			)
		then
			continue
		end

		-- World.getDarkness
		local darkness = edge(tile.x, tile.y)
		if tile:isDarkened() then
			darkness = math.max(darkness, tile.data)
		end

		if darkness > 0 then
			add(tile.x, tile.y, darkness)
		end
	end

	finish()
	Draw.flush()
	Draw.color()
	dark:end_()
end

function BlockRenderer.invalidateTile(self: BlockRenderer, tile: any)
	local camera = Core.camera
	local avgx, avgy = toInt(f32(camera.position.x / tilesize)), toInt(f32(camera.position.y / tilesize))
	local rangex = toInt(f32(camera.width / tilesize / 2)) + 3
	local rangey = toInt(f32(camera.height / tilesize / 2)) + 3

	if math.abs(avgx - tile.x) <= rangex and math.abs(avgy - tile.y) <= rangey then
		self.lastCamX, self.lastCamY = -99, -99 -- invalidate camera position so blocks get updated
	end
end

function BlockRenderer.getShadowBuffer(self: BlockRenderer): any
	return self.shadows
end

function BlockRenderer.removeFloorIndex(self: BlockRenderer, tile: any)
	if self:indexFloor(tile) then
		self.floorTree:remove(tile)
	end
end

function BlockRenderer.addFloorIndex(self: BlockRenderer, tile: any)
	if not waits(self, tile) and self:indexFloor(tile) then
		self.floorTree:insert(tile)
	end
end

function BlockRenderer.removeOverlayIndex(self: BlockRenderer, tile: any)
	if self:indexOverlay(tile) then
		self.overlayTree:remove(tile)
	end
end

function BlockRenderer.addOverlayIndex(self: BlockRenderer, tile: any)
	if not waits(self, tile) and self:indexOverlay(tile) then
		self.overlayTree:insert(tile)
	end
end

function BlockRenderer.indexBlock(_self: BlockRenderer, tile: any): boolean
	local block = tile:block()
	return tile:isCenter() and block ~= air() and block.cacheLayer == CacheLayer.normal
end

function BlockRenderer.indexBlockCached(_self: BlockRenderer, tile: any): boolean
	return tile:isCenter() and tile:block().drawCached
end

function BlockRenderer.indexOverlay(_self: BlockRenderer, tile: any): boolean
	return not tile:block().obstructsLight and tile:overlay().emitLight and Vars().world:getDarkness(tile.x, tile.y) < 3
end

function BlockRenderer.indexFloor(_self: BlockRenderer, tile: any): boolean
	return not tile:block().obstructsLight and tile:floor().emitLight and Vars().world:getDarkness(tile.x, tile.y) < 3
end

function BlockRenderer.recordIndex(self: BlockRenderer, tile: any)
	if self:indexBlock(tile) then
		self.blockTree:insert(tile)
		self.blockLightTree:insert(tile)
	end

	if self:indexBlockCached(tile) then
		self.blockCachedTree:insert(tile)
	end
	if self:indexOverlay(tile) then
		self.overlayTree:insert(tile)
	end
	if self:indexFloor(tile) then
		self.floorTree:insert(tile)
	end
end

function BlockRenderer.recacheWall(self: BlockRenderer, tile: any)
	local tiles, minimap = Vars().world.tiles, Vars().renderer.minimap
	local darkRadius = Vars().darkRadius
	local x, y = tile.x, tile.y
	-- A fill comes here for each of its tiles, one beside the last, whose surroundings are nearly the same. What the last
	-- call added is still there unless a set was emptied since, and to add it again does nothing.
	local lastX, lastY = self.wallX, self.wallY
	local emptied = minimap.emptied
	if self.wallTiles ~= tiles or emptied == nil or self.wallEmptied ~= emptied or self.darkEvents:isEmpty() then
		lastX, lastY = math.huge, math.huge
	end
	self.wallX, self.wallY, self.wallTiles, self.wallEmptied = x, y, tiles, emptied

	local minX, maxX = math.max(x - darkRadius, 0), math.min(x + darkRadius, tiles.width - 1)
	local minY, maxY = math.max(y - darkRadius, 0), math.min(y + darkRadius, tiles.height - 1)
	for cx = minX, maxX do
		local near = math.abs(cx - lastX) <= darkRadius
		for cy = minY, maxY do
			if near and math.abs(cy - lastY) <= darkRadius then
				continue
			end
			local other = tiles:get(cx, cy)
			if other ~= nil then
				self.darkEvents:add(other:pos())
				minimap:updatePixel(other)
			end
		end
	end
	-- The floor only notes the chunk, and a chunk is wider than this: its corners are in all there are.
	if minX <= maxX and minY <= maxY then
		local floor = self.floor
		floor:recacheTile(minX, minY)
		floor:recacheTile(maxX, minY)
		floor:recacheTile(minX, maxY)
		floor:recacheTile(maxX, maxY)
	end
end

function BlockRenderer.checkChanges(self: BlockRenderer)
	local world = Vars().world
	-- The port's: mostly there are none, and to find that out each would go through a table as large as the most there ever were.
	if not self.darkEvents:isEmpty() then
		self.darkEvents:each(function(pos: number)
			local tile = world:tile(pos)
			if tile ~= nil and tile:block().fillsTile then
				local darkness = world:getWallDarkness(tile)
				-- Most have none, and a tile that isn't told so has no room for it (Tile's header).
				if tile.data ~= darkness then
					tile.data = darkness
				end
			end
		end)
	end
	-- Not upstream's, and nothing without FloorRenderer.dynamic.
	self.floor:cacheAhead(self.sweep ~= nil)
end

function BlockRenderer.drawDarkness(self: BlockRenderer)
	local world, dark = Vars().world, self.dark
	if self.sweep ~= nil then
		-- What changed meanwhile (darkEvents) waits, so that no tile is light before the ground around it is.
		Draw.flush()
		dark:begin()
		Draw.proj(0, 0, dark:getWidth(), dark:getHeight())
		sweepOn(self)
		Draw.flush()
		Draw.color()
		dark:end_()
		Draw.proj(Core.camera)
	elseif not self.darkEvents:isEmpty() then
		Draw.flush()

		dark:begin()
		Draw.proj(0, 0, dark:getWidth(), dark:getHeight())

		self.darkEvents:each(function(pos: number)
			local tile = world:tile(pos)
			if tile == nil then
				return
			end
			local darkness = world:getDarkness(tile.x, tile.y)
			-- then draw the shadow
			Draw.colorl(if darkness <= 0 then 1 else brightness(darkness))
			pixel(tile)
		end)

		Draw.flush()
		Draw.color()
		dark:end_()
		self.darkEvents:clear(DARK)

		Draw.proj(Core.camera)
	end

	Draw.shader(Shaders.darkness)
	Draw.fbo(dark:getTexture(), world:width(), world:height(), tilesize, tilesize / 2, true)
	Draw.shader()
end

function BlockRenderer.drawDestroyed(self: BlockRenderer)
	if not Core.settings:getBool("destroyedblocks") then
		return
	end

	local control = Vars().control
	if control == nil then
		missing("Vars.control")
	end
	local input = control.input
	if input:isPlacing() or input:isBreaking() or (input:isRebuildSelecting() and not Core.scene:hasKeyboard()) then
		self.brokenFade = Mathf.lerpDelta(self.brokenFade, 1, f32(0.1))
	else
		self.brokenFade = Mathf.lerpDelta(self.brokenFade, 0, f32(0.1))
	end

	if self.brokenFade > f32(0.001) then
		for _, plan in playerTeam():data().plans do
			local b = plan.block
			local x, y = plan.x * tilesize + b.offset, plan.y * tilesize + b.offset
			if
				not Core.camera
					:bounds(Tmp.r1)
					:grow(tilesize * 2)
					:overlaps(Tmp.r2:setSize(b.size * tilesize):setCenter(x, y))
			then
				continue
			end

			Draw.alpha(f32(0.33) * self.brokenFade)
			Draw.mixcol(Color.white, f32(0.2) + Mathf.absin(Time.globalTime, 6, f32(0.2)))
			Draw.rect(b.fullIcon, x, y, if b.rotate then plan.rotation * 90 + b.visualRotationOffset else 0)
		end
		Draw.reset()
	end
end

function BlockRenderer.processShadows(self: BlockRenderer, ignoreBuildings: boolean?, ignoreTerrain: boolean?)
	local shadowEvents, shadows = self.shadowEvents, self.shadows
	if not shadowEvents:isEmpty() then
		local fog = Vars().state.rules.fog
		Draw.flush()

		shadows:begin()
		Draw.proj(0, 0, shadows:getWidth(), shadows:getHeight())

		for n, tile in shadowEvents do
			if n % REST == REST - 1 then
				Threads.rest()
			end
			if not tile then
				continue
			end
			local block, build = tile:block(), tile.build
			-- draw white/shadow color depending on blend
			Draw.color(
				if not block:displayShadow(tile)
						or (fog and build ~= nil and not build.wasVisible)
						or (ignoreBuildings and not block:isStatic())
						or (ignoreTerrain and block:isStatic())
					then Color.white
					else BlockRenderer.blendShadowColor
			)
			pixel(tile)
		end

		Draw.flush()
		Draw.color()
		shadows:end_()
		shadowEvents:clear()

		Draw.proj(Core.camera)
	end
end

function BlockRenderer.drawShadows(self: BlockRenderer)
	self:processShadows()

	local world = Vars().world
	Draw.shader(Shaders.darkness)
	-- Upstream works out here what fbo does.
	Draw.fbo(self.shadows:getTexture(), world:width(), world:height(), tilesize, tilesize / 2, true)
	Draw.shader()
end

-- Not upstream's: for a host that makes another place ready to be seen (roblox/client/Stage). Gets some squares of what is near the camera into the trees, or
-- draws the cached blocks of one chunk that processBlocks would, and returns whether there was one.
function BlockRenderer.cacheAhead(self: BlockRenderer): boolean
	local bounds = Core.camera:bounds(Tmp.r3):grow(tilesize * 2)
	local left, bottom = bounds.x // tilesize, bounds.y // tilesize
	local right, top = (bounds.x + bounds.width) // tilesize + 1, (bounds.y + bounds.height) // tilesize + 1
	if fetch(self, left, bottom, right, top, SQUARES) > 0 then
		return true
	end
	-- The first of those that processBlocks would find to have no list, or an old one. A block that reaches into the view may be of one beside it.
	local chunks, pteam = self.cacheChunks, playerTeam()
	local cx: number?, cy = nil, 0
	self.blockTree:intersect(bounds, function(tile: any)
		if cx ~= nil or not tile:block().drawCached then
			return
		end
		local x, y = idiv(tile.x, chunkSize), idiv(tile.y, chunkSize)
		local chunk = chunks[x + 1][y + 1]
		if not chunk or chunk.lastSeenTeam ~= pteam or table.find(chunk.dirty, true) ~= nil then
			cx, cy = x, y
		end
	end)
	if cx == nil then
		return false
	end
	for i = 0, amount - 1 do
		self:cacheChunk(i, cx, cy)
	end
	return true
end

-- What processBlocks finds a block to be, of the sum of which the tree keeps a number: cached, one with consumers, one that isn't drawn, or one that is,
-- and that has to be asked for what it is linked to.
local CACHED, CONSUMES, EXTRA, DRAWN, ASKED = 1, 2, 4, 8, 16

local function codeOf(tile: any): number
	local build, block = tile.build, tile:block()
	local code = (if block.drawCached then CACHED else 0) + (if block.hasConsumers then CONSUMES else 0)
	if not block.drawDynamic then
		return code + EXTRA
	end
	local powered = block.hasPower or build ~= nil and build.power ~= nil or PowerNode.instanceOf(block)
	return code + DRAWN + (if powered then ASKED else 0)
end

-- And of a node of the tree: the chunks of those that are cached, the tiles of the others by what they are, and which of those that are drawn, by
-- place, have to be asked.
type Part = { chunks: { number }, consumers: { any }, extras: { any }, drawn: { any }, asked: { number } }

local function partOf(node: any, whole: boolean): Part
	local part: Part = { chunks = {}, consumers = {}, extras = {}, drawn = {}, asked = {} }
	local chunks = {}
	node:each(whole, function(tile: any)
		local code = codeOf(tile)
		if bit32.btest(code, CACHED) then
			local coords = Point2.pack(idiv(tile.x, chunkSize), idiv(tile.y, chunkSize))
			if not chunks[coords] then
				chunks[coords] = true
				table.insert(part.chunks, coords)
			end
		end
		if bit32.btest(code, CONSUMES) then
			table.insert(part.consumers, tile)
		end
		if bit32.btest(code, EXTRA) then
			table.insert(part.extras, tile)
		else
			table.insert(part.drawn, tile)
			if bit32.btest(code, ASKED) then
				table.insert(part.asked, #part.drawn)
			end
		end
	end)
	return part
end

-- The same for the tree of their lights: whether it shines, and all that do.
local function shines(tile: any): number
	return if tile:block().emitLight then 1 else 0
end

local function lightsOf(node: any, whole: boolean): { any }
	local list = {}
	node:each(whole, function(tile: any)
		if tile:block().emitLight then
			table.insert(list, tile)
		end
	end)
	return list
end

-- Puts a list's items from one to another at the end of a Seq.
local function append(seq: any, list: { any }, from: number, to: number)
	if to >= from then
		table.move(list, from, to, seq.size + 1, seq.items)
		seq.size += to - from + 1
	end
end

-- Process all blocks to draw.
function BlockRenderer.processBlocks(self: BlockRenderer)
	local camera, state = Core.camera, Vars().state
	local avgx, avgy = toInt(f32(camera.position.x / tilesize)), toInt(f32(camera.position.y / tilesize))
	local rangex, rangey = toInt(f32(camera.width / tilesize / 2)), toInt(f32(camera.height / tilesize / 2))
	-- Not upstream's: only this part is drawn, and stays the same for some frames as the camera comes nearer.
	local detail = camera.detail
	if detail ~= nil then
		avgx, avgy = toInt((detail.x + detail.width / 2) / tilesize), toInt((detail.y + detail.height / 2) / tilesize)
		rangex, rangey = toInt(detail.width / tilesize / 2), toInt(detail.height / tilesize / 2)
	end

	if not state:isPaused() then
		local updateFloors = self.updateFloors
		local uitems = updateFloors.items
		for i = 1, updateFloors.size do
			local tile = uitems[i]
			tile.floor:renderUpdate(tile)
		end
	end

	-- A square a frame, before the camera is there. A chunk that comes into sight is cached whole.
	if self.ahead then
		local x, y, chunk = rangex + AHEAD, rangey + AHEAD, BlockRenderer.chunkSize
		local left, bottom = (avgx - x) // chunk * chunk, (avgy - y) // chunk * chunk
		local right, top = (avgx + x) // chunk * chunk + chunk, (avgy + y) // chunk * chunk + chunk
		self.ahead = fetch(self, left, bottom, right, top, 1) > 0
	end

	local pteam = playerTeam()
	if
		avgx == self.lastCamX
		and avgy == self.lastCamY
		and self.lastRangeX == rangex
		and self.lastRangeY == rangey
		and self.lastTeam == pteam
	then
		return
	end

	local chunksToDraw, chunksToDrawSet = self.chunksToDraw, self.chunksToDrawSet
	local tileview, lightview = self.tileview, self.lightview
	local procLinks = self.procLinks
	chunksToDraw:clear()
	chunksToDrawSet:clear()
	self.lastTeam = pteam
	tileview:clear()
	self.tileExtraCachedView:clear()
	self.tileWithConsumerView:clear()
	lightview:clear()
	procLinks:clear()
	self.dirtyChunks:clear()

	local bounds = camera:bounds(Tmp.r3):grow(tilesize * 2)
	local left, bottom = bounds.x // tilesize, bounds.y // tilesize
	local right, top = (bounds.x + bounds.width) // tilesize + 1, (bounds.y + bounds.height) // tilesize + 1
	fetch(self, left, bottom, right, top, math.huge)
	self.ahead = true

	-- draw floor lights
	local function light(tile: any)
		lightview:add(tile)
	end
	-- A tile can still be there once its floor is another one, whose light reaches elsewhere: of these nothing is kept.
	self.floorTree:intersect(bounds, light)
	self.overlayTree:intersect(bounds, light)

	self.blockLightTree:gather(bounds, {
		code = shines,
		make = lightsOf,
		out = light,
		part = function(list: { any })
			append(lightview, list, 1, #list)
		end,
	})

	if PowerNode == nil then
		PowerNode = (require :: any)("../world/blocks/power/PowerNode")
	end

	local consumers, extras = self.tileWithConsumerView, self.tileExtraCachedView
	-- One that is linked to others, or can be.
	local function ask(tile: any)
		local build = tile.build
		if build == nil or procLinks:add(build.id) then
			tileview:add(tile)
		end

		if build ~= nil and build.power ~= nil and build.power.links.size > 0 then
			for _, other in build:getPowerConnections(self.outArray2) do
				-- TODO need a generic way to render connections!
				if PowerNode.instanceOf(other.block) and procLinks:add(other.id) then
					tileview:add(other.tile)
				end
			end
		end
	end

	self.blockTree:gather(bounds, {
		code = codeOf,
		make = partOf,
		out = function(tile: any, code: number)
			if bit32.btest(code, CACHED) then
				local coords = Point2.pack(idiv(tile.x, chunkSize), idiv(tile.y, chunkSize))
				if chunksToDrawSet:add(coords) then
					chunksToDraw:add(coords)
				end
			end

			if bit32.btest(code, CONSUMES) then
				local build = tile.build
				if build ~= nil and build.team == pteam then
					consumers:add(build)
				end
			end

			if bit32.btest(code, EXTRA) then
				local build = tile.build
				if build ~= nil then
					extras:add(build)
				end
			elseif bit32.btest(code, ASKED) then
				ask(tile)
			else
				tileview:add(tile)
			end
		end,
		part = function(part: Part)
			for _, coords in part.chunks do
				if chunksToDrawSet:add(coords) then
					chunksToDraw:add(coords)
				end
			end
			for _, tile in part.consumers do
				local build = tile.build
				if build ~= nil and build.team == pteam then
					consumers:add(build)
				end
			end
			for _, tile in part.extras do
				local build = tile.build
				if build ~= nil then
					extras:add(build)
				end
			end
			local drawn, last = part.drawn, 0
			for _, at in part.asked do
				append(tileview, drawn, last + 1, at - 1)
				ask(drawn[at])
				last = at
			end
			append(tileview, drawn, last + 1, #drawn)
		end,
	})

	for _, indices in self.queuedCacheIndices do
		table.clear(indices)
	end

	for _, caches in self.queuedCacheDraws do
		for _, chunks in caches do
			table.clear(chunks)
		end
	end

	-- begin by checking any stale/uncached chunks, and caching them if necessary
	chunksToDraw:each(function(xy: number)
		local cx, cy = Point2.x(xy), Point2.y(xy)
		local chunk = self.cacheChunks[cx + 1][cy + 1]
		local stale = not chunk or chunk.lastSeenTeam ~= pteam
		for i = 0, amount - 1 do
			if stale or chunk.dirty[i + 1] then
				self:cacheChunk(i, cx, cy)
			end
		end
		-- in case it was null (it can never be null after caching)
		chunk = self.cacheChunks[cx + 1][cy + 1]

		-- The chunk, not its list: caching it anew before it is drawn gives it another.
		for layer = 1, amount do
			local index = chunk.spriteCacheIndices[layer]
			local chunks = self.queuedCacheDraws[layer][index + 1]
			if #chunks == 0 then
				table.insert(self.queuedCacheIndices[layer], index)
			end
			table.insert(chunks, chunk)
		end
	end)

	self.lastCamX = avgx
	self.lastCamY = avgy
	self.lastRangeX = rangex
	self.lastRangeY = rangey
end

-- debug method for drawing block bounds
function BlockRenderer.drawTree(self: BlockRenderer, tree: any)
	Draw.color(Color.blue)
	Lines.rect(tree.bounds)

	Draw.color(Color.green)
	for _, tile in tree.objects do
		local block = tile:block()
		Tmp.r1:setCentered(tile:worldx() + block.offset, tile:worldy() + block.offset, block.clipSize, block.clipSize)
		Lines.rect(Tmp.r1)
	end

	if not tree.leaf then
		self:drawTree(tree.botLeft)
		self:drawTree(tree.botRight)
		self:drawTree(tree.topLeft)
		self:drawTree(tree.topRight)
	end
	Draw.reset()
end

-- Has the player's team see a building in sight. Returns whether it hadn't until now.
local function see(self: BlockRenderer, build: any, flagHi: number, flagLo: number): boolean
	-- What doesn't change isn't written: a building has 0 from its class, and one more field can take a wall twice the room.
	local hi, lo = bit32.bor(build.visibleFlagsHi, flagHi), bit32.bor(build.visibleFlagsLo, flagLo)
	if hi ~= build.visibleFlagsHi then
		build.visibleFlagsHi = hi
	end
	if lo ~= build.visibleFlagsLo then
		build.visibleFlagsLo = lo
	end
	if not build.wasVisible then
		setVisible(build, true)
		self:updateShadow(build)
		Vars().renderer.minimap:update(build.tile)
		return true
	end
	return false
end

function BlockRenderer.drawBlocks(self: BlockRenderer)
	local pteam = playerTeam()
	local renderer = Vars().renderer
	local none = air()
	local flagHi, flagLo = Long.shl(0, 1, pteam.id % 64) -- 1L << pteam.id, as Java shifts

	self:drawDestroyed()

	if self.chunksToDraw.size > 0 then
		for layer = 0, amount - 1 do
			Draw.draw(BuildingCacheLayer.layers[layer + 1], function()
				if layer == 0 then
					self.dirtyChunks:each(function(c: number)
						local cx, cy = Point2.x(c), Point2.y(c)
						local chunk = self.cacheChunks[cx + 1][cy + 1]

						for l = 0, amount - 1 do
							if not chunk or chunk.dirty[l + 1] then
								self:cacheChunk(l, cx, cy)
							end
						end
					end)
					self.dirtyChunks:clear()
				end

				for _, index in self.queuedCacheIndices[layer + 1] do
					for _, chunk in self.queuedCacheDraws[layer + 1][index + 1] do
						Core.batch:call(chunk.caches[layer + 1])
					end
				end
			end)
		end
	end

	-- draw most tile stuff
	local tileview = self.tileview
	-- Upstream sets the layer for each. Each leaves it as it was, and the colors too.
	Draw.z(Layer.block)
	for i = 1, tileview.size do
		if i % SLICE == 0 then
			Threads.slice()
		end
		local tile = tileview.items[i]
		local block, build = tile:block(), tile.build

		local visible = build == nil or not build:inFogTo(pteam)

		if block ~= none and (visible or build.wasVisible) then
			block:drawBase(tile)
			Draw.reset()
			Draw.z(Layer.block)

			if block.customShadow then
				Draw.z(Layer.block - 1)
				block:drawShadow(tile)
				Draw.z(Layer.block)
				Draw.reset()
			end

			if build ~= nil then
				if visible and see(self, build, flagHi, flagLo) and block.drawCached then
					build:recache()
				end

				if build:damaged() then
					Draw.z(Layer.blockCracks)
					build:drawCracks()
					Draw.z(Layer.block)
					Draw.reset()
				end

				if build.team ~= pteam and build.block.drawTeamOverlay then
					build:drawTeam()
					Draw.z(Layer.block)
					Draw.reset()
				end
			end
		end
	end

	Threads.slice()

	-- draw overlay of extra cached tiles (they otherwise wouldn't draw cracks / status overlays)
	local extra = self.tileExtraCachedView
	for i = 1, extra.size do
		local build = extra.items[i]

		local visible = not build:inFogTo(pteam)

		if visible or build.wasVisible then
			if visible and see(self, build, flagHi, flagLo) then
				self:recacheBuilding(build.block.buildingCacheLayer, build.tile)
			end

			if build:damaged() then
				Draw.z(Layer.blockCracks)
				build:drawCracks()
			end
		end
	end

	if renderer.drawStatus and Lod.l2 then
		local consumers = self.tileWithConsumerView
		for i = 1, consumers.size do
			local build = consumers.items[i]
			if build.wasVisible then
				-- always guaranteed to be player team
				build:drawStatus()
			end
		end
	end

	if renderer.lights:enabled() then
		-- draw lights
		local lightview = self.lightview
		for i = 1, lightview.size do
			if i % SLICE == 1 then
				Threads.slice()
			end
			local tile = lightview.items[i]
			local entity, block = tile.build, tile:block()

			if entity ~= nil then
				entity:drawLight()
			elseif block.emitLight then
				block:drawEnvironmentLight(tile)
			end

			if not block.obstructsLight then
				local floor, overlay = tile:floor(), tile:overlay()

				if not floor.obstructsLight and overlay.emitLight then
					overlay:drawEnvironmentLight(tile)
				end
				if floor.forceDrawLight or (not overlay.obstructsLight and floor.emitLight) then
					floor:drawEnvironmentLight(tile)
				end
			end
		end
	end

	if BlockRenderer.drawQuadtreeDebug then
		Draw.z(Layer.overlayUI)
		Lines.stroke(1, Color.green)

		self.blockTree:intersect(Core.camera:bounds(Tmp.r1), function(tile: any)
			Lines.rect(tile:getHitbox(Tmp.r2))
		end)

		Draw.reset()
	end
end

function BlockRenderer.updateShadow(self: BlockRenderer, build: any)
	local tile = build.tile
	if tile == nil then
		return
	end
	local world = Vars().world
	local size, of = build.block.size, build.block.sizeOffset

	for x = 0, size - 1 do
		for y = 0, size - 1 do
			self.shadowEvents:add(world:tile(x + tile.x + of, y + tile.y + of) or false)
		end
	end
end

function BlockRenderer.updateShadowTile(self: BlockRenderer, tile: any)
	self.shadowEvents:add(tile)
end

return BlockRenderer
