--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/BulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: data, init, estimateDPS, calculateRange and the data-only methods; no bullet entities, drawing, sounds or net.
--
-- A bullet type: what a turret or a unit shoots. It is content, but unnamed: the dump names it bullet#id, and the
-- content check compares it by id.
--
-- The translation:
--   - BulletType(speed, damage) and BulletType() are new(speed?, damage?).
--   - init() and init(Bullet) are one init(self, b?): without a bullet, the content init the loader runs; with one,
--     the entity init, which errors.
--   - The thirteen create(...) overloads are one create(...), createNet one, and the static createBullet one: every
--     one makes a bullet entity and errors. hit(x, y) and hit(x, y, createFrags) are one hit(self, b, x?, y?,
--     createFrags?), erroring.
--   - Java's (int) cast of a float is Num.toInt, Math.max of floats Num.max, and every float step of calculateRange
--     and init Num.f32.
--   - Sounds (Sounds.none, blockHeal, explosion, ...) aren't ported (LICENSES.md): the fields stay nil, which the
--     content check skips. unitSort is a function, which the dump only marks as one: titan's bullets get theirs in
--     Blocks.sorts.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The bullet entity (M9): create, createNet, createBullet, init(bullet), update and its kin, hit and its kin,
--     despawned, onRemoved, draw and its kin, testCollision, damageMultiplier, buildingDamage and shieldDamage.
--   - removed(bullet) is onRemoved: removed is Content's field, which the dump uses (CLAUDE.md, rule 3; StatusEffect
--     names its removal hook the same).
--   - Rendering: load (DrawPart) and every draw method.
--   - Net: createNet and createBullet (Call).
--   - Units (M9): spawnUnit and despawnUnit estimateDps, and createUnits.
local Color = require("../../arc/graphics/Color")
local Content = require("../../ctype/Content")
local ContentType = require("../../ctype/ContentType")
local Fx = require("../../content/Fx")
local Interp = require("../../arc/math/Interp")
local Layer = require("../../graphics/Layer")
local Liquids = require("../../content/Liquids")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Seq = require("../../arc/struct/Seq")
local StatusEffects = require("../../content/StatusEffects")
local UnitSorts = require("../UnitSorts")
local Vars = require("../../Vars")

local f32 = Num.f32

local BulletType = setmetatable({}, Content)
BulletType.__index = BulletType

export type BulletType = any

local function notPorted(what: string): never
	error(`BulletType: not yet ported ({what})`, 3)
end

