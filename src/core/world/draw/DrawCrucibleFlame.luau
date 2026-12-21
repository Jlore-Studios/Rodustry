--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawCrucibleFlame.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering.

-- A crucible's ring of rising embers. DrawBlock's header covers what is partial; particleInterp is an
-- Interp function made by PowIn's new, as Java's field holds that object.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Interp = require("../../arc/math/Interp")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawCrucibleFlame = setmetatable({}, DrawBlock)
DrawCrucibleFlame.__index = DrawCrucibleFlame

export type DrawCrucibleFlame = any

local function notPorted(what: string): never
	error(`DrawCrucibleFlame: not yet ported ({what})`, 3)
end

function DrawCrucibleFlame.construct(self: DrawCrucibleFlame)
	DrawBlock.construct(self)
	self.flameColor = Color.valueOf("f58349")
	self.midColor = Color.valueOf("f2d585")
	self.flameRad = 1
	self.circleSpace = 2
	self.flameRadiusScl = f32(10)
	self.flameRadiusMag = f32(0.6)
	self.circleStroke = f32(1.5)
	self.x = 0
	self.y = 0
	self.alpha = f32(0.5)
	self.particles = 30
	self.particleLife = f32(70)
	self.particleRad = 7
	self.particleSize = 3
	self.fadeMargin = f32(0.4)
	self.rotateScl = f32(1.5)
	self.particleInterp = Interp.PowIn.new(f32(1.5))
end

function DrawCrucibleFlame.new(): DrawCrucibleFlame
	local self = setmetatable({}, DrawCrucibleFlame)
	DrawCrucibleFlame.construct(self)
	return self
end

function DrawCrucibleFlame.draw(_self: DrawCrucibleFlame, _build: any)
	return notPorted("rendering")
end

-- Whether x is a DrawCrucibleFlame: its class, or a superclass of its class, is DrawCrucibleFlame.
function DrawCrucibleFlame.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawCrucibleFlame then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawCrucibleFlame
