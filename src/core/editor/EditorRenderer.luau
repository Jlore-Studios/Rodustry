--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/EditorRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no shader or scissor of Gl's: steps for the host.
-- Keeps what the editor's changes make out of date: tiles of the floor, which Vars.renderer's floor renderer redraws,
-- and chunks of buildings and props, in recacheChunks. With no Vars.renderer, a headless game (Vars.headless) keeps
-- nothing to draw, and any other errors.
--
-- The translation:
--   - chunks is one array: chunk (x, y) is chunks[x + y * chunksX], an EditorSpriteCache, or nil if it has nothing.
--   - The kept lists of the floor and of the chunks are drawn where the batch's projection says, so draw sets it to the
--     camera's before them. Upstream gives the camera's to its shaders.
--   - Gl's scissor test, off and on again around the shadows, is ScissorStack's step.
local Blocks = require("../content/Blocks")
local CacheLayer = require("../graphics/CacheLayer")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw") :: any
local EditorSpriteCache = require("./EditorSpriteCache")
local IntSet = require("../arc/struct/IntSet")
local Num = require("../java/Num")
local Point2 = require("../arc/math/geom/Point2")
local ScissorStack = require("../arc/graphics/g2d/ScissorStack")
local Seq = require("../arc/struct/Seq")
local Shaders = require("../graphics/Shaders") :: any
local Structs = require("../arc/util/Structs")
local Threads = require("../arc/util/Threads")
local Tmp = require("../arc/util/Tmp")
local Vars = require("../Vars")

local EditorRenderer = {}
EditorRenderer.__index = EditorRenderer

local f32 = Num.f32

local tilesize = 8
local chunkSize = 60

-- chunksX and chunksY are how many chunks go across and up.
export type EditorRenderer = any

-- Vars.renderer.blocks, or nil in a headless game without one.
local function blockRenderer(): any
	if Vars.renderer ~= nil then
		return Vars.renderer.blocks
	elseif Vars.headless then
		return nil
	end
	error("NullPointerException: Vars.renderer is null", 2)
end

function EditorRenderer.new(): EditorRenderer
	return setmetatable(
		{ chunksX = 0, chunksY = 0, chunks = nil, recacheChunks = IntSet.new() :: any, width = 0, height = 0 },
		EditorRenderer
	)
end

function EditorRenderer.resize(self: EditorRenderer, width: number, height: number)
	local StaticWall = (require :: any)("../world/blocks/environment/StaticWall")

	self:dispose()

	self.recacheChunks:clear()
	self.chunks = {}
	self.chunksX = math.ceil(width / chunkSize)
	self.chunksY = math.ceil(height / chunkSize)

	self.width = width
	self.height = height

	--clear darkness
	for x = 0, width - 1 do
		Threads.rest()
		for y = 0, height - 1 do
			local tile = Vars.world:tile(x, y)
			if StaticWall.instanceOf(tile:block()) and tile.data ~= 0 then
				tile.data = 0
			end
		end
	end

	self:recache()
end

-- Gl.enable(Gl.scissorTest): what was cut to before is cut to again.
local function scissorAgain()
	-- There is none outside of the interface.
	local any, top = pcall(ScissorStack.peek)
	if any then
		Core.batch:call({
			name = "scissor",
			x = Num.toInt(top.x),
			y = Num.toInt(top.y),
			width = Num.toInt(top.width),
			height = Num.toInt(top.height),
		})
	end
end

function EditorRenderer.draw(self: EditorRenderer, tx: number, ty: number, tw: number, th: number)
	local renderer, editor, world, camera = Vars.renderer, Vars.editor, Vars.world, Core.camera
	if renderer == nil then
		error("NullPointerException: Vars.renderer is null", 2)
	end
	local blocks = renderer.blocks

	Draw.flush()

	--don't process terrain updates every frame (helps with lag on low end devices)
	local doUpdate = Core.graphics:getFrameId() % 2 == 0

	local prev = renderer.animateWater
	renderer.animateWater = false

	Tmp.m4:set(Draw.trans())
	Draw.trans(Tmp.m3:idt())

	Tmp.v3:set(camera.position)
	camera.position:set(f32(world:width() / 2 * tilesize), f32(world:height() / 2 * tilesize))
	camera.width = 999999
	camera.height = 999999
	camera.mat:set(Draw.proj()):mul(
		Tmp.m3
			:setToTranslation(tx, ty)
			:scale(f32(tw / (world:width() * tilesize)), f32(th / (world:height() * tilesize)))
			:translate(4, 4)
	)
	Tmp.m2:set(Draw.proj())
	if editor.showFloor then
		Draw.proj(camera.mat)
		blocks.floor:drawFloor(doUpdate, not editor.showTerrain)
	end

	--scissors are always enabled because this is drawn clipped in UI, make sure they don't interfere with drawing shadow events
	Core.batch:call({ name = "scissor" })

	if doUpdate then
		blocks:processShadows(not editor.showBuildings, not editor.showTerrain)
	end

	scissorAgain()

	Draw.proj(camera.mat)

	Draw.shader(Shaders.darkness)
	Draw.rect(
		Draw.wrap(blocks:getShadowBuffer():getTexture()),
		world:width() * tilesize / 2 - tilesize / 2,
		world:height() * tilesize / 2 - tilesize / 2,
		world:width() * tilesize,
		-world:height() * tilesize
	)
	Draw.shader()

	blocks.floor:beginDraw()
	if editor.showTerrain then
		blocks.floor:drawLayer(CacheLayer.walls, doUpdate)
	end
	renderer.animateWater = prev

	if self.chunks == nil then
		Draw.proj(Tmp.m2)
		return
	end

	if doUpdate then
		self.recacheChunks:each(function(i: number)
			Threads.rest()
			self:recacheChunk(Point2.x(i), Point2.y(i))
		end)
		self.recacheChunks:clear()
	end

	if editor.showBuildings then
		for x = 0, self.chunksX - 1 do
			for y = 0, self.chunksY - 1 do
				local mesh = self.chunks[x + y * self.chunksX]

				if mesh == nil then
					continue
				end

				mesh:render()
			end
		end
	end

	Draw.proj(Tmp.m2)

	camera.position:set(Tmp.v3)
	Draw.trans(Tmp.m4)
