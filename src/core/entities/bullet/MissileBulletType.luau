--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/MissileBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: data and the constructors.

-- A homing missile look: yellow, smoky, and loud.
--
-- The translation: MissileBulletType(speed, damage, bulletSprite), MissileBulletType(speed, damage) ("missile")
-- and MissileBulletType() (1, 1, "missile") are new(speed?, damage?, sprite?).
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local BasicBulletType = require("./BasicBulletType")
local Sounds = require("../../gen/Sounds")

local f32 = Num.f32

local MissileBulletType = setmetatable({}, BasicBulletType)
MissileBulletType.__index = MissileBulletType

export type MissileBulletType = any

-- MissileBulletType(speed, damage, bulletSprite), MissileBulletType(speed, damage) and MissileBulletType().
function MissileBulletType.construct(self: MissileBulletType, speed: number?, damage: number?, sprite: string?)
	local wantSprite = if sprite ~= nil then sprite else "missile"
	BasicBulletType.construct(self, speed, damage, wantSprite)
	self.backColor = Pal.missileYellowBack
	self.frontColor = Pal.missileYellow
	self.homingPower = f32(0.08)
	self.shrinkY = 0
	self.width = 8
	self.height = 8
	self.hitSound = Sounds.explosion
	self.trailChance = f32(0.2)
	self.lifetime = 52
end

function MissileBulletType.new(speed: number?, damage: number?, sprite: string?): MissileBulletType
	local self = setmetatable({}, MissileBulletType)
	MissileBulletType.construct(self, speed, damage, sprite)
	return self
end

function MissileBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MissileBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MissileBulletType
