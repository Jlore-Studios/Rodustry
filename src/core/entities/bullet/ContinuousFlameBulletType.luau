--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/ContinuousFlameBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- A continuous flame: the meltdown's beam.
--
-- The translation: ContinuousFlameBulletType(damage) and ContinuousFlameBulletType() are new(damage?).
--
local Color = require("../../arc/graphics/Color")
local Damage = require("../Damage")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Fx = require("../../content/Fx")
local Interp = require("../../arc/math/Interp")
local Layer = require("../../graphics/Layer")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local ContinuousBulletType = require("./ContinuousBulletType")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local ContinuousFlameBulletType = setmetatable({}, ContinuousBulletType)
ContinuousFlameBulletType.__index = ContinuousFlameBulletType

export type ContinuousFlameBulletType = any

-- ContinuousFlameBulletType(damage), and ContinuousFlameBulletType().
function ContinuousFlameBulletType.construct(self: ContinuousFlameBulletType, damage: number?)
	ContinuousBulletType.construct(self)
	self.lightStroke = 40
	self.width = f32(3.7)
	self.oscScl = f32(1.2)
	self.oscMag = f32(0.02)
	self.divisions = 25

	self.drawFlare = true
	self.flareColor = Color.valueOf("e189f5")
	self.flareWidth = 3
	self.flareInnerScl = f32(0.5)
	self.flareLength = 40
	self.flareInnerLenScl = f32(0.5)
	self.flareLayer = f32(Layer.bullet - 0.0001)
	self.flareRotSpeed = f32(1.2)
	self.rotateFlare = false
	self.lengthInterp = Interp.slope

	-- Lengths, widths, ellipse panning, and offsets, all as fractions of the base width and length. Stored as an
	-- 'interleaved' array of values: LWPO1 LWPO2 LWPO3...
	self.lengthWidthPans = {
		f32(1.12),
		f32(1.3),
		f32(0.32),
		1,
		1,
		f32(0.3),
		f32(0.8),
		f32(0.9),
		f32(0.2),
		f32(0.5),
		f32(0.8),
		f32(0.15),
		f32(0.25),
		f32(0.7),
		f32(0.1),
	}

	self.colors = {
		Color.valueOf("eb7abe"):aFloat(f32(0.55)),
		Color.valueOf("e189f5"):aFloat(f32(0.7)),
		Color.valueOf("907ef7"):aFloat(f32(0.8)),
		Color.valueOf("91a4ff"),
		Color.white:cpy(),
	}

	-- The constructor's body.
	if damage ~= nil then
		self.damage = damage
	end

	-- The instance block.
	self.optimalLifeFract = f32(0.5)
	self.length = 120
	self.hitEffect = Fx.hitFlameBeam
	self.hitSize = 4
	self.drawSize = 420
	self.lifetime = 16
	self.hitColor = self.colors[2]:cpy():aFloat(1)
	self.lightColor = self.hitColor
	self.lightOpacity = f32(0.7)
	self.laserAbsorb = false
	self.ammoMultiplier = 1
	self.pierceArmor = true
end

function ContinuousFlameBulletType.new(damage: number?): ContinuousFlameBulletType
	local self = setmetatable({}, ContinuousFlameBulletType)
	ContinuousFlameBulletType.construct(self, damage)
	return self
end

function ContinuousFlameBulletType.draw(self: ContinuousFlameBulletType, b: any)
	local mult = b:finInterp(self.lengthInterp)
	local realLength = Damage.findLength(b, f32(self.length * mult), self.laserAbsorb, self.pierceCap)
	local pans = self.lengthWidthPans

	local sin = Mathf.sin(Time.time, self.oscScl, self.oscMag)

	for i, color in self.colors do
		local pan = (i - 1) * 3
		Draw.color(color:write(Tmp.c1):mul(f32(0.9)):mul(f32(1 + Mathf.absin(Time.time, 1, f32(0.1)))))
		Drawf.flame(
			b.x,
			b.y,
			self.divisions,
			b:rotation(),
			realLength * pans[pan + 1] * (1 - sin),
			self.width * pans[pan + 2] * mult * (1 + sin),
			pans[pan + 3]
		)
	end

	if self.drawFlare then
		Draw.color(self.flareColor)
		Draw.z(self.flareLayer)

		local angle = Time.time * self.flareRotSpeed + (if self.rotateFlare then b:rotation() else 0)

		for i = 0, 3 do
			Drawf.tri(b.x, b.y, self.flareWidth, self.flareLength * (mult + sin), i * 90 + 45 + angle)
		end

		Draw.color()
		for i = 0, 3 do
			Drawf.tri(
				b.x,
				b.y,
				self.flareWidth * self.flareInnerScl,
				self.flareLength * self.flareInnerLenScl * (mult + sin),
				i * 90 + 45 + angle
			)
		end
	end

	Tmp.v1:trns(b:rotation(), realLength * 1.1)
	Drawf.light(b.x, b.y, b.x + Tmp.v1.x, b.y + Tmp.v1.y, self.lightStroke, self.lightColor, self.lightOpacity)
	Draw.reset()
end

function ContinuousFlameBulletType.currentLength(self: ContinuousFlameBulletType, b: any): number
	return f32(self.length * b:finInterp(self.lengthInterp))
end

function ContinuousFlameBulletType.drawLight(_self: ContinuousFlameBulletType, _b: any)
	--no light drawn here
end

function ContinuousFlameBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ContinuousFlameBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ContinuousFlameBulletType
