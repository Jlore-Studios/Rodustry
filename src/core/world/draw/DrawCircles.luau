--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawCircles.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the two constructors are one.

-- Expanding polygon rings that thin as they grow.
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Interp = require("../../arc/math/Interp")
local Lines = require("../../arc/graphics/g2d/Lines")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local DrawCircles = setmetatable({}, DrawBlock)
DrawCircles.__index = DrawCircles

export type DrawCircles = any

function DrawCircles.construct(self: DrawCircles, color: any?)
	DrawBlock.construct(self)
	self.color = Color.valueOf("7457ce")
	self.amount = 5
	self.sides = 15
	self.strokeMin = f32(0.2)
	self.strokeMax = 2
	self.timeScl = 160
	self.radius = 12
	self.radiusOffset = 0
	self.x = 0
	self.y = 0
	self.strokeInterp = Interp.pow3In

	if color ~= nil then
		self.color = color
	end
end

function DrawCircles.new(color: any?): DrawCircles
	local self = setmetatable({}, DrawCircles)
	DrawCircles.construct(self, color)
	return self
end

function DrawCircles.draw(self: DrawCircles, build: any)
	if build:warmup() <= f32(0.001) then
		return
	end
	Draw.color(self.color, build:warmup() * self.color.a)
	for i = 0, self.amount - 1 do
		local life = math.fmod(f32(f32(Time.time / self.timeScl) + f32(i / self.amount)), 1)
		Lines.stroke(build:warmup() * Interp.apply(self.strokeInterp, self.strokeMax, self.strokeMin, life))
		Lines.poly(build.x + self.x, build.y + self.y, self.sides, self.radiusOffset + life * self.radius)
	end
	Draw.reset()
end

-- Whether x is a DrawCircles: its class, or a superclass of its class, is DrawCircles.
function DrawCircles.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawCircles then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawCircles
