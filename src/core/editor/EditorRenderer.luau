--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/EditorRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: what changed, and the darkness it clears; no drawing.
-- Keeps what the editor's changes make out of date: tiles of the floor, which Vars.renderer's floor renderer redraws,
-- and chunks of buildings and props, in recacheChunks. With no Vars.renderer, a headless game (Vars.headless) skips the
-- floor's part, and any other errors.
--
-- A chunk is a list of its sprites in the order they are drawn, where Java has a mesh of them (EditorSpriteCache), or nil
-- if it has none. A sprite is its block's icon, centered on x and y in world units, turned by rotation degrees; with a
-- team, the block-border sprite goes over it, its corner on the icon's bottom left one, in the team's color.
--
-- Partial (port/status.json): draw errors. What it does to the chunks before it draws them is updateChunks.
local Blocks = require("../content/Blocks")
local CacheLayer = require("../graphics/CacheLayer")
local IntSet = require("../arc/struct/IntSet")
local Num = require("../java/Num")
local Point2 = require("../arc/math/geom/Point2")
local Seq = require("../arc/struct/Seq")
local Structs = require("../arc/util/Structs")
local Vars = require("../Vars")

local EditorRenderer = {}
EditorRenderer.__index = EditorRenderer

local chunkSize = 60

export type Sprite = { block: any, x: number, y: number, rotation: number, team: any }

export type EditorRenderer = typeof(setmetatable(
	{} :: {
		-- How many chunks across and up, and the chunks: chunk (x, y) is chunks[x + y * chunksX].
		chunksX: number,
		chunksY: number,
		chunks: { [number]: { Sprite } },
		recacheChunks: any,
		width: number,
		height: number,
	},
	EditorRenderer
))

local function notPorted(what: string): never
	error(`EditorRenderer: not yet ported ({what})`, 3)
end

-- Vars.renderer.blocks, or nil in a headless game without one.
local function blockRenderer(): any
	if Vars.renderer ~= nil then
		return Vars.renderer.blocks
	elseif Vars.headless then
		return nil
	end
	return notPorted("renderer")
end

function EditorRenderer.new(): EditorRenderer
	return setmetatable(
		{ chunksX = 0, chunksY = 0, chunks = {}, recacheChunks = IntSet.new() :: any, width = 0, height = 0 },
		EditorRenderer
	)
end

function EditorRenderer.resize(self: EditorRenderer, width: number, height: number)
	local StaticWall = (require :: any)("../world/blocks/environment/StaticWall")

	self:dispose()

	self.recacheChunks:clear()
	self.chunksX = math.ceil(width / chunkSize)
	self.chunksY = math.ceil(height / chunkSize)

	self.width = width
	self.height = height

	--clear darkness
	for x = 0, width - 1 do
		for y = 0, height - 1 do
			local tile = Vars.world:tile(x, y)
			if StaticWall.instanceOf(tile:block()) then
				tile.data = 0
			end
		end
	end

	self:recache()
end

function EditorRenderer.draw(_self: EditorRenderer, _tx: number, _ty: number, _tw: number, _th: number)
	notPorted("the world's renderer")
end

-- Makes the chunks that changed anew. Java does it every second frame.
function EditorRenderer.updateChunks(self: EditorRenderer)
	self.recacheChunks:each(function(i: number)
		self:recacheChunk(Point2.x(i), Point2.y(i))
	end)
	self.recacheChunks:clear()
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
	local index = cx + cy * self.chunksX
	self.chunks[index] = nil :: any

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

	if tmpTiles.size > 0 then
		local cache: { Sprite } = table.create(tmpTiles.size)
		for _, tile in tmpTiles do
			local block, build = tile:block(), tile.build
			table.insert(cache, {
				block = block,
				x = tile.x * Vars.tilesize + block.offset,
				y = tile.y * Vars.tilesize + block.offset,
				rotation = if build == nil or not block.rotate or not block.rotateDrawEditor then 0 else build:rotdeg(),
				team = if build ~= nil then build.team else nil,
			})
		end
		self.chunks[index] = cache
	end

	tmpTiles:clear()
end

function EditorRenderer.dispose(self: EditorRenderer)
	table.clear(self.chunks)
end

return EditorRenderer
