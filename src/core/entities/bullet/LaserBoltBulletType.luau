--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/LaserBoltBulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data and the constructors; no drawing.

-- A laser bolt: fast, small, and absorbed by plastanium.
--
-- The translation: LaserBoltBulletType(speed, damage) and LaserBoltBulletType() (1, 1) are new(speed?, damage?).
--
-- Partial (port/status.json): draw, which strokes the bolt, errors "not yet ported (rendering)".
local Fx = require("../../content/Fx")
local Pal = require("../../graphics/Pal")
local Num = require("../../java/Num")
local BasicBulletType = require("./BasicBulletType")

local f32 = Num.f32

local LaserBoltBulletType = setmetatable({}, BasicBulletType)
LaserBoltBulletType.__index = LaserBoltBulletType

export type LaserBoltBulletType = any

local function notPorted(what: string): never
	error(`LaserBoltBulletType: not yet ported ({what})`, 3)
end

-- LaserBoltBulletType(speed, damage), and LaserBoltBulletType().
function LaserBoltBulletType.construct(self: LaserBoltBulletType, speed: number?, damage: number?)
	BasicBulletType.construct(self, speed, damage, nil)
	self.width = 2
	self.height = 7

	-- The constructor's body.
	self.smokeEffect = Fx.hitLaser
	self.hitEffect = Fx.hitLaser
	self.despawnEffect = Fx.hitLaser
	self.hittable = false
	self.reflectable = false
	self.laserBullet = true
	self.lightColor = Pal.heal
	self.lightOpacity = f32(0.6)
end

function LaserBoltBulletType.new(speed: number?, damage: number?): LaserBoltBulletType
	-- LaserBoltBulletType(speed, damage) and LaserBoltBulletType() (1, 1).
	local wantSpeed = if speed ~= nil then speed else 1
	local wantDamage = if damage ~= nil then damage else 1
	local self = setmetatable({}, LaserBoltBulletType)
	LaserBoltBulletType.construct(self, wantSpeed, wantDamage)
	return self
end

function LaserBoltBulletType.draw(_self: LaserBoltBulletType, _b: any)
	notPorted("rendering")
end

function LaserBoltBulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LaserBoltBulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LaserBoltBulletType
