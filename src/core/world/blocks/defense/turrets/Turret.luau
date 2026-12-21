--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/Turret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, setStats, limitRange and the drawer; no building or drawing.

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
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: TurretBuild, upstream's inner class, and its abstract AmmoEntry come
--     with the buildings, and placeEnded turns a placed turret to its tile's rotation
--     through it.
--   - The drawer: load, icons, drawPlanRegion and getRegionsToOutline delegate to it and
--     error where it errors (the atlas, rendering), as GenericCrafter's do.
--   - UI: setBars' heat bar is stored under its name, its contents error,
--     as every bar's do. Rendering: drawPlace's minimum-range ring, past BaseTurret's.
--   - The sounds are nil, as every block's are.
local BaseTurret = require("./BaseTurret")
local Block = require("../../../Block")
local DrawTurret = require("../../../draw/DrawTurret")
local Fx = require("../../../../content/Fx")
local Num = require("../../../../java/Num")
local Pal = require("../../../../graphics/Pal")
local ReloadTurret = require("./ReloadTurret")
local ShootPattern = require("../../../../entities/pattern/ShootPattern")
local Stat = require("../../../meta/Stat")
local StatUnit = require("../../../meta/StatUnit")
local UnitSorts = require("../../../../entities/UnitSorts")
local Vars = require("../../../../Vars")

local f32 = Num.f32

local Turret = setmetatable({}, ReloadTurret)
Turret.__index = Turret

export type Turret = any

-- After being logic-controlled and this much time passes, the turret resumes normal AI.
Turret.logicControlCooldown = 60 * 2

local function notPorted(what: string): never
	error(`Turret: not yet ported ({what})`, 3)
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

	self.heatColor = Pal.turretHeat
	-- Optional overrides for every shot's effects.
	self.shootEffect = nil
	self.smokeEffect = nil
	self.ammoUseEffect = Fx.none
	self.shootSound = nil -- Sounds.shootDuo (sounds aren't ported)
	self.shootSoundVolume = 1
	self.chargeSound = nil -- Sounds.none (sounds aren't ported)
	self.loopSound = nil -- Sounds.none (sounds aren't ported)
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
		self:addBar("heat", function(_entity: any): any
			return notPorted("UI")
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
		notPorted("rendering")
	end
end

function Turret.rotatedOutput(_self: Turret, _x: number, _y: number): boolean
	return false
end

function Turret.placeEnded(_self: Turret, _tile: any, _builder: any, _rotation: number, _config: any)
	notPorted("buildings")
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
