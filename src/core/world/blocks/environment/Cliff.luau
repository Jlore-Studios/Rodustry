--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/environment/Cliff.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: partial: all but the drawing; Cliff's own size is cliffSize.

-- A cliff: a solid wall the map generator places at height changes, drawn by a mask in its tile's data.
--
-- The translation: Java's Cliff declares its own float size (11), which hides Block's int size (1) from Cliff's own
-- code. A Luau table has one size, Block's, which every block method reads; Cliff's is cliffSize. The content dump
-- writes the two as size (Cliff's) and size@mindustry.world.Block (Block's), and ContentData sets them under those
-- keys, so init puts Block's where the port keeps it (size) and keeps Cliff's as cliffSize. The @ key keeps its
-- value: the content check compares it (its RENAMED maps the dump's size to cliffSize).
--
-- Partial (port/status.json), each missing path erroring "not yet ported (<what>)": drawBase
-- (rendering). The cliffs regions stay nil.
local Block = require("../../Block")
local CacheLayer = require("../../../graphics/CacheLayer")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Num = require("../../../java/Num")
local Tmp = require("../../../arc/util/Tmp")

local Cliff = setmetatable({}, Block)
Cliff.__index = Cliff

export type Cliff = any

-- The content dump's key for Block's size, which Cliff's hides.
local BLOCK_SIZE = "size@mindustry.world.Block"

function Cliff.construct(self: Cliff, name: string)
	Block.construct(self, name)
	-- Java's size, Cliff's own.
	self.cliffSize = 11
	self.cliffs = nil

	self.breakable = false
	self.alwaysReplace = false
	self.solid = true
	self.cacheLayer = CacheLayer.walls
	self.fillsTile = false
	self.hasShadow = false
end

function Cliff.new(name: string): Cliff
	local self = setmetatable({}, Cliff)
	Cliff.construct(self, name)
	return self
end

function Cliff.init(self: Cliff)
	local blockSize = rawget(self, BLOCK_SIZE)
	if blockSize ~= nil then
		self.cliffSize = self.size
		self.size = blockSize
	end
	Block.init(self)
end

function Cliff.drawBase(self: Cliff, tile: any)
	Draw.color(Tmp.c1:set(tile:floor().mapColor):mul(Num.f32(1.6)))
	Draw.rect(self.cliffs[bit32.band(tile.data, 0xff) + 1], tile:worldx(), tile:worldy())
	Draw.color()
end

function Cliff.minimapColor(_self: Cliff, tile: any): number
	return Tmp.c1:set(tile:floor().mapColor):mul(Num.f32(1.2)):rgba()
end

return Cliff
