--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/PointLaserBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but loading, drawing and a client's trail.

-- A continuous bullet type that only damages in a point.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": load (the atlas), draw, and a client's
-- trail (rendering).
local Color = require("../../arc/graphics/Color")
local Damage = require("../Damage")
local Effect = require("../Effect")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Vars = require("../../Vars")
local BulletType = require("./BulletType")

local f32 = Num.f32

local PointLaserBulletType = setmetatable({}, BulletType)
PointLaserBulletType.__index = PointLaserBulletType

export type PointLaserBulletType = any

local function notPorted(what: string): never
	error(`PointLaserBulletType: not yet ported ({what})`, 3)
end

function PointLaserBulletType.construct(self: PointLaserBulletType)
	BulletType.construct(self, nil, nil)
	self.sprite = "point-laser"
	self.laser = nil
	self.laserEnd = nil

	self.color = Color.white:cpy()
	self.beamEffect = Fx.colorTrail
	self.beamEffectInterval = 3
	self.beamEffectSize = f32(3.5)

	self.oscScl = 2
	self.oscMag = f32(0.3)
	self.damageInterval = 5

	self.shake = 0

	-- The instance block.
	self.removeAfterPierce = false
	self.speed = 0
	self.despawnEffect = Fx.none
	self.lifetime = 20
	self.impact = true
	self.keepVelocity = false
	self.collides = false
	self.pierce = true
	self.hittable = false
	self.absorbable = false
	self.optimalLifeFract = f32(0.5)
	self.shootEffect = Fx.none
	self.smokeEffect = Fx.none

	-- just make it massive, users of this bullet can adjust as necessary
	self.drawSize = 1000
end

function PointLaserBulletType.new(): PointLaserBulletType
	local self = setmetatable({}, PointLaserBulletType)
	PointLaserBulletType.construct(self)
	return self
end

function PointLaserBulletType.continuousDamage(self: PointLaserBulletType): number
	return Num.f32(Num.f32(self.damage / self.damageInterval) * 60)
end

function PointLaserBulletType.estimateDPS(self: PointLaserBulletType): number
	return Num.f32(Num.f32(Num.f32(self.damage * 100) / self.damageInterval) * 3)
end

function PointLaserBulletType.load(_self: PointLaserBulletType)
	notPorted("rendering")
end

function PointLaserBulletType.draw(_self: PointLaserBulletType, _b: any)
	notPorted("rendering")
end

function PointLaserBulletType.update(self: PointLaserBulletType, b: any)
	self:updateTrail(b)
	self:updateTrailEffects(b)
	self:updateBulletInterval(b)

	if b.timerField:get(0, self.damageInterval) then
		Damage.collidePoint(b, b.team, self.hitEffect, b.aimX, b.aimY)
	end

	if b.timerField:get(1, self.beamEffectInterval) then
		self.beamEffect:at(b.aimX, b.aimY, f32(self.beamEffectSize * b:fslope()), self.hitColor)
	end

	if self.shake > 0 then
		Effect.shake(self.shake, self.shake, b)
	end
end

function PointLaserBulletType.updateTrail(self: PointLaserBulletType, _b: any)
	if not Vars.headless and self.trailLength > 0 then
		notPorted("Trail")
	end
end

local function trailEffect(self: PointLaserBulletType, b: any)
	self.trailEffect:at(
		b.aimX,
		b.aimY,
		if self.trailRotation then b:angleTo(b.aimX, b.aimY) else f32(self.trailParam * b:fslope()),
		self.trailColor
	)
end

function PointLaserBulletType.updateTrailEffects(self: PointLaserBulletType, b: any)
	if self.trailChance > 0 then
		if Mathf.chanceDelta(self.trailChance) then
			trailEffect(self, b)
		end
	end

	if self.trailInterval > 0 then
		if b:timer(0, self.trailInterval) then
			trailEffect(self, b)
		end
	end
end

function PointLaserBulletType.updateBulletInterval(self: PointLaserBulletType, b: any)
	if self.intervalBullet ~= nil and b.time >= self.intervalDelay and b.timerField:get(2, self.bulletInterval) then
		local ang = b:rotation()
		for i = 0, self.intervalBullets - 1 do
			local a = f32(f32(ang + Mathf.range(self.intervalRandomSpread)) + self.intervalAngle)
			local offset = f32(i - f32(f32(self.intervalBullets - 1) / 2))
			self.intervalBullet:create(b, b.aimX, b.aimY, f32(a + f32(offset * self.intervalSpread)))
		end
	end
end

function PointLaserBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PointLaserBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PointLaserBulletType