-- BulletType(speed, damage), and BulletType().
function BulletType.construct(self: BulletType, speed: number?, damage: number?)
	Content.construct(self)
	-- Lifetime in ticks.
	self.lifetime = 40
	-- Min/max multipliers for lifetime applied to this bullet when spawned.
	self.lifeScaleRandMin = 1
	self.lifeScaleRandMax = 1
	-- Speed in units/tick.
	self.speed = 1
	-- Min/max multipliers for velocity applied to this bullet when spawned.
	self.velocityScaleRandMin = 1
	self.velocityScaleRandMax = 1
	-- Direct damage dealt on hit.
	self.damage = 1
	-- Hitbox size.
	self.hitSize = 4
	-- Clipping hitbox.
	self.drawSize = 40
	-- Angle offset applied to bullet when spawned each time.
	self.angleOffset = 0
	self.randomAngleOffset = 0
	-- Drag as fraction of velocity.
	self.drag = 0
	-- Acceleration per frame.
	self.accel = 0
	-- Whether to pierce units.
	self.pierce = false
	-- Whether to pierce buildings.
	self.pierceBuilding = false
	-- Maximum # of pierced objects.
	self.pierceCap = -1
	-- Multiplier of damage decreased per health pierced.
	self.pierceDamageFactor = 0
	-- If positive, limits non-splash damage dealt to a fraction of the target's maximum health.
	self.maxDamageFraction = -1
	-- If false, this bullet isn't removed after pierceCap is exceeded. Expert usage only.
	self.removeAfterPierce = true
	-- For piercing lasers, setting this to true makes it get absorbed by plastanium walls.
	self.laserAbsorb = true
	-- Whether this bullet is considered a laser bullet and thus absorbed by plastanium walls.
	self.laserBullet = false
	-- Life fraction at which this bullet has the best range/damage/etc. Used for lasers and continuous turrets.
	self.optimalLifeFract = 0
	-- Z layer to drawn on.
	self.layer = Layer.bullet
	-- Effect shown on direct hit.
	self.hitEffect = Fx.hitBulletSmall
	-- Effect shown when bullet despawns.
	self.despawnEffect = Fx.hitBulletSmall
	-- Effect created when shooting.
	self.shootEffect = Fx.shootSmall
	-- Pattern used to shoot this bullet. If null, uses turret's default pattern.
	self.shootPattern = nil
	-- Effect created when charging starts; only usable in single-shot weapons with a firstShotDelay / shotDelay.
	self.chargeEffect = Fx.none
	-- Extra smoke effect created when shooting.
	self.smokeEffect = Fx.shootSmallSmoke
	-- Overrides the shoot sound in turrets if set. Does nothing in units, as they can't have multiple ammo types.
	self.shootSound = nil
	-- Sound made when hitting something or getting removed.
	self.hitSound = nil
	-- Sound made when hitting something or getting removed.
	self.despawnSound = nil
	-- Pitch of the sound made when hitting something
	self.hitSoundPitch = 1
	self.hitSoundPitchRange = f32(0.1)
	-- Volume of the sound made when hitting something
	self.hitSoundVolume = 1
	-- Extra inaccuracy when firing.
	self.inaccuracy = 0
	-- How many bullets get created per ammo item/liquid.
	self.ammoMultiplier = 2
	-- Multiplied by turret reload speed to get final shoot speed.
	self.reloadMultiplier = 1
	-- Multiplier of how much base damage is done to tiles.
	self.buildingDamageMultiplier = 1
	-- Multiplier of how much base damage is done to force shields.
	self.shieldDamageMultiplier = 1
	-- Recoil from shooter entities.
	self.recoil = 0
	-- Whether to kill the shooter when this is shot. For suicide bombers.
	self.killShooter = false
	-- Whether to instantly make the bullet disappear.
	self.instantDisappear = false
	-- Damage dealt in splash. 0 to disable.
	self.splashDamage = 0
	-- If true, splash damage is "correctly" affected by unit hitbox size.
	self.scaledSplashDamage = false
	-- Knockback in velocity.
	self.knockback = 0
	-- Should knockback follow the bullet's direction
	self.impact = false
	-- Status effect applied on hit.
	self.status = StatusEffects.none
	-- Intensity of applied status effect in terms of duration.
	self.statusDuration = 480
	-- Turret only. Function for choosing which unit to target. Overrides turret sorting
	self.unitSort = UnitSorts.closest
	-- Chance for this bullet to apply a status effect
	self.statusChance = 1
	-- Turret only. If false, blocks will not be targeted.
	self.targetBlocks = true
	-- Turret only. If false, missiles will not be targeted.
	self.targetMissiles = true
	-- Whether this bullet type collides with tiles.
	self.collidesTiles = true
	-- Whether this bullet type collides with tiles that are of the same team.
	self.collidesTeam = false
	-- Whether this bullet type collides with air/ground units.
	self.collidesAir = true
	self.collidesGround = true
	-- Whether this bullet types collides with anything at all.
	self.collides = true
	-- If true, this projectile collides with non-surface floors.
	self.collideFloor = false
	-- If true, this projectile collides with static walls
	self.collideTerrain = false
	-- Whether velocity is inherited from the shooter.
	self.keepVelocity = true
	-- If keepVelocity = true, whether to reduce lifetime proportionally to the added speed, making range consistent.
	self.scaleKeepVelocity = false
	-- Whether to scale lifetime (not actually velocity!) to disappear at the target position. Used for artillery.
	self.scaleLife = false
	-- Whether this bullet can be hit by point defense.
	self.hittable = true
	-- Whether this bullet can be reflected.
	self.reflectable = true
	-- Whether this projectile can be absorbed by shields.
	self.absorbable = true
	-- If true, the angle param in create is ignored.
	self.ignoreSpawnAngle = false
	-- Chance for this bullet to be created.
	self.createChance = 1
	-- Bullet range positive override.
	self.maxRange = -1
	-- When > 0, overrides range even if smaller than base range.
	self.rangeOverride = -1
	-- When used in a turret with multiple ammo types, this can be set to a non-zero value to influence range.
	self.rangeChange = 0
	-- When used in turrets with limitRange() applied, this adds extra range to the bullets that extends past
	-- targeting range. Only particularly relevant in vanilla.
	self.extraRangeMargin = 0
	-- Range initialized in init().
	self.range = 0
	-- When used in a turret with multiple ammo types, this can be set to a non-zero value to influence minRange
	self.minRangeChange = 0
	-- % of block health healed
	self.healPercent = 0
	-- flat amount of block health healed
	self.healAmount = 0
	-- sound played when a block is healed
	self.healSound = nil
	-- volume of heal sound
	self.healSoundVolume = f32(0.9)
	-- Fraction of bullet damage that heals that shooter.
	self.lifesteal = 0
	-- Whether to make fire on impact
	self.makeFire = false
	-- Whether this bullet will always hit blocks under it.
	self.hitUnder = false
	-- Whether to create hit effects on despawn. Forced to true if this bullet has any special effects like splash
	-- damage. Disable setDefaults to avoid override
	self.despawnHit = false
	-- If true, this bullet will create bullets when it hits anything
	self.fragOnHit = true
	-- If true, this bullet will create bullets when it despawns
	self.fragOnDespawn = true
	-- If false, this bullet will not create frags when absorbed by a shield.
	self.fragOnAbsorb = true
	-- If true, unit armor is ignored in damage calculations.
	self.pierceArmor = false
	-- Multiplies the unit/building armor used in damage calculations. Used for armor weakness, armor piercing, and
	-- anti-armor.
	self.armorMultiplier = 1
	-- Multiplies only the building armor used in damage calculations.
	self.blockArmorMultiplier = 1
	-- If true, the bullet will "stick" to enemies and get deactivated on collision.
	self.sticky = false
	-- Extra time added to bullet when it sticks to something.
	self.stickyExtraLifetime = 0
	-- Whether status and despawnHit should automatically be set.
	self.setDefaults = true
	-- Amount of shaking produced when this bullet hits something or despawns.
	self.hitShake = 0
	self.despawnShake = 0

	-- Bullet type that is created when this bullet expires.
	self.fragBullet = nil
	-- If true, frag bullets are delayed to the next frame.
	self.delayFrags = false
	-- Degree spread range of fragmentation bullets.
	self.fragRandomSpread = 360
	-- Uniform spread between each frag bullet in degrees.
	self.fragSpread = 0
	-- Angle offset of fragmentation bullets.
	self.fragAngle = 0
	-- Number of fragmentation bullets created.
	self.fragBullets = 9
	-- Random range of frag velocity as a multiplier.
	self.fragVelocityMin = f32(0.2)
	self.fragVelocityMax = 1
	-- Random range of frag lifetime as a multiplier.
	self.fragLifeMin = 1
	self.fragLifeMax = 1
	-- Random offset of frag bullets from the parent bullet.
	self.fragOffsetMin = 1
	self.fragOffsetMax = 7
	-- How many times this bullet can release frag bullets, if pierce = true.
	self.pierceFragCap = -1

	-- Bullet that is created at a fixed interval.
	self.intervalBullet = nil
	-- Interval, in ticks, between which bullet spawn.
	self.bulletInterval = 20
	-- Number of bullet spawned per interval.
	self.intervalBullets = 1
	-- Random angle added to interval bullets.
	self.intervalRandomSpread = 360
	-- Angle spread between individual interval bullets.
	self.intervalSpread = 0
	-- Angle offset for interval bullets.
	self.intervalAngle = 0
	-- Use a negative value to disable interval bullet delay.
	self.intervalDelay = -1

	-- If true, this bullet is rendered underwater. Highly experimental!
	self.underwater = false

	-- Color used for hit/despawn effects.
	self.hitColor = Color.white
	-- Color used for block heal effects.
	self.healColor = Pal.heal
	-- Effect emitted upon blocks that are healed.
	self.healEffect = Fx.healBlockFull
	-- Bullets spawned when this bullet is created. Rarely necessary, used for visuals.
	self.spawnBullets = Seq.new()
	-- Whether to display the stats of the spawned bullet.
	self.showStats = false
	-- Random angle spread of spawn bullets.
	self.spawnBulletRandomSpread = 0
	-- Unit spawned _instead of_ this bullet. Useful for missiles.
	self.spawnUnit = nil
	-- Unit spawned when this bullet hits something or despawns due to it hitting the end of its lifetime.
	self.despawnUnit = nil
	-- The chance for despawn units to spawn.
	self.despawnUnitChance = 1
	-- Amount of units spawned when this bullet despawns.
	self.despawnUnitCount = 1
	-- Random offset distance from the original bullet despawn/hit coordinate.
	self.despawnUnitRadius = f32(0.1)
	-- If true, units spawned when this bullet despawns face away from the bullet instead of the same direction as
	-- the bullet.
	self.faceOutwards = false
	-- Extra visual parts for this bullet.
	self.parts = Seq.new()

	-- Color of trail behind bullet.
	self.trailColor = Pal.missileYellowBack
	-- Chance of trail effect spawning on bullet per tick.
	self.trailChance = f32(-0.0001)
	-- Uniform interval in which trail effect is spawned.
	self.trailInterval = 0
	-- Min velocity required for trail effect to spawn.
	self.trailMinVelocity = 0
	-- Trail effect that is spawned.
	self.trailEffect = Fx.missileTrail
	-- Random offset of trail effect.
	self.trailSpread = 0
	-- Rotation/size parameter that is passed to trail. Usually, this controls size.
	self.trailParam = 2
	-- Whether the parameter passed to the trail is the bullet rotation, instead of a flat value.
	self.trailRotation = false
	-- Interpolation for trail width as function of bullet lifetime
	self.trailInterp = Interp.one
	-- Length of trail quads. Any value <= 0 disables the trail.
	self.trailLength = -1
	-- Width of trail, if trailLength > 0
	self.trailWidth = 2
	-- If trailSinMag > 0, these values are applied as a sine curve to trail width.
	self.trailSinMag = 0
	self.trailSinScl = 3
	-- If true, the bullet will attempt to circle around its shooting entity.
	self.circleShooter = false
	-- Radius that the bullet attempts to circle at.
	self.circleShooterRadius = 13
	-- Smooth extra radius value for circling.
	self.circleShooterRadiusSmooth = 10
	-- Multiplier of speed that is used to adjust velocity when circling.
	self.circleShooterRotateSpeed = f32(0.3)

	-- Use a negative value to disable splash damage.
	self.splashDamageRadius = -1
	-- If true, splash damage pierces through tiles.
	self.splashDamagePierce = false

	-- Amount of fires attempted around bullet.
	self.incendAmount = 0
	-- Spread of fires around bullet.
	self.incendSpread = 8
	-- Chance of fire being created.
	self.incendChance = 1

	-- Power of bullet ability. Usually a number between 0 and 1; try 0.1 as a starting point.
	self.homingPower = 0
	-- Range of homing effect around bullet.
	self.homingRange = 50
	-- Use a negative value to disable homing delay.
	self.homingDelay = -1
	-- Speed at which bullet rotates to follow cursor. <= 0 to disable.
	self.followAimSpeed = 0

	-- Range of healing block suppression effect.
	self.suppressionRange = -1
	-- Duration of healing block suppression effect.
	self.suppressionDuration = 480
	-- Chance of suppression effect occurring on block, scaled down by number of blocks.
	self.suppressionEffectChance = 50
	-- Color used for the regenSuppressSeek effect.
	self.suppressColor = Pal.sapBullet

	-- Color of lightning created by bullet.
	self.lightningColor = Pal.surge
	-- Number of separate lightning "roots".
	self.lightning = 0
	-- Length of each lightning strand.
	self.lightningLength = 5
	-- Extra random length added onto base length of lightning.
	self.lightningLengthRand = 0
	-- Use a negative value to use default bullet damage.
	self.lightningDamage = -1
	-- Spread of lightning, relative to bullet rotation.
	self.lightningCone = 360
	-- Offset of lightning relative to bullet rotation.
	self.lightningAngle = 0
	-- The bullet created at lightning points.
	self.lightningType = nil

	-- Scale of bullet weave pattern. Higher -> less vibration.
	self.weaveScale = 1
	-- Intensity of bullet weaving. Note that this may make bullets inaccurate.
	self.weaveMag = 0
	-- If true, the bullet weave will randomly switch directions on spawn.
	self.weaveRandom = true
	-- Rotation speed of the bullet velocity as it travels.
	self.rotateSpeed = 0

	-- Number of individual puddles created.
	self.puddles = 0
	-- Range of puddles around bullet position.
	self.puddleRange = 0
	-- Liquid count of each puddle created.
	self.puddleAmount = 5
	-- Liquid that puddles created are made of.
	self.puddleLiquid = Liquids.water

	-- Whether to display the ammo multiplayer for this bullet type in its stats.
	self.displayAmmoMultiplier = true
	-- If >0, this is displayed divided by the ammo multiplier.
	self.statLiquidConsumed = 0

	-- Radius of light emitted by this bullet; <0 to use defaults.
	self.lightRadius = -1
	-- Opacity of light color.
	self.lightOpacity = f32(0.3)
	-- Color of light emitted by this bullet.
	self.lightColor = Pal.powerLight

	self.cachedDps = -1

	-- The constructor's body.
	if speed ~= nil then
		self.speed = speed
	end
	if damage ~= nil then
		self.damage = damage
	end
end

function BulletType.new(speed: number?, damage: number?): BulletType
	local self = setmetatable({}, BulletType)
	BulletType.construct(self, speed, damage)
	return self
end

function BulletType.copy(self: BulletType): BulletType
	local out: any = setmetatable({}, getmetatable(self))
	for key, value in self do
		out[key] = value
	end
	out.id = Vars.content:getBy(out:getContentType()).size
	Vars.content:handleContent(out)
	return out
end

function BulletType.afterPatch(self: BulletType)
	Content.afterPatch(self)

	self.range = self:calculateRange()
end

function BulletType.load(_self: BulletType)
	notPorted("DrawPart")
end

-- @return estimated damage per shot. this can be very inaccurate.
function BulletType.estimateDPS(self: BulletType): number
	if self.cachedDps >= 0 then
		return self.cachedDps
	end

	if self.spawnUnit ~= nil then
		return self.spawnUnit:estimateDps()
	end
	if self.despawnUnit ~= nil then
		return self.despawnUnit:estimateDps()
	end

	local sum = f32(self.damage + f32(self.splashDamage * 0.75))
		* if self.pierce then (if self.pierceCap == -1 then 2 else Mathf.clamp(self.pierceCap, 1, 2)) else 1
	sum = f32(sum)
	if self.fragBullet ~= nil and self.fragBullet ~= self then
		sum = f32(sum + f32(f32(self.fragBullet:estimateDPS() * self.fragBullets) / 2))
	end
	for _, other in self.spawnBullets do
		sum = f32(sum + other:estimateDPS())
	end
	self.cachedDps = sum
	return sum
