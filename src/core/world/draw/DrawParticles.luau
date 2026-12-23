--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawParticles.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- Dots or polygons spiralling out from the block while it is warm, seeded per building.
local Angles = require("../../arc/math/Angles")
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Fill = require("../../arc/graphics/g2d/Fill")
local Interp = require("../../arc/math/Interp")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local DrawParticles = setmetatable({}, DrawBlock)
DrawParticles.__index = DrawParticles

export type DrawParticles = any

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

function DrawParticles.draw(self: DrawParticles, build: any)
	if build:warmup() > 0 then
		local a = self.alpha * build:warmup()
		Draw.blend(self.blending)
		Draw.color(self.color)
		local base = f32(Time.time / self.particleLife)
		DrawBlock.rand:setSeed(build.id)
		for _ = 0, self.particles - 1 do
			local fin = math.fmod(f32(DrawBlock.rand:random(2) + base), 1)
			if self.reverse then
				fin = 1 - fin
			end
			local fout = 1 - fin
			local angle = DrawBlock.rand:random(360) + math.fmod((f32(Time.time / self.rotateScl)), 360)
			local len = self.particleRad * self.particleInterp(fout)
			Draw.alpha(a * (1 - Mathf.curve(fin, 1 - self.fadeMargin)))
			if self.poly then
				Fill.poly(
					build.x + self.x + Angles.trnsx(angle, len),
					build.y + self.y + Angles.trnsy(angle, len),
					self.sides,
					self.particleSize * self.particleSizeInterp(fin) * build:warmup(),
					self.particleRotation
				)
			else
				Fill.circle(
					build.x + self.x + Angles.trnsx(angle, len),
					build.y + self.y + Angles.trnsy(angle, len),
					self.particleSize * self.particleSizeInterp(fin) * build:warmup()
				)
			end
		end
		Draw.blend()
		Draw.reset()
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
