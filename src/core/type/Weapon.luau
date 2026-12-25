--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/type/Weapon.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: bullet() and shoot() are bulletUnit and shootUnit.

-- A unit's weapon: what it shoots, how fast, and from where on the body. Its state on a unit is a WeaponMount.
--
-- The translation:
--   - Weapon(name) and Weapon() are new(name?): the name defaults to "".
--   - copy() is Java's clone: a shallow copy of the fields under the same class, as BulletType.copy does it.
--   - The regions stay nil for the renderer.
--   - Java works in floats: each step rounds with Num.f32, and update and bullet match Java to the bit
--     (data/upstream/vectors/units-weapon.json).
--   - A mount's recoils is a Luau array from 1, and otherSide is Java's index into unit.mounts, from 0.
--   - The fields bullet and shoot keep their names, which the content dump uses, so the protected methods
--     bullet(Unit, ...) and shoot(Unit, ...) that share them are bulletUnit and shootUnit (CLAUDE.md, rule 3).
local Angles = require("../arc/math/Angles")
local Blending = require("../arc/graphics/Blending")
local Bullets = require("../content/Bullets")
local Core = require("../arc/Core")
local Draw = require("../arc/graphics/g2d/Draw")
local Drawf = require("../graphics/Drawf")
local DrawPart = require("../entities/part/DrawPart")
local Effect = require("../entities/Effect")
local Fx = require("../content/Fx")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectMap = require("../arc/struct/ObjectMap")
local Pal = require("../graphics/Pal")
local Predict = require("../entities/Predict")
local Seq = require("../arc/struct/Seq")
local ShootPattern = require("../entities/pattern/ShootPattern")
local SoundLoop = require("../audio/SoundLoop")
local Sounds = require("../gen/Sounds")
local Stat = require("../world/meta/Stat")
local StatUnit = require("../world/meta/StatUnit")
local StatusEffects = require("../content/StatusEffects")
local StatValues = require("../world/meta/StatValues")
local Strings = require("../arc/util/Strings")
local Time = require("../arc/util/Time")
local Tmp = require("../arc/util/Tmp")
local Units = require("../entities/Units")
local Vars = require("../Vars")
local WeaponMount = require("../entities/units/WeaponMount")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local Weapon = {}
Weapon.__index = Weapon

export type Weapon = any

-- What a new weapon's mountType is: a class of weapons with its own mount has its own newMount. UnitType.init gives it to
-- a dumped weapon, whose lambda the dump can't hold.
Weapon.newMount = WeaponMount.new

-- `x instanceof Sized s ? s.hitSize() : 0`: a unit's or a bullet's hitSize is a field, a building's a method.
local function sizeOf(x: any): number
	local size = x.hitSize
	if type(size) == "function" then
		return size(x)
	end
	return if size ~= nil then size else 0
end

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
	self.activeSound = Sounds.none
	-- volume of active sound
	self.activeSoundVolume = 1
	-- sound used for shooting
	self.shootSound = Sounds.shoot
	-- volume of the shoot sound
	self.shootSoundVolume = 1
	-- sound used when this weapon first fires; for continuous weapons only
	self.initialShootSound = Sounds.none
	-- sound used for weapons that have a delay
	self.chargeSound = Sounds.none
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
	self.mountType = Weapon.newMount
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
		t:row()
		t:add(
			`[lightgray]{Stat.inaccuracy:localized()}: [white]{Num.toInt(self.inaccuracy)} {StatUnit.degrees:localized()}`
		)
	end
	if not self.alwaysContinuous and self.reload > 0 and not self.bullet.killShooter then
		t:row()
		t:add(
			`[lightgray]{Stat.reload:localized()}: {if self.mirror then "2x " else ""}[white]`
				.. `{Strings.autoFixed(f32(f32(60 / self.reload) * self.shoot.shots), 2)} {StatUnit.perSecond:localized()}`
		)
	end

	StatValues.ammo(ObjectMap.of(u, self.bullet))(t)
end

function Weapon.dps(self: Weapon): number
	return f32(f32(f32(self.bullet:estimateDPS() / self.reload) * self.shoot.shots) * 60)
end

function Weapon.shotsPerSec(self: Weapon): number
	return f32(f32(self.shoot.shots * 60) / self.reload)
end

