--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/BlockRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a chunk of cached blocks is a draw list of its own.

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
local Texture = require("../arc/graphics/Texture")
local Threads = require("../arc/util/Threads")
local Time = require("../arc/util/Time")
local TileTree = require("./TileTree")
local Tmp = require("../arc/util/Tmp")

local f32, idiv, toInt = Num.f32, Num.idiv, Num.toInt

local tilesize = 8
-- How many shadows to draw between two calls of Threads.rest: a fill of the map editor's has one for each tile.
local REST = 2048
-- How many blocks to draw between two places to wait for the screen's next frame.
local SLICE = 16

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
-- Not upstream's: how many tiles beside the view the chunks are cached and drawn too, one list a frame, for a host that shows
-- what isn't seen yet by and by. 0 is upstream's.
BlockRenderer.ahead = 0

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

function BlockRenderer.new(): BlockRenderer
	local self: any = setmetatable({}, BlockRenderer)

	self.floor = FloorRenderer.new()
	-- By size and crack, from 1.
	self.cracks = nil

	self.chunksToDraw = IntSeq.new()
	self.chunksToDrawSet = IntSet.new()
	-- Those beside the view (BlockRenderer.ahead), the nearest first.
	self.chunksAhead = IntSeq.new()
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
	self.outArray2 = Seq.new()
	-- A tile, or false for one that isn't in the world, which upstream's holds as null.
	self.shadowEvents = Seq.new()
	self.darkEvents = IntSet.new()
	-- Where recacheWall was last asked for, in which tiles, and how often the minimap had been emptied then.
	self.wallX, self.wallY, self.wallTiles, self.wallEmptied = math.huge, math.huge, nil, nil
	self.procLinks, self.procLights = IntSet.new(), IntSet.new()

	self.blockTree = BlockQuadtree.new(Rect.new(0, 0, 1, 1))
	self.blockCachedTree = BlockQuadtree.new(Rect.new(0, 0, 1, 1))
	self.blockLightTree = BlockLightQuadtree.new(Rect.new(0, 0, 1, 1))
	self.overlayTree = OverlayQuadtree.new(Rect.new(0, 0, 1, 1))
	self.floorTree = FloorQuadtree.new(Rect.new(0, 0, 1, 1))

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
		self:recordIndex(tile)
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
	self.chunksAhead:clear()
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
			self:recordIndex(tile)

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

function BlockRenderer.updateDarkness(self: BlockRenderer)
	local world, rules, dark = Vars().world, Vars().state.rules, self.dark
	self.darkEvents:clear()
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
	if self:indexFloor(tile) then
		self.floorTree:insert(tile)
	end
end

function BlockRenderer.removeOverlayIndex(self: BlockRenderer, tile: any)
	if self:indexOverlay(tile) then
		self.overlayTree:remove(tile)
	end
end

function BlockRenderer.addOverlayIndex(self: BlockRenderer, tile: any)
	if self:indexOverlay(tile) then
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
	-- Not upstream's, and nothing without FloorRenderer.dynamic.
	self.floor:cacheAhead()
end

function BlockRenderer.drawDarkness(self: BlockRenderer)
	local world, dark = Vars().world, self.dark
	if not self.darkEvents:isEmpty() then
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
		self.darkEvents:clear()

		Draw.proj(Core.camera)
	end

	Draw.shader(Shaders.darkness)
	Draw.fbo(dark:getTexture(), world:width(), world:height(), tilesize, tilesize / 2)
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
	Draw.fbo(self.shadows:getTexture(), world:width(), world:height(), tilesize, tilesize / 2)
	Draw.shader()
end

