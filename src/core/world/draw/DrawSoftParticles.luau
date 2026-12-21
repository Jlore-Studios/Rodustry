--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawSoftParticles.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data; draw needs rendering past its checks, load the atlas.

-- Soft additive shadow sprites drifting outward in two colors. DrawBlock's header covers what is
-- partial: with no warmup, or a clear base color, draw does nothing, as Java's doesn't.
local Color = require("../../arc/graphics/Color")
local DrawBlock = require("./DrawBlock")
local Interp = require("../../arc/math/Interp")
local Num = require("../../java/Num")

local f32 = Num.f32

local DrawSoftParticles = setmetatable({}, DrawBlock)
DrawSoftParticles.__index = DrawSoftParticles

export type DrawSoftParticles = any

local function notPorted(what: string): never
	error(`DrawSoftParticles: not yet ported ({what})`, 3)
end

function DrawSoftParticles.construct(self: DrawSoftParticles)
	DrawBlock.construct(self)
	self.region = nil
	self.color = Color.valueOf("e3ae6f")
	self.color2 = Color.valueOf("d04d46")
	self.x = 0
	self.y = 0
	self.alpha = f32(0.5)
	self.particles = 30
	self.particleLife = 70
	self.particleRad = 7
	self.particleSize = 3
	self.fadeMargin = f32(0.4)
	self.rotateScl = f32(1.5)
	self.particleInterp = Interp.PowIn.new(f32(1.5))
end

function DrawSoftParticles.new(): DrawSoftParticles
	local self = setmetatable({}, DrawSoftParticles)
	DrawSoftParticles.construct(self)
	return self
end

function DrawSoftParticles.draw(self: DrawSoftParticles, build: any)
	if build:warmup() > 0 and self.color.a > f32(0.001) then
		return notPorted("rendering")
	end
end

function DrawSoftParticles.load(_self: DrawSoftParticles, _block: any)
	return notPorted("Core.atlas")
end

-- Whether x is a DrawSoftParticles: its class, or a superclass of its class, is DrawSoftParticles.
function DrawSoftParticles.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DrawSoftParticles then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DrawSoftParticles