-- Where a mounted weapon is drawn, with its recoil, and its rotation: what drawOutline and draw both work out. Each
-- offset is Angles.trnsx and trnsy of one angle, whose sine and cosine this looks up once.
local function place(self: Weapon, unit: any, mount: any): (number, number, number)
	local rotation = f32(unit.rotation - 90)
	local realRecoil = f32(Mathf.pow(mount.recoil, self.recoilPow) * self.recoil)
	local weaponRotation = f32(rotation + (if self.rotate then mount.rotation else self.baseRotation))
	local x, y, back = self.x, self.y, -realRecoil

	local radians = f32(rotation * Mathf.degreesToRadians)
	local cos, sin = Mathf.cos(radians), Mathf.sin(radians)
	radians = f32(weaponRotation * Mathf.degreesToRadians)
	local wcos, wsin = Mathf.cos(radians), Mathf.sin(radians)

	return f32(f32(unit.x + f32(f32(x * cos) - f32(y * sin))) + f32(f32(0 * wcos) - f32(back * wsin))),
		f32(f32(unit.y + f32(f32(x * sin) + f32(y * cos))) + f32(f32(0 * wsin) + f32(back * wcos))),
		weaponRotation
end

local function outline(self: Weapon, wx: number, wy: number, weaponRotation: number)
	Draw.xscl = -(if self.flipSprite then 1 else -1)
	Draw.rect(self.outlineRegion, wx, wy, weaponRotation)
	Draw.xscl = 1
end

function Weapon.drawOutline(self: Weapon, unit: any, mount: any)
	if not self.outlineRegion:found() then
		return
	end

	local wx, wy, weaponRotation = place(self, unit, mount)
	outline(self, wx, wy, weaponRotation)
end

function Weapon.draw(self: Weapon, unit: any, mount: any)
	-- apply layer offset, roll it back at the end
	local z = Draw.z()
	Draw.z(f32(z + self.layerOffset))

	local wx, wy, weaponRotation = place(self, unit, mount)

	if self.shadow > 0 then
		Drawf.shadow(wx, wy, self.shadow)
	end

	if self.top then
		if self.drawOutline ~= Weapon.drawOutline then
			self:drawOutline(unit, mount)
		elseif self.outlineRegion:found() then
			outline(self, wx, wy, weaponRotation)
		end
	end

	local parts = self.parts
	local params = DrawPart.params
	if parts.size > 0 then
		params:set(
			mount.warmup,
			mount.reload / self.reload,
			mount.smoothReload,
			mount.heat,
			mount.recoil,
			mount.charge,
			wx,
			wy,
			weaponRotation + 90
		)
		params.sideMultiplier = if self.flipSprite then -1 else 1

		for i = 0, parts.size - 1 do
			local part = parts:get(i)
			params:setRecoil(
				if part.recoilIndex >= 0 and mount.recoils ~= nil
					then mount.recoils[part.recoilIndex + 1]
					else mount.recoil
			)
			if part.under then
				unit.type:applyColor(unit)
				part:draw(params)
			end
		end
	end

	local prev = Draw.xscl

	Draw.xscl *= -(if self.flipSprite then 1 else -1)

	-- fix color
	unit.type:applyColor(unit)

	if self.region:found() then
		Draw.rect(self.region, wx, wy, weaponRotation)
	end

	if self.cellRegion:found() then
		Draw.color(unit.type:cellColor(unit))
		Draw.rect(self.cellRegion, wx, wy, weaponRotation)
		Draw.color()
	end

	if self.heatRegion:found() and mount.heat > 0 then
		Draw.color(self.heatColor, mount.heat)
		Draw.blend(Blending.additive)
		Draw.rect(self.heatRegion, wx, wy, weaponRotation)
		Draw.blend()
		Draw.color()
	end

	Draw.xscl = prev

	if parts.size > 0 then
		for i = 0, parts.size - 1 do
			local part = parts:get(i)
			params:setRecoil(
				if part.recoilIndex >= 0 and mount.recoils ~= nil
					then mount.recoils[part.recoilIndex + 1]
					else mount.recoil
			)
			if not part.under then
				unit.type:applyColor(unit)
				part:draw(params)
			end
		end
	end

	Draw.xscl = 1

	Draw.z(z)
end

function Weapon.range(self: Weapon): number
	return self.bullet.range
end

-- The mount's place in the world: the unit's, plus the weapon's offset turned with the unit.
local function mountPos(self: Weapon, unit: any): (number, number)
	local rotation = f32(unit.rotation - 90)
	-- Angles.trnsx and trnsy, with one look at the angle's sine and cosine
	local radians = f32(rotation * Mathf.degreesToRadians)
	local cos, sin = Mathf.cos(radians), Mathf.sin(radians)
	local x, y = self.x, self.y
	return f32(unit.x + f32(f32(x * cos) - f32(y * sin))), f32(unit.y + f32(f32(x * sin) + f32(y * cos)))
