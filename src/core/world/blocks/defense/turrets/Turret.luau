--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/Turret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- The turret most turrets extend: it tracks a target in range, turns toward it, warms up,
-- reloads and fires its shoot pattern with whatever ammo its subclass keeps.
--
-- The translation:
--   - unitSort (a Sortf), unitFilter and buildingFilter (Boolfs) are Luau functions;
--     buildingFilter reads this turret's targetUnderBlocks as upstream's lambda reads the
--     field.
--   - The subclasses' limitRange(margin) and limitRange() overloads keep the name in their
--     own modules and call this limitRange(bullet, margin) or write lifetimes as upstream
--     does; Java picks between them by argument types, a Luau caller by the class it holds.
--   - In the building, the fields that share a method's name are unitField and
--     isShootingField, and rotationField is BaseTurretBuild's.
--   - The unit is UnitTypes.block's. Upstream makes it with the building. Here that takes the unit's id and random
--     numbers (unitId), and ownUnit makes the rest, 2.7 KB, when the turret first has a target or somebody asks for
--     its unit: most turrets of a large base never do. unitField is nil until then, and nobody controls such a turret.
--     unit.controller() instanceof Player is unit:isPlayer().
local AimRest = require("./AimRest")
local BaseTurret = require("./BaseTurret")
local Angles = require("../../../../arc/math/Angles")
local Bar = require("../../../../ui/Bar")
local Core: any = require("../../../../arc/Core")
local Block = require("../../../Block")
local BlockStatus = require("../../../meta/BlockStatus")
local Building: any = require("../../../../entities/Building")
local ConsumeLiquidBase = require("../../../consumers/ConsumeLiquidBase")
local ConsumeLiquids = require("../../../consumers/ConsumeLiquids")
local ConsumeLiquidsDynamic = require("../../../consumers/ConsumeLiquidsDynamic")
local ControlBlock = require("../../ControlBlock")
local Drawf = require("../../../../graphics/Drawf")
local DrawTurret = require("../../../draw/DrawTurret")
local Effect: any = require("../../../../entities/Effect")
local EntityGroup = require("../../../../entities/EntityGroup")
local EventType = require("../../../../game/EventType")
local Events = require("../../../../arc/Events")
local Fx = require("../../../../content/Fx")
local Idle = require("../../../../entities/Idle")
local LAccess = require("../../../../logic/LAccess")
local Marks = require("../../../../entities/Marks")
local Mathf = require("../../../../arc/math/Mathf")
local Num = require("../../../../java/Num")
local Pal = require("../../../../graphics/Pal")
local ReloadTurret = require("./ReloadTurret")
local Seq = require("../../../../arc/struct/Seq")
local ShootPattern = require("../../../../entities/pattern/ShootPattern")
local Sized = require("../../../../entities/Sized")
local SoundLoop = require("../../../../audio/SoundLoop")
local Sounds = require("../../../../gen/Sounds")
local Stat = require("../../../meta/Stat")
local StatUnit = require("../../../meta/StatUnit")
local Team = require("../../../../game/Team")
local Time = require("../../../../arc/util/Time")
local Tmp = require("../../../../arc/util/Tmp")
local UnitSorts = require("../../../../entities/UnitSorts")
local Vars = require("../../../../Vars")
local Vec2 = require("../../../../arc/math/geom/Vec2")
local World = require("../../../../core/World")
local Zones = require("../../../../entities/Zones")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local Trigger = EventType.Trigger

local Turret = setmetatable({}, ReloadTurret)
Turret.__index = Turret

export type Turret = any

-- After being logic-controlled and this much time passes, the turret resumes normal AI.
Turret.logicControlCooldown = 60 * 2

local unitsModule: any = nil
-- These modules use the turrets, or are other lanes' still, so they are required on first use.
local function units(): any
	if unitsModule == nil then
		unitsModule = (require :: any)("../../../../entities/Units")
	end
	return unitsModule
end

local function predict(): any
	return (require :: any)("../../../../entities/Predict")
end

local function unitTypes(): any
	return (require :: any)("../../../../content/UnitTypes")
end

-- Java's instanceof one of the generated interfaces.
local function has(x: any, component: string): boolean
	return type(x) == "table" and x.components ~= nil and x.components[component] == true
end

