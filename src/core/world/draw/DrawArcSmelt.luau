--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawArcSmelt.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering.

-- The arc smelter's rings and sparks. DrawBlock's header covers what is partial.
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawArcSmelt = setmetatable({}, DrawBlock)
DrawArcSmelt.__index = DrawArcSmelt

export type DrawArcSmelt = any

local function notPorted(what: string): never
	error(`DrawArcSmelt: not yet ported ({what})`, 3)
end

function DrawArcSmelt.construct(self: DrawArcSmelt)
	DrawBlock.construct(self)
	self.flameColor = Color.valueOf("f58349")
	self.midColor = Color.valueOf("f2d585")
	self.flameRad = 1
	self.circleSpace = 2
	self.flameRadiusScl = 3
	self.flameRadiusMag = f32(0.3)
	self.circleStroke = f32(1.5)
	self.x = 0
	self.y = 0
	self.alpha = f32(0.68)
	self.particles = 25
	self.particleLife = f32(40)
	self.particleRad = 7
	self.particleStroke = f32(1.1)
	self.particleLen = 3
	self.drawCenter = true
	self.blending = Blending.additive
end

function DrawArcSmelt.new(): DrawArcSmelt
	local self = setmetatable({}, DrawArcSmelt)
	DrawArcSmelt.construct(self)
	return self
end

function DrawArcSmelt.draw(_self: DrawArcSmelt, _build: any)
	return notPorted("rendering")
end

-- Whether x is a DrawArcSmelt: its class, or a superclass of its class, is DrawArcSmelt.
function DrawArcSmelt.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawArcSmelt then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawArcSmelt
