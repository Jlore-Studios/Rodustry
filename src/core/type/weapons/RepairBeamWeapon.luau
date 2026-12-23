--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/weapons/RepairBeamWeapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- Repairs allies with a beam. Requires a bullet with a positive maxRange; rotation must be set to true. Fixed
-- repair points are not supported.
--
-- The translation: RepairBeamWeapon(name) and RepairBeamWeapon() are new(name?).
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Draw = require("../../arc/graphics/g2d/Draw")
local Fx = require("../../content/Fx")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local lazy = require("../../java/lazy")
local Pal = require("../../graphics/Pal")
local Sounds = require("../../gen/Sounds")
local Stat = require("../../world/meta/Stat")
local StatUnit = require("../../world/meta/StatUnit")
local Time = require("../../arc/util/Time")
local Units = require("../../entities/Units")
local Vars = require("../../Vars")
local Vec2 = require("../../arc/math/geom/Vec2")
local Weapon = require("../Weapon")
local WeaponMount = require("../../entities/units/WeaponMount")

local f32 = Num.f32

-- RepairTurret needs the types, so it loads on the first draw (CLAUDE.md, rule 3).
local RepairTurret = lazy(function(): any
	return (require :: any)("../../world/blocks/units/RepairTurret")
end)

local RepairBeamWeapon = setmetatable({}, Weapon)
RepairBeamWeapon.__index = RepairBeamWeapon

export type RepairBeamWeapon = any

-- `x instanceof` a component's interface: an entity class lists its components (docs/ENTITY_COMPONENTS.md).
local function has(x: any, component: string): boolean
	return x ~= nil and x.components ~= nil and x.components[component] == true
end

-- The mount of a repair beam: where the beam ends and how strong it is.
local HealBeamMount = setmetatable({}, WeaponMount)
HealBeamMount.__index = HealBeamMount
RepairBeamWeapon.HealBeamMount = HealBeamMount

function HealBeamMount.new(weapon: any): any
	local self: any = setmetatable({}, HealBeamMount)
	WeaponMount.construct(self, weapon)
	self.offset = Vec2.new()
	self.lastEnd = Vec2.new()
	self.strength = 0
	self.effectTimer = 0
	return self
end
RepairBeamWeapon.newMount = HealBeamMount.new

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
	self.mountType = RepairBeamWeapon.newMount
	self.recoil = 0
	self.noAttack = true
	self.useAttackRange = false
	self.activeSound = Sounds.beamHeal
end

function RepairBeamWeapon.new(name: string?): RepairBeamWeapon
	local self = setmetatable({}, RepairBeamWeapon)
	RepairBeamWeapon.construct(self, name)
	return self
end

function RepairBeamWeapon.addStats(self: RepairBeamWeapon, _u: any, w: any)
	w:row()
	w:add(
		`[lightgray]{Stat.repairSpeed:localized()}: {if self.mirror then "2x " else ""}[white]`
			.. `{Num.toInt(f32(self.repairSpeed * 60))} {StatUnit.perSecond:localized()}`
	)
end

function RepairBeamWeapon.dps(_self: RepairBeamWeapon): number
	return 0
end

function RepairBeamWeapon.load(self: RepairBeamWeapon)
	Weapon.load(self)

	self.laser = Core.atlas:find("laser-white")
	self.laserEnd = Core.atlas:find("laser-white-end")
	self.laserTop = Core.atlas:find("laser-top")
	self.laserTopEnd = Core.atlas:find("laser-top-end")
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

function RepairBeamWeapon.findTarget(
	self: RepairBeamWeapon,
	unit: any,
	x: number,
	y: number,
	range: number,
	_air: boolean,
	_ground: boolean
): any
	local out = if self.targetUnits
		then Units.closest(unit.team, x, y, range, function(u: any): boolean
			return u ~= unit and u:damaged()
		end)
		else nil
	if out ~= nil or not self.targetBuildings then
		return out
	end
	return Units.findAllyTile(unit.team, x, y, range, function(b: any): boolean
		return b:damaged()
	end)
end

