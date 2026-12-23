--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawSpikes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: the two constructors are one.

-- Layers of rotating spike rings over the block.
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Lines = require("../../arc/graphics/g2d/Lines")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawSpikes = setmetatable({}, DrawBlock)
DrawSpikes.__index = DrawSpikes

export type DrawSpikes = any

function DrawSpikes.construct(self: DrawSpikes, color: any?)
	DrawBlock.construct(self)
	self.color = Color.valueOf("7457ce")
	self.amount = 10
	self.layers = 1
	self.stroke = 2
	self.rotateSpeed = f32(0.8)
	self.radius = 6
	self.length = 4
	self.x = 0
	self.y = 0
	self.layerSpeed = -1

	if color ~= nil then
		self.color = color
	end
end

function DrawSpikes.new(color: any?): DrawSpikes
	local self = setmetatable({}, DrawSpikes)
	DrawSpikes.construct(self, color)
	return self
end

function DrawSpikes.draw(self: DrawSpikes, build: any)
	if build:warmup() <= f32(0.001) then
		return
	end
	Draw.color(self.color, build:warmup() * self.color.a)
	Lines.stroke(self.stroke)
	local curSpeed = 1
	for _ = 0, self.layers - 1 do
		Lines.spikes(
			build.x + self.x,
			build.y + self.y,
			self.radius,
			self.length,
			self.amount,
			f32(f32(build:totalProgress() * self.rotateSpeed) * curSpeed)
		)
		curSpeed = f32(curSpeed * self.layerSpeed)
	end
	Draw.reset()
end

-- Whether x is a DrawSpikes: its class, or a superclass of its class, is DrawSpikes.
function DrawSpikes.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawSpikes then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawSpikes
