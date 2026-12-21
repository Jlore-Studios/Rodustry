--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawPulseShape.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering.

-- A square or diamond outline pulsing outward over the block. DrawBlock's header covers what is
-- partial.
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")

local f32 = Num.f32

local DrawPulseShape = setmetatable({}, DrawBlock)
DrawPulseShape.__index = DrawPulseShape

export type DrawPulseShape = any

local function notPorted(what: string): never
	error(`DrawPulseShape: not yet ported ({what})`, 3)
end

function DrawPulseShape.construct(self: DrawPulseShape, square: boolean?)
	DrawBlock.construct(self)
	self.color = Pal.accent:cpy()
	self.stroke = 2
	self.timeScl = 100
	self.minStroke = f32(0.2)
	self.x = 0
	self.y = 0
	self.radiusScl = 1
	self.layer = -1
	self.square = true

	if square ~= nil then
		self.square = square
	end
end

function DrawPulseShape.new(square: boolean?): DrawPulseShape
	local self = setmetatable({}, DrawPulseShape)
	DrawPulseShape.construct(self, square)
	return self
end

function DrawPulseShape.draw(_self: DrawPulseShape, _build: any)
	return notPorted("rendering")
end

-- Whether x is a DrawPulseShape: its class, or a superclass of its class, is DrawPulseShape.
function DrawPulseShape.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawPulseShape then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawPulseShape
