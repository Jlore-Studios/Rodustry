--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/HoverPart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering.

-- Expanding polygon rings under a hovering piece. Partial: draw errors on rendering. Its load does
-- nothing upstream, as here.
local Color = require("../../arc/graphics/Color")
local DrawPart = require("./DrawPart")
local Num = require("../../java/Num")

local f32 = Num.f32

local HoverPart = setmetatable({}, DrawPart)
HoverPart.__index = HoverPart

export type HoverPart = any

local function notPorted(what: string): never
	error(`HoverPart: not yet ported ({what})`, 3)
end

function HoverPart.construct(self: HoverPart)
	DrawPart.construct(self)
	self.radius = 4
	self.x = 0
	self.y = 0
	self.rotation = 0
	self.phase = 50
	self.stroke = 3
	self.minStroke = f32(0.12)
	self.circles = 2
	self.sides = 4
	self.color = Color.white
	self.mirror = false
	self.layer = -1
	self.layerOffset = 0
end

function HoverPart.new(): HoverPart
	local self = setmetatable({}, HoverPart)
	HoverPart.construct(self)
	return self
end

function HoverPart.draw(_self: HoverPart, _params: any)
	return notPorted("rendering")
end

function HoverPart.load(_self: HoverPart, _name: string) end

-- Whether x is a HoverPart: its class, or a superclass of its class, is HoverPart.
function HoverPart.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == HoverPart then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return HoverPart