function Turret.construct(self: Turret, name: string)
	ReloadTurret.construct(self, name)
	self.timerTarget = self.timers
	self.timers += 1
	-- Ticks between attempts at finding a target.
	self.targetInterval = 20
	-- The target interval with a valid target already held; -1 keeps targetInterval.
	self.newTargetInterval = f32(-1)

	-- The most ammo units held, and how many one shot spends.
	self.maxAmmo = 30
	self.ammoPerShot = 1
	-- Ammo is spent once per shot, however many bullets it makes.
	self.consumeAmmoOnce = true
	-- The least input heat firing takes, and the efficiency heat can reach.
	self.heatRequirement = f32(-1)
	self.maxHeatEfficiency = 3

	-- Bullet angle randomness in degrees, and the random parts of a bullet's speed and life.
	self.inaccuracy = 0
	self.velocityRnd = 0
	self.extraVelocity = 0
	self.lifeRnd = 0
	self.extraLife = 0
	self.scaleLifetimeOffset = 0
	-- The widest angle in degrees from the target at which it still fires.
	self.shootCone = 8
	-- Where bullets leave from; init gives an unset shootY the front edge.
	self.shootX = 0
	self.shootY = -math.huge
	self.xRand = 0
	-- A ring is drawn for minRange too.
	self.drawMinRange = false
	-- Locks on within this range without firing; init raises it to at least the range.
	self.trackingRange = 0
	-- The least bullet range, for artillery.
	self.minRange = 0
	self.minWarmup = 0
	-- A moving target is led by the pattern's first shot delay.
	self.accurateDelay = true
	self.moveWhileCharging = true
	self.reloadWhileCharging = true
	-- How long warmup holds once firing stops.
	self.warmupMaintainTime = 0
	self.shoot = ShootPattern.new()

	self.targetAir = true
	self.targetGround = true
	self.targetBlocks = true
	-- Friendly blocks, to heal them.
	self.targetHealing = false
	self.playerControllable = true
	-- The stats show ammo multipliers.
	self.displayAmmoMultiplier = true
	-- Blocks under bullets, like conveyors, are targeted.
	self.targetUnderBlocks = true
	-- Fires whenever it has ammo, targets or not.
	self.alwaysShooting = false
	self.predictTarget = true
	self.unitSort = UnitSorts.closest
	self.unitFilter = function(_u: any): boolean
		return true
	end
	self.buildingFilter = function(b: any): boolean
		return self.targetUnderBlocks or not b.block.underBullets
	end
	-- Not upstream's: whether buildingFilter is still that one, which goes by a building's block alone (findEnemy).
	self.ownFilter = self.buildingFilter

	self.heatColor = Pal.turretHeat
	-- Optional overrides for every shot's effects.
	self.shootEffect = nil
	self.smokeEffect = nil
	self.ammoUseEffect = Fx.none
	self.shootSound = Sounds.shootDuo
	self.shootSoundVolume = 1
	self.chargeSound = Sounds.none
	self.loopSound = Sounds.none
	self.loopSoundVolume = f32(0.5)
	self.soundPitchMin = f32(0.9)
	self.soundPitchMax = f32(1.1)
	-- How far behind the barrel spent ammo ejects.
	self.ammoEjectBack = 1
	self.shootWarmupSpeed = f32(0.1)
	self.linearWarmup = false
	-- The visual kick per shot, its extra counters, settle time and curve.
	self.recoil = 1
	self.recoils = -1
	self.recoilTime = f32(-1)
	self.recoilPow = f32(1.8)
	self.cooldownTime = 20
	self.elevation = f32(-1)
	self.shake = 0

	self.drawer = DrawTurret.new()

	self.liquidCapacity = 20
	self.outlinedIcon = 1
	self.drawLiquidLight = false
	self.sync = true
	self.rotate = true
	self.quickRotate = false
	self.drawArrow = false
	self.ignoreLineRotation = true
	self.rotateDrawEditor = false
	self.visualRotationOffset = f32(-90)
	self.regionRotated1 = 1
	self.regionRotated2 = 2
end

function Turret.new(name: string): Turret
	local self = setmetatable({}, Turret)
	Turret.construct(self, name)
	return self
end

function Turret.outputsItems(_self: Turret): boolean
	return false
end

function Turret.setStats(self: Turret)
	ReloadTurret.setStats(self)

	self.stats:add(Stat.inaccuracy, Num.toInt(self.inaccuracy), StatUnit.degrees)
	self.stats:add(
		Stat.reload,
		f32(
			f32(60 / f32(self.reload + (if not self.reloadWhileCharging then self.shoot.firstShotDelay else 0)))
				* self.shoot.shots
		),
		StatUnit.perSecond
	)
	self.stats:add(Stat.targetsAir, self.targetAir)
	self.stats:add(Stat.targetsGround, self.targetGround)
	if self.ammoPerShot ~= 1 then
		self.stats:add(Stat.ammoUse, self.ammoPerShot, StatUnit.perShot)
	end
	if self.heatRequirement > 0 then
		self.stats:add(Stat.input, self.heatRequirement, StatUnit.heatUnits)
	end
	if self.heatRequirement > 0 and self.maxHeatEfficiency > 0 then
		self.stats:add(Stat.maxEfficiency, Num.toInt(f32(self.maxHeatEfficiency * 100)), StatUnit.percent)
	end
end

function Turret.setBars(self: Turret)
	BaseTurret.setBars(self)

	if self.heatRequirement > 0 then
		self:addBar("heat", function(entity: any): any
			return Bar.new(function(): string
				local efficiency = Num.min(f32(entity.heatReq / self.heatRequirement), self.maxHeatEfficiency)
				return Core.bundle:format(
					"bar.heatpercent",
					{ Num.toInt(entity.heatReq), Num.toInt(f32(efficiency * 100)) }
				)
			end, function(): any
				return Pal.lightOrange
			end, function(): number
				return f32(entity.heatReq / self.heatRequirement)
			end)
		end)
	end
end

function Turret.init(self: Turret)
	if self.shootY == -math.huge then
		self.shootY = f32(self.size * Vars.tilesize / 2)
	end
	if self.elevation < 0 then
		self.elevation = f32(self.size / 2)
	end
	if self.recoilTime < 0 then
		self.recoilTime = self.reload
	end
	if self.cooldownTime < 0 then
		self.cooldownTime = self.reload
	end
	if self.newTargetInterval <= 0 then
		self.newTargetInterval = self.targetInterval
	end

	if not self.targetGround then
		self.disableOverlapCheck = true
	end

	BaseTurret.init(self)
	self.trackingRange = Num.max(self.range, self.trackingRange)
end

function Turret.load(self: Turret)
	Block.load(self)

	self.drawer:load(self)
end

function Turret.drawPlanRegion(self: Turret, plan: any, list: any)
	self.drawer:drawPlanBlock(self, plan, list)
end

function Turret.icons(self: Turret): { any }
	return self.drawer:finalIcons(self)
end

function Turret.getRegionsToOutline(self: Turret, out: any)
	self.drawer:getRegionsToOutline(self, out)
end

-- Trims a bullet's life so it dies at this turret's range (the bullet's own range change
-- and margins counted in); drag isn't handled, as upstream's comment says.
function Turret.limitRange(self: Turret, bullet: any, margin: number)
	local realRange = f32(bullet.rangeChange + self.range)
	bullet.lifetime = f32(f32(f32(f32(realRange + margin) + bullet.extraRangeMargin) + 10) / bullet.speed)
end

function Turret.drawPlace(self: Turret, x: number, y: number, rotation: number, valid: boolean)
	BaseTurret.drawPlace(self, x, y, rotation, valid)

	if self.drawMinRange then
		Drawf.dashCircle(x * Vars.tilesize + self.offset, y * Vars.tilesize + self.offset, self.minRange, Pal.placing)
	end
end

function Turret.rotatedOutput(_self: Turret, _x: number, _y: number): boolean
	return false
end

function Turret.placeEnded(self: Turret, tile: any, builder: any, rotation: number, config: any)
	ReloadTurret.placeEnded(self, tile, builder, rotation, config)
	if self.rotate and Building.instanceOf(tile.build, Turret.TurretBuild) then
		tile.build.rotationField = tile.build:rotdeg()
	end
end

-- Upstream's abstract static class AmmoEntry: how much of one ammo a turret holds. A subclass gives type(), its bullet.
local AmmoEntry: any = {}
AmmoEntry.__index = AmmoEntry
Turret.AmmoEntry = AmmoEntry

function AmmoEntry.construct(self: any)
	self.amount = 0
end

function AmmoEntry.type(_self: any): any
	error("AmmoEntry.type is abstract")
end

-- Upstream's static class BulletEntry: a bullet a continuous turret keeps in front of its barrel.
local BulletEntry: any = {}
BulletEntry.__index = BulletEntry
Turret.BulletEntry = BulletEntry

function BulletEntry.new(bullet: any, x: number, y: number, rotation: number, life: number): any
	return setmetatable({ bullet = bullet, x = x, y = y, rotation = rotation, life = life }, BulletEntry)
end

-- Upstream's inner class TurretBuild (ControlBlock).
local ReloadTurretBuild: any = ReloadTurret.ReloadTurretBuild
local TurretBuild: any = setmetatable({}, ReloadTurretBuild)
TurretBuild.__index = TurretBuild
Turret.TurretBuild = TurretBuild
Turret.buildClass = TurretBuild
TurretBuild[ControlBlock :: any] = true
TurretBuild.shouldAutoTarget = ControlBlock.shouldAutoTarget

-- What making a turret's unit takes from the world, with the building: an id, which this returns, and random numbers for its
-- resupplyTime (UnitComp) and its controller's timers (AIController.resetTimers). Only the update of a unit reads those three, and
-- this one is never updated. And its team has its rules from then on, if a computer plays it: they are looked up for the unit's
-- controller (UnitType.controller), and a team whose rules were looked up is in those that are saved and sent.
local function reserveUnit(): number
	if Team.derelict:isAI() then
		Team.derelict:rules()
	end
	local id = EntityGroup.nextId()
	Mathf.random(10)
	Mathf.random(40)
	Mathf.random(60)
	return id
end

function TurretBuild.construct(self: any, block: any)
	ReloadTurretBuild.construct(self, block)
	--TODO storing these as instance variables is horrible design
	-- Turret sprite offset, based on recoil. Updated every frame.
	self.recoilOffset = Vec2.new()

	self.ammo = Seq.new()
	self.totalAmmo = 0
	self.curRecoil = 0
	self.heat = 0
	self.logicControlTime = -1
	self.curRecoils = nil
	self.shootWarmup = 0
	self.charge = 0
	self.warmupHold = 0
	self.totalShots = 0
	self.barrelCounter = 0
	self.logicShooting = false
	self.target = nil
	-- the unit that it follows, or false (Marks.luau)
	self.follows = false
	-- whether it was turned all the way after it, as it began to rest (AimRest.luau)
	self.onto = false
	self.targetPos = Vec2.new()
	self.unitField = nil
	self.unitId = reserveUnit()
	-- where the last update would have turned it
	self.unitRotation = 0
	self.wasShooting = false
	self.isShootingField = false
	self.queuedBullets = 0

	self.heatReq = 0
	self.sideHeat = { 0, 0, 0, 0 }

	self.soundLoop = if block.loopSound == Sounds.none
		then nil
		else SoundLoop.new(block.loopSound, block.loopSoundVolume)

	self.lastRangeChange = 0
end

function TurretBuild.remove(self: any)
	Marks.leave(self)
	ReloadTurretBuild.remove(self)
	if self.soundLoop ~= nil then
		self.soundLoop:stop()
	end
end

function TurretBuild.onDestroyed(self: any)
	ReloadTurretBuild.onDestroyed(self)
	if self.soundLoop ~= nil then
		self.soundLoop:stop()
	end
end

function TurretBuild.getAmmoContent(_self: any): any
	return nil
end

-- Ammo as a fraction of capacity; used for direct turret control HUD.
function TurretBuild.getAmmoFraction(_self: any): number
	return 1
end

function TurretBuild.estimateDps(self: any): number
	Idle.settled(self)
	if not self:hasAmmo() then
		return 0
	end
	local block, ammo = self.block, self:peekAmmo()
	local rate = f32(f32(block.shoot.shots / block.reload) * 60)
	local dps = f32(rate * (if ammo == nil then 0 else ammo:estimateDPS()))
	return f32(f32(dps * self.potentialEfficiency) * self.timeScale)
end

function TurretBuild.minRange(self: any): number
	local ammo = self:peekAmmo()
	if ammo ~= nil then
		return f32(self.block.minRange + ammo.minRangeChange)
	end
	return self.block.minRange
end

function TurretBuild.range(self: any): number
	local ammo = self:peekAmmo()
	if ammo ~= nil then
		return f32(self.block.range + ammo.rangeChange)
	end
	return self.block.range
end

function TurretBuild.trackingRange(self: any): number
	return f32(f32(self:range() + self.block.trackingRange) - self.block.range)
end

function TurretBuild.warmup(self: any): number
	return self.shootWarmup
end

function TurretBuild.drawrot(self: any): number
	return f32(self.rotationField - 90)
end

function TurretBuild.shouldConsume(self: any): boolean
	return self.isShootingField or self.reloadCounter < self.block.reload
end

function TurretBuild.status(self: any): any
	if self.enabled and not self:hasAmmo() then
		return BlockStatus.noInput
	end

	return ReloadTurretBuild.status(self)
end

function TurretBuild.canControl(self: any): boolean
	return self.block.playerControllable
end

function TurretBuild.control(self: any, access: any, p1: number, p2: number?, p3: number?, p4: number?)
	Idle.wake(self)
	if access == LAccess.shoot and not self:controlled() then
		self.targetPos:set(World.unconv(f32(p1)), World.unconv(f32(p2 :: number)))
		self.logicControlTime = Turret.logicControlCooldown
		self.logicShooting = not Mathf.zero(p3 :: number)
	end

	ReloadTurretBuild.control(self, access, p1, p2, p3, p4)
end

function TurretBuild.controlObject(self: any, access: any, p1: any, p2: number?, p3: number?, p4: number?)
	Idle.wake(self)
	if access == LAccess.shootp and not self:controlled() then
		self.logicControlTime = Turret.logicControlCooldown
		self.logicShooting = not Mathf.zero(p2 :: number)

		if has(p1, "PosComp") then
			self:targetPosition(p1)
		end
	end

	ReloadTurretBuild.controlObject(self, access, p1, p2, p3, p4)
end

function TurretBuild.sense(self: any, sensor: any): number
	Idle.settled(self)
	if sensor == LAccess.ammo then
		return self.totalAmmo
	elseif sensor == LAccess.ammoCapacity then
		return self.block.maxAmmo
	elseif sensor == LAccess.rotation then
		return self.rotationField
	elseif sensor == LAccess.shootX then
		return World.conv(self.targetPos.x)
	elseif sensor == LAccess.shootY then
		return World.conv(self.targetPos.y)
	elseif sensor == LAccess.shooting then
		return if self.isShootingField then 1 else 0
	elseif sensor == LAccess.progress then
		return self:progress()
	end
	return ReloadTurretBuild.sense(self, sensor)
end

function TurretBuild.fogRadius(self: any): number
	local block = self.block
	local change = if self:hasAmmo() then self:peekAmmo().rangeChange else 0
	return f32(f32(f32(block.range + change) / Vars.tilesize) * block.fogRadiusMultiplier)
end

function TurretBuild.progress(self: any): number
	return Mathf.clamp(f32(self.reloadCounter / self.block.reload))
end

function TurretBuild.isShooting(self: any): boolean
	return self.isShootingField
end

-- Its unit, which this makes if it isn't there yet: as it would be if it had been there, and without a trace in the world.
function TurretBuild.ownUnit(self: any): any
	local unit = self.unitField
	if unit == nil then
		local rand, lastId = Mathf.rand, EntityGroup.lastId
		local teams, id = Vars.state.rules.teams.values, Team.derelict.id + 1
		local rules = teams[id]
		local seed0hi, seed0lo = rand:getState(0)
		local seed1hi, seed1lo = rand:getState(1)
		unit = unitTypes().block:create(Team.derelict)
		rand:setState(seed0hi, seed0lo, seed1hi, seed1lo)
		EntityGroup.lastId = lastId
		teams[id] = rules
		unit.id = self.unitId
		unit:setTile(self)
		unit.rotation = self.unitRotation
		unit:setTeam(self.team)
		self.unitField = unit
	end
	return unit
end

function TurretBuild.unit(self: any): any
	Idle.settled(self)
	local unit = self:ownUnit()
	--make sure stats are correct
	unit:setTile(self)
	unit:setTeam(self.team)
	return unit
end

function TurretBuild.controlled(self: any): boolean
	local unit = self.unitField
	return unit ~= nil and unit:isPlayer()
end
TurretBuild.isControlled = TurretBuild.controlled

function TurretBuild.logicControlled(self: any): boolean
	return self.logicControlTime > 0
end

function TurretBuild.isActive(self: any): boolean
	return (self.target ~= nil or self.wasShooting) and self.enabled and self.activationTimer <= 0
end

-- `ammo` is what peekAmmo says, from one who has just asked it and hasAmmo.
function TurretBuild.targetPosition(self: any, pos: any, ammo: any?)
	if pos == nil or (ammo == nil and not self:hasAmmo()) then
		return
	end
	local block = self.block
	local bullet = if ammo ~= nil then ammo else self:peekAmmo()

	local offset = Tmp.v1:setZero()

	--when delay is accurate, assume unit has moved by chargeTime already
	if block.accurateDelay and not block.moveWhileCharging and has(pos, "HitboxComp") then
		offset:set(pos.deltaX, pos.deltaY):scl(f32(block.shoot.firstShotDelay / Time.delta))
	end

	if block.predictTarget and bullet.speed >= f32(0.01) then
		self.targetPos:set(predict().intercept(self, pos, offset.x, offset.y, bullet.speed))
	else
		self.targetPos:set(pos)
	end

	if self.targetPos:isZero() then
		self.targetPos:set(pos)
	end
