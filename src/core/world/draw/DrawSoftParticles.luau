--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawSoftParticles.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- Soft additive shadow sprites drifting outward in two colors.
local Angles = require("../../arc/math/Angles")
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Interp = require("../../arc/math/Interp")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local DrawSoftParticles = setmetatable({}, DrawBlock)
DrawSoftParticles.__index = DrawSoftParticles

export type DrawSoftParticles = any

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
		local a = self.alpha * build:warmup()
		Draw.color(self.color, a)
		Draw.blend(Blending.additive)
		local base = f32(Time.time / self.particleLife)
		DrawBlock.rand:setSeed(build.id)
		for _ = 0, self.particles - 1 do
			local fin = math.fmod(f32(DrawBlock.rand:random(1) + base), 1)
			local fout = 1 - fin
			fin = 1 - fin
			fout = 1 - fout
			local angle = DrawBlock.rand:random(360) + math.fmod((f32(Time.time / self.rotateScl)), 360)
			local col = DrawBlock.rand:random(1)
			Draw.tint(self.color, self.color2, col)
			local len = self.particleRad * self.particleInterp(fout)
			Draw.alpha(a * (1 - Mathf.curve(fin, 1 - self.fadeMargin)))
			local r = self.particleSize * fin * build:warmup() * 2
			Draw.rect(
				self.region,
				build.x + self.x + Angles.trnsx(angle, len),
				build.y + self.y + Angles.trnsy(angle, len),
				r,
				r
			)
		end
		Draw.blend()
		Draw.reset()
	end
end

function DrawSoftParticles.load(self: DrawSoftParticles, block: any)
	DrawBlock.load(self, block)
	self.region = Core.atlas:find("circle-shadow")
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
