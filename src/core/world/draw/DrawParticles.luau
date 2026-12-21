--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawParticles.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering past its warmup check.

-- Dots or polygons spiralling out from the block while it is warm, seeded per building. DrawBlock's
-- header covers what is partial: at no warmup draw does nothing, as Java's doesn't.
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Interp = require("../../arc/math/Interp")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawParticles = setmetatable({}, DrawBlock)
DrawParticles.__index = DrawParticles

export type DrawParticles = any

local function notPorted(what: string): never
	error(`DrawParticles: not yet ported ({what})`, 3)
end

function DrawParticles.construct(self: DrawParticles)
	DrawBlock.construct(self)
	self.color = Color.valueOf("f2d585")
	self.sides = 12
	self.x = 0
	self.y = 0
	self.alpha = f32(0.5)
	self.particles = 30
	self.particleRotation = 0
	self.particleLife = 70
	self.particleRad = 7
	self.particleSize = 3
	self.fadeMargin = f32(0.4)
	self.rotateScl = 3
	self.reverse = false
	self.poly = false
	self.particleInterp = Interp.PowIn.new(f32(1.5))
	self.particleSizeInterp = Interp.slope
	self.blending = Blending.normal
end

function DrawParticles.new(): DrawParticles
	local self = setmetatable({}, DrawParticles)
	DrawParticles.construct(self)
	return self
end

function DrawParticles.draw(_self: DrawParticles, build: any)
	if build:warmup() > 0 then
		return notPorted("rendering")
	end
end

-- Whether x is a DrawParticles: its class, or a superclass of its class, is DrawParticles.
function DrawParticles.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawParticles then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawParticles
