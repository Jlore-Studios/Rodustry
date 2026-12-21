--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weapons/RepairBeamWeapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the weapon data, dps, init and addStats' row; no units, mounts or drawing.

-- Repairs allies with a beam. Requires a bullet with a positive maxRange; rotation must be set to true. Fixed
-- repair points are not supported.
--
-- The translation: RepairBeamWeapon(name) and RepairBeamWeapon() are new(name?). HealBeamMount, the mount
-- upstream's mountType makes, extends WeaponMount (M9): until it lands, mountType errors as Weapon's does, and
-- there is no HealBeamMount. activeSound (Sounds.beamHeal) stays nil, as Weapon's sounds do.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update (which does the repairing), findTarget and checkTarget (Units), and HealBeamMount.
--     shootUnit, upstream's shoot, does nothing, as upstream's does. Weapon's findTarget and checkTarget error,
--     so those overrides aren't restated.
--   - Rendering: draw and load (RepairTurret's beam, the atlas). Weapon's draw errors the same way.
--   - Stats: addStats starts a row of the UI table, then its repair-speed line in bundle text.
local Color = require("../../arc/graphics/Color")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Weapon = require("../Weapon")

local f32 = Num.f32

local RepairBeamWeapon = setmetatable({}, Weapon)
RepairBeamWeapon.__index = RepairBeamWeapon

export type RepairBeamWeapon = any

local function notPorted(what: string): never
	error(`RepairBeamWeapon: not yet ported ({what})`, 3)
end

-- RepairBeamWeapon(name) and RepairBeamWeapon(): upstream's instance initializer runs after Weapon's
-- constructor.
function RepairBeamWeapon.construct(self: RepairBeamWeapon, name: string?)
	Weapon.construct(self, name)
	self.targetBuildings = false
	self.targetUnits = true

	self.repairSpeed = f32(0.3)
	self.fractionRepairSpeed = 0
	self.beamWidth = 1
	self.pulseRadius = 6
	self.pulseStroke = 2
	self.widthSinMag = 0
	self.widthSinScl = 4
	self.recentDamageMultiplier = f32(0.1)

	self.laser = nil
	self.laserEnd = nil
	self.laserTop = nil
	self.laserTopEnd = nil

	self.laserColor = Color.valueOf("98ffa9")
	self.laserTopColor = Color.white:cpy()
	-- only for blocks
	self.healColor = Pal.heal
	self.healEffect = Fx.healBlockFull

	-- must be >0 to prevent various bugs
	self.reload = 1
	self.predictTarget = false
	self.autoTarget = true
	self.controllable = false
	self.rotate = true
	-- HealBeamMount::new (WeaponMount, M9): Weapon's mountType errors until mounts land.
	self.mountType = Weapon.newMount
	self.recoil = 0
	self.noAttack = true
	self.useAttackRange = false
	self.activeSound = nil
end

function RepairBeamWeapon.new(name: string?): RepairBeamWeapon
	local self = setmetatable({}, RepairBeamWeapon)
	RepairBeamWeapon.construct(self, name)
	return self
end

function RepairBeamWeapon.addStats(_self: RepairBeamWeapon, _u: any, _w: any)
	-- A row of the table, then the repair-speed line in bundle text.
	notPorted("UI")
end

function RepairBeamWeapon.dps(_self: RepairBeamWeapon): number
	return 0
end

function RepairBeamWeapon.load(_self: RepairBeamWeapon)
	notPorted("rendering")
end

-- does nothing, shooting is handled in update()
function RepairBeamWeapon.shootUnit(
	_self: RepairBeamWeapon,
	_unit: any,
	_mount: any,
	_shootX: number,
	_shootY: number,
	_rotation: number
)
end

function RepairBeamWeapon.update(_self: RepairBeamWeapon, _unit: any, _mount: any)
	notPorted("units (M9)")
end

function RepairBeamWeapon.draw(_self: RepairBeamWeapon, _unit: any, _mount: any)
	notPorted("rendering")
end

function RepairBeamWeapon.init(self: RepairBeamWeapon)
	Weapon.init(self)
	self.bullet.healPercent = self.fractionRepairSpeed
end

function RepairBeamWeapon.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RepairBeamWeapon then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RepairBeamWeapon