end

function EditorRenderer.updateStatic(_self: EditorRenderer, x: number, y: number)
	local blocks = blockRenderer()
	if blocks == nil then
		return
	end
	local floor = blocks.floor
	floor:recacheTile(x, y)
	if x > 0 then
		floor:recacheTile(x - 1, y)
	end
	if y > 0 then
		floor:recacheTile(x, y - 1)
	end
	if x < Vars.world:width() - 1 then
		floor:recacheTile(x + 1, y)
	end
	if y < Vars.world:height() - 1 then
		floor:recacheTile(x, y + 1)
	end
end

-- Vars.renderer.blocks.updateShadowTile(tile), which upstream's EditorTile calls itself.
function EditorRenderer.updateShadowTile(_self: EditorRenderer, tile: any)
	local blocks = blockRenderer()
	if blocks ~= nil then
		blocks:updateShadowTile(tile)
	end
end

-- updateBlock(tile), whose shadow changed too, or updateBlock(x, y).
function EditorRenderer.updateBlock(self: EditorRenderer, a: any, y: number?)
	if y == nil then
		self:updateBlock(a.x, a.y)
		self:updateShadowTile(a)
		return
	end
	self.recacheChunks:add(Point2.pack(Num.idiv(a, chunkSize), Num.idiv(y, chunkSize)))
end

function EditorRenderer.recache(self: EditorRenderer)
	local editor = Vars.editor
	local blocks = blockRenderer()
	if blocks ~= nil then
		blocks.floor:reload(not editor.showTerrain)
		blocks:reload()
	end

	for x = 0, self.chunksX - 1 do
		for y = 0, self.chunksY - 1 do
			Threads.rest()
			self:recacheChunk(x, y)
		end
	end
	--this causes 2 recaches, but it's necessary to fix the wrong shadows after a reload
	if not editor.showBuildings or not editor.showTerrain then
		self:recacheShadows()
	end
end

function EditorRenderer.recacheTerrain(self: EditorRenderer)
	local blocks = blockRenderer()
	if blocks ~= nil then
		blocks.floor:reload(not Vars.editor.showTerrain)
		blocks:reload()
	end
	self:recacheShadows()
end

function EditorRenderer.recacheShadows(_self: EditorRenderer)
	local blocks = blockRenderer()
	if blocks ~= nil then
		blocks:updateShadows(not Vars.editor.showBuildings, not Vars.editor.showTerrain)
	end
end

local tmpTiles = Seq.new()

function EditorRenderer.recacheChunk(self: EditorRenderer, cx: number, cy: number)
	if blockRenderer() == nil then
		return
	end
	local index = cx + cy * self.chunksX
	if self.chunks[index] ~= nil then
		self.chunks[index]:dispose()
		self.chunks[index] = nil
	end

	local cache = EditorSpriteCache.new(`editor {cx} {cy}`)

	local teamRegion = Core.atlas:find("block-border")

	local air = (Blocks :: any).air or Vars.content:block("air")
	tmpTiles:clear()

	for x = cx * chunkSize, (cx + 1) * chunkSize - 1 do
		for y = cy * chunkSize, (cy + 1) * chunkSize - 1 do
			local tile = Vars.world:tile(x, y)

			if
				tile ~= nil
				and tile:block() ~= air
				and tile:block().cacheLayer == CacheLayer.normal
				and tile:isCenter()
			then
				tmpTiles:add(tile)
			end
		end
	end

	tmpTiles:sort(Structs.comparingBool(function(b: any): boolean
		return not b:block():synthetic()
	end))

	for _, tile in tmpTiles do
		local x, y = tile.x, tile.y
		local block, build = tile:block(), tile.build

		local region = block.fullIcon

		local width, height = f32(region.width * region:scl()), f32(region.height * region:scl())
		local left = f32(f32(x * tilesize + block.offset) - f32(width / 2))
		local bottom = f32(f32(y * tilesize + block.offset) - f32(height / 2))

		cache:draw(
			block.fullIcon,
			left,
			bottom,
			f32(width / 2),
			f32(height / 2),
			width,
			height,
			if build == nil or not block.rotate or not block.rotateDrawEditor then 0 else build:rotdeg(),
			Color.whiteFloatBits
		)

		if build ~= nil then
			cache:draw(
				teamRegion,
				left,
				bottom,
				0,
				0,
				f32(teamRegion.width * teamRegion:scl()),
				f32(teamRegion.height * teamRegion:scl()),
				0,
				build.team.color:toFloatBits()
			)
		end
	end

	tmpTiles:clear()

	if not cache:isEmpty() then
		cache:build()
		self.chunks[index] = cache
	end
end

function EditorRenderer.dispose(self: EditorRenderer)
	if self.chunks == nil then
		return
	end

	for _, chunk in self.chunks do
		chunk:dispose()
	end
end

return EditorRenderer
