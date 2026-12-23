--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawCultivator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- A cultivator's growing middle, ringed by bubbles.
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Drawf = require("../../graphics/Drawf")
local Lines = require("../../arc/graphics/g2d/Lines")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local DrawCultivator = setmetatable({}, DrawBlock)
DrawCultivator.__index = DrawCultivator

export type DrawCultivator = any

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

function DrawCultivator.draw(self: DrawCultivator, build: any)
	Drawf.liquid(self.middle, build.x, build.y, build:warmup(), self.plantColor)
	Draw.color(self.bottomColor, self.plantColorLight, build:warmup())
	DrawBlock.rand:setSeed(build:pos())
	for _ = 0, self.bubbles - 1 do
		local rx = DrawBlock.rand:range(self.spread)
		local ry = DrawBlock.rand:range(self.spread)
		local life = 1
			- (math.fmod(f32(f32(Time.time / self.timeScl) + DrawBlock.rand:random(self.recurrence)), self.recurrence))
		if life > 0 then
			Lines.stroke(build:warmup() * (life + self.strokeMin))
			Lines.poly(build.x + rx + self.x, build.y + ry + self.y, self.sides, (1 - life) * self.radius)
		end
	end
	Draw.color()
end

function DrawCultivator.load(self: DrawCultivator, block: any)
	self.middle = Core.atlas:find(block.name .. "-middle")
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
