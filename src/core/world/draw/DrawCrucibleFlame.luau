--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/draw/DrawCrucibleFlame.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none past the language's.

-- A crucible's ring of rising embers. particleInterp is an Interp function made by PowIn's new, as Java's field holds
-- that object.
local Angles = require("../../arc/math/Angles")
local Blending = require("../../arc/graphics/Blending")
local Color = require("../../arc/graphics/Color")
local Draw = require("../../arc/graphics/g2d/Draw")
local DrawBlock = require("./DrawBlock")
local Fill = require("../../arc/graphics/g2d/Fill")
local Interp = require("../../arc/math/Interp")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")

local f32 = Num.f32

local DrawCrucibleFlame = setmetatable({}, DrawBlock)
DrawCrucibleFlame.__index = DrawCrucibleFlame

export type DrawCrucibleFlame = any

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

function DrawCrucibleFlame.draw(self: DrawCrucibleFlame, build: any)
	if build:warmup() > 0 and self.flameColor.a > f32(0.001) then
		Lines.stroke(self.circleStroke * build:warmup())
		local si = Mathf.absin(self.flameRadiusScl, self.flameRadiusMag)
		local a = self.alpha * build:warmup()
		Draw.blend(Blending.additive)
		Draw.color(self.midColor, a)
		Fill.circle(build.x + self.x, build.y + self.y, self.flameRad + si)
		Draw.color(self.flameColor, a)
		Lines.circle(build.x + self.x, build.y + self.y, (self.flameRad + self.circleSpace + si) * build:warmup())
		local base = f32(Time.time / self.particleLife)
		DrawBlock.rand:setSeed(build.id)
		for _ = 0, self.particles - 1 do
			local fin = math.fmod((DrawBlock.rand:random(1) + base), 1)
			local fout = 1 - fin
			local angle = DrawBlock.rand:random(360) + math.fmod((f32(Time.time / self.rotateScl)), 360)
			local len = self.particleRad * self.particleInterp(fout)
			Draw.alpha(a * (1 - Mathf.curve(fin, 1 - self.fadeMargin)))
			Fill.circle(
				build.x + Angles.trnsx(angle, len) + self.x,
				build.y + Angles.trnsy(angle, len) + self.y,
				self.particleSize * fin * build:warmup()
			)
		end
		Draw.blend()
		Draw.reset()
	end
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