end

-- @return maximum distance the bullet this bullet type has can travel.
function BulletType.calculateRange(self: BulletType): number
	if self.rangeOverride > 0 then
		return self.rangeOverride
	end
	if self.spawnUnit ~= nil then
		return f32(self.spawnUnit.lifetime * self.spawnUnit.speed)
	end
	if self.despawnUnit ~= nil then
		return f32(self.despawnUnit.lifetime * self.despawnUnit.speed)
	end
	return Num.max(
		if Mathf.zero(self.drag)
			then f32(self.speed * self.lifetime)
			else f32(f32(self.speed * f32(1 - Mathf.pow(f32(1 - self.drag), self.lifetime))) / self.drag),
		self.maxRange
	)
end

-- @return continuous damage in damage/sec, or -1 if not continuous.
function BulletType.continuousDamage(_self: BulletType): number
	return -1
end

function BulletType.heals(self: BulletType): boolean
	return self.healPercent > 0 or self.healAmount > 0
end

function BulletType.testCollision(_self: BulletType, _bullet: any, _tile: any): boolean
	return notPorted("entities (M9)")
end

-- If direct is false, this is an indirect hit and the tile was already damaged. TODO this is a mess.
function BulletType.hitTile(
	_self: BulletType,
	_b: any,
	_build: any,
	_x: number,
	_y: number,
	_initialHealth: number,
	_direct: boolean
)
	notPorted("entities (M9)")
end

function BulletType.hitEntity(_self: BulletType, _b: any, _entity: any, _health: number)
	notPorted("entities (M9)")
end

function BulletType.handlePierce(_self: BulletType, _b: any, _initialHealth: number, _x: number, _y: number)
	notPorted("entities (M9)")
end

function BulletType.damageMultiplier(_self: BulletType, _b: any): number
	return notPorted("entities (M9)")
end

function BulletType.hit(_self: BulletType, _b: any, _x: number?, _y: number?, _createFrags: boolean?)
	notPorted("entities (M9)")
end

function BulletType.createIncend(_self: BulletType, _b: any, _x: number, _y: number)
	notPorted("entities (M9)")
end

function BulletType.createPuddles(_self: BulletType, _b: any, _x: number, _y: number)
	notPorted("entities (M9)")
end

function BulletType.createSplashDamage(_self: BulletType, _b: any, _x: number, _y: number)
	notPorted("entities (M9)")
end

function BulletType.createFrags(_self: BulletType, _b: any, _x: number, _y: number)
	notPorted("entities (M9)")
end

function BulletType.createUnits(_self: BulletType, _b: any, _x: number, _y: number)
	notPorted("entities (M9)")
end

-- Called when the bullet reaches the end of its lifetime or is destroyed by something external.
function BulletType.despawned(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

-- Called when the bullet is removed for any reason. onRemoved, as StatusEffect's hook: removed is Content's
-- field (CLAUDE.md, rule 3).
function BulletType.onRemoved(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

function BulletType.buildingDamage(_self: BulletType, _b: any): number
	return notPorted("entities (M9)")
end

function BulletType.shieldDamage(_self: BulletType, _b: any): number
	return notPorted("entities (M9)")
end

function BulletType.draw(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

function BulletType.drawTrail(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

function BulletType.drawParts(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

function BulletType.drawLight(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

-- init(), the content init the loader runs, and init(bullet), the entity init: one method told apart by arity.
function BulletType.init(self: BulletType, b: any?)
	if b ~= nil then
		return notPorted("entities (M9)")
	end

	if self.pierceCap >= 1 then
		self.pierce = true
		-- pierceBuilding is not enabled by default, because a bullet may want to *not* pierce buildings
	end

	if self.setDefaults then
		if self.lightning > 0 then
			if self.status == StatusEffects.none then
				self.status = StatusEffects.shocked
			end
		end

		if self.fragBullet ~= nil or self.splashDamageRadius > 0 or self.lightning > 0 then
			self.despawnHit = true
		end
	end

	if self.fragBullet ~= nil then
		self.fragBullet.keepVelocity = false
		self.fragBullet.scaleKeepVelocity = false
	end

	if self.lightningType == nil then
		-- Bullets, on first use: BulletType requires the content, which requires this module.
		local Bullets = (require :: any)("../../content/Bullets")
		self.lightningType = if not self.collidesAir
			then Bullets.damageLightningGround
			elseif not self.collidesGround then Bullets.damageLightningAir
			else Bullets.damageLightning
	end

	if self.lightRadius <= -1 then
		self.lightRadius = Num.max(18, f32(self.hitSize * 5))
	end

	self.drawSize = Num.max(self.drawSize, f32(f32(self.trailLength * self.speed) * 2))
	self.range = self:calculateRange()
end

-- update(bullet), updateBulletInterval, updateHoming, updateWeaving, updateTrailEffects and updateTrail: the
-- entity's per-tick updates, erroring.
function BulletType.update(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

function BulletType.updateBulletInterval(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

function BulletType.updateHoming(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

function BulletType.updateWeaving(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

function BulletType.updateTrailEffects(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

function BulletType.updateTrail(_self: BulletType, _b: any)
	notPorted("entities (M9)")
end

function BulletType.getContentType(_self: BulletType): any
	return ContentType.bullet
end

-- Every upstream create(...) form, erroring: each makes a bullet entity.
function BulletType.create(_self: BulletType)
	notPorted("entities (M9)")
end

function BulletType.createNet(
	_self: BulletType,
	_team: any,
	_x: number,
	_y: number,
	_angle: number,
	_damage: number,
	_velocityScl: number,
	_lifetimeScl: number
)
	notPorted("entities (M9)")
end

function BulletType.createBullet(
	_type: any,
	_team: any,
	_x: number,
	_y: number,
	_angle: number,
	_damage: number,
	_velocityScl: number,
	_lifetimeScl: number
)
	notPorted("entities (M9)")
end

function BulletType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == BulletType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return BulletType
