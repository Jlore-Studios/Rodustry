--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weapons/PointDefenseWeapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but addStats and drawing.

-- Zaps enemy bullets out of the air with a beam. Requires a bullet with positive maxRange and damage, and
-- rotation.
--
-- shoot(Unit, ...) is shootUnit, as in Weapon, and Java's random pitch for the sound is drawn as Weapon draws it.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": addStats (its first line formats
-- bundle text into the UI table, before Weapon's rows).
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Groups = require("../../gen/Groups")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Rules = require("../../game/Rules")
local Vars = require("../../Vars")
local Vec2 = require("../../arc/math/geom/Vec2")
local Weapon = require("../Weapon")

local f32 = Num.f32

local PointDefenseWeapon = setmetatable({}, Weapon)
PointDefenseWeapon.__index = PointDefenseWeapon

export type PointDefenseWeapon = any

local function notPorted(what: string): never
	error(`PointDefenseWeapon: not yet ported ({what})`, 3)
end

-- `x instanceof Bullet`: an entity class lists its components (docs/ENTITY_COMPONENTS.md).
local function isBullet(x: any): boolean
	return x ~= nil and x.components ~= nil and x.components.BulletComp == true
end

-- PointDefenseWeapon(name) and PointDefenseWeapon(): upstream's instance initializer runs after Weapon's
-- constructor.
function PointDefenseWeapon.construct(self: PointDefenseWeapon, name: string?)
	Weapon.construct(self, name)
	self.color = Color.white
	self.beamEffect = Fx.pointBeam

	self.predictTarget = false
	self.autoTarget = true
	self.controllable = false
	self.rotate = true
	self.useAttackRange = false
	self.targetInterval = 10
end

function PointDefenseWeapon.new(name: string?): PointDefenseWeapon
	local self = setmetatable({}, PointDefenseWeapon)
	PointDefenseWeapon.construct(self, name)
	return self
end

function PointDefenseWeapon.addStats(_self: PointDefenseWeapon, _u: any, _t: any)
	-- The table's first line is the bundle's point-defense text; Weapon's rows follow it.
	notPorted("Core.bundle")
end

function PointDefenseWeapon.findTarget(
	_self: PointDefenseWeapon,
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
		return b.team ~= unit.team and b.type.hittable
	end, function(b: any): number
		return b:dst2(x, y)
	end)
end

function PointDefenseWeapon.checkTarget(
	_self: PointDefenseWeapon,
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

-- upstream's shoot
function PointDefenseWeapon.shootUnit(
	self: PointDefenseWeapon,
	unit: any,
	mount: any,
	shootX: number,
	shootY: number,
	rotation: number
)
	local target = mount.target
	if not isBullet(target) then
		return
	end

	local bullet = self.bullet
	-- not sure whether it should multiply by the damageMultiplier of the unit
	local bulletDamage = f32(f32(bullet.damage * unit.damageMultiplier) * Rules.unitDamage(Vars.state.rules, unit.team))
	if target.damage > bulletDamage then
		target.damage = f32(target.damage - bulletDamage)
	else
		target:remove()
	end

	self.beamEffect:at(shootX, shootY, rotation, self.color, Vec2.new():set(target))
	bullet.shootEffect:at(shootX, shootY, rotation, self.color)
	bullet.hitEffect:at(target.x, target.y, self.color)
	local pitch = Mathf.random(f32(0.9), f32(1.1))
	if self.shootSound ~= nil then
		self.shootSound:at(shootX, shootY, pitch)
	end
	mount.recoil = 1
	mount.heat = 1
end

function PointDefenseWeapon.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PointDefenseWeapon then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PointDefenseWeapon
