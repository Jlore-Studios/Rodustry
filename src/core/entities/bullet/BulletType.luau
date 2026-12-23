--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/bullet/BulletType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: all but sounds and bullets that are units; create's overloads are one method.
--
-- A bullet type: what a turret or a unit shoots. It is content, but unnamed: the dump names it bullet#id, and the
-- content check compares it by id.
--
-- The translation:
--   - BulletType(speed, damage) and BulletType() are new(speed?, damage?).
--   - init() and init(Bullet) are one init(self, b?): without a bullet, the content init the loader runs; with one,
--     the entity init.
--   - The create(...) overloads are one method, whose comment tells how it tells them apart. hit(b), hit(b, x, y) and
--     hit(b, x, y, createFrags) are one hit too.
--   - removed(bullet) is onRemoved: removed is Content's field, which the dump uses (CLAUDE.md, rule 3; StatusEffect
--     names its removal hook the same).
--   - Java's (int) cast of a float is Num.toInt, Math.max of floats Num.max, and every float step of calculateRange
--     and init Num.f32.
--   - Sounds (Sounds.none, blockHeal, explosion, ...) aren't ported (LICENSES.md): the fields stay nil, which the
--     content check skips. unitSort is a function, which the dump only marks as one: titan's bullets get theirs in
--     Blocks.sorts.
--
-- Partial (port/status.json), each missing path erroring "not yet ported": a client's sounds, a bullet that is a unit
-- (spawnUnit, which needs MissileAI), and what heals or burns the buildings around a hit, until Vars has the block indexer.
local Angles = require("../../arc/math/Angles")
local Color = require("../../arc/graphics/Color")
local Content = require("../../ctype/Content")
local ContentType = require("../../ctype/ContentType")
local ControlBlock: any = require("../../world/blocks/ControlBlock")
local Damage = require("../Damage")
local Draw = require("../../arc/graphics/g2d/Draw")
local Drawf = require("../../graphics/Drawf")
local DrawPart = require("../part/DrawPart")
local Effect = require("../Effect")
local EntityProcess = require("../EntityProcess")
local Events = require("../../arc/Events")
local EventType = require("../../game/EventType")
local Fires = require("../Fires")
local Fx = require("../../content/Fx")
local Interp = require("../../arc/math/Interp")
local Layer = require("../../graphics/Layer")
local Lightning = require("../Lightning")
local Liquids = require("../../content/Liquids")
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local Puddles = require("../Puddles")
local Rules = require("../../game/Rules")
local Seq = require("../../arc/struct/Seq")
local StatusEffects = require("../../content/StatusEffects")
local Time = require("../../arc/util/Time")
local Tmp = require("../../arc/util/Tmp")
local Trail = require("../../graphics/Trail")
local Units = require("../Units")
local UnitSorts = require("../UnitSorts")
local Vars = require("../../Vars")
local Vec2 = require("../../arc/math/geom/Vec2")

local f32 = Num.f32
local is = EntityProcess.is

local BulletType = setmetatable({}, Content)
BulletType.__index = BulletType

export type BulletType = any

local function notPorted(what: string): never
	error(`BulletType: not yet ported ({what})`, 3)
end

-- What needs this module to load, required on first use.
local bulletClassModule: any = nil
local function bulletClass(): any
	if bulletClassModule == nil then
		bulletClassModule = (require :: any)("../Bullet")
	end
	return bulletClassModule
end

local constructBlockModule: any = nil
local function constructBlock(): any
	if constructBlockModule == nil then
		constructBlockModule = (require :: any)("../../world/blocks/ConstructBlock")
	end
	return constructBlockModule
end

local missileAIModule: any = nil
local function missileAI(): any
	if missileAIModule == nil then
		missileAIModule = (require :: any)("../../ai/types/MissileAI")
	end
	return missileAIModule
end

local function indexer(): any
	return Vars.indexer or notPorted("the block indexer")
end

-- sound.at(...): the sounds aren't ported, so on a headless server, which plays none, this only takes the pitch, which
-- drew on Mathf.rand.
local function sound(_pitch: number)
	if not Vars.headless then
		notPorted("sounds")
	end
