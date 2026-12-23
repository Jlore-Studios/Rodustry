--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/ContinuousLaserBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- A continuous laser: the lancer's beam.
--
-- The translation: ContinuousLaserBulletType(damage) and ContinuousLaserBulletType() are new(damage?).
--
local Color = require("../../arc/graphics/Color")
local Damage = require("../Damage")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local Fx = require("../../content/Fx")
local Lines = require("../../arc/graphics/g2d/Lines")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local ContinuousBulletType = require("./ContinuousBulletType")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")

local f32 = Num.f32

local ContinuousLaserBulletType = setmetatable({}, ContinuousBulletType)
ContinuousLaserBulletType.__index = ContinuousLaserBulletType

export type ContinuousLaserBulletType = any

-- ContinuousLaserBulletType(damage), and ContinuousLaserBulletType().
function ContinuousLaserBulletType.construct(self: ContinuousLaserBulletType, damage: number?)
	ContinuousBulletType.construct(self)
	self.fadeTime = 16
	self.lightStroke = 40
	self.divisions = 13
	self.colors = { Color.valueOf("ec745855"), Color.valueOf("ec7458aa"), Color.valueOf("ff9c5a"), Color.white }
	self.strokeFrom = 2
	self.strokeTo = f32(0.5)
	self.pointyScaling = f32(0.75)
	self.backLength = 7
	self.frontLength = 35
	self.width = 9
	self.oscScl = f32(0.8)
	self.oscMag = f32(1.5)

	-- The constructor's body.
	if damage ~= nil then
		self.damage = damage
	end

	-- The instance block.
	self.shake = 1
	self.largeHit = true
	self.hitEffect = Fx.hitBeam
	self.hitSize = 4
	self.drawSize = 420
	self.lifetime = 16
	self.hitColor = self.colors[3]
	self.incendAmount = 1
	self.incendSpread = 5
	self.incendChance = f32(0.4)
	self.lightColor = Color.orange
	self.lightOpacity = f32(0.7)
end

function ContinuousLaserBulletType.new(damage: number?): ContinuousLaserBulletType
	local self = setmetatable({}, ContinuousLaserBulletType)
	ContinuousLaserBulletType.construct(self, damage)
	return self
end

function ContinuousLaserBulletType.draw(self: ContinuousLaserBulletType, b: any)
	local fadeTime = self.fadeTime
	local fout = Mathf.clamp(
		if b.time > f32(b.lifetime - fadeTime)
			then f32(1 - f32(f32(b.time - f32(self.lifetime - fadeTime)) / fadeTime))
			else 1
	)
	local realLength = Damage.findLength(b, f32(self.length * fout), self.laserAbsorb, self.pierceCap)
	local rot = b:rotation()
	local count = #self.colors

	for i = 0, count - 1 do
		Draw.color(Tmp.c1:set(self.colors[i + 1]):mul(f32(1 + Mathf.absin(Time.time, 1, f32(0.1)))))

		local colorFin = i / (count - 1)
		local baseStroke = Mathf.lerp(self.strokeFrom, self.strokeTo, colorFin)
		local stroke = (self.width + Mathf.absin(Time.time, self.oscScl, self.oscMag)) * fout * baseStroke
		local ellipseLenScl = Mathf.lerp(1 - i / count, 1, self.pointyScaling)

		Lines.stroke(stroke)
		Lines.lineAngle(b.x, b.y, rot, math.max(0, realLength - self.frontLength), false)

		--back ellipse
		Drawf.flameFront(b.x, b.y, self.divisions, rot + 180, self.backLength, stroke / 2)

		--front ellipse
		Tmp.v1:trnsExact(rot, math.max(0, realLength - self.frontLength))
		Drawf.flameFront(
			b.x + Tmp.v1.x,
			b.y + Tmp.v1.y,
			self.divisions,
			rot,
			self.frontLength * ellipseLenScl,
			stroke / 2
		)
	end

	Tmp.v1:trns(b:rotation(), realLength * 1.1)

	Drawf.light(b.x, b.y, b.x + Tmp.v1.x, b.y + Tmp.v1.y, self.lightStroke, self.lightColor, self.lightOpacity)
	Draw.reset()
end

function ContinuousLaserBulletType.drawLight(_self: ContinuousLaserBulletType, _b: any)
	--no light drawn here
end

function ContinuousLaserBulletType.currentLength(self: ContinuousLaserBulletType, b: any): number
	local fout = Mathf.clamp(
		if b.time > f32(b.lifetime - self.fadeTime)
			then f32(1 - f32(f32(b.time - f32(self.lifetime - self.fadeTime)) / self.fadeTime))
			else 1
	)
	return f32(self.length * fout)
end

function ContinuousLaserBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ContinuousLaserBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ContinuousLaserBulletType
