--!strict
-- Rodustry: original file (GPL-3.0).
-- The turrets (src/core/world/blocks/defense/turrets: ReloadTurret, Turret, PowerTurret, ItemTurret,
-- LiquidTurret, ContinuousTurret, ContinuousLiquidTurret, LaserTurret, PayloadAmmoTurret,
-- PointDefenseTurret, TractorBeamTurret): their defaults and constructors, Turret's init fix-ups and
-- limitRange arithmetic, each fed turret's ammo map and the filter consumer its init adds (with the
-- anonymous overrides: efficiency, the empty display, the liquid one's empty update and the
-- continuous liquid one's multiplier), LaserTurret's coolant fallback, the stored heat and ammo
-- bars, each turret's setStats held to Java's stats vectors by shape (with the continuous liquid
-- one's bullet mirroring and the tractor beam's status bundle error held by hand), and every
-- turret block in a content build held to Java's initialized content dump through the
-- content check's compare (tools/content/parity.luau), which "block" pending whole would otherwise
-- skip.

local assert = require("../../../../assert")
local drawn = require("../../../../drawn")
local Blocks = require("../../../../../src/core/content/Blocks")
local Building: any = require("../../../../../src/core/entities/Building")
local Bullets = require("../../../../../src/core/content/Bullets")
local Color = require("../../../../../src/core/arc/graphics/Color")
local ConsumeCoolant = require("../../../../../src/core/world/consumers/ConsumeCoolant")
local ConsumeItemFilter = require("../../../../../src/core/world/consumers/ConsumeItemFilter")
local ConsumeLiquidFilter = require("../../../../../src/core/world/consumers/ConsumeLiquidFilter")
local ConsumePayloadFilter = require("../../../../../src/core/world/consumers/ConsumePayloadFilter")
local ContentData = require("../../../../../src/core/content/ContentData")
local ContinuousLiquidTurret = require("../../../../../src/core/world/blocks/defense/turrets/ContinuousLiquidTurret")
local ContinuousTurret = require("../../../../../src/core/world/blocks/defense/turrets/ContinuousTurret")
local DrawTurret = require("../../../../../src/core/world/draw/DrawTurret")
local Env = require("../../../../../src/core/world/meta/Env")
local Fx = require("../../../../../src/core/content/Fx")
local ItemTurret = require("../../../../../src/core/world/blocks/defense/turrets/ItemTurret")
local LAccess: any = require("../../../../../src/core/logic/LAccess")
local LaserTurret = require("../../../../../src/core/world/blocks/defense/turrets/LaserTurret")
local LiquidTurret = require("../../../../../src/core/world/blocks/defense/turrets/LiquidTurret")
local Num = require("../../../../../src/core/java/Num")
local OrderedMap = require("../../../../../src/core/arc/struct/OrderedMap")
local Pal = require("../../../../../src/core/graphics/Pal")
local PayloadAmmoTurret = require("../../../../../src/core/world/blocks/defense/turrets/PayloadAmmoTurret")
local PointDefenseTurret = require("../../../../../src/core/world/blocks/defense/turrets/PointDefenseTurret")
local PowerTurret = require("../../../../../src/core/world/blocks/defense/turrets/PowerTurret")
local ReloadTurret = require("../../../../../src/core/world/blocks/defense/turrets/ReloadTurret")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local ShootPattern = require("../../../../../src/core/entities/pattern/ShootPattern")
local StatusEffects = require("../../../../../src/core/content/StatusEffects")
local TractorBeamTurret = require("../../../../../src/core/world/blocks/defense/turrets/TractorBeamTurret")
local Turret = require("../../../../../src/core/world/blocks/defense/turrets/Turret")
local UnitSorts = require("../../../../../src/core/entities/UnitSorts")
local Vars = require("../../../../../src/core/Vars")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local lib = require("../../../../../tools/content/lib")
local parity = require("../../../../../tools/content/parity")
local statshape = require("../../../../statshape")

local f32 = Num.f32

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

local function initializedBlock(name: string): { [string]: any }
	for _, entry in lib.decode(fs.readFile("data/upstream/content/initialized/block.json")).entries do
		if entry.name == name then
			return entry
		end
	end
	error(`no block {name} in the initialized dump`, 2)
end

local function fakeBullet(rangeChange: number): any
	return { rangeChange = rangeChange, extraRangeMargin = 5, speed = 2, lifetime = 0, ammoMultiplier = 4 }