end

local function damaged(build: any): boolean
	return build:damaged()
end

local bulletDamageEvent = (EventType :: any).UnitDamageEvent.new()
local bulletCreateEvent = (EventType :: any).BulletCreateEvent.new()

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

function BulletType.load(self: BulletType)
	for _, part in self.parts do
		part.turretShading = false
		part:load(nil)
	end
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

function BulletType.testCollision(self: BulletType, bullet: any, tile: any): boolean
	return not self:heals() or tile.team ~= bullet.team or tile:healthf() < 1
end

-- If direct is false, this is an indirect hit and the tile was already damaged. TODO this is a mess.
function BulletType.hitTile(
	self: BulletType,
	b: any,
	build: any,
	x: number,
	y: number,
	initialHealth: number,
	direct: boolean
)
	if self.makeFire and build.team ~= b.team then
		Fires.create(build.tile)
	end

	if self:heals() and build.team == b.team and not constructBlock().instanceOf(build.block) then
		self.healEffect:at(build.x, build.y, 0, self.healColor, build.block)
		build:heal(f32(f32(f32(self.healPercent / 100) * build.maxHealth) + self.healAmount))
		sound(Mathf.range(f32(0.1)))

		self:hit(b)
	elseif build.team ~= b.team and direct then
		self:hit(b)

		if self.lifesteal > 0 and is(b.owner, "HealthComp") then
			local result = Num.max(Num.min(build.health, self.damage), 0)
			b.owner:heal(f32(result * self.lifesteal))
		end
	end

	self:handlePierce(b, initialHealth, x, y)
end

function BulletType.hitEntity(self: BulletType, b: any, entity: any, health: number)
	local unit = is(entity, "UnitComp")
	local wasDead = unit and entity.dead

	if is(entity, "HealthComp") then
		local damage = b.damage
		local shield = if is(entity, "ShieldComp") then Num.max(entity.shield, 0) else 0
		if self.maxDamageFraction > 0 then
			local cap = f32(f32(entity.maxHealth * self.maxDamageFraction) + shield)
			damage = Num.min(damage, cap)
			--cap health to effective health for handlePierce to handle it properly
			health = Num.min(health, cap)
		else
			health = f32(health + shield)
		end
		if self.lifesteal > 0 and is(b.owner, "HealthComp") then
			local result = Num.max(Num.min(entity.health, damage), 0)
			b.owner:heal(f32(result * self.lifesteal))
		end
		if self.pierceArmor then
			entity:damagePierce(damage)
		elseif self.armorMultiplier ~= 1 then
			entity:damageArmorMult(damage, self.armorMultiplier)
		else
			entity:damage(damage)
		end
	end

	if unit then
		if entity.type.knockbackMultiplier > 0 then
			Tmp.v3:set(entity):sub(b):nor():scl(f32(f32(self.knockback * 80) * entity.type.knockbackMultiplier))
			if self.impact then
				Tmp.v3:setAngle(f32(b:rotation() + (if self.knockback < 0 then 180 else 0)))
			end
			entity:impulse(Tmp.v3)
		end

		if Mathf.chance(self.statusChance) then
			entity:apply(self.status, self.statusDuration)
		end

		Events.fire(bulletDamageEvent:set(entity, b))
	end

	if not wasDead and unit and entity.dead then
		Events.fire(EventType.UnitBulletDestroyEvent.new(entity, b))
	end

	self:handlePierce(b, health, entity.x, entity.y)
end

function BulletType.handlePierce(self: BulletType, b: any, initialHealth: number, _x: number, _y: number)
	local sub = if Mathf.zero(self.pierceDamageFactor)
		then 0
		else Num.max(f32(initialHealth * self.pierceDamageFactor), 0)
	--subtract health from each consecutive pierce
	b.damage = f32(b.damage - (if sub ~= sub then b.damage else Num.min(b.damage, sub)))

	if self.removeAfterPierce and b.damage <= 0 then
		b.hit = true
		b:remove()
	end
end

function BulletType.damageMultiplier(_self: BulletType, b: any): number
	if is(b.owner, "UnitComp") then
		return f32(b.owner.damageMultiplier * Rules.unitDamage(Vars.state.rules, b.team))
	end
	if is(b.owner, "BuildingComp") then
		return Rules.blockDamage(Vars.state.rules, b.team)
	end

	return 1
end

function BulletType.hit(self: BulletType, b: any, bx: number?, by: number?, frags: boolean?)
	local x: number, y: number = if bx == nil then b.x else bx, if by == nil then b.y else by

	self.hitEffect:at(x, y, b:rotation(), self.hitColor)
	sound(Mathf.range(self.hitSoundPitchRange))

	Effect.shake(self.hitShake, self.hitShake, b)

	if frags ~= false and self.fragOnHit then
		if self.delayFrags and self.fragBullet ~= nil and self.fragBullet.delayFrags then
			Time.run(0, function()
				self:createFrags(b, x, y)
			end)
		else
			self:createFrags(b, x, y)
		end
	end
	self:createPuddles(b, x, y)
	self:createIncend(b, x, y)
	self:createUnits(b, x, y)

	if self.suppressionRange > 0 then
		--bullets are pooled, require separate Vec2 instance
		Damage.applySuppression(
			b.team,
			b.x,
			b.y,
			self.suppressionRange,
			self.suppressionDuration,
			0,
			self.suppressionEffectChance,
			Vec2.new(b.x, b.y),
			self.suppressColor
		)
	end

	self:createSplashDamage(b, x, y)

	for _ = 1, self.lightning do
		local angle = f32(f32(b:rotation() + Mathf.range(f32(self.lightningCone / 2))) + self.lightningAngle)
		Lightning.create(
			b,
			self.lightningColor,
			if self.lightningDamage < 0 then self.damage else self.lightningDamage,
			b.x,
			b.y,
			angle,
			self.lightningLength + Mathf.randomInt(self.lightningLengthRand)
		)
	end
end

function BulletType.createIncend(self: BulletType, _b: any, x: number, y: number)
	if self.incendChance > 0 and Mathf.chance(self.incendChance) then
		Damage.createIncend(x, y, self.incendSpread, self.incendAmount)
	end
end

function BulletType.createPuddles(self: BulletType, _b: any, x: number, y: number)
	if self.puddleLiquid ~= nil and self.puddles > 0 then
		for _ = 1, self.puddles do
			local px = f32(x + Mathf.range(self.puddleRange))
			local tile = Vars.world:tileWorld(px, f32(y + Mathf.range(self.puddleRange)))
			Puddles.deposit(tile, self.puddleLiquid, self.puddleAmount)
		end
	end
end

function BulletType.createSplashDamage(self: BulletType, b: any, x: number, y: number)
	if self.splashDamageRadius > 0 and not b.absorbed then
		Damage.damage(
			b.team,
			x,
			y,
			self.splashDamageRadius,
			f32(self.splashDamage * b:damageMultiplier()),
			self.splashDamagePierce,
			self.collidesAir,
			self.collidesGround,
			self.scaledSplashDamage,
			b,
			self.armorMultiplier
		)

		if self.status ~= StatusEffects.none then
			Damage.status(
				b.team,
				x,
				y,
				self.splashDamageRadius,
				self.status,
				self.statusDuration,
				self.collidesAir,
				self.collidesGround,
				self.statusChance
			)
		end

		if self:heals() then
			indexer():eachBlock(b.team, x, y, self.splashDamageRadius, damaged, function(other: any)
				self.healEffect:at(other.x, other.y, 0, self.healColor, other.block)
				other:heal(f32(f32(f32(self.healPercent / 100) * other.maxHealth) + self.healAmount))
			end)
		end

		if self.makeFire then
			indexer():eachBlock(nil, x, y, self.splashDamageRadius, function(other: any): boolean
				return other.team ~= b.team
			end, function(other: any)
				Fires.create(other.tile)
			end)
		end
	end
end

function BulletType.createFrags(self: BulletType, b: any, x: number, y: number)
	if
		self.fragBullet ~= nil
		and (self.fragOnAbsorb or not b.absorbed)
		and (self.pierceFragCap < 0 or b.frags < self.pierceFragCap)
	then
		for i = 0, self.fragBullets - 1 do
			local len = Mathf.random(self.fragOffsetMin, self.fragOffsetMax)
			local a = f32(b:rotation() + Mathf.range(f32(self.fragRandomSpread / 2)))
			a = f32(f32(a + self.fragAngle) + f32(self.fragSpread * i))
			a = f32(a - f32(f32((self.fragBullets - 1) * self.fragSpread) / 2))
			local velocity = Mathf.random(self.fragVelocityMin, self.fragVelocityMax)
			self.fragBullet:create(
				b,
				f32(x + Angles.trnsx(a, len)),
				f32(y + Angles.trnsy(a, len)),
				a,
				velocity,
				Mathf.random(self.fragLifeMin, self.fragLifeMax)
			)
		end
		b.frags += 1
	end
end

function BulletType.createUnits(self: BulletType, b: any, x: number, y: number)
	if not Vars.net:client() and self.despawnUnit ~= nil and Mathf.chance(self.despawnUnitChance) then
		for _ = 1, self.despawnUnitCount do
			Tmp.v1:rnd(Mathf.random(self.despawnUnitRadius))
			local u = self.despawnUnit:spawn(b.team, f32(x + Tmp.v1.x), f32(y + Tmp.v1.y))
			u.rotation = if self.faceOutwards then Tmp.v1:angle() else b:rotation()
			Units.notifyUnitSpawn(u)
		end
	end
end

-- Called when the bullet reaches the end of its lifetime or is destroyed by something external.
function BulletType.despawned(self: BulletType, b: any)
	if self.despawnHit then
		self:hit(b, b.x, b.y, false)
	else
		self:createUnits(b, b.x, b.y)
	end

	self.despawnEffect:at(b.x, b.y, b:rotation(), self.hitColor)
	sound(Mathf.range(self.hitSoundPitchRange))

	Effect.shake(self.despawnShake, self.despawnShake, b)
end

-- Called when the bullet is removed for any reason. onRemoved, as StatusEffect's hook: removed is Content's
-- field (CLAUDE.md, rule 3).
function BulletType.onRemoved(self: BulletType, b: any)
	if self.trailLength > 0 and b.trail ~= nil and b.trail:size() > 0 then
		Fx.trailFade:at(b.x, b.y, self.trailWidth, self.trailColor, b.trail:copy())
	end

	if b.frags == 0 and self.fragOnDespawn and self.fragBullet ~= nil then
		self:createFrags(b, b.x, b.y)
	end
end

function BulletType.buildingDamage(_self: BulletType, b: any): number
	return f32(b.damage * b.buildingDamageMultiplier)
end

function BulletType.shieldDamage(self: BulletType, b: any): number
	return f32(b.damage * self.shieldDamageMultiplier)
end

function BulletType.draw(self: BulletType, b: any)
	self:drawTrail(b)
	self:drawParts(b)
end

function BulletType.drawTrail(self: BulletType, b: any)
	if self.trailLength > 0 and b.trail ~= nil then
		--draw below bullets
		local z = Draw.z()
		Draw.z(f32(z - f32(0.0001)))
		b.trail:draw(self.trailColor, self.trailWidth)
		Draw.z(z)
	end
end

function BulletType.drawParts(self: BulletType, b: any)
	local parts = self.parts
	if parts.size > 0 then
		local params = DrawPart.params
		params:set(b:fin(), 0, 0, 0, 0, 0, b.x, b.y, b:rotation())
		params.life = b:fin()

		for i = 1, parts.size do
			parts.items[i]:draw(params)
		end
	end
end

function BulletType.drawLight(self: BulletType, b: any)
	if self.lightOpacity <= 0 or self.lightRadius <= 0 then
		return
	end
	Drawf.light(b, self.lightRadius, self.lightColor, self.lightOpacity)
end

-- init(bullet).
local function initBullet(self: BulletType, b: any)
	if self.killShooter and is(b.owner, "HealthComp") and not b.owner.dead then
		b.owner:kill()
	end

	if self.instantDisappear then
		b.time = f32(self.lifetime + 1)
	end

	if self.spawnBullets.size > 0 then
		for _, bullet in self.spawnBullets do
			bullet:create(b, b.x, b.y, f32(b:rotation() + Mathf.range(self.spawnBulletRandomSpread)))
		end
	end
end

-- init(), the content init the loader runs, and init(bullet), the entity init: one method told apart by arity.
function BulletType.init(self: BulletType, b: any?)
	if b ~= nil then
		initBullet(self, b)
		return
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

function BulletType.update(self: BulletType, b: any)
	self:updateTrail(b)
	self:updateHoming(b)
	self:updateWeaving(b)
	self:updateTrailEffects(b)
	self:updateBulletInterval(b)
end

function BulletType.updateBulletInterval(self: BulletType, b: any)
	if self.intervalBullet ~= nil and b.time >= self.intervalDelay and b.timerField:get(2, self.bulletInterval) then
		local ang = b:rotation()
		for i = 0, self.intervalBullets - 1 do
			local a = f32(f32(ang + Mathf.range(self.intervalRandomSpread)) + self.intervalAngle)
			local offset = f32(i - f32(f32(self.intervalBullets - 1) / 2))
			self.intervalBullet:create(b, b.x, b.y, f32(a + f32(offset * self.intervalSpread)))
		end
	end
end

function BulletType.updateHoming(self: BulletType, b: any)
	if self.homingPower > f32(0.0001) and b.time >= self.homingDelay then
		local realAimX = if b.aimX < 0 then b.x else b.aimX
		local realAimY = if b.aimY < 0 then b.y else b.aimY

		local target: any
		local aimed = if b.aimTile == nil then nil else b.aimTile.build

		--home in on what the unit is aiming at
		if aimed ~= nil and aimed.team ~= b.team and self.collidesGround and not b:hasCollided(aimed.id) then
			target = aimed
		elseif self:heals() then
			--home in on allies if possible
			target = Units.closestTarget(nil, realAimX, realAimY, self.homingRange, b.team, function(e: any): boolean
				return e:checkTarget(self.collidesAir, self.collidesGround)
					and e.team ~= b.team
					and not b:hasCollided(e.id)
			end, function(t: any): boolean
				return self.collidesGround and (t.team ~= b.team or t:damaged()) and not b:hasCollided(t.id)
			end)
		else
			target = Units.closestTarget(b.team, realAimX, realAimY, self.homingRange, function(e: any): boolean
				return e ~= nil and e:checkTarget(self.collidesAir, self.collidesGround) and not b:hasCollided(e.id)
			end, function(t: any): boolean
				return t ~= nil and self.collidesGround and not b:hasCollided(t.id)
			end)
		end

		if target ~= nil then
			b.vel:setAngle(
				Angles.moveToward(b:rotation(), b:angleTo(target), f32(f32(self.homingPower * Time.delta) * 50))
			)
		end
	end

	if self.followAimSpeed > 0 and is(b.shooter, "UnitComp") then
		local angle = b:angleTo(b.shooter.aimX, b.shooter.aimY)
		b.vel:setAngle(Angles.moveToward(b.vel:angle(), angle, f32(self.followAimSpeed * Time.delta)))
	end
end

function BulletType.updateWeaving(self: BulletType, b: any)
	if self.weaveMag ~= 0 then
		local weave = f32(math.sin((b.time + math.pi * self.weaveScale / 2) / self.weaveScale))
		local side = if self.weaveRandom and Mathf.randomSeedInt(b.id, 0, 1) == 1 then -1 else 1
		b.vel:rotateRadExact(f32(f32(f32(f32(weave * self.weaveMag) * side) * Time.delta) * Mathf.degRad))
	end

	if self.rotateSpeed ~= 0 then
		b.vel:rotate(f32(self.rotateSpeed * Time.delta))
	end

	if self.circleShooter and is(b.owner, "HealthComp") and b.owner:isValid() then
		local toward = Tmp.v1:set(b.owner):sub(b)
		local outside = f32(f32(toward:len() - self.circleShooterRadius) / self.circleShooterRadiusSmooth)
		toward:rotate(f32(90 * Mathf.lerp(0, 1, f32(1 - Mathf.clamp(outside)))))
		b.vel:add(toward:limit(f32(f32(self.speed * self.circleShooterRotateSpeed) * Time.delta))):limit(self.speed)
	end