end

function TurretBuild.draw(self: any)
	self.block.drawer:draw(self)
end

function TurretBuild.drawSelect(self: any)
	ReloadTurretBuild.drawSelect(self)

	if self.block.drawMinRange then
		Drawf.dashCircle(self.x, self.y, self:minRange(), self.team.color)
	end
end

function TurretBuild.updateTile(self: any)
	local block, unit = self.block, self.unitField
	-- Upstream asks again further down. Until then only logic can let go of it, or the ammo of one that heals change.
	local valid, validates = self:validateTarget(), self.logicControlTime > 0 or block.targetHealing
	if not valid then
		self.target = nil
	end
	-- whether a player controls it, which nothing here changes
	local player = unit ~= nil and unit:isPlayer()
	self.isShootingField = block.alwaysShooting
		or (
			if player then unit.isShooting elseif self:logicControlled() then self.logicShooting else self.target ~= nil
		)

	if player then --there's no reason to update this when a player isn't controlling it
		unit.ammo = self:getAmmoFraction()
	end

	if self.soundLoop ~= nil then
		self.soundLoop:update(self.x, self.y, self:shouldActiveSound(), self:activeSoundVolume())
	end

	local warmupTarget = if (self.isShootingField and self:canConsume()) or self:charging() then 1 else 0
	if warmupTarget > 0 and not player then
		self.warmupHold = 1
	end
	if self.warmupHold > 0 then
		self.warmupHold = f32(self.warmupHold - f32(Time.delta / block.warmupMaintainTime))
		warmupTarget = 1
	end

	local warmupSpeed = f32(block.shootWarmupSpeed * (if warmupTarget > 0 then self.efficiency else 1))
	if block.linearWarmup then
		self.shootWarmup = Mathf.approachDelta(self.shootWarmup, warmupTarget, warmupSpeed)
	elseif warmupTarget > 0 or self.shootWarmup ~= 0 then --from 0 to 0 is 0
		self.shootWarmup = Mathf.lerpDelta(self.shootWarmup, warmupTarget, warmupSpeed)
	end

	self.wasShooting = false

	if self.curRecoil ~= 0 then --from 0 to 0 is 0, here and for the heat
		self.curRecoil = Mathf.approachDelta(self.curRecoil, 0, f32(1 / block.recoilTime))
	end
	if block.recoils > 0 then
		if self.curRecoils == nil then
			self.curRecoils = table.create(block.recoils, 0)
		end
		for i = 1, block.recoils do
			self.curRecoils[i] = Mathf.approachDelta(self.curRecoils[i], 0, f32(1 / block.recoilTime))
		end
	end
	if self.heat ~= 0 then
		self.heat = Mathf.approachDelta(self.heat, 0, f32(1 / block.cooldownTime))
	end
	self.charge = if self:charging()
		then Mathf.approachDelta(self.charge, 1, f32(1 / block.shoot.firstShotDelay))
		else 0

	if unit ~= nil then
		unit:setTile(self)
		unit.rotation = self.rotationField
		if unit.team ~= self.team then
			unit:setTeam(self.team)
		end
	else
		self.unitRotation = self.rotationField
	end
	self.recoilOffset:trns(self.rotationField, f32(-Mathf.pow(self.curRecoil, block.recoilPow) * block.recoil))

	if self.logicControlTime > 0 then
		self.logicControlTime = f32(self.logicControlTime - Time.delta)
	end

	if block.heatRequirement > 0 then
		self.heatReq = self:calculateHeat(self.sideHeat)
	end

	if block.rotate then
		--sync underlying rotation; 0-3 rotation is a shadowed field
		self.rotation = Mathf.modInt(Mathf.round(f32(self.rotationField / 90)), 4)
	end

	-- What hasAmmo and peekAmmo say, if that is known already. Upstream asks each time.
	local loaded: boolean?, ammo: any = self:handleReload()

	if Vars.state.rules.fog then
		local newRange = if self:hasAmmo() then self:peekAmmo().rangeChange else 0
		if newRange ~= self.lastRangeChange then
			self.lastRangeChange = newRange
			Vars.fogControl:forceUpdate(self.team, self)
		end
	end

	if self.activationTimer > 0 then
		self.activationTimer = f32(self.activationTimer - Time.delta)
		return
	end

	if loaded == nil then
		loaded = self:hasAmmo()
	end
	if loaded then
		if self.reloadCounter ~= self.reloadCounter then
			self.reloadCounter = 0
		end

		if
			self:timer(block.timerTarget, if self.target ~= nil then block.newTargetInterval else block.targetInterval)
		then
			self:findTarget()
			validates = true
		end

		if validates then
			valid = self:validateTarget()
		end
		if valid then
			if unit == nil then --it aims from here on
				unit = self:ownUnit()
			end
			local canShoot

			if player then --player behavior
				self.targetPos:set(unit.aimX, unit.aimY)
				canShoot = unit.isShooting
			elseif self.logicControlTime > 0 then --logic behavior
				canShoot = self.logicShooting
			else --default AI behavior
				local target = self.target
				if ammo == nil then
					ammo = self:peekAmmo()
				end
				self:targetPosition(target, ammo)

				if self.rotationField ~= self.rotationField then
					self.rotationField = 0
				end
				local size = if target.hitSize ~= nil then f32(Sized.hitSize(target) / f32(1.9)) else 0
				canShoot = self:within(target, f32(self:range() + size))
			end

			if not player then
				unit.aimX = self.targetPos.x
				unit.aimY = self.targetPos.y
			end

			local targetRot = self:angleTo(self.targetPos)

			if self:shouldTurn() then
				self:turnToTarget(targetRot)
			end

			if
				not block.alwaysShooting
				and Angles.angleDist(self.rotationField, targetRot) < block.shootCone
				and canShoot
			then
				self.wasShooting = true
				self:updateShooting()
			end
		else
			self.target = nil
		end

		if block.alwaysShooting then
			self.wasShooting = true
			self:updateShooting()
		end
		AimRest.after(self, TurretBuild)
	end
end

-- Whether the update leaves the reload as it is, if there is no target.
function TurretBuild.reloadRests(self: any): boolean
	return self.reloadCounter >= self.block.reload or (self.efficiency == 0 and self:baseReloadSpeed() == 0)
end

function TurretBuild.idleFor(self: any): number
	local block = self.block
	if
		self.target ~= nil
		or self.isShootingField
		or self.wasShooting
		or self.logicControlTime > 0
		or self.activationTimer > 0
		or self.warmupHold > 0
		or self.curRecoil ~= 0
		or self.heat ~= 0
		or self.charge ~= 0
		or self.queuedBullets ~= 0
		-- the sound stops at a hundredth
		or self.shootWarmup > (if block.linearWarmup then 0 else f32(0.005))
		or (self.soundLoop ~= nil and self.soundLoop.id >= 0)
		or block.alwaysShooting
		or block.targetHealing
		or block.heatRequirement > 0
		or not self:reloadRests()
		or self:controlled()
	then
		return 0
	end
	if block.recoils > 0 then
		for i = 1, block.recoils do
			if self.curRecoils == nil or self.curRecoils[i] ~= 0 then
				return 0
			end
		end
	end
	local looks = math.huge
	if self:hasAmmo() then
		local range = math.max(self:range(), self:trackingRange())
		if
			not Zones.quiet(self, Zones.UNIT, range)
			or (
				block.targetGround
				and block.targetBlocks
				and not Zones.quiet(self, Zones.BUILDING, range, Vars.state.rules.coreCapture)
			)
		then
			-- Somebody is near. It looks for a target when its timer comes round, and until then it does nothing.
			looks = Idle.left(self, block.timerTarget, block.targetInterval)
			if looks <= 0 then
				return 0
			end
		end
	end
	return math.min(looks, Idle.steady(self, not self:shouldConsume() and self:coolOnly()))
end

-- By a block's nonOptionalConsumers, which are others when they change: whether one of them takes a liquid.
local shootsWith: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- Whether its liquids are there to cool it, and no more: then they mean nothing to one that doesn't reload. A titan has hydrogen to shoot
-- with as well, and without it no ammo (canConsume).
function TurretBuild.coolOnly(self: any): boolean
	local coolant, needs = self.block.coolant, self.block.nonOptionalConsumers
	if coolant == nil or not coolant.optional then
		return false
	end
	local known = shootsWith[needs]
	if known == nil then
		known = false
		for _, cons in needs do
			known = known
				or ConsumeLiquidBase.instanceOf(cons)
				or ConsumeLiquids.instanceOf(cons)
				or ConsumeLiquidsDynamic.instanceOf(cons)
		end
		shootsWith[needs] = known
	end
	return not known
end

function TurretBuild.catchUp(self: any, idle: any, from: number, to: number)
	if self.target ~= nil then
		AimRest.catchUp(self, idle, from, to)
		return
	end
	local block = self.block
	if self.shootWarmup ~= 0 then
		self.shootWarmup = Idle.lerps(idle, self.shootWarmup, 0, f32(block.shootWarmupSpeed), from, to)
	end
	if self:hasAmmo() then
		Idle.timer(idle, self, block.timerTarget, block.targetInterval, from, to)
	end
	if self.liquids ~= nil and not self:coolOnly() then
		-- what is in its tank may be enough for a short tick, and not for a long one
		local now = Time.delta
		Time.delta = idle.deltas[to % Idle.KEPT + 1]
		self:updateConsumption()
		Time.delta = now
	end
end

function TurretBuild.handleLiquid(self: any, source: any, liquid: any, amount: number)
	if self.block.coolant ~= nil and self.liquids:currentAmount() <= f32(0.001) then
		Events.fire(Trigger.turretCool)
	end

	ReloadTurretBuild.handleLiquid(self, source, liquid, amount)
end

function TurretBuild.canConsume(self: any): boolean
	if self.block.heatRequirement > 0 and self.heatReq <= 0 then
		return false
	end
	-- ReloadTurretBuild's
	return self.potentialEfficiency > 0
end

function TurretBuild.validateTarget(self: any): boolean
	--no target is never valid. A turret that heals asks for its ammo first, which can change their order.
	if self.target == nil and not self.block.targetHealing then
		return self:controlled() or self:logicControlled()
	end
	return not units().invalidateTarget(
		self.target,
		if self:canHeal() then Team.derelict else self.team,
		self.x,
		self.y
	) or self:controlled() or self:logicControlled()
end

function TurretBuild.canHeal(self: any): boolean
	return self.block.targetHealing and self:hasAmmo() and self:peekAmmo().collidesTeam and self:peekAmmo():heals()
end

