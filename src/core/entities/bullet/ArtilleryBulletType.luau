--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/ArtilleryBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data and the constructors; no entities.

-- Artillery shells: slow, arcing, and loud.
--
-- The translation: ArtilleryBulletType(speed, damage, bulletSprite), ArtilleryBulletType(speed, damage) and
-- ArtilleryBulletType() are new(speed?, damage?, sprite?).
--
-- Partial (port/status.json): update, which times the trail off the bullet entity, errors "not yet ported
-- (entities (M9))".
local Fx = require("../../content/Fx")
local Interp = require("../../arc/math/Interp")
local Num = require("../../java/Num")
local BasicBulletType = require("./BasicBulletType")
local Sounds = require("../../gen/Sounds")

local f32 = Num.f32

local ArtilleryBulletType = setmetatable({}, BasicBulletType)
ArtilleryBulletType.__index = ArtilleryBulletType

export type ArtilleryBulletType = any

local function notPorted(what: string): never
	error(`ArtilleryBulletType: not yet ported ({what})`, 3)
end

-- ArtilleryBulletType(speed, damage, bulletSprite), ArtilleryBulletType(speed, damage) ("shell") and
-- ArtilleryBulletType() (1, 1, "shell"). The commented-out trail block stays out, as upstream leaves it out.
function ArtilleryBulletType.construct(self: ArtilleryBulletType, speed: number?, damage: number?, sprite: string?)
	local wantSprite = if sprite ~= nil then sprite else "shell"
	BasicBulletType.construct(self, speed, damage, wantSprite)
	self.trailMult = 1
	self.trailSize = 4

	-- The constructor's body. speed and damage default as BasicBulletType's do.
	self.collidesTiles = false
	self.collides = false
	self.collidesAir = false
	self.scaleLife = true
	self.hitShake = 1
	self.hitSound = Sounds.explosionArtillery
	self.hitEffect = Fx.flakExplosion
	self.shootEffect = Fx.shootBig
	self.trailEffect = Fx.artilleryTrail

	-- default settings:
	self.shrinkX = f32(0.15)
	self.shrinkY = f32(0.5)
	self.shrinkInterp = Interp.slope
end

function ArtilleryBulletType.new(speed: number?, damage: number?, sprite: string?): ArtilleryBulletType
	local self = setmetatable({}, ArtilleryBulletType)
	ArtilleryBulletType.construct(self, speed, damage, sprite)
	return self
end

function ArtilleryBulletType.update(_self: ArtilleryBulletType, _b: any)
	notPorted("entities (M9)")
end

function ArtilleryBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ArtilleryBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ArtilleryBulletType
