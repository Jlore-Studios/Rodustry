--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weapons/MineWeapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none.

-- BuildWeapon's twin for mining: a purely visual turret that aims at a unit's mine tile.
local Angles = require("../../arc/math/Angles")
local BulletType = require("../../entities/bullet/BulletType")
local Draw = require("../../arc/graphics/g2d/Draw")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Time = require("../../arc/util/Time")
local Weapon = require("../Weapon")

local f32 = Num.f32

local MineWeapon = setmetatable({}, Weapon)
MineWeapon.__index = MineWeapon

export type MineWeapon = any

-- MineWeapon() and MineWeapon(name): upstream's instance initializer runs after Weapon's constructor.
function MineWeapon.construct(self: MineWeapon, name: string?)
	Weapon.construct(self, name)
	self.rotate = true
	self.noAttack = true
	self.predictTarget = false
	self.display = false
	self.bullet = BulletType.new()
	self.useAttackRange = false
end

function MineWeapon.new(name: string?): MineWeapon
	local self = setmetatable({}, MineWeapon)
	MineWeapon.construct(self, name)
	return self
end

function MineWeapon.update(self: MineWeapon, unit: any, mount: any)
	mount.shoot = false
	mount.rotate = true

	-- always aim at mine tile
	if unit:mining() then
		mount.aimX = unit.mineTile:drawx()
		mount.aimY = unit.mineTile:drawy()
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

function MineWeapon.draw(self: MineWeapon, unit: any, mount: any)
	Weapon.draw(self, unit, mount)

	if unit:mining() then
		local z = Draw.z()
		local rotation = f32(unit.rotation - 90)
		local weaponRotation = f32(rotation + (if self.rotate then mount.rotation else 0))
		local wx =
			f32(f32(unit.x + Angles.trnsx(rotation, self.x, self.y)) + Angles.trnsx(weaponRotation, 0, -mount.recoil))
		local wy =
			f32(f32(unit.y + Angles.trnsy(rotation, self.x, self.y)) + Angles.trnsy(weaponRotation, 0, -mount.recoil))
		local sY = f32(self.shootY + Mathf.absin(Time.time, f32(1.1), 0.5))
		local px = f32(wx + Angles.trnsx(weaponRotation, self.shootX, sY))
		local py = f32(wy + Angles.trnsy(weaponRotation, self.shootX, sY))

		unit.type:drawMiningBeam(unit, px, py)
		Draw.z(z)
	end
end

function MineWeapon.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == MineWeapon then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return MineWeapon
