--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weapons/BuildWeapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none.

-- Purely visual turret. Does not shoot anything.
local Angles = require("../../arc/math/Angles")
local BulletType = require("../../entities/bullet/BulletType")
local Draw = require("../../arc/graphics/g2d/Draw")
local Num = require("../../java/Num")
local Weapon = require("../Weapon")

local f32 = Num.f32

local BuildWeapon = setmetatable({}, Weapon)
BuildWeapon.__index = BuildWeapon

export type BuildWeapon = any

-- BuildWeapon() and BuildWeapon(name): upstream's instance initializer runs after Weapon's constructor.
function BuildWeapon.construct(self: BuildWeapon, name: string?)
	Weapon.construct(self, name)
	self.rotate = true
	self.noAttack = true
	self.predictTarget = false
	self.display = false
	self.bullet = BulletType.new()
	self.useAttackRange = false
end

function BuildWeapon.new(name: string?): BuildWeapon
	local self = setmetatable({}, BuildWeapon)
	BuildWeapon.construct(self, name)
	return self
end

function BuildWeapon.update(self: BuildWeapon, unit: any, mount: any)
	mount.shoot = false
	mount.rotate = true

	-- always aim at build plan
	if unit:activelyBuilding() then
		mount.aimX = unit:buildPlan():drawx()
		mount.aimY = unit:buildPlan():drawy()
	else
		-- aim for front
		local rotation = f32(unit.rotation - 90)
		local weaponRotation = f32(rotation + self.baseRotation)
		mount.aimX = f32(
			f32(unit.x + Angles.trnsx(rotation, self.x, self.y))
				+ Angles.trnsx(weaponRotation, self.shootX, self.shootY)
		)
		mount.aimY = f32(
			f32(unit.y + Angles.trnsy(rotation, self.x, self.y))
				+ Angles.trnsy(weaponRotation, self.shootX, self.shootY)
		)
	end

	Weapon.update(self, unit, mount)
end

function BuildWeapon.draw(self: BuildWeapon, unit: any, mount: any)
	Weapon.draw(self, unit, mount)

	if unit:activelyBuilding() then
		local z = Draw.z()
		local rotation = f32(unit.rotation - 90)
		local weaponRotation = f32(rotation + (if self.rotate then mount.rotation else 0))
		local wx =
			f32(f32(unit.x + Angles.trnsx(rotation, self.x, self.y)) + Angles.trnsx(weaponRotation, 0, -mount.recoil))
		local wy =
			f32(f32(unit.y + Angles.trnsy(rotation, self.x, self.y)) + Angles.trnsy(weaponRotation, 0, -mount.recoil))
		local px = f32(wx + Angles.trnsx(weaponRotation, self.shootX, self.shootY))
		local py = f32(wy + Angles.trnsy(weaponRotation, self.shootX, self.shootY))

		unit:drawBuildingBeam(px, py)
		Draw.z(z)
	end
end

function BuildWeapon.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BuildWeapon then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BuildWeapon
