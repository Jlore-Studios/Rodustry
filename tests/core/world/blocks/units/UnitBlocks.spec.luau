--!strict
-- Rodustry: original file (GPL-3.0).
-- The unit blocks (src/core/world/blocks/units: UnitBlock, UnitFactory,
-- Reconstructor, RepairTower, RepairTurret, UnitAssembler,
-- UnitAssemblerModule, UnitCargoLoader and UnitCargoUnloadPoint): their
-- defaults and constructors, the factories' live configs and dynamic
-- consumer, the capacity maths of initCapacities (twice the largest
-- stack, per item), the assembler's area rect, the repair turret's init
-- consumers, each block's setStats held to Java's blockstats vectors
-- (stats.json), the paths that error until the buildings and the world
-- land, and every unit block in a content build held to Java's
-- initialized content dump through the content check's compare
-- (tools/content/parity.luau), which "block" pending whole would
-- otherwise skip.

local Block = require("../../../../../src/core/world/Block")
local BlockFlag = require("../../../../../src/core/world/meta/BlockFlag")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local ConsumeCoolant = require("../../../../../src/core/world/consumers/ConsumeCoolant")
local ConsumeItemDynamic = require("../../../../../src/core/world/consumers/ConsumeItemDynamic")
local ConsumeLiquid = require("../../../../../src/core/world/consumers/ConsumeLiquid")
local ConsumePowerCondition = require("../../../../../src/core/world/consumers/ConsumePowerCondition")
local ContentData = require("../../../../../src/core/content/ContentData")
local Env = require("../../../../../src/core/world/meta/Env")
local Fx = require("../../../../../src/core/content/Fx")
local Item = require("../../../../../src/core/type/Item")
local ItemStack = require("../../../../../src/core/type/ItemStack")
local Items = require("../../../../../src/core/content/Items")
local LiquidStack = require("../../../../../src/core/type/LiquidStack")
local Liquids = require("../../../../../src/core/content/Liquids")
local Num = require("../../../../../src/core/java/Num")
local Pal = require("../../../../../src/core/graphics/Pal")
local PayloadBlock = require("../../../../../src/core/world/blocks/payloads/PayloadBlock")
local PayloadStack = require("../../../../../src/core/type/PayloadStack")
local Reconstructor = require("../../../../../src/core/world/blocks/units/Reconstructor")
local Rect = require("../../../../../src/core/arc/math/geom/Rect")
local RepairTower = require("../../../../../src/core/world/blocks/units/RepairTower")
local RepairTurret = require("../../../../../src/core/world/blocks/units/RepairTurret")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Team = require("../../../../../src/core/game/Team")
local UnitAssembler = require("../../../../../src/core/world/blocks/units/UnitAssembler")
local UnitAssemblerModule = require("../../../../../src/core/world/blocks/units/UnitAssemblerModule")
local UnitBlock = require("../../../../../src/core/world/blocks/units/UnitBlock")
local UnitCargoLoader = require("../../../../../src/core/world/blocks/units/UnitCargoLoader")
local UnitCargoUnloadPoint = require("../../../../../src/core/world/blocks/units/UnitCargoUnloadPoint")
local UnitCommand = require("../../../../../src/core/ai/UnitCommand")
local UnitFactory = require("../../../../../src/core/world/blocks/units/UnitFactory")
local UnitType = require("../../../../../src/core/type/UnitType")
local UnitTypes = require("../../../../../src/core/content/UnitTypes")
local Vars = require("../../../../../src/core/Vars")
local assert = require("../../../../assert")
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