end

-- unit.rotation - 90 + (rotate ? mount.rotation : baseRotation)
local function weaponRotationOf(self: Weapon, unit: any, mount: any): number
	return f32(f32(unit.rotation - 90) + (if self.rotate then mount.rotation else self.baseRotation))
end

-- update's weaponRotation, bulletX and bulletY.
local function barrelOf(self: Weapon, unit: any, mount: any): (number, number, number)
	local mountX, mountY = mountPos(self, unit)
	local weaponRotation = weaponRotationOf(self, unit, mount)
	-- Angles.trnsx and trnsy of the shooting point, with one look at the angle's sine and cosine
	local radians = f32(weaponRotation * Mathf.degreesToRadians)
	local cos, sin = Mathf.cos(radians), Mathf.sin(radians)
	local shootX, shootY = self.shootX, self.shootY
	return weaponRotation,
		f32(mountX + f32(f32(shootX * cos) - f32(shootY * sin))),
		f32(mountY + f32(f32(shootX * sin) + f32(shootY * cos)))
end

-- Whether a unit moves at a speed at which the weapon shoots.
local function fastEnough(self: Weapon, unit: any): boolean
	local velLen = if unit:isRemote() then unit.vel:len() else f32(unit:deltaLen() / Time.delta)
	return velLen >= self.minShootVelocity and (self.maxShootVelocity == -1 or velLen <= self.maxShootVelocity)
end

function Weapon.update(self: Weapon, unit: any, mount: any)
	local bullet = self.bullet
	local can = unit:canShoot()
	local lastReload = mount.reload
	-- Most weapons are at rest, with all of these at 0, where they stay: so what is 0 isn't worked out.
	local reload = f32(lastReload - f32(Time.delta * unit.reloadMultiplier))
	mount.reload = if reload > 0 then reload else Num.max(reload, 0)
	if mount.recoil ~= 0 then
		mount.recoil = Mathf.approachDelta(mount.recoil, 0, f32(unit.reloadMultiplier / self.recoilTime))
	end
	if self.recoils > 0 then
		if mount.recoils == nil then
			mount.recoils = table.create(self.recoils, 0)
		end
		for i = 1, self.recoils do
			mount.recoils[i] = Mathf.approachDelta(mount.recoils[i], 0, f32(unit.reloadMultiplier / self.recoilTime))
		end
	end
	if mount.smoothReload ~= 0 or mount.reload ~= 0 or self.reload == 0 then
		mount.smoothReload =
			Mathf.lerpDelta(mount.smoothReload, f32(mount.reload / self.reload), self.smoothReloadSpeed)
	end
	mount.charge = if mount.charging and self.shoot.firstShotDelay > 0
		then Mathf.approachDelta(mount.charge, 1, f32(1 / self.shoot.firstShotDelay))
		else 0

	local warmupTarget = if (can and mount.shoot)
			or (self.continuous and mount.bullet ~= nil)
			or mount.charging
		then 1
		else 0
	-- It stays where it is once it is there.
	if mount.warmup ~= warmupTarget then
		mount.warmup = if self.linearWarmup
			then Mathf.approachDelta(mount.warmup, warmupTarget, self.shootWarmupSpeed)
			else Mathf.lerpDelta(mount.warmup, warmupTarget, self.shootWarmupSpeed)
	end

	-- worked out below for what asks for it, which a weapon at rest doesn't
	local mountX, mountY = 0, 0
	local placed = false

	-- find a new target
	if not self.controllable and self.autoTarget then
		mountX, mountY = mountPos(self, unit)
		placed = true
		mount.retarget = f32(mount.retarget - Time.delta)
		if mount.retarget <= 0 then
			mount.target =
				self:findTarget(unit, mountX, mountY, bullet.range, bullet.collidesAir, bullet.collidesGround)
			mount.retarget = if mount.target == nil then self.targetInterval else self.targetSwitchInterval
		end

		if mount.target ~= nil and self:checkTarget(unit, mount.target, mountX, mountY, bullet.range) then
			mount.target = nil
		end

		local shoot = false

		local target = mount.target
		if target ~= nil then
			shoot = target:within(
				mountX,
				mountY,
				f32(f32(bullet.range + math.abs(self.shootY)) + f32(sizeOf(target) / 2))
			) and can

			if self.predictTarget then
				local to = Predict.intercept(unit, target, bullet)
				mount.aimX = to.x
				mount.aimY = to.y
			else
				mount.aimX = target.x
				mount.aimY = target.y
			end
		end

		mount.shoot = shoot
		mount.rotate = shoot

		-- note that shooting state is not affected, as these cannot be controlled
		-- logic will return shooting as false even if these return true, which is fine
	end

	-- rotate if applicable
	if self.rotate and (mount.rotate or mount.shoot) and can then
		if not placed then
			mountX, mountY = mountPos(self, unit)
			placed = true
		end
		mount.targetRotation = f32(Angles.angle(mountX, mountY, mount.aimX, mount.aimY) - unit.rotation)
		mount.rotation = Angles.moveToward(mount.rotation, mount.targetRotation, f32(self.rotateSpeed * Time.delta))
		if self.rotationLimit < 360 then
			local dst = Angles.angleDist(mount.rotation, self.baseRotation)
			local limit = f32(self.rotationLimit / 2)
			if dst > limit then
				mount.rotation = Angles.moveToward(mount.rotation, self.baseRotation, f32(dst - limit))
			end
		end
	elseif not self.rotate then
		mount.rotation = self.baseRotation
		mount.targetRotation = unit:angleTo(mount.aimX, mount.aimY)
	end

	-- a weapon at rest: what follows would change nothing, and most weapons are
	if
		not mount.shoot
		and not self.alwaysShooting
		and lastReload == 0
		and mount.reload == 0
		and mount.heat == 0
		and mount.bullet == nil
		and mount.sound == nil
	then
		return
	end
	-- weaponRotation, bulletX, bulletY and shootAngle are worked out where they are asked for (barrelOf): a weapon that reloads
	-- doesn't ask

	if self.alwaysShooting then
		mount.shoot = true
	end

	-- update continuous state
	if self.continuous and mount.bullet ~= nil then
		local current = mount.bullet
		if not current:isAdded() or current.time >= current.lifetime or current.type ~= bullet then
			mount.bullet = nil
		else
			local weaponRotation, bulletX, bulletY = barrelOf(self, unit, mount)
			local shootAngle = self:bulletRotation(unit, mount, bulletX, bulletY)
			current:rotation(f32(weaponRotation + 90))
			current:set(bulletX, bulletY)
			mount.reload = self.reload
			mount.recoil = 1
			unit.vel:add(Tmp.v1:trns(f32(current:rotation() + 180), f32(current.type.recoil * Time.delta)))
			if self.shootSound ~= Sounds.none and not Vars.headless then
				if mount.sound == nil then
					mount.sound = SoundLoop.new(self.shootSound, 1)
				end
				mount.sound:update(bulletX, bulletY, true)
			end

			-- target length of laser
			local shootLength = Num.min(Mathf.dst(bulletX, bulletY, mount.aimX, mount.aimY), self:range())
			-- current length of laser
			local curLength = Mathf.dst(bulletX, bulletY, current.aimX, current.aimY)
			-- resulting length of the bullet (smoothed)
			local resultLength = Mathf.approachDelta(curLength, shootLength, self.aimChangeSpeed)
			-- actual aim end point based on length
			mount.lastLength = resultLength
			Tmp.v1:trns(shootAngle, resultLength):add(bulletX, bulletY)

			current.aimX = Tmp.v1.x
			current.aimY = Tmp.v1.y

			if self.alwaysContinuous and mount.shoot then
				current.time = f32(f32(current.lifetime * current.type.optimalLifeFract) * mount.warmup)
				current.keepAlive = true

				unit:apply(self.shootStatus, self.shootStatusDuration)
			end
		end
	else
		-- heat decreases when not firing
		mount.heat = Num.max(f32(mount.heat - f32(f32(Time.delta * unit.reloadMultiplier) / self.cooldownTime)), 0)

		if mount.sound ~= nil then
			local _, bulletX, bulletY = barrelOf(self, unit, mount)
			mount.sound:update(bulletX, bulletY, false)
		end
	end

	-- flip weapon shoot side for alternating weapons
	local wasFlipped = mount.side
	local half = f32(self.reload / 2)
	if
		self.otherSide >= 0
		and self.alternate
		and mount.side == self.flipSprite
		and self.otherSide < #unit.mounts
		and mount.reload <= half
		and lastReload > half
	then
		local other = unit.mounts[self.otherSide + 1]
		other.side = not other.side
		mount.side = not mount.side
	end

	if
		not Vars.headless
		and (Vars :: any).control ~= nil
		and self.activeSound ~= Sounds.none
		and mount.shoot
		and can
		and mount.warmup >= self.minWarmup
	then
		(Vars :: any).control.sound:loop(self.activeSound, unit, self.activeSoundVolume)
	end

	-- shoot if applicable. The conditions change nothing, so reload and warmup, which most fail by, come before what takes longer
	if
		mount.shoot -- must be shooting
		and can -- must be able to shoot
		and (not self.alternate or wasFlipped == self.flipSprite)
		and mount.warmup >= self.minWarmup -- must be warmed up
		-- reload has to be 0, or it has to be an always-continuous weapon
		and (mount.reload <= f32(0.0001) or (self.alwaysContinuous and mount.bullet == nil))
	then
		self:release(unit, mount)
	end
end

-- The last of update: a weapon that is ready shoots, if its unit is fast enough and it points where it aims.
function Weapon.release(self: Weapon, unit: any, mount: any)
	if
		-- if the bullet kills the shooter, you should only ever be able to shoot once
		not (self.bullet.killShooter and mount.totalShots > 0)
		-- check velocity requirements
		and fastEnough(self, unit)
		-- has to be within the cone
		and (
			self.alwaysShooting
			or Angles.within(
				if self.rotate then mount.rotation else f32(unit.rotation + self.baseRotation),
				mount.targetRotation,
				self.shootCone
			)
		)
	then
		local _, bulletX, bulletY = barrelOf(self, unit, mount)
		self:shootUnit(unit, mount, bulletX, bulletY, self:bulletRotation(unit, mount, bulletX, bulletY))

		mount.reload = self.reload
	end
end

function Weapon.findTarget(
	self: Weapon,
	unit: any,
	x: number,
	y: number,
	range: number,
	air: boolean,
	ground: boolean
): any
	return Units.closestTarget(unit.team, x, y, f32(range + math.abs(self.shootY)), function(u: any): boolean
		return u:checkTarget(air, ground)
	end, function(t: any): boolean
		return ground and (unit.type.targetUnderBlocks or not t.block.underBullets)
	end)
end

function Weapon.checkTarget(self: Weapon, unit: any, target: any, x: number, y: number, range: number): boolean
	return Units.invalidateTarget(target, unit.team, x, y, f32(range + math.abs(self.shootY)))
end

function Weapon.bulletRotation(self: Weapon, unit: any, mount: any, bulletX: number, bulletY: number): number
	if self.rotate then
		return f32(unit.rotation + mount.rotation)
	end
	return f32(
		f32(
			Angles.angle(bulletX, bulletY, mount.aimX, mount.aimY)
				+ f32(unit.rotation - unit:angleTo(mount.aimX, mount.aimY))
		) + self.baseRotation
	)
end

-- upstream's shoot
function Weapon.shootUnit(self: Weapon, unit: any, mount: any, shootX: number, shootY: number, rotation: number)
	unit:apply(self.shootStatus, self.shootStatusDuration)

	local bullet = self.bullet
	if self.shoot.firstShotDelay > 0 then
		mount.charging = true
		self.chargeSound:at(shootX, shootY, Mathf.random(self.soundPitchMin, self.soundPitchMax))
		bullet.chargeEffect:at(
			shootX,
			shootY,
			rotation,
			if bullet.keepVelocity or self.parentizeEffects then unit else nil
		)
	end

	self.shoot:shoot(
		mount.barrelCounter,
		function(xOffset: number, yOffset: number, angle: number, delayTicks: number, mover: any)
			-- this is incremented immediately, as it is used for total bullet creation amount detection
			mount.totalShots += 1
			local barrel = mount.barrelCounter

			if delayTicks > 0 then
				Time.run(delayTicks, function()
					-- hack: make sure the barrel is the same as what it was when the bullet was queued to fire
					local prev = mount.barrelCounter
					mount.barrelCounter = barrel
					self:bulletUnit(unit, mount, xOffset, yOffset, angle, mover)
					mount.barrelCounter = prev
				end)
			else
				self:bulletUnit(unit, mount, xOffset, yOffset, angle, mover)
			end
		end,
		function()
			mount.barrelCounter += 1
		end
	)
end

-- upstream's bullet
function Weapon.bulletUnit(
	self: Weapon,
	unit: any,
	mount: any,
	xOffset: number,
	yOffset: number,
	angleOffset: number,
	mover: any
)
	if not unit:isAdded() then
		return
	end

	mount.charging = false
	local bullet = self.bullet
	local xSpread = Mathf.range(self.xRand)
	local ySpread = Mathf.range(self.yRand)
	local weaponRotation = weaponRotationOf(self, unit, mount)
	local mountX, mountY = mountPos(self, unit)
	local offsetX = f32(f32(self.shootX + xOffset) + xSpread)
	local offsetY = f32(f32(self.shootY + yOffset) + ySpread)
	local bulletX = f32(mountX + Angles.trnsx(weaponRotation, offsetX, offsetY))
	local bulletY = f32(mountY + Angles.trnsy(weaponRotation, offsetX, offsetY))
	local shootAngle = f32(self:bulletRotation(unit, mount, bulletX, bulletY) + angleOffset)
	local baseLife = f32(f32(f32(1 - self.lifeRnd) + Mathf.random(self.lifeRnd)) + self.extraLife)
	local lifeScl = if bullet.scaleLife
		then f32(baseLife * Mathf.clamp(f32(Mathf.dst(bulletX, bulletY, mount.aimX, mount.aimY) / bullet.range)))
		else baseLife
	local angle = f32(shootAngle + Mathf.range(f32(self.inaccuracy + bullet.inaccuracy)))

	-- Pass the missile's shooter down to its bullets. Its AI needs the content, which needs this module.
	local controller = unit.controller
	local MissileAI = (require :: any)("../ai/types/MissileAI")
	local shooter = if MissileAI.instanceOf(controller) then controller.shooter else unit
	mount.bullet = bullet:create(
		unit,
		shooter,
		unit.team,
		bulletX,
		bulletY,
		angle,
		-1,
		f32(f32(f32(1 - self.velocityRnd) + Mathf.random(self.velocityRnd)) + self.extraVelocity),
		lifeScl,
		nil,
		mover,
		mount.aimX,
		mount.aimY,
		mount.target
	)
	self:handleBullet(unit, mount, mount.bullet)

	local shootSound = if not self.continuous then self.shootSound else self.initialShootSound
	shootSound:at(bulletX, bulletY, Mathf.random(self.soundPitchMin, self.soundPitchMax), self.shootSoundVolume)

	if mount.allowShootEffects then
		self.ejectEffect:at(mountX, mountY, f32(angle * Mathf.sign(self.x)))
		bullet.shootEffect:at(bulletX, bulletY, angle, bullet.hitColor, unit)
		bullet.smokeEffect:at(bulletX, bulletY, angle, bullet.hitColor, unit)
	end

	unit.vel:add(Tmp.v1:trns(f32(shootAngle + 180), bullet.recoil));
	(Effect :: any).shake(self.shake, self.shake, bulletX, bulletY)
	mount.recoil = 1
	if self.recoils > 0 then
		mount.recoils[Num.imod(mount.barrelCounter, self.recoils) + 1] = 1
	end
	mount.heat = 1
end

-- override to do special things to a bullet after spawning
function Weapon.handleBullet(self: Weapon, unit: any, mount: any, bullet: any)
	if self.continuous then
		local weaponRotation = weaponRotationOf(self, unit, mount)
		local mountX, mountY = mountPos(self, unit)
		local bulletX = f32(mountX + Angles.trnsx(weaponRotation, self.shootX, self.shootY))
		local bulletY = f32(mountY + Angles.trnsy(weaponRotation, self.shootX, self.shootY))
		-- make sure the length updates to the last set value
		Tmp.v1
			:trns(self:bulletRotation(unit, mount, bulletX, bulletY), f32(self.shootY + mount.lastLength))
			:add(bulletX, bulletY)
		bullet.aimX = Tmp.v1.x
		bullet.aimY = Tmp.v1.y
	end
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

function Weapon.load(self: Weapon)
	self.region = Core.atlas:find(self.name)
	self.heatRegion = Core.atlas:find(self.name .. "-heat")
	self.cellRegion = Core.atlas:find(self.name .. "-cell")
	self.outlineRegion = Core.atlas:find(self.name .. "-outline")

	for i = 0, self.parts.size - 1 do
		-- The content dump's parts come as plain tables, whose classes are given here.
		local part = DrawPart.adopt(self.parts:get(i))
		self.parts:set(i, part)
		part.turretShading = false
		part:load(self.name)
	end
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

function Weapon.toString(self: Weapon): string
	return if self.name == nil or self.name == "" then "Weapon" else "Weapon: " .. self.name
end
Weapon.__tostring = Weapon.toString

return Weapon
