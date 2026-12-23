--!strict
-- Rodustry: original file (GPL-3.0).
-- The power blocks (src/core/world/blocks/power: PowerBlock, PowerDistributor,
-- PowerGenerator, ConsumeGenerator, HeaterGenerator, SolarGenerator, ThermalGenerator,
-- ImpactReactor, NuclearReactor, VariableReactor, Battery, PowerNode, LongPowerNode,
-- BeamNode, PowerDiode, LightBlock): their defaults and constructors, the inits that wire
-- consumers, lights and clip sizes, the live arithmetic (the displayed productions,
-- ImpactReactor's statWarmup against JDK 21's float bits, PowerDiode's bar fraction,
-- LightBlock's minimap color and color config, PowerNode's plan clip), the stored bar
-- slots, each block's setStats held to Java's stats vectors by shape, and every power
-- block in a content build held to Java's initialized content dump
-- through the content check's compare (tools/content/parity.luau), which "block" pending
-- whole would otherwise skip, a battery's init-made drawer included.
-- The content build also proves Block's dumped-filter reinstall: the combustion, steam and
-- rtg generators carry ConsumeItemFlammable, ConsumeItemExplode and ConsumeItemRadioactive
-- whose dumped filters are $lambda markers their apply would call as tables.

local assert = require("../../../../assert")
local drawn = require("../../../../drawn")
local keep = require("../../../../keep")
local Attribute = require("../../../../../src/core/world/meta/Attribute")
local Battery = require("../../../../../src/core/world/blocks/power/Battery")
local BeamNode = require("../../../../../src/core/world/blocks/power/BeamNode")
local Block = require("../../../../../src/core/world/Block")
local BlockFlag = require("../../../../../src/core/world/meta/BlockFlag")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local Color = require("../../../../../src/core/arc/graphics/Color")
local ConsumeGenerator = require("../../../../../src/core/world/blocks/power/ConsumeGenerator")
local ConsumePower = require("../../../../../src/core/world/consumers/ConsumePower")
local ConsumeItemFlammable = require("../../../../../src/core/world/consumers/ConsumeItemFlammable")
local ConsumeLiquidFilter = require("../../../../../src/core/world/consumers/ConsumeLiquidFilter")
local ContentData = require("../../../../../src/core/content/ContentData")
local DrawDefault = require("../../../../../src/core/world/draw/DrawDefault")
local DrawHeatOutput = require("../../../../../src/core/world/draw/DrawHeatOutput")
local DrawMulti = require("../../../../../src/core/world/draw/DrawMulti")
local DrawPlasma = require("../../../../../src/core/world/draw/DrawPlasma")
local DrawPower = require("../../../../../src/core/world/draw/DrawPower")
local DrawRegion = require("../../../../../src/core/world/draw/DrawRegion")
local Env = require("../../../../../src/core/world/meta/Env")
local Fx = require("../../../../../src/core/content/Fx")
local HeaterGenerator = require("../../../../../src/core/world/blocks/power/HeaterGenerator")
local ImpactReactor = require("../../../../../src/core/world/blocks/power/ImpactReactor")
local Layer = require("../../../../../src/core/graphics/Layer")
local LightBlock = require("../../../../../src/core/world/blocks/power/LightBlock")
local LiquidStack = require("../../../../../src/core/type/LiquidStack")
local LongPowerNode = require("../../../../../src/core/world/blocks/power/LongPowerNode")
local NuclearReactor = require("../../../../../src/core/world/blocks/power/NuclearReactor")
local Num = require("../../../../../src/core/java/Num")
local Pal = require("../../../../../src/core/graphics/Pal")
local PowerBlock = require("../../../../../src/core/world/blocks/power/PowerBlock")
local PowerDiode = require("../../../../../src/core/world/blocks/power/PowerDiode")
local PowerDistributor = require("../../../../../src/core/world/blocks/power/PowerDistributor")
local PowerGenerator = require("../../../../../src/core/world/blocks/power/PowerGenerator")
local PowerNode = require("../../../../../src/core/world/blocks/power/PowerNode")
local Point2 = require("../../../../../src/core/arc/math/geom/Point2")
local PowerModule = require("../../../../../src/core/world/modules/PowerModule")
local SolarGenerator = require("../../../../../src/core/world/blocks/power/SolarGenerator")
local Stat = require("../../../../../src/core/world/meta/Stat")
local Stats = require("../../../../../src/core/world/meta/Stats")
local TargetPriority = require("../../../../../src/core/entities/TargetPriority")
local Team = require("../../../../../src/core/game/Team")
local ThermalGenerator = require("../../../../../src/core/world/blocks/power/ThermalGenerator")
local Tile = require("../../../../../src/core/world/Tile")
local VariableReactor = require("../../../../../src/core/world/blocks/power/VariableReactor")
local Vars = require("../../../../../src/core/Vars")
local World = require("../../../../../src/core/core/World")
local fs = require("@lune/fs")
local json = require("../../../../../tools/json")
local lib = require("../../../../../tools/content/lib")
local statshape = require("../../../../statshape")
local parity = require("../../../../../tools/content/parity")
local sounds = require("../../../../sounds")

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

