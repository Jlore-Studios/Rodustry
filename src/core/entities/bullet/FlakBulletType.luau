--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/FlakBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data and the constructors; no entities.

-- Flak: a proximity-fused shell.
--
-- The translation: FlakBulletType(speed, damage) and FlakBulletType() (1, 1) are new(speed?, damage?).
--
-- Partial (port/status.json): update, which primes off the bullet entity's neighbors, errors "not yet ported
-- (entities (M9))".
local Fx = require("../../content/Fx")
local BasicBulletType = require("./BasicBulletType")

local FlakBulletType = setmetatable({}, BasicBulletType)
FlakBulletType.__index = FlakBulletType

export type FlakBulletType = any

local function notPorted(what: string): never
	error(`FlakBulletType: not yet ported ({what})`, 3)
end

-- FlakBulletType(speed, damage), and FlakBulletType().
function FlakBulletType.construct(self: FlakBulletType, speed: number?, damage: number?)
	BasicBulletType.construct(self, speed, damage, "shell")
	self.explodeRange = 30
	self.explodeDelay = 5
	self.flakDelay = 0
	self.flakInterval = 6

	-- The constructor's body.
	self.splashDamage = 15
	self.splashDamageRadius = 34
	self.hitEffect = Fx.flakExplosionBig
	self.width = 8
	self.height = 10
	self.collidesGround = false
end

function FlakBulletType.new(speed: number?, damage: number?): FlakBulletType
	-- FlakBulletType(speed, damage) and FlakBulletType() (1, 1).
	local wantSpeed = if speed ~= nil then speed else 1
	local wantDamage = if damage ~= nil then damage else 1
	local self = setmetatable({}, FlakBulletType)
	FlakBulletType.construct(self, wantSpeed, wantDamage)
	return self
end

function FlakBulletType.update(_self: FlakBulletType, _b: any)
	notPorted("entities (M9)")
end

function FlakBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == FlakBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return FlakBulletType
