--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawBubbles.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the two constructors are one.

-- Rising bubble outlines over a warmed block, seeded per building.
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Fill = require("../../arc/graphics/g2d/Fill")
local Lines = require("../../arc/graphics/g2d/Lines")
local Lod = require("../../graphics/Lod")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local DrawBubbles = setmetatable({}, DrawBlock)
DrawBubbles.__index = DrawBubbles

export type DrawBubbles = any

function DrawBubbles.construct(self: DrawBubbles, color: any?)
	DrawBlock.construct(self)
	self.color = Color.valueOf("7457ce")
	self.amount = 12
	self.sides = 8
	self.strokeMin = f32(0.2)
	self.spread = 3
	self.timeScl = 30
	self.recurrence = 6
	self.radius = 3
	self.fill = false

	if color ~= nil then
		self.color = color
	end
end

function DrawBubbles.new(color: any?): DrawBubbles
	local self = setmetatable({}, DrawBubbles)
	DrawBubbles.construct(self, color)
	return self
end

function DrawBubbles.draw(self: DrawBubbles, build: any)
	if build:warmup() <= f32(0.001) or not Lod.l1 then
		return
	end
	Draw.color(self.color)
	Draw.alpha(build:warmup() * Lod.alpha1)
	DrawBlock.rand:setSeed(build.id)
	for _ = 0, self.amount - 1 do
		local x = DrawBlock.rand:range(self.spread)
		local y = DrawBlock.rand:range(self.spread)
		local life = 1
			- (math.fmod(f32(f32(Time.time / self.timeScl) + DrawBlock.rand:random(self.recurrence)), self.recurrence))
		if life > 0 then
			local rad = (1 - life) * self.radius
			if self.fill then
				Fill.circle(build.x + x, build.y + y, rad)
			else
				Lines.stroke(build:warmup() * (life + self.strokeMin))
				Lines.poly(build.x + x, build.y + y, self.sides, rad)
			end
		end
	end
	Draw.color()
end

-- Whether x is a DrawBubbles: its class, or a superclass of its class, is DrawBubbles.
function DrawBubbles.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawBubbles then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawBubbles
