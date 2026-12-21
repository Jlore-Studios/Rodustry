--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawBubbles.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering past its warmup guard.

-- Rising bubble outlines over a warmed block, seeded per building. DrawBlock's header covers what is
-- partial: the warmup half of draw's guard is live, and past it the Lod check and the drawing error on
-- rendering.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawBubbles = setmetatable({}, DrawBlock)
DrawBubbles.__index = DrawBubbles

export type DrawBubbles = any

local function notPorted(what: string): never
	error(`DrawBubbles: not yet ported ({what})`, 3)
end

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

function DrawBubbles.draw(_self: DrawBubbles, build: any)
	if build:warmup() <= f32(0.001) then
		return
	end
	return notPorted("rendering")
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
