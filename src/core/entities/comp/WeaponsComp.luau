--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/WeaponsComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin; mounts is an array from 1.

-- An entity with weapons: a mount for each of its type's, and where they aim.
--
-- controlWeapons(rotateShoot) and controlWeapons(rotate, shoot) are one method. So are aim(pos), aim(x, y) and
-- aim(x, y, clearTarget).
local Num = require("../../java/Num")
local PosComp = require("./PosComp")
local RotComp = require("./RotComp")
local StatusComp = require("./StatusComp")
local TeamComp = require("./TeamComp")
local Tmp = require("../../arc/util/Tmp")
local VelComp = require("./VelComp")

local f32 = Num.f32

local WeaponsComp = {}

export type Fields = {
	mounts: { any },
	isRotate: boolean,
	aimX: number,
	aimY: number,
	isShooting: boolean,
}

WeaponsComp.fields = {
	isRotate = false,
	aimX = 0,
	aimY = 0,
	isShooting = false,
}

WeaponsComp.component = {
	name = "WeaponsComp",
	syncLocal = { mounts = true },
	noSerialize = { aimX = true, aimY = true },
	depends = { TeamComp, PosComp, RotComp, VelComp, StatusComp } :: { any },
	fresh = {
		-- weapon mount array, never null
		{
			name = "mounts",
			make = function(): any
				return {}
			end,
		},
	},
}

function WeaponsComp.setWeaponRotation(entity: any, rotation: number)
	for _, mount in entity.mounts do
		mount.rotation = rotation
	end
end

function WeaponsComp.setupWeapons(entity: any, def: any)
	local mounts = table.create(def.weapons.size)
	for i = 0, def.weapons.size - 1 do
		local weapon = def.weapons:get(i)
		mounts[i + 1] = weapon.mountType(weapon)
	end
	entity.mounts = mounts
end

function WeaponsComp.controlWeapons(entity: any, rotate: boolean, shootArg: boolean?)
	local shoot = if shootArg ~= nil then shootArg else rotate
	for _, mount in entity.mounts do
		if mount.weapon.controllable then
			mount.rotate = rotate
			mount.shoot = shoot
		end
	end
	entity.isRotate = rotate
	entity.isShooting = shoot
end

-- Aim at something. This will make all mounts point at it.
function WeaponsComp.aim(entity: any, xArg: any, yArg: number?, clearTarget: boolean?)
	if type(xArg) == "table" then
		entity:aim(xArg:getX(), xArg:getY())
		return
	end
	local aimDst = entity.type.aimDst
	Tmp.v1:set(xArg, yArg):sub(entity.x, entity.y)
	if Tmp.v1:len() < aimDst then
		Tmp.v1:setLength(aimDst)
	end

	local x = f32(Tmp.v1.x + entity.x)
	local y = f32(Tmp.v1.y + entity.y)

	for _, mount in entity.mounts do
		if mount.weapon.controllable then
			if clearTarget then
				mount.target = nil
			end
			mount.aimX = x
			mount.aimY = y
		end
	end

	entity.aimX = x
	entity.aimY = y
end

function WeaponsComp.canShoot(entity: any): boolean
	return not entity.disarmed
end

function WeaponsComp.remove(entity: any)
	for _, mount in entity.mounts do
		if mount.weapon.continuous and mount.bullet ~= nil and mount.bullet.owner == entity then
			mount.bullet.time = f32(mount.bullet.lifetime - 10)
			mount.bullet = nil
		end

		if mount.sound ~= nil then
			mount.sound:stop()
		end
	end
end

-- Update shooting and rotation for this unit.
function WeaponsComp.update(entity: any)
	for _, mount in entity.mounts do
		mount.weapon:update(entity, mount)
	end
end

return WeaponsComp
