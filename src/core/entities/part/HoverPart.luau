--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/part/HoverPart.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- Expanding polygon rings under a hovering piece.
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawPart = require("./DrawPart")
local Lines = require("../../arc/graphics/g2d/Lines")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local HoverPart = setmetatable({}, DrawPart)
HoverPart.__index = HoverPart

export type HoverPart = any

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

function HoverPart.draw(self: HoverPart, params: any)
	local z = Draw.z()
	if self.layer > 0 then
		Draw.z(self.layer)
	end
	if self.under and self.turretShading then
		Draw.z(z - 0.0001)
	end
	Draw.z(Draw.z() + self.layerOffset)
	local len = if self.mirror and params.sideOverride == -1 then 2 else 1
	Draw.color(self.color)
	for c = 0, self.circles - 1 do
		local fin = math.fmod(f32(f32(Time.time / self.phase) + f32(c / self.circles)), 1)
		Lines.stroke((1 - fin) * self.stroke + self.minStroke)
		for s = 0, len - 1 do
			-- use specific side if necessary
			local i = if params.sideOverride == -1 then s else params.sideOverride
			local sign = (if i == 0 then 1 else -1) * params.sideMultiplier
			Tmp.v1:set(self.x * sign, self.y):rotate(params.rotation - 90)
			local rx = params.x + Tmp.v1.x
			local ry = params.y + Tmp.v1.y
			Lines.poly(rx, ry, self.sides, self.radius * fin, f32(params.rotation + f32(self.rotation * sign)))
		end
	end
	Draw.reset()
	Draw.z(z)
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