function TurretBuild.findEnemy(self: any, range: number): any
	local block = self.block
	local ammo = self:peekAmmo()
	local sort = if ammo.unitSort ~= UnitSorts.closest then ammo.unitSort else block.unitSort
	if block.targetAir and not block.targetGround then
		return units().bestEnemy(self.team, self.x, self.y, range, function(e: any): boolean
			return not e.dead and not e:isGrounded() and block.unitFilter(e)
		end, sort)
	else
		local buildings = block.targetGround and block.targetBlocks and (ammo == nil or ammo.targetBlocks)
		local missiles = ammo == nil or ammo.targetMissiles
		return units().bestTarget(
			self.team,
			self.x,
			self.y,
			range,
			function(e: any): boolean
				return not e.dead
					and block.unitFilter(e)
					and (e:isGrounded() or block.targetAir)
					and (not e:isGrounded() or block.targetGround)
					and (missiles or not has(e, "TimedKillComp"))
			end,
			if buildings then block.buildingFilter else UnitSorts.noBuilding,
			sort,
			if block.buildingFilter == block.ownFilter then self else nil
		)
	end
end

function TurretBuild.findTarget(self: any)
	local trackRange, range = self:trackingRange(), self:range()

	self.target = self:findEnemy(range)
	--find another target within the tracking range, but only if there's nothing else (always prioritize standard target)
	if not Mathf.equal(trackRange, range) and self.target == nil then
		self.target = self:findEnemy(trackRange)
	end

	if self.target == nil and self:canHeal() then
		self.target = units().findAllyTile(self.team, self.x, self.y, range, function(b: any): boolean
			return b:damaged() and b ~= self
		end)
	end
end

function TurretBuild.turnToTarget(self: any, targetRot: number)
	self.rotationField = Angles.moveToward(
		self.rotationField,
		targetRot,
		f32(f32(self.block.rotateSpeed * self:delta()) * self.potentialEfficiency)
	)
end

function TurretBuild.shouldTurn(self: any): boolean
	return self.block.moveWhileCharging or not self:charging()
end

function TurretBuild.updateEfficiencyMultiplier(self: any)
	local block = self.block
	if block.heatRequirement > 0 then
		local least = if self:cheating() then 1 else 0
		self.efficiency = f32(
			self.efficiency
				* Num.min(Num.max(f32(self.heatReq / block.heatRequirement), least), block.maxHeatEfficiency)
		)
	end
end

-- Consume ammo and return a type.
function TurretBuild.useAmmo(self: any): any
	if self:cheating() then
		return self:peekAmmo()
	end

	local ammoPerShot = self.block.ammoPerShot
	local entry = self.ammo:peek()
	Idle.tell(self)
	entry.amount -= ammoPerShot
	if entry.amount <= 0 then
		self.ammo:pop()
	end
	self.totalAmmo -= ammoPerShot
	self.totalAmmo = math.max(self.totalAmmo, 0)
	return entry:type()
end

-- Returns the ammo type that will be returned if useAmmo is called.
function TurretBuild.peekAmmo(self: any): any
	return if self.ammo.size == 0 then nil else self.ammo:peek():type()
end

-- Returns whether the turret has ammo.
function TurretBuild.hasAmmo(self: any): boolean
	local ammo, ammoPerShot = self.ammo, self.block.ammoPerShot
	--skip first entry if it has less than the required amount of ammo
	if ammo.size >= 2 and ammo:peek().amount < ammoPerShot then
		for i = 0, ammo.size - 1 do
			if ammo:get(i).amount >= ammoPerShot then
				ammo:swap(ammo.size - 1, i)
				break
			end
		end
	end

	--used for "side-ammo" like gas in some turrets
	if not self:canConsume() then
		return false
	end

	return ammo.size > 0 and (ammo:peek().amount >= ammoPerShot or self:cheating())
end

function TurretBuild.charging(self: any): boolean
	return self.queuedBullets > 0 and self.block.shoot.firstShotDelay > 0
end

-- What updateReload returns, if it was asked and what the turret was cooled with doesn't change it.
function TurretBuild.handleReload(self: any): (boolean?, any)
	--turret always reloads regardless of whether it's targeting something
	if (self.block.reloadWhileCharging or not self:charging()) and self.reloadCounter < self.block.reload then
		--update the two reload related methods
		local loaded, ammo = self:updateReload()
		-- One of another class may not say whether it used any: then it is asked again.
		if self:updateCooling() == false then
			return loaded, ammo
		end
	end
	return nil, nil
end

-- Returns what hasAmmo said, and then the ammo.
function TurretBuild.updateReload(self: any): (boolean?, any)
	local loaded = self:hasAmmo()
	local ammo = if loaded then self:peekAmmo() else nil
	-- ammoReloadMultiplier()
	local multiplier = if loaded then ammo.reloadMultiplier else 1
	self.reloadCounter = f32(self.reloadCounter + f32(f32(self:delta() * multiplier) * self:baseReloadSpeed()))
	return loaded, ammo
end

function TurretBuild.ammoReloadMultiplier(self: any): number
	return if self:hasAmmo() then self:peekAmmo().reloadMultiplier else 1
end

function TurretBuild.updateShooting(self: any)
	local block = self.block
	if self.reloadCounter >= block.reload and not self:charging() and self.shootWarmup >= block.minWarmup then
		local ammo = self:peekAmmo()

		self:shoot(ammo)

		self.reloadCounter = math.fmod(self.reloadCounter, block.reload)
	end
end

