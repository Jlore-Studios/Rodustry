--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawCultivator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw and load need rendering and the atlas.

-- A cultivator's growing middle, ringed by bubbles. DrawBlock's header covers what is partial.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawCultivator = setmetatable({}, DrawBlock)
DrawCultivator.__index = DrawCultivator

export type DrawCultivator = any

local function notPorted(what: string): never
	error(`DrawCultivator: not yet ported ({what})`, 3)
end

function DrawCultivator.construct(self: DrawCultivator)
	DrawBlock.construct(self)
	self.plantColor = Color.valueOf("5541b1")
	self.plantColorLight = Color.valueOf("7457ce")
	self.bottomColor = Color.valueOf("474747")

	self.bubbles = 12
	self.sides = 8
	self.strokeMin = f32(0.2)
	self.spread = 3
	self.timeScl = f32(70)
	self.recurrence = 6
	self.radius = 3
	self.x = 0
	self.y = 0

	self.middle = nil
end

function DrawCultivator.new(): DrawCultivator
	local self = setmetatable({}, DrawCultivator)
	DrawCultivator.construct(self)
	return self
end

function DrawCultivator.draw(_self: DrawCultivator, _build: any)
	return notPorted("rendering")
end

function DrawCultivator.load(_self: DrawCultivator, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawCultivator: its class, or a superclass of its class, is DrawCultivator.
function DrawCultivator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawCultivator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawCultivator
