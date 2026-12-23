--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/BombBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: data and the constructors.

-- Template class for an unmoving shrinking bullet.
--
-- The translation: BombBulletType(damage, radius, sprite), BombBulletType(damage, radius) ("shell") and
-- BombBulletType() (1, 1, "shell") are new(damage?, radius?, sprite?).
local Num = require("../../java/Num")
local BasicBulletType = require("./BasicBulletType")
local Sounds = require("../../gen/Sounds")

local f32 = Num.f32

local BombBulletType = setmetatable({}, BasicBulletType)
BombBulletType.__index = BombBulletType

export type BombBulletType = any

-- BombBulletType(damage, radius, sprite), BombBulletType(damage, radius) and BombBulletType().
function BombBulletType.construct(self: BombBulletType, damage: number?, radius: number?, sprite: string?)
	local wantSprite = if sprite ~= nil then sprite else "shell"
	BasicBulletType.construct(self, f32(0.7), 0, wantSprite)
	self.splashDamageRadius = if radius ~= nil then radius else 1
	self.splashDamage = if damage ~= nil then damage else 1

	-- The constructor's body.
	self.collidesTiles = false
	self.collides = false
	self.shrinkY = f32(0.7)
	self.lifetime = 30
	self.drag = f32(0.05)
	self.keepVelocity = false
	self.collidesAir = false
	self.hitSound = Sounds.explosion
end

function BombBulletType.new(damage: number?, radius: number?, sprite: string?): BombBulletType
	local self = setmetatable({}, BombBulletType)
	BombBulletType.construct(self, damage, radius, sprite)
	return self
end

function BombBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BombBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BombBulletType