end

local function trailEffect(self: BulletType, b: any)
	if self.trailSpread > 0 then
		Tmp.v1:rnd(Mathf.random(self.trailSpread))
	else
		Tmp.v1:setZero()
	end
	self.trailEffect:at(
		f32(b.x + Tmp.v1.x),
		f32(b.y + Tmp.v1.y),
		if self.trailRotation then b:rotation() else self.trailParam,
		self.trailColor
	)
end

function BulletType.updateTrailEffects(self: BulletType, b: any)
	local canSpawn = self.trailMinVelocity <= 0 or b.vel:len2() >= f32(self.trailMinVelocity * self.trailMinVelocity)

	if self.trailChance > 0 and canSpawn then
		if Mathf.chanceDelta(self.trailChance) then
			trailEffect(self, b)
		end
	end

	if self.trailInterval > 0 and canSpawn then
		if b:timer(0, self.trailInterval) then
			trailEffect(self, b)
		end
	end
end

function BulletType.updateTrail(self: BulletType, b: any)
	if not Vars.headless and self.trailLength > 0 then
		if b.trail == nil then
			b.trail = Trail.new(self.trailLength)
		end
		b.trail.length = self.trailLength
		local wave = if self.trailSinMag > 0 then Mathf.absin(Time.time, self.trailSinScl, self.trailSinMag) else 0
		b.trail:update(b.x, b.y, f32(self.trailInterp(b:fin()) * f32(1 + wave)))
	end
end

function BulletType.getContentType(_self: BulletType): any
	return ContentType.bullet
end

-- Every upstream create(...) form. They are told apart by how many arguments a call passes and by whether the second or
-- third is a team, so a call passes what Java's does, a trailing nil included:
--   (owner, x, y, angle)
--   (owner, team, x, y, angle, velocityScl?, lifetimeScl?, mover?)
--   (parent, x, y, angle, velocityScl?, lifeScale?), where parent is a bullet
--   (owner, team, x, y, angle, damage, velocityScl, lifetimeScl, data, mover?, and aimX, aimY)
--   (owner, shooter, team, x, y, angle, damage, velocityScl, lifetimeScl, data, mover, aimX, aimY, target?)
-- Each ends in the last form, createFull, which is the one a subclass overrides. It may return nil.
function BulletType.create(self: BulletType, ...: any): any?
	local count = select("#", ...)
	if count >= 13 then
		return self:createFull(...)
	end
	local owner, a, b, c, d, e, f, g, h, mover, aimX, aimY = ...
	if type(a) == "number" then
		if is(owner, "BulletComp") then
			local scl, life = if d == nil then 1 else d, if e == nil then 1 else e
			return self:createFull(
				owner.owner,
				owner.shooter,
				owner.team,
				a,
				b,
				c,
				-1,
				scl,
				life,
				nil,
				nil,
				-1,
				-1,
				nil
			)
		end
		return self:createFull(owner, owner, owner.team, a, b, c, -1, 1, 1, nil, nil, -1, -1, nil)
	elseif count >= 9 then
		if count < 12 then
			aimX, aimY = -1, -1
		end
		return self:createFull(owner, owner, a, b, c, d, e, f, g, h, mover, aimX, aimY, nil)
	end
	-- here e is velocityScl, f lifetimeScl and g the mover
	local scl, life = if e == nil then 1 else e, if f == nil then 1 else f
	return self:createFull(owner, owner, a, b, c, d, -1, scl, life, nil, g, -1, -1, nil)
end

