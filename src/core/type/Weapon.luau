--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/Weapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the weapon data, dps, flip, copy, init and addStats' gates; no units, mounts, drawing or sounds.

-- A unit's weapon: what it shoots, how fast, and from where on the body. The units that carry one come with M9.
--
-- The translation:
--   - Weapon(name) and Weapon() are new(name?): the name defaults to "".
--   - copy() is Java's clone: a shallow copy of the fields under the same class, as BulletType.copy does it.
--   - Sounds (activeSound, shootSound, initialShootSound, chargeSound) aren't ported (LICENSES.md): the fields
--     stay nil, which the content check skips. mountType (WeaponMount::new) makes a mount (M9), so it is a
--     function that errors until WeaponMount lands. The regions stay nil for the renderer.
--   - The fields bullet and shoot keep their names, which the content dump uses, so the protected methods
--     bullet(Unit, ...) and shoot(Unit, ...) that share them are bulletUnit and shootUnit (CLAUDE.md, rule 3).
--   - toString is __tostring, as Obj gives it (CLAUDE.md, rule 3).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update, shoot, bullet, handleBullet, bulletRotation, findTarget and checkTarget, which read a
--     unit, its mount and the entity groups; mountType's mounts.
--   - Rendering: draw, drawOutline and load (Draw, the atlas, DrawPart).
--   - Stats: addStats writes its inaccuracy and reload rows to a UI table with bundle text, so each
--     errors at its row, in upstream's order; past both, the ammo display errors the same way.
local Bullets = require("../content/Bullets")
local Fx = require("../content/Fx")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local Pal = require("../graphics/Pal")
local Seq = require("../arc/struct/Seq")
local ShootPattern = require("../entities/pattern/ShootPattern")
local StatValues = require("../world/meta/StatValues")
local StatusEffects = require("../content/StatusEffects")

local f32 = Num.f32

local Weapon = {}
Weapon.__index = Weapon

export type Weapon = any

local function notPorted(what: string): never
	error(`Weapon: not yet ported ({what})`, 3)
end

-- WeaponMount::new, until WeaponMount is ported (M9).
local function newMount(_weapon: Weapon): any
	return notPorted("WeaponMount (M9)")
end
Weapon.newMount = newMount

-- Weapon(name) and Weapon().
function Weapon.construct(self: Weapon, name: string?)
	-- displayed weapon region
	self.name = nil
	-- bullet shot
	self.bullet = Bullets.placeholder
	-- shell ejection effect
	self.ejectEffect = Fx.none
	-- whether weapon should appear in the stats of a unit with this weapon
	self.display = true
	-- whether to create a flipped copy of this weapon upon initialization. default: true
	self.mirror = true
	-- whether to flip the weapon's sprite when rendering. internal use only - do not set!
	self.flipSprite = false
	-- whether to shoot the weapons in different arms one after another, rather than all at once; only valid when mirror = true
	self.alternate = true
	-- whether to rotate toward the target independently of unit
	self.rotate = false
	-- Whether to show the sprite of the weapon in the database.
	self.showStatSprite = true
	-- rotation at which this weapon starts at.
	self.baseRotation = 0
	-- whether to draw the outline on top.
	self.top = true
	-- whether to hold the bullet in place while firing; it will still require reload.
	self.continuous = false
	-- whether this weapon uses continuous fire without reloading; implies continuous = true
	self.alwaysContinuous = false
	-- Speed at which the turret can change its bullet "aim" distance. This is only used for point laser bullets.
	self.aimChangeSpeed = math.huge
	-- whether this weapon can be aimed manually by players
	self.controllable = true
	-- whether this weapon can be automatically aimed by the unit
	self.aiControllable = true
	-- whether this weapon is always shooting, regardless of targets ore cone
	self.alwaysShooting = false
	-- whether to automatically target relevant units in update(); only works when controllable = false.
	self.autoTarget = false
	-- whether to perform target trajectory prediction
	self.predictTarget = true
	-- if true, this weapon is used for attack range calculations
	self.useAttackRange = true
	-- ticks to wait in-between targets
	self.targetInterval = 40
	self.targetSwitchInterval = 70
	-- rotation speed of weapon when rotation is enabled, in degrees/t
	self.rotateSpeed = 20
	-- weapon reload in frames
	self.reload = 1
	-- inaccuracy of degrees of each shot
	self.inaccuracy = 0
	-- intensity and duration of each shot's screen shake
	self.shake = 0
	-- visual weapon knockback.
	self.recoil = f32(1.5)
	-- Number of additional counters for recoil.
	self.recoils = -1
	-- time taken for weapon to return to starting position in ticks. uses reload time by default
	self.recoilTime = -1
	-- power curve applied to visual recoil
	self.recoilPow = f32(1.8)
	-- ticks to cool down the heat region
	self.cooldownTime = 20
	-- projectile/effect offsets from center of weapon
	self.shootX = 0
	self.shootY = 3
	-- offsets of weapon position on unit
	self.x = 5
	self.y = 0
	-- Random spread on the X/Y axis.
	self.xRand = 0
	self.yRand = 0
	-- pattern used for bullets
	self.shoot = ShootPattern.new()
	-- radius of shadow drawn under the weapon; <0 to disable
	self.shadow = -1
	-- fraction of velocity that is random
	self.velocityRnd = 0
	-- extra velocity that is added as a fraction
	self.extraVelocity = 0
	-- fraction of lifetime that is random
	self.lifeRnd = 0
	-- extra lifetime that is added as a fraction
	self.extraLife = 0
	-- The half-radius of the cone in which shooting will start.
	self.shootCone = 5
	-- Cone in which the weapon can rotate relative to its mount.
	self.rotationLimit = 361
	-- minimum weapon warmup before firing (this is not linear, do NOT use 1!)
	self.minWarmup = 0
	-- lerp speed for shoot warmup, only used for parts
	self.shootWarmupSpeed = f32(0.1)
	self.smoothReloadSpeed = f32(0.15)
	-- If true, shoot warmup is linear instead of a curve.
	self.linearWarmup = false
	-- random sound pitch range
	self.soundPitchMin = f32(0.8)
	self.soundPitchMax = 1
	-- whether shooter rotation is ignored when shooting.
	self.ignoreRotation = false
	-- If true, this weapon cannot be used to attack targets.
	self.noAttack = false
	-- min velocity required for this weapon to shoot. -1 to disable the limit.
	self.minShootVelocity = -1
	-- max velocity at which this weapon to shoot. -1 to disable the limit.
	self.maxShootVelocity = -1
	-- should the shoot effects follow the unit (effects need followParent set to true for this to work)
	self.parentizeEffects = false
	-- internal value used for alternation - do not change!
	self.otherSide = -1
	-- draw Z offset relative to the default value
	self.layerOffset = 0
	-- sound looped when shooting
	self.activeSound = nil
	-- volume of active sound
	self.activeSoundVolume = 1
	-- sound used for shooting
	self.shootSound = nil
	-- volume of the shoot sound
	self.shootSoundVolume = 1
	-- sound used when this weapon first fires; for continuous weapons only
	self.initialShootSound = nil
	-- sound used for weapons that have a delay
	self.chargeSound = nil
	-- displayed region (autoloaded)
	self.region = nil
	-- heat region, must be same size as region (optional)
	self.heatRegion = nil
	-- cell region, must be same size as region (optional)
	self.cellRegion = nil
	-- outline region to display if top is false
	self.outlineRegion = nil
	-- heat region tint
	self.heatColor = Pal.turretHeat
	-- status effect applied when shooting
	self.shootStatus = StatusEffects.none
	-- type of weapon mount to be used
	self.mountType = newMount
	-- status effect duration when shot
	self.shootStatusDuration = f32(60 * 5)
	-- whether this weapon should fire when its owner dies
	self.shootOnDeath = false
	-- If not null and shootOnDeath == true, overrides the weapon's shoot effect only when its owner dies.
	self.shootOnDeathEffect = nil
	-- extra animated parts
	self.parts = Seq.new()

	self.name = if name ~= nil then name else ""