function TurretBuild.shoot(self: any, bulletType: any)
	local block = self.block
	local angle = f32(self.rotationField - 90)
	local bulletX = f32(self.x + Angles.trnsx(angle, block.shootX, block.shootY))
	local bulletY = f32(self.y + Angles.trnsy(angle, block.shootX, block.shootY))

	if block.shoot.firstShotDelay > 0 then
		block.chargeSound:at(bulletX, bulletY, Mathf.random(block.soundPitchMin, block.soundPitchMax))
		bulletType.chargeEffect:at(bulletX, bulletY, self.rotationField)
	end

	local pattern = if bulletType.shootPattern ~= nil then bulletType.shootPattern else block.shoot

	pattern:shoot(
		self.barrelCounter,
		function(xOffset: number, yOffset: number, shotAngle: number, delayTicks: number, mover: any)
			self.queuedBullets += 1
			local barrel = self.barrelCounter

			if delayTicks > 0 then
				Time.run(delayTicks, function()
					-- it may rest until the shot leaves
					Idle.wake(self)
					--hack: make sure the barrel is the same as what it was when the bullet was queued to fire
					local prev = self.barrelCounter
					self.barrelCounter = barrel
					self:bullet(bulletType, xOffset, yOffset, shotAngle, mover)
					self.barrelCounter = prev
				end)
			else
				self:bullet(bulletType, xOffset, yOffset, shotAngle, mover)
			end
		end,
		function()
			self.barrelCounter += 1
		end
	)

	if block.consumeAmmoOnce then
		self:useAmmo()
	end
end

function TurretBuild.bullet(
	self: any,
	bulletType: any,
	xOffset: number,
	yOffset: number,
	angleOffset: number,
	mover: any
)
	local block = self.block
	self.queuedBullets -= 1

	if self.dead or (not block.consumeAmmoOnce and not self:hasAmmo()) then
		return
	end

	local rotation = self.rotationField
	local angle = f32(rotation - 90)
	local xSpread = Mathf.range(block.xRand)
	local sideX, sideY = f32(f32(block.shootX + xOffset) + xSpread), f32(block.shootY + yOffset)
	local bulletX = f32(self.x + Angles.trnsx(angle, sideX, sideY))
	local bulletY = f32(self.y + Angles.trnsy(angle, sideX, sideY))
	local shootAngle = f32(f32(rotation + angleOffset) + Mathf.range(f32(block.inaccuracy + bulletType.inaccuracy)))

	local baseLife = f32(f32(f32(1 - block.lifeRnd) + Mathf.random(block.lifeRnd)) + block.extraLife)
	local lifeScl = baseLife
	if bulletType.scaleLife then
		local dst = Mathf.dst(bulletX, bulletY, self.targetPos.x, self.targetPos.y)
		lifeScl = Mathf.clamp(
			f32(f32(f32(baseLife + block.scaleLifetimeOffset) * dst) / bulletType.range),
			f32(self:minRange() / bulletType.range),
			f32(self:range() / bulletType.range)
		)
	end

	--TODO aimX / aimY for multi shot turrets?
	self:handleBullet(
		bulletType:create(
			self,
			self.team,
			bulletX,
			bulletY,
			shootAngle,
			-1,
			f32(f32(f32(1 - block.velocityRnd) + Mathf.random(block.velocityRnd)) + block.extraVelocity),
			lifeScl,
			nil,
			mover,
			self.targetPos.x,
			self.targetPos.y
		),
		xOffset,
		yOffset,
		f32(shootAngle - rotation)
	)

	local shootEffect = if block.shootEffect == nil then bulletType.shootEffect else block.shootEffect
	shootEffect:at(bulletX, bulletY, f32(rotation + angleOffset), bulletType.hitColor)
	local smokeEffect = if block.smokeEffect == nil then bulletType.smokeEffect else block.smokeEffect
	smokeEffect:at(bulletX, bulletY, f32(rotation + angleOffset), bulletType.hitColor)
	local shootSound = if bulletType.shootSound ~= Sounds.none then bulletType.shootSound else block.shootSound
	shootSound:at(bulletX, bulletY, Mathf.random(block.soundPitchMin, block.soundPitchMax), block.shootSoundVolume)

	block.ammoUseEffect:at(
		f32(self.x - Angles.trnsx(rotation, block.ammoEjectBack)),
		f32(self.y - Angles.trnsy(rotation, block.ammoEjectBack)),
		f32(rotation * Mathf.sign(xOffset))
	)

	if block.shake > 0 then
		Effect.shake(block.shake, block.shake, self)
	end

	self.curRecoil = 1
	if block.recoils > 0 then
		self.curRecoils[Num.imod(self.barrelCounter, block.recoils) + 1] = 1
	end
	self.heat = 1
	self.totalShots += 1

	if not block.consumeAmmoOnce then
		self:useAmmo()
	end
end

function TurretBuild.handleBullet(
	_self: any,
	_bullet: any,
	_offsetX: number,
	_offsetY: number,
	_angleOffset: number
)
end

function TurretBuild.activeSoundVolume(self: any): number
	return self.shootWarmup
end

function TurretBuild.shouldActiveSound(self: any): boolean
	return self.shootWarmup > f32(0.01) and self.block.loopSound ~= Sounds.none
end

function TurretBuild.write(self: any, write: any)
	ReloadTurretBuild.write(self, write)
	write:f(self.reloadCounter)
	write:f(self.rotationField)
end

function TurretBuild.read(self: any, read: any, revision: number)
	ReloadTurretBuild.read(self, read, revision)

	if revision >= 1 then
		self.reloadCounter = read:f()
		self.rotationField = read:f()
	end
end

function TurretBuild.version(_self: any): number
	return 1
end

function TurretBuild.readSync(self: any, read: any, revision: number)
	--maintain rotation and reload when syncing so clients don't see turrets snapping around
	local oldRot, oldReload = self.rotationField, self.reloadCounter

	self:readAll(read, revision)

	self.rotationField = oldRot
	self.reloadCounter = oldReload
end

-- Whether x is a Turret: its class, or a superclass of its class, is Turret.
function Turret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Turret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Turret