function BulletType.createFull(
	self: BulletType,
	owner: any?,
	shooter: any?,
	team: any,
	x: number,
	y: number,
	angle: number,
	damage: number,
	velocityScl: number,
	lifetimeScl: number,
	data: any?,
	mover: any?,
	aimX: number,
	aimY: number,
	target: any?
): any?
	angle = f32(angle + f32(self.angleOffset + Mathf.range(self.randomAngleOffset)))

	if not Mathf.chance(self.createChance) then
		return nil
	end
	if self.ignoreSpawnAngle then
		angle = 0
	end
	if self.spawnUnit ~= nil then
		--don't spawn units clientside!
		if not Vars.net:client() then
			local spawned = self.spawnUnit:create(team)
			spawned:set(x, y)
			spawned.rotation = angle
			--immediately spawn at top speed, since it was launched
			if self.spawnUnit.missileAccelTime <= 0 then
				spawned.vel:trns(angle, self.spawnUnit.speed)
			end
			--assign unit owner
			local controller = spawned.controller
			if missileAI().instanceOf(controller) then
				if is(shooter, "UnitComp") then
					controller.shooter = shooter
				end

				if shooter ~= nil and (shooter :: any)[ControlBlock] == true then
					controller.shooter = (shooter :: any):unit()
				end
			end
			spawned:add()
			Units.notifyUnitSpawn(spawned)
		end
		--Since bullet init is never called, handle killing shooter here
		if self.killShooter and is(owner, "HealthComp") and not (owner :: any).dead then
			(owner :: any):kill()
		end

		--no bullet returned
		return nil
	end

	local bullet: any = bulletClass().create()
	bullet.type = self
	bullet.owner = owner
	bullet.shooter = if shooter == nil then owner else shooter
	bullet.team = team
	bullet.time = 0
	bullet.originX = x
	bullet.originY = y
	if not (aimX == -1 and aimY == -1) then
		bullet.aimTile = if is(target, "BuildingComp") then (target :: any).tile else Vars.world:tileWorld(aimX, aimY)
	end
	bullet.aimX = aimX
	bullet.aimY = aimY

	bullet:initVel(
		angle,
		f32(
			f32(self.speed * velocityScl)
				* (
					if self.velocityScaleRandMin ~= 1 or self.velocityScaleRandMax ~= 1
						then Mathf.random(self.velocityScaleRandMin, self.velocityScaleRandMax)
						else 1
				)
		)
	)
	bullet:set(x, y)
	bullet.lastX = x
	bullet.lastY = y
	bullet.lifetime = f32(
		f32(self.lifetime * lifetimeScl)
			* (
				if self.lifeScaleRandMin ~= 1 or self.lifeScaleRandMax ~= 1
					then Mathf.random(self.lifeScaleRandMin, self.lifeScaleRandMax)
					else 1
			)
	)
	bullet.data = data
	bullet.hitSize = self.hitSize
	bullet.mover = mover
	bullet.damage = f32((if damage < 0 then self.damage else damage) * bullet:damageMultiplier())
	bullet.buildingDamageMultiplier = self.buildingDamageMultiplier
	--reset trail
	if bullet.trail ~= nil then
		bullet.trail:clear()
	end
	bullet:add()

	if self.keepVelocity and is(owner, "VelComp") then
		local len = bullet.vel:len()
		bullet.vel:add((owner :: any).vel)

		if self.scaleKeepVelocity then
			local newLen = bullet.vel:len()
			--only reduce lifetime, never add
			if newLen > 0 then
				bullet.lifetime = f32(bullet.lifetime * Num.min(1, f32(len / newLen)))
			end
		end
	end
	return bullet
end

-- Call.createBullet(this, ...): the server runs createBullet itself. Sending it is transport.
function BulletType.createNet(
	self: BulletType,
	team: any,
	x: number,
	y: number,
	angle: number,
	damage: number,
	velocityScl: number,
	lifetimeScl: number
)
	BulletType.createBullet(self, team, x, y, angle, damage, velocityScl, lifetimeScl)
end

function BulletType.createBullet(
	type_: any,
	team: any,
	x: number,
	y: number,
	angle: number,
	damage: number,
	velocityScl: number,
	lifetimeScl: number
)
	if type_ == nil then
		return
	end
	local bullet = type_:create(nil, team, x, y, angle, damage, velocityScl, lifetimeScl, nil)
	Events.fire(bulletCreateEvent:set(bullet))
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
