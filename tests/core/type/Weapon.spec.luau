--!strict
-- Rodustry: original file (GPL-3.0).
-- Weapon and its subclasses (src/core/type/Weapon.luau, src/core/type/weapons/): the defaults, dps off a real
-- bullet, flip, copy and init, addStats' rows in upstream's order, and the subclasses' instance initializers. Every path that needs the search for
-- targets, the atlas or the stats table errors. WeaponVectors.spec holds the weapons at work to Java's. The base game's weapons are held to Java's by tests/ContentParity.spec, through
-- UnitType.init's mirrors and UnitType.estimateDps.

local assert = require("../../assert")
local BulletType = require("../../../src/core/entities/bullet/BulletType")
local Bullets = require("../../../src/core/content/Bullets")
local BuildWeapon = require("../../../src/core/type/weapons/BuildWeapon")
local Fx = require("../../../src/core/content/Fx")
local MineWeapon = require("../../../src/core/type/weapons/MineWeapon")
local Num = require("../../../src/core/java/Num")
local PointDefenseBulletWeapon = require("../../../src/core/type/weapons/PointDefenseBulletWeapon")
local PointDefenseWeapon = require("../../../src/core/type/weapons/PointDefenseWeapon")
local RepairBeamWeapon = require("../../../src/core/type/weapons/RepairBeamWeapon")
local ShootAlternate = require("../../../src/core/entities/pattern/ShootAlternate")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local Vars = require("../../../src/core/Vars")
local Weapon = require("../../../src/core/type/Weapon")

local f32 = Num.f32

local function loadBase()
	Vars.init()
	StatusEffects.load()
	Bullets.load()
end

