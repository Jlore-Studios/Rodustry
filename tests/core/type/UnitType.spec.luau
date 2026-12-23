--!strict
-- Rodustry: original file (GPL-3.0).
-- UnitType and its subtypes (src/core/type/): the type data, the requirements, setStats (held to Java's
-- contentstats vectors, stats.json), and the data-only methods; every
-- path that needs the unit entity, AI, weapons, abilities, drawing, sounds or pathfinding errors.

local LAccess = require("../../../src/core/logic/LAccess")
local assert = require("../../assert")
local Core = require("../../../src/core/arc/Core") :: any
local ContentType = require("../../../src/core/ctype/ContentType")
local ControlPathfinder = require("../../../src/core/ai/ControlPathfinder")
local EntityMapping = require("../../../src/core/gen/EntityMapping")
local Env = require("../../../src/core/world/meta/Env")
local ErekirUnitType = require("../../../src/core/type/unit/ErekirUnitType")
local Fx = require("../../../src/core/content/Fx")
local GroundAI = require("../../../src/core/ai/types/GroundAI")
local ItemStack = require("../../../src/core/type/ItemStack")
local Items = require("../../../src/core/content/Items")
local MissileAI = require("../../../src/core/ai/types/MissileAI")
local MissileUnitType = require("../../../src/core/type/unit/MissileUnitType")
local NeoplasmUnitType = require("../../../src/core/type/unit/NeoplasmUnitType")
local Num = require("../../../src/core/java/Num")
local ObjectSet = require("../../../src/core/arc/struct/ObjectSet")
local Pal = require("../../../src/core/graphics/Pal")
local Pathfinder = require("../../../src/core/ai/Pathfinder")
local RegenAbility = require("../../../src/core/entities/abilities/RegenAbility")
local Seq = require("../../../src/core/arc/struct/Seq")
local StatusEffect = require("../../../src/core/type/StatusEffect")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local TankUnitType = require("../../../src/core/type/unit/TankUnitType")
local Team = require("../../../src/core/game/Team")
local DrawList = require("../../../src/view/DrawList")
local LiquidExplodeAbility = require("../../../src/core/entities/abilities/LiquidExplodeAbility")
local LiquidRegenAbility = require("../../../src/core/entities/abilities/LiquidRegenAbility")
local Liquids = require("../../../src/core/content/Liquids") :: any
local UnitType = require("../../../src/core/type/UnitType")
local Vars = require("../../../src/core/Vars")
local Weapon = require("../../../src/core/type/Weapon")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local sounds = require("../../sounds")
local statshape = require("../../statshape")

local f32 = Num.f32
local UnitEngine = UnitType.UnitEngine

-- Fresh content for the constructors that read it (mine items, immunities).
local function loadBase()
	Vars.init()
	Items.load()
	StatusEffects.load()
end

local function weapon(dps: number, killShooter: boolean): any
	return {
		dps = function()
			return dps
		end,
		bullet = { killShooter = killShooter },
	}
end

