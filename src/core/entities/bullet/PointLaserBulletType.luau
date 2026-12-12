--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/PointLaserBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data, continuousDamage and estimateDPS; no entities, drawing or loading.

-- A continuous bullet type that only damages in a point.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": load (regions: the atlas); draw,
-- update, updateTrail, updateTrailEffects and updateBulletInterval (the bullet entity); and damage and effects,
-- which read it.
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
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

function PointLaserBulletType.update(_self: PointLaserBulletType, _b: any)
	notPorted("entities (M9)")
end

function PointLaserBulletType.updateTrail(_self: PointLaserBulletType, _b: any)
	notPorted("entities (M9)")
end

function PointLaserBulletType.updateTrailEffects(_self: PointLaserBulletType, _b: any)
	notPorted("entities (M9)")
end

function PointLaserBulletType.updateBulletInterval(_self: PointLaserBulletType, _b: any)
	notPorted("entities (M9)")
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
