--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/EditorRenderer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: what changed, and the darkness it clears; no drawing.
-- Keeps what the editor's changes make out of date: tiles of the floor, which Vars.renderer's floor renderer redraws,
-- and chunks of buildings, in recacheChunks. A headless game has no Vars.renderer: there the floor's part does nothing.
--
-- Partial (port/status.json): draw and recacheChunk, which make and draw the chunks' sprites, error. The world's renderer
-- (view) and the block icons come first.
local IntSet = require("../arc/struct/IntSet")
local Num = require("../java/Num")
local Point2 = require("../arc/math/geom/Point2")
local Vars = require("../Vars")

local EditorRenderer = {}
EditorRenderer.__index = EditorRenderer

local chunkSize = 60

export type EditorRenderer = typeof(setmetatable(
	{} :: {
		-- How many chunks across and up: the size of Java's chunks.
		chunksX: number,
		chunksY: number,
		recacheChunks: any,
		width: number,
		height: number,
	},
	EditorRenderer
))

local function notPorted(what: string): never
	error(`EditorRenderer: not yet ported ({what})`, 3)
end

function EditorRenderer.new(): EditorRenderer
	return setmetatable(
		{ chunksX = 0, chunksY = 0, recacheChunks = IntSet.new() :: any, width = 0, height = 0 },
		EditorRenderer
	)
end

function EditorRenderer.resize(self: EditorRenderer, width: number, height: number)
	local StaticWall = (require :: any)("../world/blocks/environment/StaticWall")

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

function EditorRenderer.updateStatic(_self: EditorRenderer, x: number, y: number)
	if Vars.renderer == nil then
		return
	end
	local floor = Vars.renderer.blocks.floor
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

-- updateBlock(tile), whose shadow changed too, or updateBlock(x, y).
function EditorRenderer.updateBlock(self: EditorRenderer, a: any, y: number?)
	if y == nil then
		self:updateBlock(a.x, a.y)
		if Vars.renderer ~= nil then
			Vars.renderer.blocks:updateShadowTile(a)
		end
		return
	end
	self.recacheChunks:add(Point2.pack(Num.idiv(a, chunkSize), Num.idiv(y, chunkSize)))
end

-- Java makes every chunk's sprites here. The port marks them all, so that whoever draws them makes them.
function EditorRenderer.recache(self: EditorRenderer)
	local editor = Vars.editor
	if Vars.renderer ~= nil then
		Vars.renderer.blocks.floor:reload(not editor.showTerrain)
		Vars.renderer.blocks:reload()
	end

	for x = 0, self.chunksX - 1 do
		for y = 0, self.chunksY - 1 do
			self.recacheChunks:add(Point2.pack(x, y))
		end
	end
	--this causes 2 recaches, but it's necessary to fix the wrong shadows after a reload
	if not editor.showBuildings or not editor.showTerrain then
		self:recacheShadows()
	end
end

function EditorRenderer.recacheTerrain(self: EditorRenderer)
	if Vars.renderer ~= nil then
		Vars.renderer.blocks.floor:reload(not Vars.editor.showTerrain)
		Vars.renderer.blocks:reload()
	end
	self:recacheShadows()
end

function EditorRenderer.recacheShadows(_self: EditorRenderer)
	if Vars.renderer ~= nil then
		Vars.renderer.blocks:updateShadows(not Vars.editor.showBuildings, not Vars.editor.showTerrain)
	end
end

function EditorRenderer.recacheChunk(_self: EditorRenderer, _cx: number, _cy: number)
	notPorted("EditorSpriteCache")
end

-- Frees the chunks. The port holds none.
function EditorRenderer.dispose(_self: EditorRenderer) end

return EditorRenderer
