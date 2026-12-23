--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/effect/ParticleEffect.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The most essential effect class. Can create particles in various shapes.
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Effect = require("../Effect")
local Interp = require("../../arc/math/Interp")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Rand = require("../../arc/math/Rand")
local Vec2 = require("../../arc/math/geom/Vec2")

local f32 = Num.f32

local rand = Rand.new()
local rv = Vec2.new()

local ParticleEffect = setmetatable({}, Effect)
ParticleEffect.__index = ParticleEffect

export type ParticleEffect = any

function ParticleEffect.new(): ParticleEffect
	local self: any = setmetatable(Effect.new() :: any, ParticleEffect)
	-- Particle color.
	self.colorFrom = Color.new(Color.white)
	self.colorTo = Color.new(Color.white)
	-- Number of particles created.
	self.particles = 6
	-- If true, the particle's length is set in a random range from 0 to length.
	self.randLength = true
	-- Gives the effect flipping compatability like casing effects.
	self.casingFlip = false
	self.cone = 180
	self.length = 20
	self.baseLength = 0
	-- Particle size/length/radius interpolation.
	self.interp = Interp.linear
	-- Particle size interpolation. Nil to use interp.
	self.sizeInterp = nil
	-- Particle color interpolation. Nil to use interp.
	self.colorInterp = nil
	-- Offset position of the particle.
	self.offsetX = 0
	self.offsetY = 0
	-- Particle light properties.
	self.lightScl = 2
	self.lightOpacity = f32(0.6)
	-- Color of the light each particle emits.
	self.lightColor = nil
	-- Spin in degrees per tick.
	self.spin = 0
	-- Controls the initial and final sprite sizes.
	self.sizeFrom = 2
	self.sizeTo = 0
	-- Controls the amount of ticks the effect waits before changing size.
	self.sizeChangeStart = 0
	-- Controls the amount of ticks the effect waits before changing width.
	self.widthChangeStart = 0
	-- Controls the amount of ticks the effect waits before changing height.
	self.heightChangeStart = 0
	-- Whether the rotation adds with the parent
	self.useRotation = true
	-- Rotation offset.
	self.offset = 0
	-- Sprite to draw.
	self.region = "circle"
	-- Particle width and height properties as a ratio of its radius. Does nothing to line particles.
	self.widthFrom = 1
	self.widthTo = 1
	self.heightFrom = 1
	self.heightTo = 1
	-- Particle width interpolation. Nil to use sizeInterp.
	self.widthInterp = nil
	-- Particle height interpolation. Nil to use sizeInterp.
	self.heightInterp = nil
	-- line only
	self.line = false
	self.strokeFrom = 2
	self.strokeTo = 0
	self.lenFrom = 4
	self.lenTo = 2
	self.cap = true
	self.tex = nil
	return self
end

function ParticleEffect.init(self: ParticleEffect)
	self.clip = Num.max(self.clip, f32(self.length + Num.max(self.sizeFrom, self.sizeTo)))
	self.sizeChangeStart = Mathf.clamp(self.sizeChangeStart, 0, self.lifetime)
	if self.sizeInterp == nil then
		self.sizeInterp = self.interp
	end
	if self.widthInterp == nil then
		self.widthInterp = self.sizeInterp
	end
	if self.heightInterp == nil then
		self.heightInterp = self.sizeInterp
	end
	if self.colorInterp == nil then
		self.colorInterp = self.interp
	end
end

function ParticleEffect.renderContainer(self: ParticleEffect, e: any)
	if self.tex == nil then
		self.tex = Core.atlas:find(self.region)
	end
	local realRotation = if self.useRotation
		then (if self.casingFlip then math.abs(e.rotation) else e.rotation)
		else self.baseRotation
	local flip = if self.casingFlip then -Mathf.sign(e.rotation) else 1
	local rawfin = e:fin()
	local fin = e:finInterp(self.interp)
	local colFin = e:finInterp(self.colorInterp)
	local rad = Interp.apply(
		self.sizeInterp,
		self.sizeFrom,
		self.sizeTo,
		Mathf.curve(rawfin, self.sizeChangeStart / self.lifetime, 1)
	) * 2
	local width = rad
		* Interp.apply(
			self.widthInterp,
			self.widthFrom,
			self.widthTo,
			Mathf.curve(rawfin, self.widthChangeStart / self.lifetime, 1)
		)
	local height = rad
		* Interp.apply(
			self.heightInterp,
			self.heightFrom,
			self.heightTo,
			Mathf.curve(rawfin, self.heightChangeStart / self.lifetime, 1)
		)
	local ox = e.x + Angles.trnsx(realRotation, self.offsetX * flip, self.offsetY)
	local oy = e.y + Angles.trnsy(realRotation, self.offsetX * flip, self.offsetY)
	Draw.color(self.colorFrom, self.colorTo, colFin)
	local lightColor = if self.lightColor == nil then Draw.getColor() else self.lightColor
	if self.line then
		Lines.stroke(Interp.apply(self.sizeInterp, self.strokeFrom, self.strokeTo, rawfin))
		local len = Interp.apply(self.sizeInterp, self.lenFrom, self.lenTo, rawfin)
		rand:setSeed(e.id)
		for _ = 1, self.particles do
			local l = self.length * fin + self.baseLength
			rv:trns(realRotation + rand:range(self.cone), if not self.randLength then l else rand:random(l))
			local x = rv.x
			local y = rv.y
			Lines.lineAngle(ox + x, oy + y, Mathf.angle(x, y), len, self.cap)
			Drawf.light(ox + x, oy + y, len * self.lightScl, lightColor, f32(self.lightOpacity * Draw.getColorAlpha()))
		end
	else
		rand:setSeed(e.id)
		for _ = 1, self.particles do
			local l = self.length * fin + self.baseLength
			rv:trns(realRotation + rand:range(self.cone), if not self.randLength then l else rand:random(l))
			local x = rv.x
			local y = rv.y
			Draw.rect(
				self.tex,
				ox + x,
				oy + y,
				width,
				height / self.tex:ratio(),
				realRotation + self.offset + e.time * self.spin
			)
			Drawf.light(ox + x, oy + y, rad * self.lightScl, lightColor, f32(self.lightOpacity * Draw.getColorAlpha()))
		end
	end
end

return ParticleEffect
