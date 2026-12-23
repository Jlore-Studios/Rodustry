--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weapons/PointDefenseBulletWeapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the constructors are one.

-- Fires a bullet to intercept enemy bullets. The fired bullet MUST be of type InterceptorBulletType.
local Groups = require("../../gen/Groups")
local Num = require("../../java/Num")
local Weapon = require("../Weapon")

local PointDefenseBulletWeapon = setmetatable({}, Weapon)
PointDefenseBulletWeapon.__index = PointDefenseBulletWeapon

export type PointDefenseBulletWeapon = any

local f32 = Num.f32

-- `x instanceof Bullet`: an entity class lists its components (docs/ENTITY_COMPONENTS.md).
local function isBullet(x: any): boolean
	return x ~= nil and x.components ~= nil and x.components.BulletComp == true
end

-- PointDefenseBulletWeapon(name) and PointDefenseBulletWeapon(): upstream's instance initializer runs after
-- Weapon's constructor.
function PointDefenseBulletWeapon.construct(self: PointDefenseBulletWeapon, name: string?)
	Weapon.construct(self, name)
	self.damageTargetWeight = 10

	self.autoTarget = true
	self.controllable = false
	self.rotate = true
	self.useAttackRange = false
	self.targetInterval = 5
	self.targetSwitchInterval = 5
end

function PointDefenseBulletWeapon.new(name: string?): PointDefenseBulletWeapon
	local self = setmetatable({}, PointDefenseBulletWeapon)
	PointDefenseBulletWeapon.construct(self, name)
	return self
end

function PointDefenseBulletWeapon.findTarget(
	self: PointDefenseBulletWeapon,
	unit: any,
	x: number,
	y: number,
	range: number,
	_air: boolean,
	_ground: boolean
): any
	local size = f32(range * 2)
	local bullets = Groups.bullet:intersect(f32(x - range), f32(y - range), size, size)
	return bullets:minFloatf(function(b: any): boolean
		return b.team ~= unit.team and b.type.hittable and not (b.type.collidesAir and not b.type.collidesTiles)
	end, function(b: any): number
		return f32(b:dst2(x, y) - f32(b.damage * self.damageTargetWeight))
	end)
end

function PointDefenseBulletWeapon.checkTarget(
	_self: PointDefenseBulletWeapon,
	unit: any,
	target: any,
	_x: number,
	_y: number,
	range: number
): boolean
	return not (
		target:within(unit, range)
		and target.team ~= unit.team
		and isBullet(target)
		and target.type ~= nil
		and target.type.hittable
	)
end

function PointDefenseBulletWeapon.handleBullet(self: PointDefenseBulletWeapon, unit: any, mount: any, bullet: any)
	Weapon.handleBullet(self, unit, mount, bullet)

	if isBullet(mount.target) then
		bullet.data = mount.target
	end
end

function PointDefenseBulletWeapon.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PointDefenseBulletWeapon then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PointDefenseBulletWeapon
