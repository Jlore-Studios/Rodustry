--!strict
-- Rodustry: original file (GPL-3.0).
-- WeaponMount and UnitController (src/core/entities/units/): a mount's first state, and the interface's defaults.
-- tests/core/type/WeaponVectors.spec.luau holds the mounts at work to Java's.

local assert = require("../../../assert")
local RepairBeamWeapon = require("../../../../src/core/type/weapons/RepairBeamWeapon")
local UnitController = require("../../../../src/core/entities/units/UnitController")
local Weapon = require("../../../../src/core/type/Weapon")
local WeaponMount = require("../../../../src/core/entities/units/WeaponMount")

return {
	["a mount starts at its weapon's base rotation, ready to fire"] = function()
		local weapon = Weapon.new("a")
		weapon.baseRotation = 45
		local mount = weapon.mountType(weapon)
		assert.equal(getmetatable(mount), WeaponMount)
		assert.equal(mount.weapon, weapon)
		assert.equal(mount.rotation, 45)
		for _, name in
			{ "reload", "recoil", "heat", "warmup", "charge", "smoothReload", "totalShots", "retarget", "lastLength" }
		do
			assert.equal(mount[name], 0, name)
		end
		assert.equal(mount.allowShootEffects, true)
		assert.equal(mount.shoot, false)
		assert.equal(mount.side, false)
		assert.equal(mount.target, nil)
	end,

	["a repair beam's mount also holds where its beam ends"] = function()
		local weapon = RepairBeamWeapon.new()
		local mount = weapon.mountType(weapon)
		assert.equal(getmetatable(mount), RepairBeamWeapon.HealBeamMount)
		assert.equal(mount.weapon, weapon)
		assert.equal(mount.strength, 0)
		assert.equal(mount.effectTimer, 0)
		assert.truthy(mount.offset ~= mount.lastEnd)
	end,

	["a controller's defaults"] = function()
		assert.equal(UnitController.isValidController({}), true)
		assert.equal(UnitController.isLogicControllable({}), false)
		UnitController.updateUnit({})
		UnitController.hit({}, nil)
		UnitController.removed({}, nil)
		UnitController.afterRead({}, nil)
	end,
}