-- Not upstream's: which chunks beside the view have something to draw, for BlockRenderer.ahead.
local function findAhead(self: BlockRenderer)
	local chunksAhead = self.chunksAhead
	chunksAhead:clear()
	if BlockRenderer.ahead <= 0 then
		return
	end
	local camera, cacheChunks, size = Core.camera, self.cacheChunks, chunkSize * tilesize
	local x, y = camera.position.x, camera.position.y
	local halfx, halfy =
		camera.width / 2 + BlockRenderer.ahead * tilesize, camera.height / 2 + BlockRenderer.ahead * tilesize
	local away: { [number]: number } = {}
	-- Its tiles reach from half a tile before it. The one beside it has none in that, less an edge.
	local inside = tilesize / 2 - 1
	for cx = math.max(0, (x - halfx) // size), math.min(#cacheChunks - 1, (x + halfx) // size) do
		for cy = math.max(0, (y - halfy) // size), math.min(#cacheChunks[1] - 1, (y + halfy) // size) do
			local coords = Point2.pack(cx, cy)
			if
				not self.chunksToDrawSet:contains(coords)
				and self.blockCachedTree:any(cx * size - inside, cy * size - inside, size - 2, size - 2)
			then
				-- How far its nearest edge is from the view.
				local beside = math.abs((cx + 0.5) * size - x) - (camera.width + size) / 2
				local above = math.abs((cy + 0.5) * size - y) - (camera.height + size) / 2
				away[coords] = math.max(beside, above)
				chunksAhead:add(coords)
			end
		end
	end
	if chunksAhead.size > 1 then
		local all = table.move(chunksAhead.items, 1, chunksAhead.size, 1, {})
		table.sort(all, function(a: number, b: number): boolean
			return if away[a] ~= away[b] then away[a] < away[b] else a < b
		end)
		table.move(all, 1, #all, 1, chunksAhead.items)
	end
end

-- Not upstream's: caches one list more of a chunk that comes into view next.
local function cacheAhead(self: BlockRenderer)
	local chunksAhead = self.chunksAhead
	for i = 1, chunksAhead.size do
		local xy = chunksAhead.items[i]
		local cx, cy = Point2.x(xy), Point2.y(xy)
		local chunk = self.cacheChunks[cx + 1][cy + 1]
		for layer = 0, amount - 1 do
			if not chunk or not chunk.caches[layer + 1] then
				self:cacheChunk(layer, cx, cy)
				-- The others are still dirty: a chunk that is seen before it has them gets them then.
				return
			end
		end
	end
end

-- Process all blocks to draw.
function BlockRenderer.processBlocks(self: BlockRenderer)
	local camera, state = Core.camera, Vars().state
	local avgx, avgy = toInt(f32(camera.position.x / tilesize)), toInt(f32(camera.position.y / tilesize))
	local rangex, rangey = toInt(f32(camera.width / tilesize / 2)), toInt(f32(camera.height / tilesize / 2))

	if not state:isPaused() then
		local updateFloors = self.updateFloors
		local uitems = updateFloors.items
		for i = 1, updateFloors.size do
			local tile = uitems[i]
			tile.floor:renderUpdate(tile)
		end
	end

	local pteam = playerTeam()
	if
		avgx == self.lastCamX
		and avgy == self.lastCamY
		and self.lastRangeX == rangex
		and self.lastRangeY == rangey
		and self.lastTeam == pteam
	then
		cacheAhead(self)
		return
	end

	local chunksToDraw, chunksToDrawSet = self.chunksToDraw, self.chunksToDrawSet
	local tileview, lightview = self.tileview, self.lightview
	local procLinks, procLights = self.procLinks, self.procLights
	chunksToDraw:clear()
	chunksToDrawSet:clear()
	self.lastTeam = pteam
	tileview:clear()
	self.tileExtraCachedView:clear()
	self.tileWithConsumerView:clear()
	lightview:clear()
	procLinks:clear()
	procLights:clear()
	self.dirtyChunks:clear()

	local bounds = camera:bounds(Tmp.r3):grow(tilesize * 2)

	-- draw floor lights
	local function light(tile: any)
		lightview:add(tile)
	end
	self.floorTree:intersect(bounds, light)
	self.overlayTree:intersect(bounds, light)

	self.blockLightTree:intersect(bounds, function(tile: any)
		if tile:block().emitLight and (tile.build == nil or procLights:add(tile.build:pos())) then
			lightview:add(tile)
		end
	end)

	if PowerNode == nil then
		PowerNode = (require :: any)("../world/blocks/power/PowerNode")
	end

	self.blockTree:intersect(bounds, function(tile: any)
		local build, block = tile.build, tile:block()

		if block.drawCached then
			local coords = Point2.pack(idiv(tile.x, chunkSize), idiv(tile.y, chunkSize))
			if chunksToDrawSet:add(coords) then
				chunksToDraw:add(coords)
			end
		end

		if build ~= nil and block.hasConsumers and build.team == pteam then
			self.tileWithConsumerView:add(build)
		end

		if not block.drawDynamic then
			if build ~= nil then
				self.tileExtraCachedView:add(build)
			end
			return
		end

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
	end)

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

	findAhead(self)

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

	local chunksAhead = self.chunksAhead
	if self.chunksToDraw.size > 0 or chunksAhead.size > 0 then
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
				for i = 1, chunksAhead.size do
					local xy = chunksAhead.items[i]
					local chunk = self.cacheChunks[Point2.x(xy) + 1][Point2.y(xy) + 1]
					if chunk and chunk.caches[layer + 1] then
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