return {
	["a weapon starts with upstream's defaults"] = function()
		loadBase()
		local w = Weapon.new()
		assert.equal(w.name, "")
		assert.equal(w.bullet, Bullets.placeholder)
		assert.equal(w.ejectEffect, Fx.none)
		assert.equal(w.display, true)
		assert.equal(w.mirror, true)
		assert.equal(w.alternate, true)
		assert.equal(w.rotate, false)
		assert.equal(w.aimChangeSpeed, math.huge)
		assert.equal(w.reload, 1)
		assert.equal(w.recoil, f32(1.5))
		assert.equal(w.recoils, -1)
		assert.equal(w.recoilTime, -1)
		assert.equal(w.shootX, 0)
		assert.equal(w.shootY, 3)
		assert.equal(w.x, 5)
		assert.equal(w.shoot.shots, 1)
		assert.equal(w.otherSide, -1)
		assert.equal(w.shootStatus, StatusEffects.none)
		assert.equal(w.shootStatusDuration, 300)
		assert.equal(w.parts.size, 0)
		assert.equal(tostring(w), "Weapon")
		assert.equal(tostring(Weapon.new("dagger-weapon")), "Weapon: dagger-weapon")
	end,

	["dps and shotsPerSec come off the bullet, the reload and the pattern"] = function()
		local w = Weapon.new()
		local b = BulletType.new(1, 10)
		w.bullet = b
		w.reload = 30
		w.shoot.shots = 2
		-- (10 / 30) * 2 * 60, float step by float step.
		assert.equal(w:dps(), f32(f32(f32(10 / 30) * 2) * 60))
		assert.equal(w:shotsPerSec(), 4)
		assert.equal(w:range(), b.range)
		assert.equal(RepairBeamWeapon.new():dps(), 0)
	end,

	["flip negates the side and flips a copy of the pattern"] = function()
		local w = Weapon.new()
		local shoot = ShootAlternate.new(4)
		w.shoot = shoot
		w.x = 6
		w.shootX = 1
		w.baseRotation = 15
		w:flip()
		assert.equal(w.x, -6)
		assert.equal(w.shootX, -1)
		assert.equal(w.baseRotation, -15)
		assert.equal(w.flipSprite, true)
		assert.truthy(w.shoot ~= shoot, "flip copies the pattern")
		assert.equal(w.shoot.mirror, true)
		assert.equal(shoot.mirror, false)
	end,

	["copy is a shallow clone under the same class"] = function()
		local w = RepairBeamWeapon.new("beam")
		w.reload = 9
		local c = w:copy()
		assert.truthy(c ~= w)
		assert.truthy(RepairBeamWeapon.instanceOf(c))
		assert.equal(c.name, "beam")
		assert.equal(c.reload, 9)
		assert.equal(c.bullet, w.bullet)
	end,

	["init makes an always-continuous weapon continuous, and a repair beam heals"] = function()
		local w = Weapon.new()
		w.alwaysContinuous = true
		w:init()
		assert.equal(w.continuous, true)

		local beam = RepairBeamWeapon.new()
		local b = BulletType.new(1, 0)
		beam.bullet = b
		beam.fractionRepairSpeed = f32(0.06)
		beam:init()
		assert.equal(b.healPercent, f32(0.06))
		assert.truthy(b:heals())
	end,

	["the subclasses run their instance initializers"] = function()
		local build = BuildWeapon.new()
		assert.equal(build.rotate, true)
		assert.equal(build.noAttack, true)
		assert.equal(build.display, false)
		assert.equal(build.useAttackRange, false)
		assert.truthy(BulletType.instanceOf(build.bullet))

		local mine = MineWeapon.new("mine")
		assert.equal(mine.name, "mine")
		assert.equal(mine.noAttack, true)

		local zap = PointDefenseWeapon.new()
		assert.equal(zap.autoTarget, true)
		assert.equal(zap.controllable, false)
		assert.equal(zap.targetInterval, 10)
		assert.equal(zap.beamEffect, Fx.pointBeam)

		local interceptor = PointDefenseBulletWeapon.new()
		assert.equal(interceptor.damageTargetWeight, 10)
		assert.equal(interceptor.targetInterval, 5)
		assert.equal(interceptor.targetSwitchInterval, 5)

		local beam = RepairBeamWeapon.new()
		assert.equal(beam.repairSpeed, f32(0.3))
		assert.equal(beam.targetUnits, true)
		assert.equal(beam.targetBuildings, false)
		assert.equal(beam.noAttack, true)
		assert.equal(beam.healEffect, Fx.healBlockFull)
	end,

	["addStats errors at its rows in order, and past them at the ammo display"] = function()
		loadBase()
		local w = Weapon.new()
		assert.equal(w:hasStats(nil), true)
		w.display = false
		assert.equal(w:hasStats(nil), false, "display is the whole of hasStats")

		-- No inaccuracy, a plain bullet and a reload: the reload row.
		assert.errors(function()
			w:addStats({}, nil)
		end, "Weapon: not yet ported (UI)")
		-- A shooter-killing bullet closes that row, and the ammo display is reached.
		w.bullet = { killShooter = true }
		assert.errors(function()
			w:addStats({}, nil)
		end, "StatValues: not yet ported (UI)")
		-- Inaccuracy's row comes first, whatever the bullet does.
		w.inaccuracy = 3
		assert.errors(function()
			w:addStats({}, nil)
		end, "Weapon: not yet ported (UI)")
		-- Continuous fire and no reload each close the reload row the same way.
		w.inaccuracy = 0
		w.bullet = { killShooter = false }
		w.alwaysContinuous = true
		assert.errors(function()
			w:addStats({}, nil)
		end, "StatValues: not yet ported (UI)")
		w.alwaysContinuous = false
		w.reload = 0
		assert.errors(function()
			w:addStats({}, nil)
		end, "StatValues: not yet ported (UI)")

		assert.errors(function()
			PointDefenseWeapon.new():addStats({}, nil)
		end, "PointDefenseWeapon: not yet ported (Core.bundle)")
		assert.errors(function()
			RepairBeamWeapon.new():addStats({}, nil)
		end, "RepairBeamWeapon: not yet ported (UI)")
	end,

	["what other systems own isn't ported"] = function()
		local w = Weapon.new()
		assert.errors(function()
			w:draw(nil, nil)
		end, "Weapon: not yet ported (rendering)")
		assert.errors(function()
			w:drawOutline(nil, nil)
		end, "Weapon: not yet ported (rendering)")
		assert.errors(function()
			w:load()
		end, "Weapon: not yet ported (rendering)")
		assert.errors(function()
			w:findTarget(nil, 0, 0, 10, true, true)
		end, "Weapon: not yet ported (Units)")
		assert.errors(function()
			w:checkTarget(nil, nil, 0, 0, 10)
		end, "Weapon: not yet ported (Units)")
		assert.errors(function()
			PointDefenseWeapon.new():findTarget(nil, 0, 0, 10, true, true)
		end, "PointDefenseWeapon: not yet ported (Groups)")
		assert.errors(function()
			PointDefenseBulletWeapon.new():findTarget(nil, 0, 0, 10, true, true)
		end, "PointDefenseBulletWeapon: not yet ported (Groups)")
		assert.errors(function()
			RepairBeamWeapon.new():findTarget(nil, 0, 0, 10, true, true)
		end, "RepairBeamWeapon: not yet ported (Units)")
	end,

	["an interceptor bullet is handed the bullet it goes for"] = function()
		local w = PointDefenseBulletWeapon.new()
		local target, fired = { components = { BulletComp = true } }, {} :: any
		w:handleBullet(nil, { target = target }, fired)
		assert.equal(fired.data, target)
		fired = {}
		w:handleBullet(nil, { target = { components = { UnitComp = true } } }, fired)
		assert.equal(fired.data, nil)
	end,
}