return keep({ Vars }, {
	["PowerBlock and PowerDistributor set the base power flags"] = function()
		build()
		local block = PowerBlock.new("plainish")
		assert.truthy(PowerBlock.instanceOf(block))
		assert.equal(block.update, true)
		assert.equal(block.solid, true)
		assert.equal(block.hasPower, true)
		assert.truthy(rawequal(block.group, BlockGroup.power))
		assert.equal(block.consumesPower, true, "Block's default, kept")
		assert.equal(block.outputsPower, false)

		local dist = PowerDistributor.new("distish")
		assert.truthy(PowerDistributor.instanceOf(dist))
		assert.truthy(PowerBlock.instanceOf(dist))
		assert.equal(dist.consumesPower, false)
		assert.equal(dist.outputsPower, true)
	end,

	["PowerGenerator has upstream's defaults, and setBars stores its power bar"] = function()
		build()
		local gen = PowerGenerator.new("gennish")
		assert.truthy(PowerGenerator.instanceOf(gen))
		assert.truthy(PowerDistributor.instanceOf(gen))
		assert.equal(gen.powerProduction, 0)
		assert.truthy(rawequal(gen.generationType, Stat.basePowerGeneration))
		assert.truthy(DrawDefault.instanceOf(gen.drawer))
		assert.equal(gen.explosionRadius, 12)
		assert.equal(gen.explosionDamage, 0)
		assert.truthy(rawequal(gen.explodeEffect, Fx.none))
		assert.equal(sounds.name(gen.explodeSound), "none")
		assert.equal(gen.explosionPuddles, 10)
		assert.equal(gen.explosionPuddleRange, 16, "two tiles")
		assert.equal(gen.explosionPuddleAmount, 100)
		assert.equal(gen.explosionPuddleLiquid, nil)
		assert.equal(gen.explosionMinWarmup, 0)
		assert.equal(gen.explosionShake, 0)
		assert.equal(gen.explosionShakeDuration, 6)
		assert.equal(gen.explosionBreaksProps, true)
		assert.equal(gen.explosionScorchSize, 0)
		assert.equal(gen.explosionIgnitionChance, 0)
		assert.equal(gen.explosionScaleIgnitionChance, true)
		assert.equal(gen.explosionSpeed, f32(0.4))
		assert.equal(gen.explosionFireballs, 0)
		assert.equal(gen.sync, true)
		assert.equal(gen.baseExplosiveness, 5)
		assert.equal(gen.flags:contains(BlockFlag.generator), true)
		assert.equal(gen.flags:contains(BlockFlag.reactor), false)
		assert.equal(gen:getDisplayedPowerProduction(), 0)
		gen.powerProduction = f32(2.5)
		assert.equal(gen:getDisplayedPowerProduction(), f32(2.5))
		assert.equal(gen:outputsItems(), false)
		gen:setStats()
		assert.equal(gen.stats.useCategories, true, "setStats runs")
		drawn.withAtlas({ gen.name }, function()
			gen:load()
			assert.equal(drawn.regionNames(gen:icons()), { gen.name })
		end)

		gen:init()
		assert.truthy(gen.barMap:containsKey("power"))
		assert.errors(function()
			gen.barMap:get("power")({})
		end, "not yet ported (UI)")
	end,

	["ConsumeGenerator's init finds its filters, shares its multipliers and lights up"] = function()
		build()
		local content = Vars.content
		local gen = ConsumeGenerator.new("burnish")
		assert.truthy(ConsumeGenerator.instanceOf(gen))
		assert.equal(gen.itemDuration, 120)
		assert.equal(gen.warmupSpeed, f32(0.05))
		assert.equal(gen.effectChance, f32(0.01))
		assert.truthy(rawequal(gen.generateEffect, Fx.none))
		assert.truthy(rawequal(gen.consumeEffect, Fx.none))
		assert.equal(gen.generateEffectRange, 3)
		assert.equal(gen.baseLightRadius, 65)
		assert.equal(gen.outputLiquid, nil)
		assert.equal(gen.explodeOnFull, false)
		assert.equal(gen.filterItem, nil)
		assert.equal(gen.filterLiquid, nil)
		assert.equal(gen.itemDurationMultipliers.size, 0)

		local flammable = gen:consume(ConsumeItemFlammable.new())
		local liquids = gen:consume(ConsumeLiquidFilter.new(function(_liquid: any): boolean
			return true
		end, f32(0.1)))
		local water = content:liquid("water")
		gen.outputLiquid = LiquidStack.new(water, f32(0.1))
		gen.explodeOnFull = true
		gen.size = 2
		gen:init()
		assert.truthy(rawequal(gen.filterItem, flammable))
		assert.truthy(rawequal(gen.filterLiquid, liquids))
		assert.truthy(
			rawequal(flammable.itemDurationMultipliers, gen.itemDurationMultipliers),
			"init hands the consumer the block's own map"
		)
		assert.equal(gen.outputsLiquid, true)
		assert.equal(gen.hasLiquids, true)
		assert.truthy(rawequal(gen.explosionPuddleLiquid, water), "explodeOnFull takes the output liquid")
		assert.equal(gen.emitLight, true)
		assert.equal(gen.lightRadius, 130, "the base radius times the size")
		assert.truthy(gen.barMap:containsKey("liquid-water"), "the output liquid's bar")
		gen:setStats()
		assert.equal(gen.stats.useCategories, true, "setStats runs")
	end,

	["HeaterGenerator turns to face its heat and stores its heat bar"] = function()
		build()
		local gen = HeaterGenerator.new("warmish")
		assert.truthy(HeaterGenerator.instanceOf(gen))
		assert.truthy(ConsumeGenerator.instanceOf(gen))
		assert.equal(gen.heatOutput, 10)
		assert.equal(gen.warmupRate, f32(0.15))
		assert.truthy(DrawMulti.instanceOf(gen.drawer))
		assert.truthy(DrawDefault.instanceOf(gen.drawer.drawers[1]))
		assert.truthy(DrawHeatOutput.instanceOf(gen.drawer.drawers[2]))
		assert.equal(gen.rotateDraw, false)
		assert.equal(gen.rotate, true)
		assert.equal(gen.canOverdrive, false)
		assert.equal(gen.drawArrow, true)
		assert.equal(gen:rotatedOutput(0, 0), false)
		gen:init()
		assert.truthy(gen.barMap:containsKey("heat"))
		assert.errors(function()
			gen.barMap:get("heat")({})
		end, "not yet ported (UI)")
		gen:setStats()
		assert.equal(gen.stats.useCategories, true, "setStats runs")
	end,

	["SolarGenerator drops the generator flag and works anywhere"] = function()
		build()
		local gen = SolarGenerator.new("sunnish")
		assert.truthy(SolarGenerator.instanceOf(gen))
		assert.truthy(PowerGenerator.instanceOf(gen))
		assert.equal(gen.flags.size, 0)
		assert.equal(gen.envEnabled, Env.any)
		gen:setStats()
		assert.equal(gen.stats.useCategories, true, "setStats runs")
	end,

	["ThermalGenerator scales its displayed production and clips its light past init"] = function()
		build()
		local content = Vars.content
		local gen = ThermalGenerator.new("thermish")
		assert.truthy(ThermalGenerator.instanceOf(gen))
		assert.truthy(rawequal(gen.generateEffect, Fx.none))
		assert.equal(gen.effectChance, f32(0.05))
		assert.equal(gen.minEfficiency, 0)
		assert.equal(gen.displayEfficiencyScale, 1)
		assert.equal(gen.displayEfficiency, true)
		assert.equal(gen.outputLiquid, nil)
		assert.truthy(rawequal(gen.attribute, Attribute.heat))
		assert.equal(gen.noUpdateDisabled, true)
		gen.powerProduction = 9
		gen.displayEfficiencyScale = 4
		assert.equal(gen:getDisplayedPowerProduction(), f32(2.25))
		local function ground(floor: string): any
			local tile: any = Tile.new(0, 0)
			tile.floorField = content:block(floor)
			return tile
		end
		-- only where the ground gives more than minEfficiency
		assert.equal(gen:canPlaceOn(ground("stone"), nil, 0), false)
		assert.equal(gen:canPlaceOn(ground("hotrock"), nil, 0), true)
		gen.minEfficiency = content:block("hotrock").attributes:get(Attribute.heat)
		assert.equal(gen:canPlaceOn(ground("hotrock"), nil, 0), false)
		assert.equal(gen:canPlaceOn(ground("magmarock"), nil, 0), true)
		gen.minEfficiency = 0

		gen.outputLiquid = LiquidStack.new(content:liquid("water"), f32(0.1))
		gen.size = 2
		gen:init()
		assert.equal(gen.outputsLiquid, true)
		assert.equal(gen.hasLiquids, true)
		assert.equal(gen.emitLight, true)
		-- 45 * size 2 * 2 * 2, past Block's own light clip
		assert.equal(gen.lightClipSize, 360)
		gen:setStats()
		assert.equal(gen.stats.useCategories, true, "setStats runs")
	end,

	["ImpactReactor takes power to make power, and statWarmup is Java's to the bit"] = function()
		build()
		local gen = ImpactReactor.new("impactish")
		assert.truthy(ImpactReactor.instanceOf(gen))
		assert.equal(gen.timerUse, 1, "Block's dump timer took 0")
		assert.equal(gen.timers, 2)
		assert.equal(gen.warmupSpeed, f32(0.001))
		assert.equal(gen.itemDuration, 60)
		assert.equal(gen.hasPower, true)
		assert.equal(gen.hasLiquids, true)
		assert.equal(gen.liquidCapacity, 30)
		assert.equal(gen.hasItems, true)
		assert.equal(gen.outputsPower, true)
		assert.equal(gen.consumesPower, true)
		assert.equal(gen.flags:contains(BlockFlag.reactor), true)
		assert.equal(gen.flags:contains(BlockFlag.generator), true)
		assert.equal(gen.lightRadius, 115)
		assert.equal(gen.emitLight, true)
		assert.equal(gen.envEnabled, Env.any)
		assert.truthy(DrawMulti.instanceOf(gen.drawer))
		assert.truthy(DrawRegion.instanceOf(gen.drawer.drawers[1]))
		assert.equal(gen.drawer.drawers[1].suffix, "-bottom")
		assert.truthy(DrawPlasma.instanceOf(gen.drawer.drawers[2]))
		assert.truthy(DrawDefault.instanceOf(gen.drawer.drawers[3]))
		assert.equal(gen.explosionShake, 6)
		assert.equal(gen.explosionShakeDuration, 16)
		assert.equal(gen.explosionDamage, 7600)
		assert.equal(gen.explosionMinWarmup, f32(0.3))
		assert.truthy(rawequal(gen.explodeEffect, Fx.impactReactorExplosion))
		assert.equal(sounds.name(gen.explodeSound), "explosionReactor2")

		-- JDK 21: -(float)Math.log(progress) / 0.001f / 60f, by float bits.
		assert.equal(Num.floatToIntBits(gen:statWarmup(1)), -2147483648, "log(1) negated is -0")
		assert.equal(Num.floatToIntBits(gen:statWarmup(f32(0.5))), 1094244057)
		assert.equal(Num.floatToIntBits(gen:statWarmup(f32(0.1))), 1108967795)
		assert.equal(Num.floatToIntBits(gen:statWarmup(f32(0.01))), 1117356403)
		assert.equal(Num.floatToIntBits(gen:statWarmup(f32(0.001))), 1122386477)
		assert.equal(Num.floatToIntBits(gen:statWarmup(2)), -1053239591)
		gen.warmupSpeed = f32(0.05)
		assert.equal(gen:statWarmup(f32(0.1)), f32(0.76752836))

		gen.stats = {}
		gen:init()
		assert.equal(gen.stats.timePeriod, 60, "setBars copies the item duration")
		assert.truthy(gen.barMap:containsKey("power"))
		gen.stats = Stats.new()
		gen:setStats()
		assert.equal(gen.stats.useCategories, true, "setStats runs")
		assert.equal(gen.stats.timePeriod, 60, "the item duration is the stats' period")
	end,

	["NuclearReactor burns thorium, heats, and stores its heat bar"] = function()
		build()
		local content = Vars.content
		local gen = NuclearReactor.new("thorish")
		assert.truthy(NuclearReactor.instanceOf(gen))
		assert.equal(gen.timerFuel, 1)
		assert.equal(gen.timers, 2)
		assert.equal(gen.lightColor:toString(), "7f19eaff")
		assert.equal(gen.coolColor.a, 0)
		assert.equal(gen.coolColor.r, 1)
		assert.equal(gen.hotColor:toString(), "ff9575a3")
		assert.equal(gen.itemDuration, 120)
		assert.equal(gen.heating, f32(0.01))
		assert.equal(gen.heatOutput, 8)
		assert.equal(gen.heatWarmupRate, 1)
		assert.equal(gen.heatConsumeRate, 10)
		assert.equal(gen.ambientCooldownTime, 1200)
		assert.equal(gen.smokeThreshold, f32(0.3))
		assert.equal(gen.flashThreshold, f32(0.46))
		assert.equal(gen.coolantPower, f32(0.5))
		assert.truthy(rawequal(gen.fuelItem, content:item("thorium")))
		assert.equal(gen.topRegion, nil)
		assert.equal(gen.lightsRegion, nil)
		assert.equal(gen.itemCapacity, 30)
		assert.equal(gen.liquidCapacity, 30)
		assert.equal(gen.hasItems, true)
		assert.equal(gen.hasLiquids, true)
		assert.equal(gen.rebuildable, false)
		assert.equal(gen.flags:contains(BlockFlag.reactor), true)
		assert.equal(gen.schematicPriority, -5)
		assert.equal(gen.envEnabled, Env.any)
		assert.equal(gen.explosionRadius, 19)
		assert.equal(gen.explosionDamage, 5000)
		assert.truthy(rawequal(gen.explodeEffect, Fx.reactorExplosion))
		gen:init()
		assert.truthy(gen.barMap:containsKey("heat"))
		gen:setStats()
		assert.equal(gen.stats.useCategories, true, "setStats runs")
	end,

	["VariableReactor starts at full production and stores both of its bars"] = function()
		build()
		local content = Vars.content
		local gen = VariableReactor.new("fluxish")
		assert.truthy(VariableReactor.instanceOf(gen))
		assert.equal(gen.maxHeat, 100)
		assert.equal(gen.unstableSpeed, f32(f32(1 / 60) / 3))
		assert.equal(gen.warmupSpeed, f32(0.1))
		assert.truthy(rawequal(gen.effect, Fx.fluxVapor))
		assert.equal(gen.effectChance, f32(0.05))
		assert.equal(gen.effectColor:toString(), "ffdf9dff")
		assert.equal(gen.flashThreshold, f32(0.01))
		assert.equal(gen.flashAlpha, f32(0.4))
		assert.equal(gen.flashSpeed, 7)
		assert.truthy(rawequal(gen.flashColor1, Color.red))
		assert.equal(gen.flashColor2:toString(), "89e8b6ff")
		assert.equal(gen.lightsRegion, nil)
		assert.equal(gen.powerProduction, 20)
		assert.equal(gen.rebuildable, false)
		assert.equal(gen.explosionRadius, 16)
		assert.equal(gen.explosionDamage, 1500)
		assert.equal(gen.explodeEffect, nil, "its MultiEffect isn't ported")
		assert.equal(gen.explosionPuddles, 70)
		assert.equal(gen.explosionPuddleRange, 48, "six tiles")
		assert.truthy(rawequal(gen.explosionPuddleLiquid, content:liquid("slag")))
		assert.equal(gen.explosionPuddleAmount, 100)
		gen:init()
		assert.truthy(gen.barMap:containsKey("instability"))
		assert.truthy(gen.barMap:containsKey("heat"))
		gen:setStats()
		assert.equal(gen.stats.useCategories, true, "setStats runs")
	end,

	["Battery stores without updating, and init installs its drawer"] = function()
		build()
		local bat = Battery.new("battish")
		assert.truthy(Battery.instanceOf(bat))
		assert.truthy(PowerDistributor.instanceOf(bat))
		assert.equal(bat.drawer, nil)
		assert.equal(bat.emptyLightColor:toString(), "f8c266ff")
		assert.equal(bat.fullLightColor:toString(), "fb9567ff")
		assert.equal(bat.outputsPower, true)
		assert.equal(bat.consumesPower, true, "past PowerDistributor's false")
		assert.equal(bat.canOverdrive, false)
		assert.equal(bat.flags:contains(BlockFlag.battery), true)
		assert.truthy(bit32.band(bat.envEnabled, Env.space) ~= 0)
		assert.equal(bat.destructible, true)
		assert.equal(bat.update, false)
		bat:init()
		assert.truthy(DrawMulti.instanceOf(bat.drawer), "checkDrawDefault ran in init")
		assert.truthy(DrawDefault.instanceOf(bat.drawer.drawers[1]))
		assert.truthy(DrawPower.instanceOf(bat.drawer.drawers[2]))
		assert.truthy(
			rawequal(bat.drawer.drawers[2].emptyLightColor, bat.emptyLightColor),
			"the light colors are the battery's own"
		)
		assert.truthy(rawequal(bat.drawer.drawers[2].fullLightColor, bat.fullLightColor))
		assert.truthy(DrawRegion.instanceOf(bat.drawer.drawers[3]))
		assert.equal(bat.drawer.drawers[3].suffix, "-top")
		drawn.withAtlas({ bat.name, bat.name .. "-top" }, function()
			bat:load()
			assert.equal(drawn.regionNames(bat:icons()), { bat.name, bat.name .. "-top" }, "each drawer's icons")
		end)
	end,

	["PowerNode links by config, clips to its laser range, and stores its bars"] = function()
		build()
		-- Initializing the game's nodes, which earlier specs do, raises it. Making one doesn't.
		PowerNode.maxRange = 0
		local node = PowerNode.new("nodish")
		assert.truthy(PowerNode.instanceOf(node))
		assert.truthy(PowerBlock.instanceOf(node))
		assert.equal(node.laser, nil)
		assert.equal(node.laserEnd, nil)
		assert.equal(node.laserRange, 6)
		assert.equal(node.maxNodes, 3)
		assert.equal(node.autolink, true)
		assert.equal(node.drawRange, true)
		assert.equal(node.sameBlockConnection, false)
		assert.equal(node.laserScale, f32(0.25))
		assert.equal(node.useLod, true)
		assert.equal(node.powerLayer, Layer.power)
		assert.truthy(rawequal(node.laserColor1, Color.white))
		assert.truthy(rawequal(node.laserColor2, Pal.powerLight))
		assert.equal(node.configurable, true)
		assert.equal(node.ignoreResizeConfig, true)
		assert.equal(node.consumesPower, false)
		assert.equal(node.outputsPower, false)
		assert.equal(node.canOverdrive, false)
		assert.equal(node.swapDiagonalPlacement, true)
		assert.equal(node.schematicPriority, -10)
		assert.equal(node.drawDisabled, false)
		assert.truthy(bit32.band(node.envEnabled, Env.space) ~= 0)
		assert.equal(node.destructible, true)
		assert.equal(node.delayLandingConfig, true)
		assert.equal(node.drawCached, true)
		assert.equal(node.update, false)
		assert.equal(node.configurations.size, 2)
		assert.truthy(node.configurations:containsKey(Block.INTEGER))
		assert.truthy(node.configurations:containsKey(Block.POINT2_ARRAY))
		assert.equal(PowerNode.returnInt, 0)
		assert.equal(PowerNode.maxRange, 0)
		assert.truthy(PowerNode.graphs ~= nil)
		-- size 1: twice the laser range in world units, plus the block
		assert.equal(node:planConfigClipSize(), 104)
		node:setStats()
		assert.equal(node.stats.useCategories, true, "setStats runs")

		node:init()
		assert.equal(node.clipSize, 48, "the laser range in world units")
		assert.truthy(node.barMap:containsKey("power"))
		assert.truthy(node.barMap:containsKey("batteries"))
		assert.truthy(node.barMap:containsKey("connections"))
		assert.errors(function()
			node.barMap:get("power")({})
		end, "not yet ported (UI)")
	end,

	["PowerNode's configs link and unlink buildings in range, and merge and split their graphs"] = function()
		build()
		Vars.world = World.new()
		Vars.world:resize(20, 20)
		Vars.world.tiles:fill()
		local node = PowerNode.new("nodish")
		node:init()
		local other = PowerNode.new("nodish2")
		other.laserRange = 9
		other.maxNodes = 1
		other:init()

		local function place(block: any, x: number, y: number, team: any): any
			local tile = Vars.world:tile(x, y)
			local made: any = block:newBuilding()
			made.block = block
			made.tile = tile
			made.team = team
			made.x, made.y = x * Vars.tilesize, y * Vars.tilesize
			made.power = PowerModule.new()
			made.power.graph:add(made)
			tile.blockField = block
			tile.build = made
			return made
		end

		local a = place(node, 2, 2, Team.sharded)
		local b = place(node, 8, 2, Team.sharded)
		local far = place(node, 2, 11, Team.sharded)
		local wide = place(other, 11, 2, Team.sharded)
		local enemy = place(node, 3, 3, Team.crux)

		assert.equal(node:linkValid(a, a), false, "itself")
		assert.equal(node:linkValid(a, nil), false, "nothing")
		assert.equal(node:linkValid(a, enemy), false, "another team")
		assert.equal(node:linkValid(a, b), true)
		assert.equal(node:linkValid(a, far), false, "9 tiles off, past a range of 6")
		assert.equal(node:linkValid(a, wide), true, "in the other node's range, if not in this one's")
		node.sameBlockConnection = true
		assert.equal(node:linkValid(a, wide), false, "another block")
		node.sameBlockConnection = false

		local link = node.configurations:get(Block.INTEGER)
		link(a, wide:pos())
		assert.truthy(a:linked(wide) and wide:linked(a), "both ends hold the link")
		assert.truthy(rawequal(a.power.graph, wide.power.graph))
		assert.equal(node:linkValid(b, wide), false, "it is full")
		assert.equal(node:linkValid(b, wide, false), true, "unless fullness is not asked about")
		assert.equal(node:linkValid(a, wide), true, "a full node's own link stays valid")
		link(b, wide:pos())
		assert.equal(b.power.links.size, 0)
		link(a, far:pos())
		assert.equal(a.power.links.size, 1, "out of range")

		local config = a:config()
		assert.equal(#config, 1)
		assert.equal(config[1].x, 9)
		assert.equal(config[1].y, 0)

		link(a, wide:pos())
		assert.equal(a.power.links.size, 0, "the same config unlinks")
		assert.equal(wide.power.links.size, 0)
		assert.equal(rawequal(a.power.graph, wide.power.graph), false)
		assert.equal(a.power.graph.all.size, 1)
		assert.equal(wide.power.graph.all.size, 1)

		-- a point list replaces what was linked
		link(a, wide:pos())
		node.configurations:get(Block.POINT2_ARRAY)(a, { Point2.new(6, 0) })
		assert.equal(a.power.links.size, 1)
		assert.truthy(a:linked(b) and b:linked(a))
		assert.equal(wide.power.links.size, 0)
		assert.truthy(rawequal(a.power.graph, b.power.graph))
	end,

	["LongPowerNode glows and draws no range"] = function()
		build()
		local node = LongPowerNode.new("beamish")
		assert.truthy(LongPowerNode.instanceOf(node))
		assert.truthy(PowerNode.instanceOf(node))
		assert.equal(node.glow, nil)
		assert.equal(node.glowColor:toString(), "cbfd8172")
		assert.equal(node.glowScl, 16)
		assert.equal(node.glowMag, f32(0.6))
		assert.equal(node.drawRange, false)
		drawn.withAtlas({ "power-beam", "power-beam-end" }, function()
			node:load()
			assert.equal(node.laser.name, "power-beam", "a node without a beam of its own takes the common one")
			assert.equal(node.laserEnd.name, "power-beam-end")
		end)
		drawn.withAtlas({ "beamish-beam", "beamish-beam-end", "power-beam", "power-beam-end" }, function()
			node:load()
			assert.equal(node.laser.name, "beamish-beam")
			assert.equal(node.laserEnd.name, "beamish-beam-end")
		end)
	end,

	["BeamNode passes under bullets and clips a tile past its range"] = function()
		build()
		local node = BeamNode.new("beamnish")
		assert.truthy(BeamNode.instanceOf(node))
		assert.truthy(PowerBlock.instanceOf(node))
		assert.equal(node.range, 5)
		assert.equal(node.laser, nil)
		assert.truthy(rawequal(node.laserColor1, Color.white))
		assert.equal(node.laserColor2:toString(), "ffd9c2ff")
		assert.equal(node.pulseScl, 7)
		assert.equal(node.pulseMag, f32(0.05))
		assert.equal(node.laserWidth, f32(0.4))
		assert.equal(node.consumesPower, false)
		assert.equal(node.outputsPower, false)
		assert.equal(node.drawDisabled, false)
		assert.truthy(bit32.band(node.envEnabled, Env.space) ~= 0)
		assert.equal(node.allowDiagonal, false)
		assert.equal(node.underBullets, true)
		assert.equal(node.priority, TargetPriority.transport)
		assert.equal(BeamNode.maxRange, 30)
		node:init()
		-- the block, plus twice (range + 1) tiles
		assert.equal(node.clipSize, 104)
		assert.truthy(node.barMap:containsKey("power"))
		assert.truthy(node.barMap:containsKey("batteries"))
		node:setStats()
		assert.equal(node.stats.useCategories, true, "setStats runs")
	end,

	["PowerDiode is insulated, and bar reads a side's stored fraction"] = function()
		build()
		local diode = PowerDiode.new("diodish")
		assert.truthy(PowerDiode.instanceOf(diode))
		assert.truthy(Block.instanceOf(diode))
		assert.equal(PowerBlock.instanceOf(diode), false, "a Block directly, not a PowerBlock")
		assert.equal(diode.arrow, nil)
		assert.equal(diode.rotate, true)
		assert.equal(diode.update, true)
		assert.equal(diode.solid, true)
		assert.equal(diode.insulated, true)
		assert.truthy(rawequal(diode.group, BlockGroup.power))
		assert.equal(diode.noUpdateDisabled, true)
		assert.equal(diode.schematicPriority, 10)
		assert.truthy(bit32.band(diode.envEnabled, Env.space) ~= 0)

		assert.equal(diode:bar(nil), 0, "no building on that side")
		assert.equal(diode:bar({ block = { hasPower = false } }), 0, "no power on that side")
		local fakeBuild: any = {
			block = { hasPower = true },
			power = {
				graph = {
					getLastPowerStored = function(_self: any): number
						return 30
					end,
					getTotalBatteryCapacity = function(_self: any): number
						return 40
					end,
				},
			},
		}
		assert.equal(diode:bar(fakeBuild), f32(0.75))
		diode:init()
		assert.truthy(diode.barMap:containsKey("back"))
		assert.truthy(diode.barMap:containsKey("front"))
	end,

	["LightBlock lights by its radius, and its color config and minimap color are live"] = function()
		build()
		local light = LightBlock.new("lampish")
		assert.truthy(LightBlock.instanceOf(light))
		assert.equal(light.brightness, f32(0.9))
		assert.equal(light.radius, 200)
		assert.equal(light.topRegion, nil)
		assert.equal(light.hasPower, true)
		assert.equal(light.update, true)
		assert.equal(light.configurable, true)
		assert.equal(light.saveConfig, true)
		assert.truthy(bit32.band(light.envEnabled, Env.space) ~= 0)
		assert.equal(light.swapDiagonalPlacement, true)
		local fakeBuild: any = {}
		light.configurations:get(Block.INTEGER)(fakeBuild, 0x123456)
		assert.equal(fakeBuild.color, 0x123456, "the int config is the building's color")
		assert.equal(light:minimapColor({ build = nil }), 0)
		assert.equal(light:minimapColor({ build = { color = 0x12345600 } }), Num.int32(0x123456ff), "alpha forced on")
		light:init()
		assert.equal(light.lightRadius, 500, "the radius times 2.5")
		assert.equal(light.lightClipSize, 1500)
		assert.equal(light.emitLight, true)
	end,

	["every power block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose power blocks this test holds to the dump.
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
			["mindustry.world.blocks.power.Battery"] = true,
			["mindustry.world.blocks.power.BeamNode"] = true,
			["mindustry.world.blocks.power.ConsumeGenerator"] = true,
			["mindustry.world.blocks.power.HeaterGenerator"] = true,
			["mindustry.world.blocks.power.ImpactReactor"] = true,
			["mindustry.world.blocks.power.LightBlock"] = true,
			["mindustry.world.blocks.power.LongPowerNode"] = true,
			["mindustry.world.blocks.power.NuclearReactor"] = true,
			["mindustry.world.blocks.power.PowerDiode"] = true,
			["mindustry.world.blocks.power.PowerNode"] = true,
			["mindustry.world.blocks.power.SolarGenerator"] = true,
			["mindustry.world.blocks.power.ThermalGenerator"] = true,
			["mindustry.world.blocks.power.VariableReactor"] = true,
		}
		local mismatches, compared = parity.mismatches(skip)
		assert.truthy(compared > 0, "it compares the blocks")
		local wrong = {}
		for _, mismatch in mismatches do
			if ours[mismatch.class] then
				-- The check expects the tech trees' planets; a block in no tree gets its planet from
				-- Block.postInit instead, and is held to the dump below (Turrets.spec).
				if mismatch.field ~= "shownPlanets" then
					table.insert(wrong, `{mismatch.ref}: {mismatch.why}`)
				end
			end
		end
		assert.equal(#wrong, 0, table.concat(wrong, "\n"))

		-- By hand: the classes are the ported ones, each block's shownPlanets is Java's, and
		-- init's wiring is real: the combustion generator's filter is its flammable consumer
		-- (whose dumped $lambda filter was reinstalled, so it knows coal from copper), the
		-- impact reactor's stats carry its item duration, and a battery's drawer is the
		-- DrawMulti its init made, its power drawer holding the battery's light colors.
		local content = Vars.content
		assert.truthy(PowerNode.instanceOf(content:block("power-node")))
		assert.truthy(LongPowerNode.instanceOf(content:block("beam-link")))
		assert.truthy(BeamNode.instanceOf(content:block("beam-node")))
		assert.truthy(PowerDiode.instanceOf(content:block("diode")))
		assert.truthy(Battery.instanceOf(content:block("battery")))
		assert.truthy(ConsumeGenerator.instanceOf(content:block("combustion-generator")))
		assert.truthy(HeaterGenerator.instanceOf(content:block("neoplasia-reactor")))
		assert.truthy(SolarGenerator.instanceOf(content:block("solar-panel")))
		assert.truthy(ThermalGenerator.instanceOf(content:block("thermal-generator")))
		assert.truthy(NuclearReactor.instanceOf(content:block("thorium-reactor")))
		assert.truthy(ImpactReactor.instanceOf(content:block("impact-reactor")))
		assert.truthy(VariableReactor.instanceOf(content:block("flux-reactor")))
		assert.truthy(LightBlock.instanceOf(content:block("illuminator")))
		local combustion = content:block("combustion-generator") :: any
		assert.truthy(ConsumeItemFlammable.instanceOf(combustion.filterItem), "init found its filter consumer")
		assert.equal(combustion.filterItem.filter(content:item("coal")), true)
		assert.equal(combustion.filterItem.filter(content:item("copper")), false)
		assert.truthy(
			rawequal(combustion.filterItem.itemDurationMultipliers, combustion.itemDurationMultipliers),
			"and shares the block's multipliers"
		)
		assert.equal(combustion.itemDurationMultipliers:get(content:item("pyratite"), 1), 3, "the dump's multipliers")
		assert.equal(combustion.itemDurationMultipliers:get(content:item("coal"), 1), 1)
		local impact = content:block("impact-reactor") :: any
		assert.equal(impact.stats.timePeriod, impact.itemDuration, "setBars ran in its init")
		local battery = content:block("battery") :: any
		assert.truthy(DrawMulti.instanceOf(battery.drawer))
		assert.truthy(DrawPower.instanceOf(battery.drawer.drawers[2]))
		assert.truthy(rawequal(battery.drawer.drawers[2].emptyLightColor, battery.emptyLightColor))
		local names = {
			"power-node",
			"power-node-large",
			"surge-tower",
			"diode",
			"battery",
			"battery-large",
			"combustion-generator",
			"thermal-generator",
			"steam-generator",
			"differential-generator",
			"rtg-generator",
			"solar-panel",
			"solar-panel-large",
			"thorium-reactor",
			"impact-reactor",
			"beam-node",
			"beam-tower",
			"beam-link",
			"turbine-condenser",
			"chemical-combustion-chamber",
			"pyrolysis-generator",
			"flux-reactor",
			"neoplasia-reactor",
			"illuminator",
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
		local water = Vars.content:liquid("water")
		local byName: { [string]: any } = {}
		byName.powerGenerator = statBlock(PowerGenerator.new("statshape-power-generator"))
		local consume = statBlock(ConsumeGenerator.new("statshape-consume-generator"))
		consume.outputLiquid = LiquidStack.new(water, f32(0.1))
		byName.consumeGenerator = consume
		byName.consumeGeneratorBare = statBlock(ConsumeGenerator.new("statshape-consume-generator-bare"))
		byName.heaterGenerator = statBlock(HeaterGenerator.new("statshape-heater-generator"))
		byName.solarGenerator = statBlock(SolarGenerator.new("statshape-solar-generator"))
		local thermal = statBlock(ThermalGenerator.new("statshape-thermal-generator"))
		thermal.outputLiquid = LiquidStack.new(water, f32(0.1))
		byName.thermalGenerator = thermal
		byName.thermalGeneratorBare = statBlock(ThermalGenerator.new("statshape-thermal-generator-bare"))
		byName.nuclearReactor = statBlock(NuclearReactor.new("statshape-nuclear-reactor"))
		local impact = statBlock(ImpactReactor.new("statshape-impact-reactor"))
		impact.powerProduction = 65
		impact.consPower = ConsumePower.new(f32(2), 0, false)
		byName.impactReactor = impact
		byName.impactReactorBare = statBlock(ImpactReactor.new("statshape-impact-reactor-bare"))
		byName.variableReactor = statBlock(VariableReactor.new("statshape-variable-reactor"))
		byName.powerNode = statBlock(PowerNode.new("statshape-power-node"))
		byName.beamNode = statBlock(BeamNode.new("statshape-beam-node"))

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
		assert.equal(seen, 13, "every Java power case replayed")
		assert.equal(consume.stats.timePeriod, 120, "a consume generator's period is its item duration")
		assert.equal(byName.nuclearReactor.stats.timePeriod, 120, "a nuclear reactor's period is its item duration")
		assert.equal(impact.stats.timePeriod, 60, "an impact reactor's period is its item duration")

		-- LongPowerNode inherits PowerNode's setStats, as Java's does.
		local longNode = statBlock(LongPowerNode.new("statshape-long-node"))
		longNode:setStats()
		assert.truthy(
			string.find(statshape.shape(longNode.stats), "powerConnections:1", 1, true) ~= nil,
			"a long node's stats are a power node's"
		)

		-- ConsumeGenerator's productionTime gate, which the vectors' held items always satisfy.
		local empty = statBlock(ConsumeGenerator.new("statshape-consume-empty"))
		empty.hasItems = false
		empty.itemCapacity = 0
		empty:setStats()
		assert.truthy(
			string.find(statshape.shape(empty.stats), "productionTime", 1, true) == nil,
			"no productionTime without items"
		)

		-- The reactors' figures (meta/StatTexts.spec holds their text to Java's, at other numbers too).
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
		local meltdown = statValues(byName.nuclearReactor, "meltdownTime")
		assert.equal(meltdown.size, 1)
		assert.equal(statshape.texts(byName.nuclearReactor.stats, "meltdownTime"), { { "???bar.nevermelts???" } })
		local warmup = statValues(impact, "warmupTime")
		assert.equal(warmup.size, 1)
		assert.equal(statshape.texts(impact.stats, "warmupTime"), {
			{ "115.12 ???unit.seconds??? ~ 11.5 ???unit.seconds??? ???unit.powerequilibrium???" },
		})

		-- NuclearReactor's heat line sits behind its UI guard: with a UI present it errors
		-- there (the planet read isn't ported), and no heat output never reaches it.
		Vars.ui = {}
		local guarded = statBlock(NuclearReactor.new("statshape-nuclear-guarded"))
		assert.errors(function()
			guarded:setStats()
		end, "not yet ported (UI)", "past the UI guard, the heat line errors")
		local cold = statBlock(NuclearReactor.new("statshape-nuclear-cold"))
		cold.heatOutput = 0
		cold:setStats()
		assert.equal(cold.stats.useCategories, true, "no heat output skips the heat line")
		Vars.ui = nil
	end,
})
