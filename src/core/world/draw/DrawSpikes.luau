--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawSpikes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering past its warmup guard.

-- Layers of rotating spike rings over the block. DrawBlock's header covers what is partial: draw's
-- warmup guard is live, and past it the drawing errors on rendering.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawSpikes = setmetatable({}, DrawBlock)
DrawSpikes.__index = DrawSpikes

export type DrawSpikes = any

local function notPorted(what: string): never
	error(`DrawSpikes: not yet ported ({what})`, 3)
end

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

function DrawSpikes.draw(_self: DrawSpikes, build: any)
	if build:warmup() <= f32(0.001) then
		return
	end
	return notPorted("rendering")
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
