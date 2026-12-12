--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/ExplosionBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: data and the constructors.

-- Template class for a non-drawing bullet type that makes an explosion and disappears instantly.
--
-- The translation: ExplosionBulletType(splashDamage, splashDamageRadius) and ExplosionBulletType() are new(splash?,
-- radius?).
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local BulletType = require("./BulletType")

local ExplosionBulletType = setmetatable({}, BulletType)
ExplosionBulletType.__index = ExplosionBulletType

export type ExplosionBulletType = any

-- ExplosionBulletType(splashDamage, splashDamageRadius), and ExplosionBulletType(), whose splash and radius stay 0.
function ExplosionBulletType.construct(self: ExplosionBulletType, splash: number?, radius: number?)
	BulletType.construct(self, nil, nil)

	-- The instance block: it runs before the constructor's body.
	self.hittable = false
	self.lifetime = 1
	self.speed = 0
	self.rangeOverride = 20
	self.shootEffect = Fx.massiveExplosion
	self.instantDisappear = true
	self.scaledSplashDamage = true
	self.killShooter = true
	self.collides = false
	self.keepVelocity = false

	-- The constructor's body.
	if splash ~= nil then
		self.splashDamage = splash
	end
	if radius ~= nil then
		self.splashDamageRadius = radius
		self.rangeOverride = Num.max(self.rangeOverride, Num.f32(Num.f32(radius * 2) / 3))
	end
end

function ExplosionBulletType.new(splash: number?, radius: number?): ExplosionBulletType
	local self = setmetatable({}, ExplosionBulletType)
	ExplosionBulletType.construct(self, splash, radius)
	return self
end

function ExplosionBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ExplosionBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ExplosionBulletType