end

return {
	["Turret has upstream's defaults, and init fills in what construction left open"] = function()
		build()
		local turret = Turret.new("turretish")
		assert.truthy(Turret.instanceOf(turret))
		assert.truthy(ReloadTurret.instanceOf(turret))
		assert.equal(turret.timerTarget, 1, "Block's own timer took 0")
		assert.equal(turret.timers, 2)
		assert.equal(turret.reload, 10, "ReloadTurret's default")
		assert.equal(turret.targetInterval, 20)
		assert.equal(turret.newTargetInterval, f32(-1))
		assert.equal(turret.maxAmmo, 30)
		assert.equal(turret.ammoPerShot, 1)
		assert.equal(turret.consumeAmmoOnce, true)
		assert.equal(turret.heatRequirement, f32(-1))
		assert.equal(turret.maxHeatEfficiency, 3)
		assert.equal(turret.shootCone, 8)
		assert.equal(turret.shootX, 0)
		assert.equal(turret.shootY, -math.huge)
		assert.equal(turret.accurateDelay, true)
		assert.equal(turret.moveWhileCharging, true)
		assert.equal(turret.reloadWhileCharging, true)
		assert.truthy(ShootPattern.instanceOf(turret.shoot))
		assert.equal(turret.targetAir, true)
		assert.equal(turret.targetGround, true)
		assert.equal(turret.targetBlocks, true)
		assert.equal(turret.targetHealing, false)
		assert.equal(turret.playerControllable, true)
		assert.equal(turret.displayAmmoMultiplier, true)
		assert.equal(turret.targetUnderBlocks, true)
		assert.equal(turret.alwaysShooting, false)
		assert.equal(turret.predictTarget, true)
		assert.truthy(rawequal(turret.unitSort, UnitSorts.closest))
		assert.equal(turret.unitFilter({}), true)
		assert.equal(turret.buildingFilter({ block = { underBullets = true } }), true)
		turret.targetUnderBlocks = false
		assert.equal(turret.buildingFilter({ block = { underBullets = true } }), false)
		assert.equal(turret.buildingFilter({ block = { underBullets = false } }), true)
		turret.targetUnderBlocks = true
		assert.truthy(rawequal(turret.heatColor, Pal.turretHeat))
		assert.truthy(rawequal(turret.ammoUseEffect, Fx.none))
		assert.equal(turret.shootEffect, nil)
		assert.equal(turret.loopSoundVolume, f32(0.5))
		assert.equal(turret.soundPitchMin, f32(0.9))
		assert.equal(turret.soundPitchMax, f32(1.1))
		assert.equal(turret.shootWarmupSpeed, f32(0.1))
		assert.equal(turret.recoil, 1)
		assert.equal(turret.recoils, -1)
		assert.equal(turret.recoilTime, f32(-1))
		assert.equal(turret.recoilPow, f32(1.8))
		assert.equal(turret.cooldownTime, 20)
		assert.equal(turret.elevation, f32(-1))
		assert.truthy(DrawTurret.instanceOf(turret.drawer), "a hand-made turret holds its DrawTurret")
		assert.equal(turret.liquidCapacity, 20)
		assert.equal(turret.outlinedIcon, 1)
		assert.equal(turret.sync, true)
		assert.equal(turret.rotate, true)
		assert.equal(turret.quickRotate, false)
		assert.equal(turret.visualRotationOffset, f32(-90))
		assert.equal(turret.regionRotated1, 1)
		assert.equal(turret.regionRotated2, 2)
		assert.equal(Turret.logicControlCooldown, 120)
		assert.equal(turret:outputsItems(), false)
		assert.equal(turret:rotatedOutput(0, 0), false)

		turret.size = 3
		turret.trackingRange = 30
		turret:init()
		assert.equal(turret.shootY, 12, "half of three tiles")
		assert.equal(turret.elevation, f32(1.5))
		assert.equal(turret.recoilTime, 10, "the reload")
		assert.equal(turret.cooldownTime, 20, "already set, kept")
		assert.equal(turret.newTargetInterval, 20, "the target interval")
		assert.equal(turret.trackingRange, 80, "raised to the range after Block's init")
		turret:setStats()
		assert.equal(turret.stats.useCategories, true, "setStats runs")
		drawn.withAtlas({ turret.name, "block-3" }, function()
			assert.equal(drawn.regionNames(turret:icons()), { "error" }, "no regions loaded")
			turret:load()
			assert.equal(drawn.regionNames(turret:icons()), { "block-3", turret.name }, "its base, then its preview")
		end)
		-- Placed facing up, the turret's own building starts turned up. Any other is left as it is.
		local placed: any = setmetatable({ rotation = 1, rotationField = 0 }, Turret.TurretBuild)
		turret:placeEnded({ build = placed }, nil, 1, nil)
		assert.equal(placed.rotationField, 90)
		local other: any = { rotation = 1, rotationField = 0 }
		turret:placeEnded({ build = other }, nil, 1, nil)
		assert.equal(other.rotationField, 0)
	end,

	["a ground-blind turret skips the overlap check, and a negative cooldown takes the reload"] = function()
		build()
		local turret = Turret.new("skyward")
		turret.targetGround = false
		turret.cooldownTime = f32(-5)
		turret.shootY = 7
		turret:init()
		assert.equal(turret.disableOverlapCheck, true)
		assert.equal(turret.cooldownTime, 10)
		assert.equal(turret.shootY, 7, "a set shootY is kept")
	end,

	["limitRange trims a bullet's life to the range, margins counted"] = function()
		build()
		local turret = Turret.new("trimmer")
		local bullet = fakeBullet(10)
		turret:limitRange(bullet, 3)
		-- (80 + 10 + 3 + 5 + 10) / 2
		assert.equal(bullet.lifetime, 54)
		local power = PowerTurret.new("zappy")
		assert.truthy(PowerTurret.instanceOf(power))
		assert.equal(power.hasPower, true)
		assert.equal(power.shootType, nil)
		power.shootType = fakeBullet(0)
		power:limitRange(7)
		-- (80 + 7 + 5 + 10) / 2
		assert.equal(power.shootType.lifetime, 51)
	end,

	["a heat-hungry turret stores its heat bar"] = function()
		build()
		local turret = Turret.new("heaty")
		turret.heatRequirement = 30
		turret:init()
		assert.truthy(turret.barMap:containsKey("heat"))
		assert.errors(function()
			turret.barMap:get("heat")({})
		end, "not yet ported (UI)")
	end,

	["ItemTurret takes its ammo in pairs, and init adds the filter that reads the held ammo"] = function()
		build()
		local content = Vars.content
		local turret = ItemTurret.new("peashooter")
		assert.truthy(ItemTurret.instanceOf(turret))
		assert.equal(turret.hasItems, true)
		assert.truthy(OrderedMap.instanceOf(turret.ammoTypes))
		local copper, coal = content:item("copper"), content:item("coal")
		local bullet = fakeBullet(16)
		turret:ammo({ copper, bullet })
		assert.equal(turret.ammoTypes.size, 1)
		assert.truthy(rawequal(turret.ammoTypes:get(copper), bullet))
		turret.ammoPerShot = 3
		turret:init()
		-- range 80 + the bullet's 16 + the 56 margin, past BaseTurret's own 136
		assert.equal(turret.placeOverlapRange, 152)
		assert.equal(turret.consumeBuilder.size, 1)
		local consumer = turret.consumeBuilder.items[1]
		assert.truthy(ConsumeItemFilter.instanceOf(consumer))
		assert.equal(consumer.filter(copper), true)
		assert.equal(consumer.filter(coal), false)
		consumer:display({}) -- upstream's anonymous override shows nothing
		-- Upstream's filter asks for an ItemTurretBuild.
		local fakeBuild: any = setmetatable({
			ammo = Seq.new(),
			cheating = function(_self: any): boolean
				return false
			end,
		}, ItemTurret.ItemTurretBuild)
		assert.equal(consumer:efficiency(fakeBuild), 0, "no ammo held")
		fakeBuild.ammo:add({ amount = 2 })
		assert.equal(consumer:efficiency(fakeBuild), 0, "less than a shot held")
		fakeBuild.ammo:peek().amount = 3
		assert.equal(consumer:efficiency(fakeBuild), 1, "a shot's worth held")
		fakeBuild.ammo:peek().amount = 1
		fakeBuild.cheating = function(_self: any): boolean
			return true
		end
		assert.equal(consumer:efficiency(fakeBuild), 1, "cheating needs no full shot")
		assert.truthy(turret.barMap:containsKey("ammo"))
		assert.errors(function()
			turret.barMap:get("ammo")({})
		end, "not yet ported (UI)")
		turret:limitRange()
		-- the default margin is 9: (80 + 16 + 9 + 5 + 10) / 2
		assert.equal(bullet.lifetime, 60)
	end,

	["LiquidTurret sprays without smoke, and its init consumer never drains on update"] = function()
		build()
		local content = Vars.content
		local turret = LiquidTurret.new("hose")
		assert.truthy(LiquidTurret.instanceOf(turret))
		assert.equal(turret.hasLiquids, true)
		assert.equal(turret.extinguish, true)
		assert.truthy(rawequal(turret.shootEffect, Fx.none))
		assert.truthy(rawequal(turret.smokeEffect, Fx.none))
		local water, oil = content:liquid("water"), content:liquid("oil")
		local bullet = fakeBullet(0)
		turret:ammo({ water, bullet })
		assert.truthy(rawequal(turret.ammoTypes:get(water), bullet))
		turret:init()
		local consumer = turret.consumeBuilder.items[1]
		assert.truthy(ConsumeLiquidFilter.instanceOf(consumer))
		assert.equal(consumer.amount, 1)
		assert.equal(consumer.filter(water), true)
		assert.equal(consumer.filter(oil), false)
		consumer:display({})
		consumer:updateBuilding({}) -- the override spends nothing; the building spends as it fires
	end,

	["ContinuousTurret keeps its placeholder bullet until content gives it one"] = function()
		build()
		local turret = ContinuousTurret.new("beamish")
		assert.truthy(ContinuousTurret.instanceOf(turret))
		assert.truthy(rawequal(turret.shootType, Bullets.placeholder))
		assert.equal(turret.aimChangeSpeed, math.huge)
		assert.equal(turret.scaleDamageEfficiency, false)
		assert.equal(turret.coolantMultiplier, 1)
		assert.equal(turret.displayAmmoMultiplier, false)
		assert.truthy(bit32.band(turret.envEnabled, Env.space) ~= 0)
		turret:setStats()
		assert.equal(turret.stats.useCategories, true, "setStats runs")
	end,

	["ContinuousLiquidTurret spends a sixtieth a tick, scaled by the current bullet"] = function()
		build()
		local content = Vars.content
		local turret = ContinuousLiquidTurret.new("sprayer")
		assert.truthy(ContinuousLiquidTurret.instanceOf(turret))
		assert.equal(turret.hasLiquids, true)
		assert.equal(turret.liquidConsumed, f32(1 / 60))
		assert.truthy(rawequal(turret.shootEffect, Fx.none))
		local water, oil = content:liquid("water"), content:liquid("oil")
		local bullet = fakeBullet(0) -- ammoMultiplier 4
		turret:ammo({ water, bullet })
		turret:init()
		local consumer = turret.consumeBuilder.items[1]
		assert.truthy(ConsumeLiquidFilter.instanceOf(consumer))
		assert.equal(consumer.amount, f32(1 / 60))
		assert.equal(consumer.filter(oil), false)
		consumer:display({})
		local fakeBuild: any = {
			liquids = {
				current = function(_self: any): any
					return water
				end,
			},
		}
		assert.equal(consumer.multiplier(fakeBuild), f32(0.25), "one unit per four of ammo")
		fakeBuild.liquids.current = function(_self: any): any
			return oil
		end
		assert.equal(consumer.multiplier(fakeBuild), 1, "no bullet for the held liquid")
	end,

	["LaserTurret takes any liquid consumer as coolant when no coolant consumer is there"] = function()
		build()
		local content = Vars.content
		local turret = LaserTurret.new("melty")
		assert.truthy(LaserTurret.instanceOf(turret))
		assert.truthy(PowerTurret.instanceOf(turret))
		assert.equal(turret.firingMoveFract, f32(0.25))
		assert.equal(turret.shootDuration, 100)
		assert.equal(turret.coolantMultiplier, 1)
		local liquid = turret:consumeLiquid(content:liquid("water"), f32(0.5))
		turret:init()
		assert.truthy(rawequal(turret.coolant, liquid), "the fallback past BaseTurret's lookup")
	end,

	["PayloadAmmoTurret holds three payloads, keys them at init, and trims lifetimes directly"] = function()
		build()
		local content = Vars.content
		local turret = PayloadAmmoTurret.new("lobber")
		assert.truthy(PayloadAmmoTurret.instanceOf(turret))
		assert.equal(turret.maxAmmo, 3)
		assert.equal(turret.acceptsPayload, true)
		assert.equal(turret.ammoKeys, nil, "init copies the keys")
		local router, duo = content:block("router"), content:block("duo")
		local bullet = fakeBullet(0)
		turret:ammo({ router, bullet })
		turret:limitRange()
		assert.equal(bullet.lifetime, f32(81 / 2), "range plus the default margin 1, over speed")
		turret:init()
		assert.equal(#turret.ammoKeys, 1)
		assert.truthy(rawequal(turret.ammoKeys[1], router))
		local consumer = turret.consumeBuilder.items[1]
		assert.truthy(ConsumePayloadFilter.instanceOf(consumer))
		assert.equal(consumer.filter(router), true)
		assert.equal(consumer.filter(duo), false)
		consumer:display({})
		local fakeBuild: any = {
			payloads = {
				any = function(_self: any): boolean
					return false
				end,
			},
		}
		assert.equal(consumer:efficiency(fakeBuild), 0)
		fakeBuild.payloads.any = function(_self: any): boolean
			return true
		end
		assert.equal(consumer:efficiency(fakeBuild), 1)
	end,

	["PointDefenseTurret turns fast, reloads its own way, and icons with its base"] = function()
		build()
		local turret = PointDefenseTurret.new("segmentish")
		assert.truthy(PointDefenseTurret.instanceOf(turret))
		assert.truthy(ReloadTurret.instanceOf(turret))
		assert.equal(turret.timerTarget, 1)
		assert.equal(turret.retargetTime, 5)
		assert.truthy(rawequal(turret.color, Color.white))
		assert.truthy(rawequal(turret.beamEffect, Fx.pointBeam))
		assert.truthy(rawequal(turret.hitEffect, Fx.pointHit))
		assert.truthy(rawequal(turret.shootEffect, Fx.sparkShoot))
		assert.equal(turret.shootCone, 5)
		assert.equal(turret.bulletDamage, 10)
		assert.equal(turret.shootLength, 3)
		assert.equal(turret.rotateSpeed, 20)
		assert.equal(turret.reload, 30, "past ReloadTurret's 10")
		assert.equal(turret.coolantMultiplier, 2)
		turret.baseRegion = "base"
		turret.region = "turret"
		local icons = turret:icons()
		assert.equal(icons[1], "base")
		assert.equal(icons[2], "turret")
		turret:setStats()
		assert.equal(turret.stats.useCategories, true, "setStats runs")
	end,

	["TractorBeamTurret pulls air targets and clips past its beam"] = function()
		build()
		local turret = TractorBeamTurret.new("parallaxish")
		assert.truthy(TractorBeamTurret.instanceOf(turret))
		assert.equal(turret.timerTarget, 1)
		assert.equal(turret.retargetTime, 5)
		assert.equal(turret.shootCone, 6)
		assert.equal(turret.shootLength, 5)
		assert.equal(turret.laserWidth, f32(0.6))
		assert.equal(turret.force, f32(0.3))
		assert.equal(turret.scaledForce, 0)
		assert.equal(turret.damage, 0)
		assert.equal(turret.targetAir, true)
		assert.equal(turret.targetGround, false)
		assert.truthy(rawequal(turret.laserColor, Color.white))
		assert.truthy(rawequal(turret.status, StatusEffects.none))
		assert.equal(turret.statusDuration, 300)
		assert.equal(turret.statusChance, 1)
		assert.equal(turret.shootSoundVolume, f32(0.9))
		assert.equal(turret.rotateSpeed, 10)
		assert.equal(turret.coolantMultiplier, 1)
		assert.truthy(bit32.band(turret.envEnabled, Env.space) ~= 0)
		turret.baseRegion = "base"
		turret.region = "turret"
		assert.equal(turret:icons()[1], "base")
		turret:init()
		-- size 1: 8 plus twice (range 80 + a tile)
		assert.equal(turret.clipSize, 184)
	end,

	["every turret block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose turret blocks this test holds to the dump.
		local skip = {
			bullet = true,
			effect = true,
			item = true,
			liquid = true,
			planet = true,
			sector = true,
			status = true,
			techtree = true,
			unit = true,
			unitCommand = true,
			unitStance = true,
			weather = true,
		}
		local ours = {
			["mindustry.world.blocks.defense.turrets.ContinuousLiquidTurret"] = true,
			["mindustry.world.blocks.defense.turrets.ContinuousTurret"] = true,
			["mindustry.world.blocks.defense.turrets.ItemTurret"] = true,
			["mindustry.world.blocks.defense.turrets.LaserTurret"] = true,
			["mindustry.world.blocks.defense.turrets.LiquidTurret"] = true,
			["mindustry.world.blocks.defense.turrets.PointDefenseTurret"] = true,
			["mindustry.world.blocks.defense.turrets.PowerTurret"] = true,
			["mindustry.world.blocks.defense.turrets.TractorBeamTurret"] = true,
		}
		local mismatches, compared = parity.mismatches(skip)
		assert.truthy(compared > 0, "it compares the blocks")
		local wrong = {}
		for _, mismatch in mismatches do
			if ours[mismatch.class] then
				-- The check expects the tech trees' planets; a block in no tree gets its planet from
				-- Block.postInit instead, and is held to the dump below (DefenseBlocks.spec).
				if mismatch.field ~= "shownPlanets" then
					table.insert(wrong, `{mismatch.ref}: {mismatch.why}`)
				end
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n"))

		-- By hand: the classes are the ported ones, each block's shownPlanets is Java's, and the
		-- consumers init added are real: duo's item filter knows its ammo, wave's liquid filter
		-- never drains, and sublimate's multiplier reads its current bullet.
		local content = Vars.content
		assert.truthy(rawequal(Blocks.duo, content:block("duo")))
		assert.truthy(ItemTurret.instanceOf(Blocks.duo))
		assert.truthy(ItemTurret.instanceOf(Blocks.scathe))
		assert.truthy(LiquidTurret.instanceOf(Blocks.wave))
		assert.truthy(LiquidTurret.instanceOf(Blocks.tsunami))
		assert.truthy(PowerTurret.instanceOf(Blocks.lancer))
		assert.truthy(LaserTurret.instanceOf(Blocks.meltdown))
		assert.truthy(ContinuousTurret.instanceOf(Blocks.lustre))
		assert.truthy(ContinuousLiquidTurret.instanceOf(Blocks.sublimate))
		assert.truthy(PointDefenseTurret.instanceOf(Blocks.segment))
		assert.truthy(TractorBeamTurret.instanceOf(Blocks.parallax))
		assert.truthy(rawequal(Blocks.duo.coolant, Blocks.duo.consumeBuilder.items[1]), "the dump's one coolant")
		local duoFilter = Blocks.duo.consumeBuilder.items[Blocks.duo.consumeBuilder.size]
		assert.truthy(ConsumeItemFilter.instanceOf(duoFilter), "init added duo's item filter last")
		assert.equal(duoFilter.filter(content:item("copper")), true)
		assert.equal(duoFilter.filter(content:item("coal")), false)
		local waveFilter = Blocks.wave.consumeBuilder.items[1]
		assert.truthy(ConsumeLiquidFilter.instanceOf(waveFilter))
		assert.equal(waveFilter.filter(content:liquid("water")), true)
		waveFilter:updateBuilding({})
		local names = {
			"duo",
			"scatter",
			"scorch",
			"hail",
			"swarmer",
			"salvo",
			"fuse",
			"ripple",
			"cyclone",
			"foreshadow",
			"spectre",
			"breach",
			"diffuse",
			"titan",
			"disperse",
			"scathe",
			"smite",
			"wave",
			"tsunami",
			"lancer",
			"arc",
			"afflict",
			"malign",
			"meltdown",
			"lustre",
			"sublimate",
			"segment",
			"parallax",
		}
		for _, name in names do
			local block = content:block(name)
			assert.truthy(block ~= nil, name)
			assert.equal(ContentData.isStandIn(block), false, name)
			assert.equal(
				parity.compare(initializedBlock(name).shownPlanets, block.shownPlanets),
				nil,
				`{name}'s shownPlanets`
			)
		end
	end,

	["each turret's setStats adds and removes Java's entries"] = function()
		build()
		-- Vectors.java's blockstats: each block allocated with what Block.setStats reads set the
		-- same way (size 2, no requirements or consumers, items and liquids held, not synthetic).
		local function statBlock(block: any): any
			block.size = 2
			block.update = false
			block.destructible = false
			block.requirements = {}
			block.consumers = {}
			block.hasItems = true
			block.itemCapacity = 10
			block.hasLiquids = true
			block.liquidCapacity = 20
			block.instantTransfer = false
			return block
		end
		local byName: { [string]: any } = {}
		local reloaded = statBlock(ReloadTurret.new("statshape-reload-turret"))
		reloaded.coolant = ConsumeCoolant.new(f32(0.5))
		byName.reloadTurret = reloaded
		byName.reloadTurretBare = statBlock(ReloadTurret.new("statshape-reload-turret-bare"))
		local turret = statBlock(Turret.new("statshape-turret"))
		turret.ammoPerShot = 2
		turret.heatRequirement = 10
		byName.turret = turret
		byName.turretBare = statBlock(Turret.new("statshape-turret-bare"))
		local heated = statBlock(Turret.new("statshape-turret-heat"))
		heated.heatRequirement = 10
		heated.maxHeatEfficiency = 0
		byName.turretHeat = heated
		byName.itemTurret = statBlock(ItemTurret.new("statshape-item-turret"))
		byName.liquidTurret = statBlock(LiquidTurret.new("statshape-liquid-turret"))
		byName.powerTurret = statBlock(PowerTurret.new("statshape-power-turret"))
		byName.continuousTurret = statBlock(ContinuousTurret.new("statshape-continuous-turret"))
		byName.continuousLiquidTurret = statBlock(ContinuousLiquidTurret.new("statshape-continuous-liquid-turret"))
		local laser = statBlock(LaserTurret.new("statshape-laser-turret"))
		laser.coolant = ConsumeCoolant.new(f32(0.5))
		byName.laserTurret = laser
		byName.laserTurretBare = statBlock(LaserTurret.new("statshape-laser-turret-bare"))
		byName.payloadAmmoTurret = statBlock(PayloadAmmoTurret.new("statshape-payload-turret"))
		byName.pointDefenseTurret = statBlock(PointDefenseTurret.new("statshape-point-turret"))
		local tractor = statBlock(TractorBeamTurret.new("statshape-tractor-turret"))
		tractor.damage = f32(0.5)
		byName.tractorBeamTurret = tractor
		byName.tractorBeamBare = statBlock(TractorBeamTurret.new("statshape-tractor-turret-bare"))

		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local seen = 0
		for _, want in vectors.blockstats do
			local block = byName[want.name]
			if block == nil then
				continue -- the other families' cases are their own specs'
			end
			block:setStats()
			assert.equal(statshape.shape(block.stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 16, "every Java turret case replayed")

		-- A continuous liquid turret mirrors its liquid use onto each bullet, which the
		-- vectors' empty ammo maps never show.
		local sprayer = statBlock(ContinuousLiquidTurret.new("statshape-sprayer"))
		local bullet = fakeBullet(0)
		sprayer:ammo({ Vars.content:liquid("water"), bullet })
		sprayer:setStats()
		assert.equal(bullet.statLiquidConsumed, f32(1 / 60), "the bullet carries the turret's liquid use")

		-- A tractor beam's status line is there only beside a real status with a chance: no
		-- chance leaves the line out entirely.
		local beamer = statBlock(TractorBeamTurret.new("statshape-beamer"))
		beamer.status = StatusEffects.burning
		beamer:setStats()
		assert.equal(statshape.texts(beamer.stats, "abilities"), nil)
		local harmless = statBlock(TractorBeamTurret.new("statshape-harmless"))
		harmless.status = StatusEffects.burning
		harmless.statusChance = 0
		harmless:setStats()
		assert.truthy(
			string.find(statshape.shape(harmless.stats), "status", 1, true) == nil,
			"no status line at no chance"
		)
	end,

	["a turret's building hands on what Building does too, and stops its sound as it goes"] = function()
		build()
		local calls: { string } = {}
		local before = {}
		for _, name in { "remove", "onDestroyed", "placed", "controlObject" } do
			before[name] = Building[name]
			Building[name] = function()
				table.insert(calls, name)
			end
		end
		local ok, err = pcall(function()
			local turret: any = setmetatable({
				block = { activationTime = 30 },
				activationTimer = 0,
				soundLoop = {
					stop = function()
						table.insert(calls, "stop")
					end,
				},
			}, Turret.TurretBuild)
			turret:remove()
			turret:onDestroyed()
			turret:placed()
			assert.equal(turret.activationTimer, 30)
			turret:controlObject(LAccess.config, nil, 0, 0, 0)
		end)
		for name, func in before do
			Building[name] = func
		end
		assert.truthy(ok, err)
		assert.equal(table.concat(calls, " "), "remove stop onDestroyed stop placed controlObject")
	end,
}