return {
	["a unit type starts with upstream's defaults"] = function()
		loadBase()
		local u = UnitType.new("dagger")
		assert.equal(u.name, "dagger")
		assert.equal(u.envRequired, 0)
		assert.equal(u.envEnabled, Env.terrestrial)
		assert.equal(u.envDisabled, Env.scorching)
		assert.equal(u.speed, f32(1.1))
		assert.equal(u.boostMultiplier, 1)
		assert.equal(u.rotateSpeed, 5)
		assert.equal(u.drag, f32(0.3))
		assert.equal(u.accel, f32(0.5))
		assert.equal(u.hitSize, 6)
		assert.equal(u.deathShake, -1)
		assert.equal(u.stepShake, -1)
		assert.equal(u.riseSpeed, f32(0.08))
		assert.equal(u.fallSpeed, f32(0.018))
		assert.equal(u.health, 200)
		assert.equal(u.armor, 0)
		assert.equal(u.range, -1)
		assert.equal(u.maxRange, -1)
		assert.equal(u.mineRange, 70)
		assert.equal(u.circleTargetRadius, 80)
		assert.equal(u.crashDamageMultiplier, 1)
		assert.equal(u.wreckHealthMultiplier, f32(0.25))
		assert.equal(u.dpsEstimate, -1)
		assert.equal(u.clipSize, -1)
		assert.equal(u.strafePenalty, f32(0.5))
		assert.equal(u.researchCostMultiplier, 50)
		assert.equal(u.groundLayer, require("../../../src/core/graphics/Layer").groundUnit)
		assert.equal(u.flyingLayer, -1)
		assert.equal(u.payloadCapacity, 8)
		assert.equal(u.buildSpeed, -1)
		assert.equal(u.aimDst, -1)
		assert.equal(u.buildBeamOffset, f32(3.8))
		assert.equal(u.mineBeamOffset, -math.huge)
		assert.equal(u.shadowElevation, -1)
		assert.equal(u.engineOffset, 5)
		assert.equal(u.engineSize, f32(2.5))
		assert.equal(u.itemOffsetY, 3)
		assert.equal(u.lightRadius, -1)
		assert.equal(u.lightOpacity, f32(0.6))
		assert.equal(u.fogRadius, -1)
		assert.equal(u.waveTrailX, 4)
		assert.equal(u.waveTrailY, -3)
		assert.equal(u.trailScl, 1)
		assert.equal(u.isEnemy, true)
		assert.equal(u.flying, false)
		assert.equal(u.wobble, true)
		assert.equal(u.targetAir, true)
		assert.equal(u.faceTarget, true)
		assert.equal(u.circleTarget, false)
		assert.equal(u.canBoost, false)
		assert.equal(u.boostWhenBuilding, true)
		assert.equal(u.logicControllable, true)
		assert.equal(u.playerControllable, true)
		assert.equal(u.allowedInPayloads, true)
		assert.equal(u.hittable, true)
		assert.equal(u.killable, true)
		assert.equal(u.targetable, true)
		assert.equal(u.vulnerableWithPayloads, false)
		assert.equal(u.physics, true)
		assert.equal(u.canDrown, true)
		assert.equal(u.useUnitCap, true)
		assert.equal(u.createWreck, true)
		assert.equal(u.createScorch, true)
		assert.equal(u.lowAltitude, false)
		assert.equal(u.allowLegStep, false)
		assert.equal(u.hovering, false)
		assert.equal(u.omniMovement, true)
		assert.equal(u.healFlash, true)
		assert.equal(u.canHeal, false)
		assert.equal(u.canAttack, true)
		assert.equal(u.hidden, false)
		assert.equal(u.internal, false)
		assert.equal(u.bounded, true)
		assert.equal(u.naval, false)
		assert.equal(u.hoverable, true)
		assert.equal(u.alwaysCreateOutline, false)
		assert.equal(u.squareShape, false)
		assert.equal(u.drawBuildBeam, true)
		assert.equal(u.drawCell, true)
		assert.equal(u.drawShields, true)
		assert.equal(u.drawBody, true)
		assert.equal(u.drawMinimap, true)
		assert.equal(u.abilities.size, 0)
		assert.equal(u.weapons.size, 0)
		assert.equal(u.immunities.size, 0)
		assert.equal(u.healColor, Pal.heal)
		assert.equal(u.lightColor, Pal.powerLight)
		assert.equal(u.shieldColor, nil)
		assert.equal(sounds.name(u.deathSound), "unset")
		assert.equal(u.deathSoundVolume, 1)
		assert.equal(u.loopSoundVolume, f32(0.5))
		assert.equal(u.stepSoundVolume, f32(0.5))
		assert.equal(u.stepSoundPitchRange, f32(0.1))
		assert.equal(u.tankMoveVolume, f32(0.5))
		assert.equal(u.fallEffect, Fx.fallSmoke)
		assert.equal(u.deathExplosionEffect, Fx.dynamicExplosion)
		assert.equal(u.treadEffect, nil)
		assert.equal(u.parts.size, 0)
		assert.equal(u.engines.size, 0)
		assert.equal(u.useEngineElevation, true)
		assert.equal(u.engineColor, nil)
		assert.equal(u.trailLength, 0)
		assert.equal(u.flowfieldPathType, -1)
		assert.equal(u.pathCost, nil)
		assert.equal(u.pathCostId, 0)
		assert.equal(u.sample, nil)
		assert.equal(u.targetFlags, {})
		assert.equal(u.allowChangeCommands, true)
		assert.equal(u.commands.size, 0)
		assert.equal(u.defaultCommand, nil)
		assert.equal(u.stances.size, 0)
		assert.equal(u.outlineColor, Pal.darkerMetal)
		assert.equal(u.outlineRadius, 3)
		assert.equal(u.itemCapacity, -1)
		assert.equal(u.ammoCapacity, 1)
		assert.equal(u.mineTier, -1)
		assert.equal(u.mineSpeed, 1)
		assert.equal(u.mineWalls, false)
		assert.equal(u.mineFloor, true)
		assert.equal(u.mineSoundVolume, f32(0.6))
		assert.equal(u.mineItems.size, 4)
		assert.equal(u.legCount, 4)
		assert.equal(u.legGroupSize, 2)
		assert.equal(u.legLength, 10)
		assert.equal(u.legSpeed, f32(0.1))
		assert.equal(u.legMaxLength, f32(1.75))
		assert.equal(u.legMinLength, 0)
		assert.equal(u.legSplashRange, 5)
		assert.equal(u.legBaseUnder, false)
		assert.equal(u.lockLegBase, false)
		assert.equal(u.legContinuousMove, false)
		assert.equal(u.flipBackLegs, true)
		assert.equal(u.emitWalkSound, true)
		assert.equal(u.mechSideSway, f32(0.54))
		assert.equal(u.mechFrontSway, f32(0.1))
		assert.equal(u.mechStride, -1)
		assert.equal(u.mechStepParticles, false)
		assert.equal(u.mechLegColor, Pal.darkMetal)
		assert.equal(u.treadRects, {})
		assert.equal(u.treadFrames, 18)
		assert.equal(u.segments, 0)
		assert.equal(u.segmentUnits, 1)
		assert.equal(u.segmentUnit, nil)
		assert.equal(u.segmentMag, 2)
		assert.equal(u.segmentScl, 4)
		assert.equal(u.segmentPhase, 5)
		assert.equal(u.segmentRotSpeed, 1)
		assert.equal(u.segmentMaxRot, 30)
		assert.equal(u.segmentSpacing, -1)
		assert.equal(u.segmentRotationRange, 80)
		assert.equal(u.crawlSlowdown, f32(0.5))
		assert.equal(u.crushDamage, 0)
		assert.equal(u.crawlSlowdownFrac, f32(0.55))
		assert.equal(u.lifetime, 300)
		assert.equal(u.homingDelay, 10)
		assert.equal(u.region, nil)
		assert.equal(u.wreckRegions, nil)
		assert.equal(u.buildTime, -1)
		assert.equal(u.totalRequirements, nil)
		assert.equal(u.selectionSize, 30)
		assert.truthy(UnitType.instanceOf(u))
		assert.truthy(not UnitType.instanceOf({}))
	end,

	["postInit tags the database by flight, then posts"] = function()
		loadBase()
		local ground = UnitType.new("dagger")
		ground:postInit()
		assert.equal(ground.databaseTag, "unit-ground")
		assert.equal(ground.databaseCategory, "unit")

		local air = UnitType.new("flare")
		air.flying = true
		air:postInit()
		assert.equal(air.databaseTag, "unit-air")

		local naval = UnitType.new("risso")
		naval.naval = true
		naval:postInit()
		assert.equal(naval.databaseTag, "unit-naval")

		local tagged = UnitType.new("scepter")
		tagged.databaseTag = "boss"
		tagged:postInit()
		assert.equal(tagged.databaseTag, "boss")
	end,

	["supportsEnv, isBanned, hasWeapons and needsBodyOutline"] = function()
		loadBase()
		local u = UnitType.new("dagger")
		assert.equal(u:supportsEnv(Env.terrestrial), true)
		assert.equal(u:supportsEnv(Env.scorching), false)
		assert.equal(u:supportsEnv(Env.space), false)
		u.envRequired = Env.terrestrial
		assert.equal(u:supportsEnv(Env.terrestrial), true)
		assert.equal(u:supportsEnv(0), false)
		assert.equal(u:isBanned(), false)
		assert.equal(u:hasWeapons(), false)
		u.weapons:add({})
		assert.equal(u:hasWeapons(), true)
		assert.equal(u:needsBodyOutline(), false)
		u.alwaysCreateOutline = true
		assert.equal(u:needsBodyOutline(), true)
		assert.equal(u:getContentType(), ContentType.unit)
		assert.equal(u:isHidden(), false)
		u.hidden = true
		assert.equal(u:isHidden(), true)
	end,

	["a type no block builds has no requirements"] = function()
		loadBase()
		local u = UnitType.new("dagger")
		assert.equal(u:getRequirements(), nil)
		assert.equal(u:getFirstRequirements(), nil)
		assert.equal(u:getRequirements(), nil)
		assert.equal(u:researchRequirements(), {})
		assert.equal(u:researchRequirements(), {})
		assert.equal(u:getTotalRequirements(), {})
		assert.equal(u:getBuildTime(), -1)

		local seen = {}
		u:getDependencies(function(d)
			table.insert(seen, d)
		end)
		assert.equal(seen, {})
	end,

	["setEnginesMirror doubles and mirrors"] = function()
		loadBase()
		local u = UnitType.new("dagger")
		u:setEnginesMirror({ UnitEngine.new(1, -5, 2.5, -90) })
		assert.equal(u.engines.size, 2)
		-- as Java's floats: 180 - 0.1f, and 180 - 200.3f + 360
		u:setEnginesMirror({ UnitEngine.new(0, 0, 1, f32(0.1)), UnitEngine.new(0, 0, 1, f32(200.3)) })
		assert.equal(u.engines:get(3).rotation, f32(180 - f32(0.1)))
		assert.equal(u.engines:get(5).rotation, f32(f32(180 - f32(200.3)) + 360))
		local base = u.engines:get(0)
		local mirror = u.engines:get(1)
		assert.equal({ base.x, base.y, base.radius, base.rotation }, { 1, -5, 2.5, -90 })
		assert.equal({ mirror.x, mirror.y, mirror.radius, mirror.rotation }, { -1, -5, 2.5, 270 })
	end,

	["a UnitEngine news, copies, and draws nothing for a unit on the ground"] = function()
		local e: any = UnitEngine.new(1, 2, 3, 4)
		assert.equal({ e.x, e.y, e.radius, e.rotation }, { 1, 2, 3, 4 })
		assert.equal(e.color, nil)
		local out: any = e:copy()
		assert.truthy(out ~= e)
		assert.equal({ out.x, out.y, out.radius, out.rotation }, { 1, 2, 3, 4 })
		local batch = Core.batch
		local list = DrawList.new(16)
		Core.batch = list :: any
		e:draw({ type = { useEngineElevation = true }, elevation = 0 })
		Core.batch = batch
		assert.equal(list.count, 0)
	end,

	["allowCommand reads the commands, and the queries read the flags"] = function()
		loadBase()
		local u = UnitType.new("dagger")
		assert.equal(u:allowCommand({}, "move"), false)
		u.commands:add("move")
		assert.equal(u:allowCommand({}, "move"), true)
		assert.equal(u:isTargetable({}, {}), true)
		assert.equal(u:isKillable({}), true)
		assert.equal(u:isHittable({}), true)
		u.targetable = false
		u.vulnerableWithPayloads = true
		-- this one carries no payloads
		assert.equal(u:isTargetable({}, {}), false)
	end,

	["update, killed and landed are empty"] = function()
		loadBase()
		local u = UnitType.new("dagger")
		u:update({})
		u:updatePayload({}, nil, nil)
		u:killed({})
		u:landed({})
	end,

	["estimateDps sums weapons and scales down suiciders"] = function()
		loadBase()
		local u = UnitType.new("dagger")
		u.weapons:add(weapon(10, false))
		u.weapons:add(weapon(5, false))
		assert.equal(u:estimateDps(), 15)
		assert.equal(u.dpsEstimate, 15)
		-- The estimate caches.
		u.weapons:add(weapon(100, false))
		assert.equal(u:estimateDps(), 15)

		local suicide = UnitType.new("crawler")
		suicide.weapons:add(weapon(30, true))
		assert.equal(suicide:estimateDps(), f32(30 / 15))
	end,

	["init wires the defaults, mirrors weapons and estimates dps"] = function()
		loadBase()
		local BulletType = require("../../../src/core/entities/bullet/BulletType")
		local u = UnitType.new("dagger")
		local w = Weapon.new()
		local b = BulletType.new(5, 9)
		b.lifetime = 30
		b:init()
		w.bullet = b
		w.reload = 65
		u.weapons:add(w)
		u:init()

		-- The mirror: a flipped copy beside the original, each side naming the other, reloads doubled.
		assert.equal(u.weapons.size, 2)
		assert.equal(u.weapons:get(0), w)
		assert.equal(w.reload, 130)
		assert.equal(w.recoilTime, 130)
		local copy = u.weapons:get(1)
		assert.equal(copy.reload, 130)
		assert.equal(copy.x, -w.x)
		assert.equal(w.otherSide, 1)
		assert.equal(copy.otherSide, 0)

		-- The data defaults upstream's init derives from hitSize 6 and a 150-range bullet.
		assert.equal(u.lightRadius, 60)
		assert.equal(u.clipSize, 66)
		assert.equal(u.range, 146)
		assert.equal(u.maxRange, 146)
		assert.equal(u.aimDst, 12)
		assert.equal(u.itemCapacity, 20)
		assert.equal(u.canAttack, true)
		assert.equal(u.canHeal, false)
		assert.equal(u.dpsEstimate, u.weapons:get(0):dps() + u.weapons:get(1):dps())
		assert.equal(b.cachedDps, 9)
		assert.equal(u.commands.size > 0, true)
		assert.equal(u.defaultCommand, u.commands:first())
		assert.equal(u.stances.size > 0, true)
		assert.truthy(u.treadEffect ~= nil, "init makes a tread effect")
		assert.equal((u.sample :: any).className, "MechUnit")
		assert.equal(u.allowLegStep, false)
	end,

	["setStats adds Java's entries"] = function()
		-- Vectors.java's contentstats: each type allocated with what setStats reads set the same way
		-- (Java's unconstructed fields are 0 and false, so each read is set here; the full case's
		-- sample is a plain unit there, a plain table here, as Payloadc isn't ported).
		local function statUnit(name: string): any
			local u = UnitType.new(name)
			u.crushDamage = 0
			u.legSplashDamage = 0
			u.legSplashRange = 0
			u.targetAir = false
			u.targetGround = false
			u.abilities = Seq.new()
			u.flying = false
			u.canBoost = false
			u.boostMultiplier = 0
			u.mineTier = 0
			u.mineSpeed = 0
			u.buildSpeed = 0
			u.sample = nil
			u.firstRequirements = nil
			u.weapons = Seq.new()
			u.immunities = ObjectSet.new()
			return u
		end
		local setups: { [string]: () -> any } = {
			unitTypeBare = function(): any
				local u = statUnit("bare")
				u.health = 100
				u.armor = 2
				u.speed = 1
				u.hitSize = 8
				u.itemCapacity = 10
				u.maxRange = 80
				u.flying = true
				local ability = RegenAbility.new()
				ability.display = false
				u.abilities = Seq.with(ability)
				return u
			end,
			unitTypeFull = function(): any
				local u = statUnit("full")
				u.health = 200
				u.armor = 3
				u.speed = f32(0.5)
				u.hitSize = 16
				u.itemCapacity = 20
				u.maxRange = 120
				u.crushDamage = 2
				u.legSplashDamage = 3
				u.legSplashRange = 10
				u.targetAir = true
				u.abilities = Seq.with(RegenAbility.new())
				u.canBoost = true
				u.boostMultiplier = 2
				u.mineTier = 2
				u.mineSpeed = f32(1.5)
				u.buildSpeed = f32(1.25)
				u.sample = {}
				u.payloadCapacity = 64
				u.firstRequirements = { ItemStack.new(Items.copper, 3) }
				u.weapons = Seq.with(Weapon.new())
				u.immunities = ObjectSet.with(StatusEffect.new("immuneone"), StatusEffect.new("immunetwo"))
				return u
			end,
			unitTypeGround = function(): any
				local u = statUnit("ground")
				u.health = 150
				u.hitSize = 12
				u.maxRange = 40
				u.legSplashDamage = 3
				u.mineTier = 1
				return u
			end,
		}

		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local seen = 0
		for _, want in vectors.contentstats do
			local setup = setups[want.name]
			if setup == nil then
				continue -- the other types' cases are their own specs'
			end
			loadBase()
			local u = setup()
			u:setStats()
			assert.equal(statshape.shape(u.stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 3, "the Java unit type cases replayed")
	end,

	["a type makes units of the class its name has, and display errors"] = function()
		loadBase()
		local u = UnitType.new("dagger")
		local made = u:create(Team.crux)
		assert.equal({ made.className, made.type, made.team, made.health }, { "MechUnit", u, Team.crux, u.health })
		assert.truthy(not made:isAdded())
		assert.equal(MissileUnitType.new("quell-missile").constructor().className, "TimedKillUnit")
		-- A name that isn't mapped is a plain unit's, until the check maps it.
		local other = UnitType.new("unmapped-rodustry")
		assert.equal(other.constructor().className, "UnitEntity")
		other:checkEntityMapping(other.constructor())
		assert.equal(EntityMapping.map("unmapped-rodustry"), other.constructor)
		EntityMapping.nameMap:remove("unmapped-rodustry")
		other.constructor = nil :: any
		assert.errors(function()
			other:checkEntityMapping(made)
		end, "No constructor set up for unit 'unmapped-rodustry'")
		assert.truthy(GroundAI.instanceOf(u.aiController()))
		assert.errors(function()
			other:createIcons(nil)
		end, "No constructor set up for unit 'unmapped-rodustry', add this argument")
		assert.equal(u:sense(LAccess.payloadCapacity), 0)
		assert.equal(u:sense(LAccess.health), u.health)
		assert.equal(u:senseObject(LAccess.name), u.name)
		assert.errors(function()
			u:display({}, nil)
		end, "UI")
	end,

	["beforeParse clears the caches"] = function()
		loadBase()
		local u = UnitType.new("dagger")
		u.totalRequirements = {}
		u.cachedRequirements = {}
		u.firstRequirements = {}
		u:beforeParse()
		assert.equal(u.totalRequirements, nil)
		assert.equal(u.cachedRequirements, nil)
		assert.equal(u.firstRequirements, nil)
	end,

	["afterPatch clears the caches and works the path type out anew"] = function()
		loadBase()
		local u = UnitType.new("dagger")
		u.totalRequirements = {}
		u.flowfieldPathType = 5
		u.pathCostId = 5
		u:afterPatch()
		assert.equal(u.totalRequirements, nil)
		assert.equal(u.flowfieldPathType, Pathfinder.costGround)
		assert.equal(u.pathCost, ControlPathfinder.costGround)
		assert.equal(u.pathCostId, 0)
	end,

	["initPathType goes by how the unit moves, and keeps what is set"] = function()
		loadBase()
		local C, P = ControlPathfinder, Pathfinder
		for _, case in
			{
				{ "naval", P.costNaval, C.costNaval },
				{ "allowLegStep", P.costLegs, C.costLegs },
				{ "flying", P.costNone, C.costGround },
				{ "hovering", P.costHover, C.costHover },
			} :: { { any } }
		do
			local u: any = UnitType.new("path-" .. case[1])
			u[case[1]] = true
			u:initPathType()
			assert.equal(u.flowfieldPathType, case[2], case[1])
			assert.equal(u.pathCost, case[3], case[1])
			assert.equal(u.pathCostId, C.costTypes:indexOf(case[3]), case[1])
			u.naval, u.allowLegStep, u.flying, u.hovering = false, false, false, false
			u:initPathType()
			assert.equal(u.flowfieldPathType, case[2], `{case[1]}, again`)
		end
		local own: any = UnitType.new("path-own")
		own.pathCost = function()
			return 1
		end
		own:initPathType()
		assert.equal(own.pathCostId, 0, "a cost of its own has no id")
	end,

	["erekir, tank, missile and neoplasm hold their presets"] = function()
		loadBase()
		local erekir = ErekirUnitType.new("merui")
		assert.equal(erekir.outlineColor, Pal.darkOutline)
		assert.equal(erekir.envDisabled, Env.space)
		assert.equal(erekir.researchCostMultiplier, 10)
		assert.truthy(UnitType.instanceOf(erekir))
		assert.truthy(ErekirUnitType.instanceOf(erekir))

		local tank = TankUnitType.new("stell")
		assert.equal(tank.squareShape, true)
		assert.equal(tank.omniMovement, false)
		assert.equal(tank.rotateMoveFirst, true)
		assert.equal(tank.rotateSpeed, f32(1.3))
		assert.equal(tank.envDisabled, Env.none)
		assert.equal(tank.speed, f32(0.8))
		assert.truthy(ErekirUnitType.instanceOf(tank))
		assert.truthy(TankUnitType.instanceOf(tank))

		local missile = MissileUnitType.new("quell-missile")
		assert.equal(missile.playerControllable, false)
		assert.equal(missile.createWreck, false)
		assert.equal(missile.isEnemy, false)
		assert.equal(missile.useUnitCap, false)
		assert.equal(missile.flying, true)
		assert.equal(missile.envEnabled, Env.any)
		assert.equal(missile.physics, false)
		assert.equal(missile.bounded, false)
		assert.equal(missile.trailLength, 7)
		assert.equal(missile.hidden, true)
		assert.equal(missile.speed, 4)
		assert.equal(missile.lifetime, f32(60 * f32(1.7)))
		assert.equal(missile.rotateSpeed, 2.5)
		assert.equal(missile.range, 6)
		assert.equal(missile.targetPriority, -1)
		assert.equal(missile.fogRadius, 2)
		assert.equal(sounds.name(missile.loopSound), "loopMissileTrail")
		assert.equal(missile.loopSoundVolume, f32(0.05))
		assert.equal(missile.drawMinimap, false)
		assert.truthy(MissileAI.instanceOf(missile.controller({})))
		assert.truthy(UnitType.instanceOf(missile))
		assert.truthy(MissileUnitType.instanceOf(missile))

		local neo = NeoplasmUnitType.new("renale")
		assert.equal(neo.outlineColor, Pal.neoplasmOutline)
		assert.truthy(neo.immunities:contains(StatusEffects.burning))
		assert.truthy(neo.immunities:contains(StatusEffects.melting))
		assert.equal(neo.envDisabled, Env.none)
		assert.equal(neo.drawCell, false)
		assert.equal(neo.healFlash, true)
		assert.equal(neo.healColor, Pal.neoplasm1)
		assert.equal(neo.abilities.size, 3)
		assert.truthy(RegenAbility.instanceOf(neo.abilities:get(0)))
		-- what the dump has for renale's
		assert.equal(neo.abilities:get(0).percentAmount, 0.02380952425301075)
		assert.truthy(LiquidExplodeAbility.instanceOf(neo.abilities:get(1)))
		assert.equal(neo.abilities:get(1).liquid, Liquids.neoplasm)
		assert.truthy(LiquidRegenAbility.instanceOf(neo.abilities:get(2)))
		assert.equal(neo.abilities:get(2).liquid, Liquids.neoplasm)
		assert.equal(neo.abilities:get(2).slurpEffect, Fx.neoplasmHeal)
		assert.truthy(UnitType.instanceOf(neo))
		assert.truthy(NeoplasmUnitType.instanceOf(neo))
	end,
}
