--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawCells.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw and load need rendering and the atlas.

-- A liquid middle with cells drifting inside it while the block is warm. DrawBlock's header covers
-- what is partial.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawCells = setmetatable({}, DrawBlock)
DrawCells.__index = DrawCells

export type DrawCells = any

local function notPorted(what: string): never
	error(`DrawCells: not yet ported ({what})`, 3)
end

function DrawCells.construct(self: DrawCells)
	DrawBlock.construct(self)
	self.middle = nil
	self.color = Color.white:cpy()
	self.particleColorFrom = Color.black:cpy()
	self.particleColorTo = Color.black:cpy()
	self.particles = 12
	self.range = 4
	self.recurrence = 2
	self.radius = f32(1.8)
	self.lifetime = f32(60 * 3)
end

function DrawCells.new(): DrawCells
	local self = setmetatable({}, DrawCells)
	DrawCells.construct(self)
	return self
end

function DrawCells.draw(_self: DrawCells, _build: any)
	return notPorted("rendering")
end

function DrawCells.load(_self: DrawCells, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawCells: its class, or a superclass of its class, is DrawCells.
function DrawCells.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawCells then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawCells
