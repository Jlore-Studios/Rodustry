--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weapons/MineWeapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but drawing.

-- BuildWeapon's twin for mining: a purely visual turret that aims at a unit's mine tile.
--
-- Partial (port/status.json): draw, which draws the beam to the mine tile, errors "not yet ported" as Weapon's does.
local Angles = require("../../arc/math/Angles")
local BulletType = require("../../entities/bullet/BulletType")
local Num = require("../../java/Num")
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