return {
	["UnitBlock is a rotating payload block of the units group"] = function()
		build()
		local block = UnitBlock.new("unitblockish")
		assert.truthy(UnitBlock.instanceOf(block))
		assert.truthy(PayloadBlock.instanceOf(block))
		assert.truthy(Block.instanceOf(block))
		assert.truthy(rawequal(block.group, BlockGroup.units))
		assert.equal(block.outputsPayload, true, "past PayloadBlock's false")
		assert.equal(block.rotate, true)
		assert.equal(block.update, true)
		assert.equal(block.solid, true)

		-- The remote reaches a unit block's building only.
		local spawned = 0
		local function counts(self: any)
			spawned += 1
			assert.truthy(self ~= nil)
		end
		UnitBlock.unitBlockSpawn(nil)
		UnitBlock.unitBlockSpawn({})
		UnitBlock.unitBlockSpawn({ build = { spawned = counts } })
		assert.equal(spawned, 0)
		UnitBlock.unitBlockSpawn({ build = setmetatable({ spawned = counts }, UnitFactory.buildClass) })
		assert.equal(spawned, 1)
	end,

	["UnitFactory has upstream's defaults, configs and dynamic consumer"] = function()
		build()
		local factory = UnitFactory.new("unitfactoryish")
		assert.truthy(UnitFactory.instanceOf(factory))
		assert.truthy(UnitBlock.instanceOf(factory))
		assert.equal(#factory.capacities, 0)
		assert.equal(factory.plans.size, 0)
		assert.equal(factory.plans.capacity, 4, "Seq(4)")
		assert.equal(factory.createSound, nil, "sounds aren't ported")
		assert.equal(factory.createSoundVolume, 1)
		assert.equal(factory.hasPower, true)
		assert.equal(factory.hasItems, true)
		assert.equal(factory.configurable, true)
		assert.equal(factory.clearOnDoubleTap, true)
		assert.equal(factory.regionRotated1, 1)
		assert.equal(factory.commandable, true)
		assert.equal(factory.ambientSound, nil)
		assert.equal(factory.ambientSoundVolume, f32(0.09))
		assert.equal(factory:outputsItems(), false, "outright, past Block's hasItems read")

		local plan = UnitFactory.UnitPlan.new(UnitTypes.dagger, 900, { ItemStack.new(Items.silicon, 10) })
		assert.truthy(rawequal(plan.unit, UnitTypes.dagger))
		assert.equal(plan.time, 900)
		assert.equal(plan.requirements[1].amount, 10)
		factory.plans:add(plan)
		factory.plans:add(UnitFactory.UnitPlan.new(UnitTypes.crawler, 600, { ItemStack.new(Items.coal, 5) }))

		-- The Integer config over a fake build, upstream's handler.
		local fake: any = { currentPlan = -1, progressField = 7, command = "cmdish" }
		function fake.unit(self: any): any
			return if self.currentPlan == -1 then nil else factory.plans:get(self.currentPlan).unit
		end
		local byInt = factory.configurations:get(Block.INTEGER)
		byInt(fake, 1)
		assert.equal(fake.currentPlan, 1)
		assert.equal(fake.progressField, 0, "a new plan restarts progress")
		-- The crawler's commands hold no "cmdish": the stale command drops.
		assert.equal(fake.command, nil)
		byInt(fake, 1)
		assert.equal(fake.currentPlan, 1, "same plan again: nothing happens")
		byInt(fake, 2)
		assert.equal(fake.currentPlan, -1, "the plan count itself is already past the last plan")
		byInt(fake, 5)
		assert.equal(fake.currentPlan, -1, "past the last plan is no plan")
		byInt(fake, -2)
		assert.equal(fake.currentPlan, -1)
		factory.configurable = false
		byInt(fake, 0)
		assert.equal(fake.currentPlan, -1, "ignored while not configurable")
		factory.configurable = true

		-- The UnitType config finds the plan by its unit.
		local byType = factory.configurations:get(UnitType)
		byType(fake, UnitTypes.dagger)
		assert.equal(fake.currentPlan, 0)
		byType(fake, UnitTypes.nova)
		assert.equal(fake.currentPlan, -1, "no plan builds it")

		-- The command config and the clear.
		factory.configurations:get(UnitCommand)(fake, "otherish")
		assert.equal(fake.command, "otherish")
		factory.configurations:get(Block.VOID)(fake, nil)
		assert.equal(fake.command, nil, "cleared")

		-- The dynamic consumer reads the current plan's requirements, clamped.
		local dynamic = factory.consumeBuilder:get(0)
		assert.truthy(ConsumeItemDynamic.instanceOf(dynamic))
		assert.truthy(rawequal(dynamic.items({ currentPlan = 0 }), plan.requirements))
		assert.truthy(
			rawequal(dynamic.items({ currentPlan = 99 }), factory.plans:get(1).requirements),
			"clamped to the last plan"
		)
		assert.truthy(rawequal(dynamic.items({ currentPlan = -1 }), ItemStack.empty))

		factory.region, factory.outRegion, factory.topRegion = "regionish", "outish", "topish"
		local icons = factory:icons()
		assert.equal(icons[1], "regionish")
		assert.equal(icons[2], "outish")
		assert.equal(icons[3], "topish")

		assert.errors(function()
			factory:drawPlanRegion({}, nil)
		end, "not yet ported (rendering)")
	end,

	["UnitFactory.initCapacities sizes by plan and scales consumers by unit cost"] = function()
		build()
		local factory = UnitFactory.new("capacityish")
		factory.plans:add(UnitFactory.UnitPlan.new(UnitTypes.dagger, 900, {
			ItemStack.new(Items.silicon, 10),
			ItemStack.new(Items.lead, 30),
		}))
		factory.plans:add(UnitFactory.UnitPlan.new(UnitTypes.crawler, 600, {
			ItemStack.new(Items.silicon, 25),
		}))
		factory:initCapacities()
		assert.equal(#factory.capacities, Vars.content:items().size)
		assert.equal(factory.capacities[Items.silicon.id + 1], 50, "twice the largest silicon stack")
		assert.equal(factory.capacities[Items.lead.id + 1], 60)
		assert.equal(factory.capacities[Items.copper.id + 1], 0)
		assert.equal(factory.itemCapacity, 60, "the largest of them, past the 10 floor")

		local bare = UnitFactory.new("barecapacityish")
		bare:initCapacities()
		assert.equal(bare.itemCapacity, 10, "the floor with no plans")

		local multiplier = factory.consumeBuilder:get(0).multiplier
		assert.equal(type(multiplier), "function")
		assert.equal(multiplier({ team = Team.sharded }), 1, "the rules' unit cost at its defaults")

		factory:checkContentArrayCapacity(2, 0)
		assert.equal(#factory.capacities, 2, "truncated to the content there is")
		factory:checkContentArrayCapacity(4, 0)
		assert.equal(#factory.capacities, 4, "grown back, zero-filled")
		assert.equal(factory.capacities[4], 0)

		-- getPlanConfigs offers every unbanned plan unit.
		local options = Seq.new()
		factory:getPlanConfigs(options)
		assert.equal(options.size, 2)
		assert.truthy(rawequal(options:get(0), UnitTypes.dagger))

		-- setBars takes progress and units slots whose contents error.
		factory:setBars()
		assert.equal(factory.barMap:containsKey("progress"), true)
		assert.equal(factory.barMap:containsKey("units"), true)
		assert.errors(function()
			factory.barMap:get("progress")({})
		end, "not yet ported (UI)")
	end,

	["Reconstructor has upstream's defaults, upgrades and command config"] = function()
		build()
		local reconstructor = Reconstructor.new("reconstructorish")
		assert.truthy(Reconstructor.instanceOf(reconstructor))
		assert.truthy(UnitBlock.instanceOf(reconstructor))
		assert.equal(reconstructor.constructTime, 120)
		assert.equal(reconstructor.upgrades.size, 0)
		assert.equal(#reconstructor.capacities, 0)
		assert.equal(reconstructor.createSound, nil)
		assert.equal(reconstructor.createSoundVolume, 1)
		assert.equal(reconstructor.showAllCommands, true)
		assert.equal(reconstructor.regionRotated1, 1)
		assert.equal(reconstructor.regionRotated2, 2, "the in-region's rotation slot")
		assert.equal(reconstructor.commandable, true)
		assert.equal(reconstructor.configurable, true)

		reconstructor:addUpgrade(UnitTypes.dagger, UnitTypes.mace)
		assert.equal(reconstructor.upgrades.size, 1)
		assert.truthy(rawequal(reconstructor.upgrades:get(0)[1], UnitTypes.dagger), "from first")
		assert.truthy(rawequal(reconstructor.upgrades:get(0)[2], UnitTypes.mace), "to second")

		local fake: any = {}
		reconstructor.configurations:get(UnitCommand)(fake, "cmdish")
		assert.equal(fake.command, "cmdish")
		reconstructor.configurations:get(Block.VOID)(fake, nil)
		assert.equal(fake.command, nil, "cleared")

		reconstructor.region, reconstructor.inRegion = "regionish", "inish"
		reconstructor.outRegion, reconstructor.topRegion = "outish", "topish"
		local icons = reconstructor:icons()
		assert.equal(icons[1], "regionish")
		assert.equal(icons[2], "inish")
		assert.equal(icons[3], "outish")
		assert.equal(icons[4], "topish")

		assert.errors(function()
			reconstructor:drawPlanRegion({}, nil)
		end, "not yet ported (rendering)")
	end,

	["Reconstructor.initCapacities reads its ConsumeItems, or stays at the floor"] = function()
		build()
		local reconstructor = Reconstructor.new("reconcapacityish")
		reconstructor:initCapacities()
		assert.equal(#reconstructor.capacities, Vars.content:items().size)
		assert.equal(reconstructor.itemCapacity, 10, "no item consumer: the floor")
		assert.equal(reconstructor.capacities[Items.silicon.id + 1], 0)

		local fed = Reconstructor.new("fedreconish")
		fed:consumeItems({ ItemStack.new(Items.silicon, 40), ItemStack.new(Items.graphite, 15) })
		fed:initCapacities()
		assert.equal(fed.capacities[Items.silicon.id + 1], 80, "twice the stack")
		assert.equal(fed.capacities[Items.graphite.id + 1], 30)
		assert.equal(fed.itemCapacity, 80)
		assert.equal(type(fed.consumeBuilder:get(0).multiplier), "function", "scaled by unit cost")
	end,

	["RepairTower has upstream's heal data and flag"] = function()
		build()
		local tower = RepairTower.new("repairtowerish")
		assert.truthy(RepairTower.instanceOf(tower))
		assert.truthy(Block.instanceOf(tower))
		assert.equal(RepairTower.refreshInterval, 6)
		assert.equal(tower.range, 80)
		assert.truthy(rawequal(tower.circleColor, Pal.heal), "the palette's own color")
		assert.equal(rawequal(tower.glowColor, Pal.heal), false, "a copy at half alpha")
		assert.equal(tower.glowColor.a, f32(0.5))
		assert.equal(tower.glowColor.r, Pal.heal.r)
		assert.equal(tower.circleSpeed, 120)
		assert.equal(tower.circleStroke, 3)
		assert.equal(tower.squareRad, 3)
		assert.equal(tower.squareSpinScl, f32(0.8))
		assert.equal(tower.glowMag, f32(0.5))
		assert.equal(tower.glowScl, 8)
		assert.equal(tower.healAmount, 1)
		assert.equal(tower.glow, nil)
		assert.equal(tower.update, true)
		assert.equal(tower.solid, true)
		assert.equal(tower.suppressable, true)
		assert.truthy(tower.flags:contains(BlockFlag.repair))

		assert.errors(function()
			tower:drawPlace(0, 0, 0, true)
		end, "not yet ported (rendering)")
	end,

	["RepairTurret has upstream's data and its init installs the conditional power"] = function()
		build()
		local turret = RepairTurret.new("repairturretish")
		assert.truthy(RepairTurret.instanceOf(turret))
		assert.truthy(Block.instanceOf(turret))
		assert.equal(turret.timerEffect, turret.timerTarget + 1, "two timers, in field order")
		assert.equal(turret.timers, turret.timerEffect + 1)
		assert.equal(turret.repairRadius, 50)
		assert.equal(turret.repairSpeed, f32(0.3))
		assert.equal(turret.powerUse, 0)
		assert.equal(turret.length, 5)
		assert.equal(turret.beamWidth, 1)
		assert.equal(turret.pulseRadius, 6)
		assert.equal(turret.pulseStroke, 2)
		assert.equal(turret.acceptCoolant, false)
		assert.equal(turret.coolantUse, f32(0.5))
		assert.truthy(rawequal(turret.coolEffect, Fx.fuelburn))
		assert.equal(turret.coolantMultiplier, 1)
		assert.equal(turret.laserColor:toString(), "98ffa9ff")
		assert.equal(rawequal(turret.laserTopColor, turret.laserColor), false)
		assert.equal(turret.hasPower, true)
		assert.equal(turret.outlineIcon, true)
		assert.truthy(rawequal(turret.group, BlockGroup.projectors))
		assert.truthy(bit32.btest(turret.envEnabled, Env.space), "space added to Block's ground")
		assert.equal(turret.ambientSound, nil)
		assert.equal(turret.ambientSoundVolume, 1)
		assert.truthy(turret.flags:contains(BlockFlag.repair))

		turret.powerUse = f32(0.4)
		turret:init()
		assert.truthy(ConsumePowerCondition.instanceOf(turret.consPower))
		assert.equal(turret.consPower.usage, f32(0.4))
		assert.equal(turret.consPower:requestedPower({}), 0, "no target, no draw")
		assert.equal(turret.consPower:requestedPower({ target = {} }), f32(0.4))
		assert.truthy(turret.clipSize >= 58, "the radius and a tile, at least")

		local cooled = RepairTurret.new("cooledturretish")
		cooled.acceptCoolant = true
		cooled:init()
		assert.equal(cooled.hasLiquids, true, "init turns liquids on for the coolant")
		local coolant = cooled.consumeBuilder:get(0)
		assert.truthy(ConsumeCoolant.instanceOf(coolant))
		assert.equal(coolant.optional, true)
		assert.equal(coolant.booster, true)

		turret.baseRegion, turret.region = "baseish", "regionish"
		local icons = turret:icons()
		assert.equal(icons[1], "baseish")
		assert.equal(icons[2], "regionish")

		assert.errors(function()
			RepairTurret.drawBeam(0, 0, 0, 0, 0, nil, nil, 0, 0, 0, 0, nil, nil, nil, nil, nil, nil, nil, nil)
		end, "not yet ported (rendering)")
	end,

	["UnitCargoLoader holds its items for its drone"] = function()
		build()
		local loader = UnitCargoLoader.new("cargoloaderish")
		assert.truthy(UnitCargoLoader.instanceOf(loader))
		assert.truthy(Block.instanceOf(loader))
		assert.truthy(rawequal(loader.unitType, UnitTypes.manifold), "the field initializer's drone")
		assert.equal(loader.unitBuildTime, 480)
		assert.equal(loader.polyStroke, f32(1.8))
		assert.equal(loader.polyRadius, 8)
		assert.equal(loader.polySides, 6)
		assert.equal(loader.polyRotateSpeed, 1)
		assert.truthy(rawequal(loader.polyColor, Pal.accent))
		assert.equal(loader.solid, true)
		assert.equal(loader.update, true)
		assert.equal(loader.hasItems, true)
		assert.equal(loader.itemCapacity, 200)
		assert.equal(loader.ambientSound, nil)
		assert.equal(loader:outputsItems(), false, "outright: the drone carries them out")

		loader:setBars()
		assert.equal(loader.barMap:containsKey("units"), true)
		assert.errors(function()
			loader.barMap:get("units")({})
		end, "not yet ported (UI)")

		-- Only while the team may still make the drone.
		loader.unitType = UnitTypes.assemblyDrone
		assert.equal(UnitTypes.assemblyDrone.useUnitCap, false)
		Vars.state.rules.unitCap, Vars.state.rules.unitCapVariable = 0, false
		assert.equal(loader:canPlaceOn({}, Team.sharded, 0), true)
		loader.unitType = UnitTypes.manifold
		assert.equal(loader:canPlaceOn({}, Team.sharded, 0), false)
		Vars.state.rules.unitCap = 1
		assert.equal(loader:canPlaceOn({}, Team.sharded, 0), true)

		-- The remote reaches a building that tethers units only, with the drone's id.
		local ids = {}
		local function records(_self: any, id: number)
			table.insert(ids, id)
		end
		UnitCargoLoader.unitTetherBlockSpawned(nil, 1)
		UnitCargoLoader.unitTetherBlockSpawned({}, 2)
		UnitCargoLoader.unitTetherBlockSpawned({ build = { spawned = records } }, 3)
		UnitCargoLoader.unitTetherBlockSpawned(
			{ build = setmetatable({ spawned = records }, UnitCargoLoader.buildClass) },
			4
		)
		assert.equal(#ids, 1)
		assert.equal(ids[1], 4)
	end,

	["UnitCargoUnloadPoint has upstream's data and a direct item config"] = function()
		build()
		local point = UnitCargoUnloadPoint.new("unloadpointish")
		assert.truthy(UnitCargoUnloadPoint.instanceOf(point))
		assert.truthy(Block.instanceOf(point))
		assert.equal(point.staleTimeDuration, 360, "six seconds full before drones give up")
		assert.equal(point.topRegion, nil)
		assert.equal(point.update, true)
		assert.equal(point.solid, true)
		assert.equal(point.hasItems, true)
		assert.equal(point.configurable, true)
		assert.equal(point.saveConfig, true)
		assert.equal(point.clearOnDoubleTap, true)
		assert.truthy(point.flags:contains(BlockFlag.unitCargoUnloadPoint))

		local fake: any = {}
		point.configurations:get(Item)(fake, Items.copper)
		assert.truthy(rawequal(fake.item, Items.copper))
		local removed = { removed = true }
		point.configurations:get(Item)(fake, removed)
		assert.truthy(rawequal(fake.item, removed), "upstream assigns it as given, no removed check")
		point.configurations:get(Block.VOID)(fake, nil)
		assert.equal(fake.item, nil, "cleared")
	end,

	["a content build's assembler plans are AssemblerUnitPlans, with a Seq of stacks"] = function()
		build()
		local tank = Vars.content:block("tank-assembler") :: any
		assert.equal(tank.plans.size, 2)
		local plan = tank.plans:get(1)
		assert.truthy(rawequal(getmetatable(plan), UnitAssembler.AssemblerUnitPlan))
		assert.truthy(rawequal(plan.unit, UnitTypes.conquer))
		assert.equal(plan.time, 10800)
		assert.truthy(Seq.instanceOf(plan.requirements))
		assert.equal(plan.requirements.size, 2)
		assert.equal(plan.requirements:get(1).amount, 20)
		assert.truthy(PayloadStack.instanceOf(plan.requirements:get(1)))
	end,

	["UnitAssembler has upstream's data, plans and area rect"] = function()
		build()
		local assembler = UnitAssembler.new("assemblerish")
		assert.truthy(UnitAssembler.instanceOf(assembler))
		assert.truthy(PayloadBlock.instanceOf(assembler))
		assert.equal(assembler.areaSize, 11)
		assert.truthy(rawequal(assembler.droneType, UnitTypes.assemblyDrone))
		assert.equal(assembler.dronesCreated, 4)
		assert.equal(assembler.droneConstructTime, 240)
		assert.equal(#assembler.capacities, 0)
		assert.equal(assembler.plans.size, 0)
		assert.equal(assembler.plans.capacity, 4)
		assert.equal(assembler.createSound, nil)
		assert.equal(assembler.createSoundVolume, 1)
		assert.equal(assembler.consPayload, nil, "until init")
		assert.equal(assembler.consItem, nil)
		assert.equal(assembler.rotateDraw, false)
		assert.equal(assembler.acceptsPayload, true)
		assert.truthy(assembler.flags:contains(BlockFlag.unitAssembler))
		assert.truthy(rawequal(assembler.group, BlockGroup.units))
		assert.equal(assembler.commandable, true)
		assert.equal(assembler.quickRotate, false, "past Block's true: its area must not swing freely")
		assert.equal(assembler.ambientSoundVolume, f32(0.13))

		local plan = UnitAssembler.AssemblerUnitPlan.new(UnitTypes.vanquish, 3000, Seq.new())
		assert.truthy(rawequal(plan.unit, UnitTypes.vanquish))
		assert.equal(plan.time, 3000)
		assert.equal(plan.itemReq, nil)
		assert.equal(plan.liquidReq, nil)
		local yeet = UnitAssembler.YeetData.new("targetish", "itemish")
		assert.equal(yeet.target, "targetish")
		assert.equal(yeet.item, "itemish")

		-- The area, a block of size 1: an 88-square pushed 48 forward.
		local rect = assembler:getRect(Rect.new(), 0, 0, 0)
		assert.equal(rect.width, 88)
		assert.equal(rect.x, 4, "-44 centred, plus 48 in facing 0's x")
		assert.equal(rect.y, -44)
		local turned = assembler:getRect(Rect.new(), 0, 0, 1)
		assert.equal(turned.x, -44)
		assert.equal(turned.y, 4, "facing 1 pushes it in y")

		assembler.region, assembler.sideRegion1, assembler.topRegion = "regionish", "sideish", "topish"
		local icons = assembler:icons()
		assert.equal(icons[1], "regionish")
		assert.equal(icons[2], "sideish")
		assert.equal(icons[3], "topish")

		assert.errors(function()
			assembler:canPlaceOn({}, Team.sharded, 0)
		end, "not yet ported (the world)")

		-- The two remotes reach an assembler's building only.
		local units, drones = 0, {}
		local made: any = {}
		function made.spawned(_self: any)
			units += 1
		end
		function made.droneSpawned(_self: any, id: number)
			table.insert(drones, id)
		end
		for _, tile in { {}, { build = made } } :: { any } do
			UnitAssembler.assemblerUnitSpawned(tile)
			UnitAssembler.assemblerDroneSpawned(tile, 1)
		end
		assert.equal(units + #drones, 0)
		setmetatable(made, UnitAssembler.buildClass)
		UnitAssembler.assemblerUnitSpawned({ build = made })
		UnitAssembler.assemblerDroneSpawned({ build = made }, 7)
		assert.equal(units, 1)
		assert.equal(drones[1], 7)
	end,

	["UnitAssembler.initCapacities and setBars follow its plans"] = function()
		build()
		local assembler = UnitAssembler.new("assemblercapacityish")
		local plan = UnitAssembler.AssemblerUnitPlan.new(UnitTypes.vanquish, 3000, Seq.new())
		plan.itemReq = { ItemStack.new(Items.titanium, 20) }
		plan.liquidReq = { LiquidStack.new(Liquids.water, f32(0.5)) }
		assembler.plans:add(plan)
		assembler.liquidFilter = table.create(Vars.content:liquids().size, false)
		assembler:initCapacities()
		assert.equal(assembler.capacities[Items.titanium.id + 1], 40, "twice the stack")
		assert.equal(assembler.itemCapacity, 40)
		assert.equal(assembler.liquidFilter[Liquids.water.id + 1], true, "the plan's liquid passes the filter")

		assembler:setBars()
		assert.equal(assembler.barMap:containsKey("liquid"), false, "per-liquid bars replace the one")
		assert.equal(assembler.barMap:containsKey(`liquid-{Liquids.water.name}`), true)
		assert.equal(assembler.barMap:containsKey("progress"), true)
		assert.equal(assembler.barMap:containsKey("units"), true)

		local dry = UnitAssembler.new("dryassemblerish")
		dry:setBars()
		assert.equal(dry.barMap:containsKey("progress"), true, "no liquids to name, the rest holds")
	end,

	["UnitAssemblerModule has upstream's data and tier"] = function()
		build()
		local moduleBlock = UnitAssemblerModule.new("assemblermoduleish")
		assert.truthy(UnitAssemblerModule.instanceOf(moduleBlock))
		assert.truthy(PayloadBlock.instanceOf(moduleBlock))
		assert.equal(moduleBlock.tier, 1)
		assert.equal(moduleBlock.rotate, true)
		assert.equal(moduleBlock.rotateDraw, false)
		assert.equal(moduleBlock.acceptsPayload, true, "past PayloadBlock's false")
		assert.equal(moduleBlock.sideRegion1, nil)
		assert.equal(moduleBlock.sideRegion2, nil)

		moduleBlock.region, moduleBlock.topRegion = "regionish", "topish"
		local icons = moduleBlock:icons()
		assert.equal(icons[1], "regionish")
		assert.equal(icons[2], "topish")

		assert.errors(function()
			moduleBlock:canPlaceOn({ x = 0, y = 0 }, Team.sharded, 0)
		end, "not yet ported (the world)")
	end,

	["each block's setStats adds and removes Java's entries"] = function()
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
		byName.unitFactory = statBlock(UnitFactory.new("statshape-unit-factory"))
		local reconstructor = statBlock(Reconstructor.new("statshape-reconstructor"))
		reconstructor.constructTime = 600
		byName.reconstructor = reconstructor
		local tower = statBlock(RepairTower.new("statshape-repair-tower"))
		tower.range = 80
		tower.healAmount = 1
		byName.repairTower = tower
		local turret = statBlock(RepairTurret.new("statshape-repair-turret"))
		turret.repairRadius = 112
		turret.repairSpeed = f32(0.3)
		byName.repairTurret = turret
		byName.unitAssembler = statBlock(UnitAssembler.new("statshape-unit-assembler"))
		local moduleBlock = statBlock(UnitAssemblerModule.new("statshape-assembler-module"))
		moduleBlock.tier = 2
		byName.unitAssemblerModule = moduleBlock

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
		assert.equal(seen, 6, "every Java unit case replayed")
		assert.equal(reconstructor.stats.timePeriod, 600, "a reconstructor's period is its construct time")

		-- The factories' and the assembler's output values are StatValues: calling one waits
		-- for the UI tables.
		local function statValues(block: any, statName: string): any
			for _, entry in block.stats:toMap():entries() do
				for _, inner in entry.value:entries() do
					if inner.key.name == statName then
						return inner.value
					end
				end
			end
			return nil
		end
		for _, name in { "unitFactory", "reconstructor", "unitAssembler" } do
			local outputValues = statValues(byName[name], "output")
			assert.equal(outputValues.size, 1, name)
			assert.errors(function()
				outputValues:get(0)({})
			end, "not yet ported (UI)", `{name}'s output value`)
		end

		-- A repair turret that accepts coolant drops a boosting consumer's booster entry,
		-- then takes its own booster line to the bundle text (its range and repair speed
		-- are already in).
		local cooled = statBlock(RepairTurret.new("statshape-repair-turret-cooled"))
		cooled.acceptCoolant = true
		local coolant = ConsumeLiquid.new(Liquids.water, f32(0.25))
		coolant:boost()
		cooled.consumers = { coolant }
		assert.errors(function()
			cooled:setStats()
		end, "not yet ported (Core.bundle)", "a cooled repair turret's booster line")
		local cooledShape = statshape.shape(cooled.stats)
		assert.truthy(string.find(cooledShape, "booster", 1, true) == nil, "the consumer's booster was removed")
		assert.truthy(
			string.find(cooledShape, "repairSpeed:1", 1, true) ~= nil,
			"the repair speed landed before the booster line"
		)
	end,

	["every unit block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose unit blocks this test holds to the dump.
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
			["mindustry.world.blocks.units.Reconstructor"] = true,
			["mindustry.world.blocks.units.RepairTower"] = true,
			["mindustry.world.blocks.units.RepairTurret"] = true,
			["mindustry.world.blocks.units.UnitAssembler"] = true,
			["mindustry.world.blocks.units.UnitAssemblerModule"] = true,
			["mindustry.world.blocks.units.UnitCargoLoader"] = true,
			["mindustry.world.blocks.units.UnitCargoUnloadPoint"] = true,
			["mindustry.world.blocks.units.UnitFactory"] = true,
		}
		local mismatches, compared = parity.mismatches(skip)
		assert.truthy(compared > 0, "it compares the blocks")
		local wrong = {}
		for _, mismatch in mismatches do
			if ours[mismatch.class] then
				-- The check expects the tech trees' planets; a block in no tree gets its planet
				-- from Block.postInit instead, and is held to the dump below (PowerBlocks.spec).
				if mismatch.field ~= "shownPlanets" then
					table.insert(wrong, `{mismatch.ref}: {mismatch.why}`)
				end
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n"))

		-- By hand: the classes are the ported ones, each block's shownPlanets is Java's, and
		-- init's wiring is real: the factories' and reconstructors' derived capacities, the
		-- assembler's clip over its area, and the repair turret's conditional power.
		local content = Vars.content
		local classes = {
			["unit-cargo-loader"] = UnitCargoLoader,
			["unit-cargo-unload-point"] = UnitCargoUnloadPoint,
			["ground-factory"] = UnitFactory,
			["air-factory"] = UnitFactory,
			["naval-factory"] = UnitFactory,
			["tank-fabricator"] = UnitFactory,
			["ship-fabricator"] = UnitFactory,
			["mech-fabricator"] = UnitFactory,
			["additive-reconstructor"] = Reconstructor,
			["multiplicative-reconstructor"] = Reconstructor,
			["exponential-reconstructor"] = Reconstructor,
			["tetrative-reconstructor"] = Reconstructor,
			["tank-refabricator"] = Reconstructor,
			["ship-refabricator"] = Reconstructor,
			["mech-refabricator"] = Reconstructor,
			["prime-refabricator"] = Reconstructor,
			["repair-point"] = RepairTurret,
			["repair-turret"] = RepairTurret,
			["tank-assembler"] = UnitAssembler,
			["ship-assembler"] = UnitAssembler,
			["mech-assembler"] = UnitAssembler,
			["basic-assembler-module"] = UnitAssemblerModule,
			["unit-repair-tower"] = RepairTower,
		}
		local names = {}
		for name in classes do
			table.insert(names, name)
		end
		table.sort(names)
		for _, name in names do
			local block = content:block(name)
			assert.truthy(block ~= nil, name)
			assert.truthy(classes[name].instanceOf(block), name)
			assert.equal(ContentData.isStandIn(block), false, name)
			assert.equal(
				parity.compare(initializedBlock(name).shownPlanets, block.shownPlanets),
				nil,
				`{name}'s shownPlanets`
			)
		end

		local groundFactory = content:block("ground-factory") :: any
		assert.equal(groundFactory.itemCapacity, 60)
		assert.equal(
			groundFactory.capacities[Items.silicon.id + 1],
			initializedBlock("ground-factory").capacities[Items.silicon.id + 1]
		)
		assert.equal(groundFactory.plans.size, 3)
		assert.truthy(rawequal(groundFactory.plans:get(0).unit, UnitTypes.dagger))
		local additive = content:block("additive-reconstructor") :: any
		assert.equal(additive.itemCapacity, 80, "twice its 40-silicon consumer stack")
		assert.equal(additive.upgrades.size, 7)
		local tankAssembler = content:block("tank-assembler") :: any
		assert.equal(tankAssembler.clipSize, 264, "(areaSize + 1) tiles over the assembly area")
		assert.truthy(tankAssembler.consPayload ~= nil, "init installed the payload consumer")
		assert.truthy(tankAssembler.consItem ~= nil)
		local repairTurret = content:block("repair-turret") :: any
		assert.truthy(ConsumePowerCondition.instanceOf(repairTurret.consPower), "init ran")
	end,
}