function RepairBeamWeapon.checkTarget(
	_self: RepairBeamWeapon,
	unit: any,
	target: any,
	_x: number,
	_y: number,
	range: number
): boolean
	return not (
		target:within(unit, f32(range + f32(unit.hitSize / 2)))
		and target.team == unit.team
		and has(target, "HealthComp")
		and target:damaged()
		and target:isValid()
	)
end

local worldModule: any = nil

function RepairBeamWeapon.update(self: RepairBeamWeapon, unit: any, mount: any)
	Weapon.update(self, unit, mount)

	local weaponRotation = f32(unit.rotation - 90)
	local wx = f32(unit.x + Angles.trnsx(weaponRotation, self.x, self.y))
	local wy = f32(unit.y + Angles.trnsy(weaponRotation, self.x, self.y))

	local heal = mount
	local canShoot = mount.shoot

	if not self.autoTarget then
		heal.target = nil
		if canShoot then
			heal.lastEnd:set(heal.aimX, heal.aimY)

			if
				not self.rotate
				and not Angles.within(Angles.angle(wx, wy, heal.aimX, heal.aimY), unit.rotation, self.shootCone)
			then
				canShoot = false
			end
		end

		-- limit range
		heal.lastEnd:sub(wx, wy):limit(self:range()):add(wx, wy)

		if self.targetBuildings then
			-- snap to closest building
			if worldModule == nil then
				worldModule = (require :: any)("../../core/World")
			end
			local World = worldModule
			World.raycastEachWorld(wx, wy, heal.lastEnd.x, heal.lastEnd.y, function(x: number, y: number)
				local build = Vars.world:build(x, y) :: any
				if build ~= nil and build.team == unit.team and build:damaged() then
					heal.target = build
					heal.lastEnd:set(x * Vars.tilesize, y * Vars.tilesize)
					return true
				end
				return false
			end)
		end
		-- upstream doesn't support healing units manually yet either
	end

	heal.strength =
		Mathf.lerpDelta(heal.strength, Mathf.num(if self.autoTarget then mount.target ~= nil else canShoot), f32(0.2))

	local target = mount.target
	-- create heal effect periodically
	if canShoot and has(target, "BuildingComp") and target:damaged() then
		heal.effectTimer = f32(heal.effectTimer + Time.delta)
		if heal.effectTimer >= self.reload then
			self.healEffect:at(target.x, target.y, 0, self.healColor, target.block)
			heal.effectTimer = 0
		end
	end

	if canShoot and has(target, "HealthComp") then
		local flat = f32(f32(self.repairSpeed * heal.strength) * Time.delta)
		local fraction = f32(f32(self.fractionRepairSpeed * heal.strength) * Time.delta)
		local baseAmount = f32(flat + f32(f32(fraction * target.maxHealth) / 100))
		local recent = has(target, "BuildingComp") and target:wasRecentlyDamaged()
		target:heal(f32((if recent then self.recentDamageMultiplier else 1) * baseAmount))
	end
end

function RepairBeamWeapon.draw(self: RepairBeamWeapon, unit: any, mount: any)
	Weapon.draw(self, unit, mount)

	if unit:canShoot() then
		local weaponRotation = f32(unit.rotation - 90)
		local wx = f32(unit.x + Angles.trnsx(weaponRotation, self.x, self.y))
		local wy = f32(unit.y + Angles.trnsy(weaponRotation, self.x, self.y))
		local z = Draw.z()
		RepairTurret().drawBeam(
			wx,
			wy,
			f32(unit.rotation + mount.rotation),
			self.shootY,
			unit.id,
			if mount.target == nil or self.controllable then nil else mount.target,
			unit.team,
			mount.strength,
			self.pulseStroke,
			self.pulseRadius,
			f32(self.beamWidth + Mathf.absin(self.widthSinScl, self.widthSinMag)),
			mount.lastEnd,
			mount.offset,
			self.laserColor,
			self.laserTopColor,
			self.laser,
			self.laserEnd,
			self.laserTop,
			self.laserTopEnd
		)
		Draw.z(z)
	end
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