end

function Weapon.new(name: string?): Weapon
	local self = setmetatable({}, Weapon)
	Weapon.construct(self, name)
	return self
end

function Weapon.hasStats(self: Weapon, _u: any): boolean
	return self.display
end

function Weapon.addStats(self: Weapon, u: any, t: any)
	if self.inaccuracy > 0 then
		-- A row of the table, then the inaccuracy line in bundle text.
		notPorted("UI")
	end
	if not self.alwaysContinuous and self.reload > 0 and not self.bullet.killShooter then
		-- A row of the table, then the reload line in bundle text.
		notPorted("UI")
	end

	StatValues.ammo(ObjectMap.of(u, self.bullet))(t)
end

function Weapon.dps(self: Weapon): number
	return f32(f32(f32(self.bullet:estimateDPS() / self.reload) * self.shoot.shots) * 60)
end

function Weapon.shotsPerSec(self: Weapon): number
	return f32(f32(self.shoot.shots * 60) / self.reload)
end

function Weapon.drawOutline(_self: Weapon, _unit: any, _mount: any)
	notPorted("rendering")
end

function Weapon.draw(_self: Weapon, _unit: any, _mount: any)
	notPorted("rendering")
end

function Weapon.range(self: Weapon): number
	return self.bullet.range
end

function Weapon.update(_self: Weapon, _unit: any, _mount: any)
	notPorted("units (M9)")
end

function Weapon.findTarget(
	_self: Weapon,
	_unit: any,
	_x: number,
	_y: number,
	_range: number,
	_air: boolean,
	_ground: boolean
): any
	return notPorted("units (M9)")
end

function Weapon.checkTarget(_self: Weapon, _unit: any, _target: any, _x: number, _y: number, _range: number): boolean
	return notPorted("units (M9)")
end

function Weapon.bulletRotation(_self: Weapon, _unit: any, _mount: any, _bulletX: number, _bulletY: number): number
	return notPorted("units (M9)")
end

function Weapon.shootUnit(_self: Weapon, _unit: any, _mount: any, _shootX: number, _shootY: number, _rotation: number)
	notPorted("units (M9)")
end

function Weapon.bulletUnit(
	_self: Weapon,
	_unit: any,
	_mount: any,
	_xOffset: number,
	_yOffset: number,
	_angleOffset: number,
	_mover: any
)
	notPorted("units (M9)")
end

-- override to do special things to a bullet after spawning
function Weapon.handleBullet(_self: Weapon, _unit: any, _mount: any, _bullet: any)
	notPorted("units (M9)")
end

function Weapon.flip(self: Weapon)
	self.x = -self.x
	self.shootX = -self.shootX
	self.baseRotation = -self.baseRotation
	self.flipSprite = not self.flipSprite
	self.shoot = self.shoot:copy()
	self.shoot:flip()
end

function Weapon.copy(self: Weapon): Weapon
	local out: any = setmetatable({}, getmetatable(self))
	for key, value in self do
		out[key] = value
	end
	return out
end

function Weapon.init(self: Weapon)
	if self.alwaysContinuous then
		self.continuous = true
	end
end

function Weapon.load(_self: Weapon)
	notPorted("rendering")
end

function Weapon.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Weapon then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

Weapon.__tostring = function(self: Weapon): string
	return if self.name == nil or self.name == "" then "Weapon" else "Weapon: " .. self.name
end

return Weapon
