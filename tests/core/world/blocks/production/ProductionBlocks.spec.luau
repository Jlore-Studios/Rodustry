--!strict
-- Rodustry: original file (GPL-3.0).
-- The production and heat blocks (src/core/world/blocks/production and .../heat):
-- their defaults and constructors, GenericCrafter's output wiring in init and
-- afterPatch, the drills' times, combs and ore counts, the pumps' placement reads, the
-- bar slots, each block's setStats held to Java's stats vectors by shape, and the paths
-- that still error, and every production
-- and heat block in a content build held to Java's
-- initialized content dump through the content check's compare (tools/content/parity.luau),
-- which "block" pending whole would otherwise skip.

local Attribute = require("../../../../../src/core/world/meta/Attribute")
local AttributeCrafter = require("../../../../../src/core/world/blocks/production/AttributeCrafter")
local Attributes = require("../../../../../src/core/world/blocks/Attributes")
local BeamDrill = require("../../../../../src/core/world/blocks/production/BeamDrill")
local Block = require("../../../../../src/core/world/Block")
local BlockFlag = require("../../../../../src/core/world/meta/BlockFlag")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local BurstDrill = require("../../../../../src/core/world/blocks/production/BurstDrill")
local ContentData = require("../../../../../src/core/content/ContentData")
local DrawDefault = require("../../../../../src/core/world/draw/DrawDefault")
local DrawMulti = require("../../../../../src/core/world/draw/DrawMulti")
local DrawPumpLiquid = require("../../../../../src/core/world/draw/DrawPumpLiquid")
local Drill = require("../../../../../src/core/world/blocks/production/Drill")
local Env = require("../../../../../src/core/world/meta/Env")
local Fracker = require("../../../../../src/core/world/blocks/production/Fracker")
local Fx = require("../../../../../src/core/content/Fx")
local GenericCrafter = require("../../../../../src/core/world/blocks/production/GenericCrafter")
local HeatConductor = require("../../../../../src/core/world/blocks/heat/HeatConductor")
local HeatCrafter = require("../../../../../src/core/world/blocks/production/HeatCrafter")
local HeatProducer = require("../../../../../src/core/world/blocks/heat/HeatProducer")
local Incinerator = require("../../../../../src/core/world/blocks/production/Incinerator")
local ItemIncinerator = require("../../../../../src/core/world/blocks/production/ItemIncinerator")
local ItemStack = require("../../../../../src/core/type/ItemStack")
local Items = require("../../../../../src/core/content/Items")
local LiquidBlock = require("../../../../../src/core/world/blocks/liquid/LiquidBlock")
local LiquidStack = require("../../../../../src/core/type/LiquidStack")
local Liquids = require("../../../../../src/core/content/Liquids")
local Num = require("../../../../../src/core/java/Num")
local ObjectFloatMap = require("../../../../../src/core/arc/struct/ObjectFloatMap")
local ObjectIntMap = require("../../../../../src/core/arc/struct/ObjectIntMap")
local Pump = require("../../../../../src/core/world/blocks/production/Pump")
local Rand = require("../../../../../src/core/arc/math/Rand")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Separator = require("../../../../../src/core/world/blocks/production/Separator")
local SolidPump = require("../../../../../src/core/world/blocks/production/SolidPump")
local Vars: any = require("../../../../../src/core/Vars")
local WallCrafter = require("../../../../../src/core/world/blocks/production/WallCrafter")
local ConsumeItems = require("../../../../../src/core/world/consumers/ConsumeItems")
local ConsumeLiquid = require("../../../../../src/core/world/consumers/ConsumeLiquid")
local World = require("../../../../../src/core/core/World")
local assert = require("../../../../assert")
local keep = require("../../../../keep")
local draws = require("../../../../productiondraws")
local drawn = require("../../../../drawn")
local json = require("../../../../../tools/json")
local statshape = require("../../../../statshape")
local fs = require("@lune/fs")
local lib = require("../../../../../tools/content/lib")
local parity = require("../../../../../tools/content/parity")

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

-- A fake ore tile for a drill: a drop (or none), a non-static block, and itself as its
-- own linked tiles unless linked says otherwise.
local function oreTile(drop: any, linked: { any }?): any
	local tile: any = {}
	function tile.drop(_self: any): any
		return drop
	end
	function tile.block(_self: any): any
		return {
			isStatic = function(_b: any): boolean
				return false
			end,
		}
	end
	function tile.getLinkedTilesAs(_self: any, _block: any, _tmp: any): any
		return Seq.with(table.unpack(linked or { tile }))
	end
	return tile
end

-- A fake floor tile for a pump or an attribute crafter.
local function floorTile(floor: any, linked: { any }?): any
	local tile: any = {}
	function tile.floor(_self: any): any
		return floor
	end
	function tile.getLinkedTilesAs(_self: any, _block: any, _tmp: any): any
		return Seq.with(table.unpack(linked or { tile }))
	end
	return tile
end

local itemCount = 0
local function fakeItem(hardness: number, lowPriority: boolean): any
	itemCount += 1
	return { id = itemCount, hardness = hardness, lowPriority = lowPriority }
end

return keep({}, {
	["GenericCrafter has upstream's defaults, and init wires its outputs both ways"] = function()
		build()
		local crafter = GenericCrafter.new("craftish")
		assert.truthy(GenericCrafter.instanceOf(crafter))
		assert.truthy(Block.instanceOf(crafter))
		assert.equal(crafter.outputItem, nil)
		assert.equal(crafter.outputItems, nil)
		assert.equal(crafter.outputLiquid, nil)
		assert.equal(crafter.outputLiquids, nil)
		assert.equal(crafter.liquidOutputDirections[1], -1)
		assert.equal(crafter.dumpExtraLiquid, true)
		assert.equal(crafter.ignoreLiquidFullness, false)
		assert.equal(crafter.craftTime, 80)
		assert.truthy(rawequal(crafter.craftEffect, Fx.none))
		assert.truthy(rawequal(crafter.updateEffect, Fx.none))
		assert.equal(crafter.updateEffectChance, f32(0.04))
		assert.equal(crafter.updateEffectSpread, f32(4))
		assert.equal(crafter.warmupSpeed, f32(0.019))
		assert.equal(crafter.legacyReadWarmup, false)
		assert.truthy(DrawDefault.instanceOf(crafter.drawer))
		assert.equal(crafter.update, true)
		assert.equal(crafter.solid, true)
		assert.equal(crafter.hasItems, true)
		assert.equal(crafter.sync, true)
		assert.equal(crafter.ambientSoundVolume, f32(0.03))
		assert.truthy(crafter.flags:contains(BlockFlag.factory))
		assert.equal(crafter.drawArrow, false)
		assert.equal(crafter:outputsItems(), false, "no output items yet")
		crafter:setStats()
		assert.equal(crafter.stats.useCategories, true, "setStats runs")
		assert.equal(crafter.stats.timePeriod, 80, "the craft time is the stats' period")
		drawn.withAtlas({ crafter.name }, function()
			crafter:load()
			assert.equal(crafter.region.name, crafter.name)
			assert.equal(
				drawn.regionNames(crafter:icons()),
				{ crafter.name },
				"the drawer's icon is the block's region"
			)
		end)
		assert.equal(crafter:rotatedOutput(0, 0), false)
		assert.equal(crafter:rotatedOutput(0, 0, {}), false, "nothing built there")
		assert.equal(crafter:rotatedOutput(0, 0, { build = {} }), false, "what's built there is no conduit")
		crafter:drawOverlay(0, 0, 0) -- no liquid outputs: upstream draws nothing

		crafter.outputItem = ItemStack.new(Items.copper, 2)
		crafter.outputLiquids = { LiquidStack.new(Liquids.water, f32(0.5)), LiquidStack.new(Liquids.oil, f32(0.25)) }
		crafter.hasLiquids = false
		crafter:init()
		assert.truthy(rawequal(crafter.outputItems[1], crafter.outputItem), "the single item becomes the array")
		assert.truthy(rawequal(crafter.outputLiquid, crafter.outputLiquids[1]), "written back for sensing")
		assert.equal(crafter.outputsLiquid, true)
		assert.equal(crafter.hasItems, true)
		assert.equal(crafter.hasLiquids, true, "an output liquid makes it hold liquids")
		assert.equal(crafter:outputsItems(), true)
		assert.equal(crafter.barMap:containsKey("liquid"), false, "the dynamic liquid bar is replaced")
		assert.equal(crafter.barMap:containsKey("liquid-water"), true)
		assert.equal(crafter.barMap:containsKey("liquid-oil"), true)
		crafter.liquidOutputDirections = { 1 }

		local patched = GenericCrafter.new("patchcraft")
		patched.outputLiquids = nil
		patched:afterPatch()
		assert.equal(patched.outputsLiquid, false, "afterPatch recomputes it")
		-- a directed output draws its icon
		draws.with(draws.overlays)
	end,

	["Drill has upstream's defaults, times its items, and counts the ore under a tile"] = function()
		build()
		local drill = Drill.new("drillish")
		assert.truthy(Drill.instanceOf(drill))
		assert.equal(drill.hardnessDrillMultiplier, f32(50))
		assert.truthy(ObjectIntMap.instanceOf(drill.oreCount))
		assert.truthy(Seq.instanceOf(drill.itemArray))
		assert.equal(drill.tier, 0)
		assert.equal(drill.drillTime, 300)
		assert.equal(drill.liquidBoostIntensity, f32(1.6))
		assert.equal(drill.warmupSpeed, f32(0.015))
		assert.equal(drill.blockedItem, nil)
		assert.equal(drill.blockedItems, nil)
		assert.equal(drill.drawMineItem, true)
		assert.truthy(rawequal(drill.drillEffect, Fx.mine))
		assert.equal(drill.drillEffectRnd, f32(-1))
		assert.equal(drill.drillEffectChance, f32(0.02))
		assert.equal(drill.rotateSpeed, f32(2))
		assert.truthy(rawequal(drill.updateEffect, Fx.pulverizeSmall))
		assert.truthy(ObjectFloatMap.instanceOf(drill.drillMultipliers))
		assert.equal(drill.drawSpinSprite, true)
		assert.equal(drill.heatColor:toString(), "ff5512ff")
		assert.truthy(rawequal(drill.group, BlockGroup.drills))
		assert.equal(drill.ambientSoundVolume, f32(0.019))
		assert.equal(bit32.band(drill.envEnabled, Env.space), Env.space)
		assert.truthy(drill.flags:contains(BlockFlag.drill))
		drill:setStats()
		assert.equal(drill.stats.useCategories, true, "setStats runs")
		-- What drawPlace draws is ProductionDraws.spec's to check. Off the map there is no tile, so it counts no ore.
		local world = Vars.world
		Vars.world = World.new()
		drill.returnCount = 7
		drill:drawPlace(0, 0, 0, true)
		assert.equal(drill.returnCount, 7, "the last count stays")
		drill.returnCount = 0
		Vars.world = world

		local copper = fakeItem(1, false)
		local lead = fakeItem(2, false)
		local scrap = fakeItem(0, true)
		drill.tier = 2
		drill.drillMultipliers:put(lead, f32(2))
		assert.equal(drill:getDrillTime(copper), f32(350), "300 + 50 of hardness")
		assert.equal(drill:getDrillTime(lead), f32(200), "(300 + 100) over its multiplier of 2")
		drill.drillMultipliers:put(copper, 1.5)
		assert.equal(drill:getDrillTime(copper), f32(350 / 1.5), "which needn't be whole")
		drill.drillMultipliers:remove(copper, 0)
		assert.equal(drill:canMine(nil), false)
		assert.equal(drill:canMine(oreTile(copper)), true)
		assert.equal(drill:canMine(oreTile(nil)), false, "nothing to drop")
		assert.equal(drill:canMine(oreTile(fakeItem(3, false))), false, "past its tier")

		local tiles =
			{ oreTile(copper), oreTile(copper), oreTile(lead), oreTile(scrap), oreTile(scrap), oreTile(scrap) }
		local top = oreTile(nil, tiles)
		drill:countOre(top)
		assert.truthy(rawequal(drill.returnItem, copper), "the dominant non-low-priority item")
		assert.equal(drill.returnCount, 2)
		assert.equal(drill:canPlaceOn(oreTile(copper), nil, 0), true, "a size-1 drill reads its own tile")

		drill.blockedItem = copper
		drill.size = 2
		drill:init()
		assert.equal(drill.drillEffectRnd, 2, "an unset effect range takes the size")
		assert.truthy(Seq.instanceOf(drill.blockedItems), "the single blocked item becomes the list")
		assert.equal(drill:canMine(oreTile(copper)), false, "blocked")
		assert.equal(drill:canPlaceOn(top, nil, 0), true, "lead still mineable somewhere under it")
		assert.equal(drill.barMap:containsKey("drillspeed"), true, "setBars ran in init")
	end,

	["BeamDrill and BurstDrill time their items without hardness, and keep their defaults"] = function()
		build()
		local beam = BeamDrill.new("beamish")
		assert.truthy(BeamDrill.instanceOf(beam))
		assert.truthy(not Drill.instanceOf(beam), "a Block, not a Drill")
		assert.truthy(rawequal(getmetatable(beam.rand), Rand))
		assert.equal(beam.drillTime, f32(200))
		assert.equal(beam.range, 5)
		assert.equal(beam.tier, 1)
		assert.equal(beam.laserWidth, f32(0.65))
		assert.equal(beam.optionalBoostIntensity, f32(2.5))
		assert.equal(beam.sparkColor:toString(), "fd9e81ff")
		assert.equal(beam.sparks, 7)
		assert.equal(beam.sparkSize, f32(3.5))
		assert.equal(beam.heatColor:toString(), "ff5959e5")
		assert.equal(beam.regionRotated1, 1)
		assert.equal(beam.ignoreLineRotation, true)
		assert.equal(beam:outputsItems(), true)
		assert.equal(beam:rotatedOutput(0, 0), false)
		local item = fakeItem(9, false)
		assert.equal(beam:getDrillTime(item), f32(200), "hardness does not enter it")
		beam.drillMultipliers:put(item, f32(4))
		assert.equal(beam:getDrillTime(item), f32(50))
		beam.drillMultipliers:put(item, 3)
		assert.equal(beam:getDrillTime(item), f32(200 / 3), "which needn't be whole")
		beam.blockedItem = item
		beam:init()
		assert.truthy(Seq.instanceOf(beam.blockedItems))
		assert.equal(beam.clipSize, f32(8 + 7 * 8 * 2), "init clips past its range")

		local burst = BurstDrill.new("burstish")
		assert.truthy(BurstDrill.instanceOf(burst))
		assert.truthy(Drill.instanceOf(burst))
		assert.equal(burst.shake, f32(2))
		assert.equal(burst.speedCurve(f32(0.5)), f32(0.25), "pow2In")
		assert.equal(burst.invertedTime, f32(200))
		assert.equal(burst.arrows, 3)
		assert.equal(burst.arrowColor:toString(), "feb380ff")
		assert.truthy(not rawequal(burst.glowColor, burst.arrowColor), "glow copies the arrow color")
		assert.equal(burst.glowColor:toString(), "feb380ff")
		assert.equal(burst.hardnessDrillMultiplier, 0)
		assert.equal(burst.drillEffectRnd, 0)
		assert.truthy(rawequal(burst.drillEffect, Fx.shockwave))
		assert.equal(burst.ambientSoundVolume, f32(0.18))
		burst.drillTime = 300
		assert.equal(burst:getDrillTime(fakeItem(9, false)), f32(300), "no hardness term")
		burst:setStats()
		assert.equal(burst.stats.useCategories, true, "setStats runs")
	end,

	["Pump and SolidPump read their tiles, and Fracker needs ground oil"] = function()
		build()
		local pump = Pump.new("pumpish")
		assert.truthy(Pump.instanceOf(pump))
		assert.truthy(LiquidBlock.instanceOf(pump))
		assert.equal(pump.pumpAmount, f32(0.2))
		assert.equal(pump.consumeTime, f32(300))
		assert.equal(pump.warmupSpeed, f32(0.019))
		assert.equal(pump.floating, true)
		assert.equal(pump.envEnabled, Env.terrestrial)
		assert.truthy(DrawMulti.instanceOf(pump.drawer))
		assert.truthy(DrawPumpLiquid.instanceOf(pump.drawer.drawers[2]))
		drawn.withAtlas({ pump.name, pump.name .. "-liquid" }, function()
			pump:load()
			assert.equal(pump.region.name, pump.name)
			assert.equal(pump.drawer.drawers[2].liquid.name, pump.name .. "-liquid", "load loads the drawer")
		end)
		local wet = floorTile({ liquidDrop = Liquids.water, isLiquid = true })
		local dry = floorTile({ liquidDrop = nil, isLiquid = false })
		assert.equal(pump:canPump(wet), true)
		assert.equal(pump:canPump(dry), false)
		assert.equal(pump:canPump(nil), false)
		assert.equal(pump:canPlaceOn(wet, nil, 0), true)
		pump.size = 2
		local mixed = floorTile({ liquidDrop = nil }, { wet, floorTile({ liquidDrop = Liquids.oil }) })
		assert.equal(pump:canPlaceOn(mixed, nil, 0), false, "two liquids under one pump")
		local uniform = floorTile({ liquidDrop = nil }, { wet, wet })
		assert.equal(pump:canPlaceOn(uniform, nil, 0), true)
		pump:setBars()
		assert.equal(pump.barMap:containsKey("liquid"), true, "its own liquid bar slot")

		local solid = SolidPump.new("solidish")
		assert.truthy(SolidPump.instanceOf(solid))
		assert.truthy(rawequal(solid.result, Liquids.water))
		assert.truthy(rawequal(solid.updateEffect, Fx.none))
		assert.equal(solid.baseEfficiency, f32(1))
		assert.equal(solid.attribute, nil)
		assert.equal(solid.hasPower, true)
		assert.equal(solid:outputsItems(), false)
		assert.equal(solid:canPump(wet), false, "a liquid floor is no good to it")
		local ground = floorTile({ liquidDrop = nil, isLiquid = false, attributes = Attributes.new() })
		assert.equal(solid:canPump(ground), true)
		assert.equal(solid:canPlaceOn(ground, nil, 0), true, "base efficiency over its tile")
		solid.baseEfficiency = 0
		assert.equal(solid:canPlaceOn(ground, nil, 0), false, "nothing to pump at no base efficiency")
		solid.baseEfficiency = f32(0.00001)
		assert.equal(solid:canPlaceOn(ground, nil, 0), false, "exactly the threshold is not past it")
		solid.attribute = Attribute.water
		ground:floor().attributes:set(Attribute.water, f32(0.5))
		assert.equal(solid:canPlaceOn(ground, nil, 0), true, "the attribute carries it")

		local fracker = Fracker.new("frackish")
		assert.truthy(Fracker.instanceOf(fracker))
		assert.truthy(SolidPump.instanceOf(fracker))
		assert.equal(fracker.itemUseTime, f32(100))
		assert.equal(fracker.hasItems, true)
		assert.equal(bit32.band(fracker.envRequired, Env.groundOil), Env.groundOil)
		fracker:setStats()
		assert.equal(fracker.stats.useCategories, true, "setStats runs")
		assert.equal(fracker.stats.timePeriod, f32(100), "the item use time is the stats' period")
	end,

	["AttributeCrafter places by its floors and slots its bars; the heat blocks keep theirs"] = function()
		build()
		local crafter = AttributeCrafter.new("attrish")
		assert.truthy(AttributeCrafter.instanceOf(crafter))
		assert.truthy(GenericCrafter.instanceOf(crafter))
		assert.truthy(rawequal(crafter.attribute, Attribute.heat))
		assert.equal(crafter.baseEfficiency, f32(1))
		assert.equal(crafter.maxBoost, f32(1))
		assert.equal(crafter.minEfficiency, f32(-1))
		assert.equal(crafter.outputScale, f32(0))
		assert.equal(crafter.boostScale, f32(1))
		local attrs = Attributes.new()
		attrs:set(Attribute.heat, f32(0.5))
		local tile = floorTile({ attributes = attrs })
		crafter.minEfficiency = f32(1.5)
		assert.equal(crafter:canPlaceOn(tile, nil, 0), true, "base plus the floor's heat")
		crafter.minEfficiency = f32(1.51)
		assert.equal(crafter:canPlaceOn(tile, nil, 0), false)
		crafter:setBars()
		assert.equal(crafter.barMap:containsKey("efficiency"), true)
		assert.equal(crafter.barMap:containsKey("yield"), false, "no output scale, no yield bar")
		local yielder = AttributeCrafter.new("yieldish")
		yielder.outputScale = f32(1)
		yielder:setBars()
		assert.equal(yielder.barMap:containsKey("yield"), true)
		local quiet = AttributeCrafter.new("quietish")
		quiet.boostScale = 0
		quiet:setBars()
		assert.equal(quiet.barMap:containsKey("efficiency"), false, "nothing to show")

		local heat = HeatCrafter.new("heatish")
		assert.truthy(HeatCrafter.instanceOf(heat))
		assert.equal(heat.heatRequirement, f32(10))
		assert.equal(heat.overheatScale, f32(1))
		assert.equal(heat.maxEfficiency, f32(4))
		heat:setBars()
		assert.equal(heat.barMap:containsKey("heat"), true)

		local producer = HeatProducer.new("warmish")
		assert.truthy(HeatProducer.instanceOf(producer))
		assert.truthy(GenericCrafter.instanceOf(producer))
		assert.equal(producer.heatOutput, f32(10))
		assert.equal(producer.warmupRate, f32(0.15))
		assert.equal(producer.rotate, true)
		assert.equal(producer.canOverdrive, false)
		assert.equal(producer.drawArrow, true)
		assert.equal(producer.flags.size, 0, "not a standard crafter")
		producer:setBars()
		assert.equal(producer.barMap:containsKey("heat"), true)

		local conductor = HeatConductor.new("conductish")
		assert.truthy(HeatConductor.instanceOf(conductor))
		assert.equal(conductor.visualMaxHeat, f32(15))
		assert.equal(conductor.splitHeat, false)
		assert.equal(conductor.size, 3)
		assert.equal(conductor.rotateDraw, false)
		assert.equal(conductor.noUpdateDisabled, true)
		drawn.withAtlas({ conductor.name }, function()
			conductor:load()
			assert.equal(drawn.regionNames(conductor:icons()), { conductor.name })
		end)
		conductor:setBars()
		assert.equal(conductor.barMap:containsKey("heat"), true)
	end,

	["Separator finds its item consumer in init, and the incinerators keep their data"] = function()
		build()
		local separator = Separator.new("seppish")
		assert.truthy(Separator.instanceOf(separator))
		assert.equal(separator.results, nil)
		assert.equal(separator.craftTime, 0)
		assert.equal(separator.hasLiquids, true)
		assert.equal(separator.sync, true)
		drawn.withAtlas({ separator.name }, function()
			separator:load()
			assert.equal(drawn.regionNames(separator:icons()), { separator.name })
		end)
		separator:consumeItems(ItemStack.with(Items.scrap, 1))
		separator:init()
		assert.truthy(separator.consItems ~= nil, "init finds the item consumer")
		assert.truthy(rawequal(separator.consItems, separator.consumeBuilder:peek()))

		local burner = Incinerator.new("burnish")
		assert.truthy(Incinerator.instanceOf(burner))
		assert.truthy(rawequal(burner.effect, Fx.fuelburn))
		assert.equal(burner.flameColor:toString(), "ffad9dff")
		assert.equal(burner.hasPower, true)
		assert.equal(burner.hasLiquids, true)

		local slag = ItemIncinerator.new("slaggish")
		assert.truthy(ItemIncinerator.instanceOf(slag))
		assert.truthy(rawequal(slag.effect, Fx.incinerateSlag))
		assert.equal(slag.effectChance, f32(0.2))
		slag.region = {}
		slag.topRegion = {}
		local icons = slag:icons()
		assert.truthy(rawequal(icons[1], slag.region))
		assert.truthy(rawequal(icons[2], slag.topRegion))
	end,

	["WallCrafter keeps its data, its timer and its booster read"] = function()
		build()
		local crafter = WallCrafter.new("wallish")
		assert.truthy(WallCrafter.instanceOf(crafter))
		assert.equal(crafter.drillTime, f32(150))
		assert.equal(crafter.liquidBoostIntensity, f32(1.6))
		assert.truthy(rawequal(crafter.updateEffect, Fx.mineWallSmall))
		assert.truthy(rawequal(crafter.attribute, Attribute.sand))
		assert.truthy(rawequal(crafter.output, Items.sand))
		assert.equal(crafter.boostItemUseTime, f32(120))
		assert.equal(crafter.hasLiquidBooster, false)
		assert.equal(crafter.timerUse, 1, "the timer after Block's dump timer")
		assert.equal(crafter.regionRotated1, 1)
		assert.equal(crafter.ignoreLineRotation, true)
		assert.equal(crafter:outputsItems(), true)
		assert.equal(crafter:rotatedOutput(0, 0), false)
		crafter:consumeLiquid(Liquids.water, f32(0.5)):boost()
		crafter:init()
		assert.equal(crafter.hasLiquidBooster, true, "the boosted liquid consumer boosts it")
		assert.equal(crafter.barMap:containsKey("drillspeed"), true)
	end,

	["every production and heat block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose production blocks this test holds to the dump.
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
		local ours: { [string]: boolean } = {}
		for _, class in
			{
				"heat.HeatConductor",
				"heat.HeatProducer",
				"production.AttributeCrafter",
				"production.BeamDrill",
				"production.BurstDrill",
				"production.Drill",
				"production.Fracker",
				"production.GenericCrafter",
				"production.HeatCrafter",
				"production.Incinerator",
				"production.ItemIncinerator",
				"production.Pump",
				"production.Separator",
				"production.SolidPump",
				"production.WallCrafter",
			}
		do
			ours[`mindustry.world.blocks.{class}`] = true
		end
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
		-- the inits ran: a press has its output array, a separator its consumer, a drill its
		-- blocked list, a cliff crusher its booster answer.
		local content = Vars.content
		assert.truthy(GenericCrafter.instanceOf(content:block("graphite-press")))
		assert.truthy(AttributeCrafter.instanceOf(content:block("cultivator")))
		assert.truthy(HeatCrafter.instanceOf(content:block("surge-crucible")))
		assert.truthy(HeatProducer.instanceOf(content:block("electric-heater")))
		assert.truthy(HeatConductor.instanceOf(content:block("heat-redirector")))
		assert.truthy(Separator.instanceOf(content:block("separator")))
		assert.truthy(Incinerator.instanceOf(content:block("incinerator")))
		assert.truthy(ItemIncinerator.instanceOf(content:block("slag-incinerator")))
		assert.truthy(Pump.instanceOf(content:block("mechanical-pump")))
		assert.truthy(SolidPump.instanceOf(content:block("water-extractor")))
		assert.truthy(Fracker.instanceOf(content:block("oil-extractor")))
		assert.truthy(Drill.instanceOf(content:block("mechanical-drill")))
		assert.truthy(BeamDrill.instanceOf(content:block("plasma-bore")))
		assert.truthy(BurstDrill.instanceOf(content:block("impact-drill")))
		assert.truthy(WallCrafter.instanceOf(content:block("cliff-crusher")))
		local press = content:block("graphite-press") :: any
		assert.truthy(rawequal(press.outputItems[1], press.outputItem), "GenericCrafter.init ran")
		assert.truthy(rawequal((content:block("disassembler") :: any).consItems.items[1].item, Items.scrap))
		local impact = content:block("impact-drill") :: any
		assert.truthy(rawequal(impact.blockedItems:get(0), Items.thorium), "Drill.init made the blocked list")
		assert.equal(impact.drillMultipliers:get(Items.beryllium, 0), f32(2), "the dumped multipliers adopted")
		assert.equal((content:block("cliff-crusher") :: any).hasLiquidBooster, false)
		assert.truthy(ObjectIntMap.instanceOf((content:block("laser-drill") :: any).oreCount))
		local names = {
			"graphite-press",
			"multi-press",
			"silicon-smelter",
			"silicon-crucible",
			"kiln",
			"plastanium-compressor",
			"phase-weaver",
			"surge-smelter",
			"cryofluid-mixer",
			"pyratite-mixer",
			"blast-mixer",
			"melter",
			"separator",
			"disassembler",
			"spore-press",
			"pulverizer",
			"coal-centrifuge",
			"incinerator",
			"silicon-arc-furnace",
			"electrolyzer",
			"atmospheric-concentrator",
			"oxidation-chamber",
			"electric-heater",
			"slag-heater",
			"phase-heater",
			"heat-redirector",
			"small-heat-redirector",
			"heat-router",
			"slag-incinerator",
			"carbide-crucible",
			"slag-centrifuge",
			"surge-crucible",
			"cyanogen-synthesizer",
			"phase-synthesizer",
			"heat-reactor",
			"mechanical-pump",
			"rotary-pump",
			"impulse-pump",
			"reinforced-pump",
			"mechanical-drill",
			"pneumatic-drill",
			"laser-drill",
			"blast-drill",
			"water-extractor",
			"cultivator",
			"oil-extractor",
			"vent-condenser",
			"cliff-crusher",
			"large-cliff-crusher",
			"plasma-bore",
			"large-plasma-bore",
			"impact-drill",
			"eruption-drill",
			"heat-source",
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
		local itemStacks = { ItemStack.new(Items.copper, 2), ItemStack.new(Items.lead, 1) }
		local liquidStacks = { LiquidStack.new(Liquids.water, f32(0.5)), LiquidStack.new(Liquids.oil, f32(0.25)) }
		local byName: { [string]: any } = {}
		local generic = statBlock(GenericCrafter.new("statshape-generic"))
		generic.outputItems = itemStacks
		generic.outputLiquids = liquidStacks
		byName.genericCrafter = generic
		byName.genericCrafterBare = statBlock(GenericCrafter.new("statshape-generic-bare"))
		local attributed = statBlock(AttributeCrafter.new("statshape-attribute"))
		attributed.outputItems = itemStacks
		attributed.outputScale = f32(0.5)
		byName.attributeCrafter = attributed
		local flat = statBlock(AttributeCrafter.new("statshape-attribute-flat"))
		flat.baseEfficiency = 0
		byName.attributeCrafterFlat = flat
		byName.heatCrafter = statBlock(HeatCrafter.new("statshape-heat-crafter"))
		byName.heatProducer = statBlock(HeatProducer.new("statshape-heat-producer"))
		local separator = statBlock(Separator.new("statshape-separator"))
		separator.craftTime = f32(15)
		separator.results = itemStacks
		byName.separator = separator
		byName.pump = statBlock(Pump.new("statshape-pump"))
		local solid = statBlock(SolidPump.new("statshape-solid-pump"))
		solid.attribute = Attribute.heat
		byName.solidPump = solid
		byName.solidPumpNoAttr = statBlock(SolidPump.new("statshape-solid-pump-none"))
		byName.fracker = statBlock(Fracker.new("statshape-fracker"))
		byName.drill = statBlock(Drill.new("statshape-drill"))
		local burst = statBlock(BurstDrill.new("statshape-burst"))
		burst.drillTime = 300
		byName.burstDrill = burst
		byName.beamDrill = statBlock(BeamDrill.new("statshape-beam"))
		byName.wallCrafter = statBlock(WallCrafter.new("statshape-wall"))

		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local seen = 0
		for _, want in vectors.blockstats do
			local block = byName[want.name]
			if block == nil then
				continue -- the distribution cases are DistributionBlocks.spec's, liquidJunction LiquidBlocks.spec's
			end
			block:setStats()
			assert.equal(statshape.shape(block.stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 15, "every Java production case replayed")
		assert.equal(separator.stats.timePeriod, f32(15), "a separator's period is its craft time")

		-- GenericCrafter's productionTime clause, which the vectors' held items always satisfy:
		-- no items held and no outputs, no line; an output alone brings it back.
		local empty = statBlock(GenericCrafter.new("statshape-generic-empty"))
		empty.hasItems = false
		empty.itemCapacity = 0
		empty:setStats()
		assert.truthy(
			string.find(statshape.shape(empty.stats), "productionTime", 1, true) == nil,
			"no productionTime without items or outputs"
		)
		local producing = statBlock(GenericCrafter.new("statshape-generic-producing"))
		producing.hasItems = false
		producing.itemCapacity = 0
		producing.outputItems = itemStacks
		producing:setStats()
		assert.truthy(
			string.find(statshape.shape(producing.stats), "productionTime:1", 1, true) ~= nil,
			"an output alone adds productionTime"
		)

		-- Separator's output value is a StatValue. What it shows is held to Java's in
		-- tests/core/world/blocks/BlockDisplays.spec.luau.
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
		local outputValues = statValues(separator, "output")
		assert.equal(outputValues.size, 1)
		assert.equal(type(outputValues:get(0)), "function", "the separator's output value")

		-- A boosting liquid consumer gives a drill its booster line, and an item consumer gives
		-- a wall crafter its own (its period is set on the way).
		local boosted = statBlock(Drill.new("statshape-drill-boosted"))
		local coolant = ConsumeLiquid.new(Liquids.water, f32(0.25))
		coolant:boost()
		boosted.consumers = { coolant }
		boosted:setStats()
		assert.equal(
			statshape.shape(boosted.stats),
			statshape.shape(byName.drill.stats) .. ";optional>booster:1",
			"a boosted drill's booster line"
		)
		local walled = statBlock(WallCrafter.new("statshape-wall-boosted"))
		walled.itemConsumer = ConsumeItems.new(itemStacks)
		walled:setStats()
		assert.equal(
			statshape.shape(walled.stats),
			statshape.shape(byName.wallCrafter.stats) .. ";optional>booster:1",
			"a boosted wall crafter's booster line"
		)
		assert.equal(walled.stats.timePeriod, f32(120), "the item boost time is the stats' period")
	end,
})
