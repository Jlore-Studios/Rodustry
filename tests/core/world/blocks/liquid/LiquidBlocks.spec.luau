--!strict
-- Rodustry: original file (GPL-3.0).
-- The liquid blocks (src/core/world/blocks/liquid: LiquidBlock, Conduit, ArmoredConduit,
-- LiquidRouter, LiquidJunction and LiquidBridge): their defaults and constructors, the
-- init that wires a conduit's junction and bridge replacements, the blends the Autotiler
-- reads decide, the liquid junction's bar removal and its setStats held to
-- Java's stats vectors by shape, and the paths that error until the buildings
-- and Placement land, and every liquid block in a
-- content build held to Java's initialized content dump through the content check's
-- compare (tools/content/parity.luau), which "block" pending whole would otherwise skip.
-- That compare also proves the replacements after init: conduit's are Blocks.liquidJunction
-- and Blocks.bridgeConduit, and reinforced-conduit's junction is its reinforced one.

local ArmoredConduit = require("../../../../../src/core/world/blocks/liquid/ArmoredConduit")
local Block = require("../../../../../src/core/world/Block")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local BuildingCacheLayer = require("../../../../../src/core/graphics/BuildingCacheLayer")
local Conduit = require("../../../../../src/core/world/blocks/liquid/Conduit")
local ContentData = require("../../../../../src/core/content/ContentData")
local Core = require("../../../../../src/core/arc/Core")
local drawn = require("../../../../drawn")
local Env = require("../../../../../src/core/world/meta/Env")
local ItemBridge = require("../../../../../src/core/world/blocks/distribution/ItemBridge")
local LiquidBlock = require("../../../../../src/core/world/blocks/liquid/LiquidBlock")
local LiquidBridge = require("../../../../../src/core/world/blocks/liquid/LiquidBridge")
local LiquidJunction = require("../../../../../src/core/world/blocks/liquid/LiquidJunction")
local LiquidRouter = require("../../../../../src/core/world/blocks/liquid/LiquidRouter")
local Num = require("../../../../../src/core/java/Num")
local TargetPriority = require("../../../../../src/core/entities/TargetPriority")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local Tile = require("../../../../../src/core/world/Tile")
local Liquid = require("../../../../../src/core/type/Liquid")
local Vars = require("../../../../../src/core/Vars")
local assert = require("../../../../assert")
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

-- A block that holds (and maybe outputs) liquid, for the blending reads. Each takes its
-- own name, as two content objects can't share one.
local otherCount = 0
local function fakeOther(outputs: boolean): any
	otherCount += 1
	local other = Block.new(`wetish-{otherCount}`)
	other.hasLiquids = true
	other.outputsLiquid = outputs
	other.rotate = true
	return other
end

-- A world answering tile(x, y) with real tiles at the given spots (Edges reads it for a
-- facing edge), and the call that puts the old world back.
local function grantWorld(coords: { { number } }): () -> ()
	local byKey: { [string]: any } = {}
	for _, c in coords do
		byKey[`{c[1]},{c[2]}`] = Tile.new(c[1], c[2])
	end
	local varsAny = Vars :: any
	local saved = varsAny.world
	varsAny.world = {
		tile = function(_self: any, x: number, y: number): any
			return byKey[`{x},{y}`]
		end,
	}
	return function()
		varsAny.world = saved
	end
end

return {
	["LiquidBlock is upstream's liquid base; its drawing helper errors"] = function()
		build()
		local base = LiquidBlock.new("baseish")
		assert.truthy(LiquidBlock.instanceOf(base))
		assert.truthy(Block.instanceOf(base))
		assert.equal(base.liquidRegion, nil)
		assert.equal(base.topRegion, nil)
		assert.equal(base.bottomRegion, nil)
		assert.equal(base.update, true)
		assert.equal(base.solid, true)
		assert.equal(base.hasLiquids, true)
		assert.truthy(rawequal(base.group, BlockGroup.liquids))
		assert.equal(base.outputsLiquid, true)
		assert.equal(base.envEnabled, Num.int32(bit32.bor(Env.terrestrial, Env.space, Env.underwater)))

		base.bottomRegion = {}
		base.topRegion = {}
		local icons = base:icons()
		assert.truthy(rawequal(icons[1], base.bottomRegion))
		assert.truthy(rawequal(icons[2], base.topRegion))
		local list = drawn.setupRenderer()
		local frames = {}
		for i = 1, Liquid.animationFrames do
			frames[i] = Core.atlas:find("plain")
		end
		Vars.renderer.fluidFrames = { frames, frames }
		list:begin()
		LiquidBlock.drawTiledFrames(2, 8, 8, 0, Vars.content:liquid("water"), 1)
		list:finish()
		assert.equal(list.count, 4, "a frame per tile. DrawerDraws.spec holds them to Java's")
		drawn.teardownRenderer()
	end,

	["Conduit has upstream's defaults, and init wires the junction and bridge replacements"] = function()
		build()
		local pipe = Conduit.new("pipish")
		assert.truthy(Conduit.instanceOf(pipe))
		assert.truthy(LiquidBlock.instanceOf(pipe))
		assert.equal(pipe.timerFlow, 1, "the timer after Block's dump timer")
		assert.equal(pipe.botColor:toString(), "565656ff")
		assert.equal(pipe.topRegions, nil)
		assert.equal(pipe.botRegions, nil)
		assert.equal(pipe.capRegion, nil)
		assert.equal(pipe.rotateRegions, nil)
		assert.equal(pipe.padCorners, true)
		assert.equal(pipe.leaks, true)
		assert.equal(pipe.junctionReplacement, nil)
		assert.equal(pipe.bridgeReplacement, nil)
		assert.equal(pipe.rotBridgeReplacement, nil)
		assert.equal(pipe.rotate, true)
		assert.equal(pipe.solid, false)
		assert.equal(pipe.floating, true)
		assert.equal(pipe.underBullets, true)
		assert.equal(pipe.conveyorPlacement, true)
		assert.equal(pipe.noUpdateDisabled, true)
		assert.equal(pipe.canOverdrive, false)
		assert.equal(pipe.priority, TargetPriority.transport)
		assert.equal(pipe.drawCached, true)
		assert.truthy(rawequal(pipe.buildingCacheLayer, BuildingCacheLayer.under))
		assert.equal(Conduit.rotatePad, f32(6))
		assert.equal(Conduit.hpad, f32(0.75))
		assert.equal(Conduit.rotateOffsets[2][1], f32(-0.75))
		assert.equal(Conduit.rotateOffsets[2][2], f32(0.75))
		assert.truthy(rawequal(pipe:getReplacement({}, nil), pipe), "no junction replacement yet")
		pipe:handlePlacementLine(nil) -- no bridge replacement yet: upstream returns
		assert.errors(function()
			pipe:load()
		end, "not yet ported (rendering)")
		assert.errors(function()
			pipe:icons()
		end, "not yet ported (rendering)")
		assert.errors(function()
			pipe:drawPlanRegion({}, nil)
		end, "not yet ported (rendering)")

		pipe:init()
		local content = Vars.content
		assert.truthy(rawequal(pipe.junctionReplacement, content:block("liquid-junction")))
		assert.truthy(rawequal(pipe.bridgeReplacement, content:block("bridge-conduit")))
		-- LiquidBuildings.spec holds getReplacement to Java
		assert.truthy(
			rawequal(pipe:getReplacement({ x = 0, y = 0, rotation = 0 }, Seq.new()), pipe),
			"no plans to join"
		)
		assert.errors(function()
			pipe:handlePlacementLine(nil)
		end, "not yet ported (Placement)")

		local kept = Conduit.new("keptpipe")
		local bridge = LiquidBridge.new("bridgeish")
		kept.bridgeReplacement = bridge
		kept:init()
		assert.truthy(rawequal(kept.bridgeReplacement, bridge), "an ItemBridge replacement is kept")
		assert.truthy(ItemBridge.instanceOf(bridge), "the bridge is one")

		local swapped = Conduit.new("swappipe")
		swapped.bridgeReplacement = Conduit.new("notbridge")
		swapped:init()
		assert.truthy(
			rawequal(swapped.bridgeReplacement, content:block("bridge-conduit")),
			"a non-bridge replacement is replaced"
		)

		local tile: any = { x = 0, y = 0 }
		assert.equal(pipe:blends(tile, 0, 1, 0, 0, fakeOther(true)), true, "an outputting block it faces")
		local dry = fakeOther(true)
		dry.hasLiquids = false
		assert.equal(pipe:blends(tile, 0, 1, 0, 0, dry), false, "no liquids, no blend")
		local restoreWorld = grantWorld({ { 1, 0 } })
		assert.equal(
			pipe:blends(tile, 0, 1, 0, 0, fakeOther(false)),
			true,
			"a non-outputting block this one is looking at"
		)
		restoreWorld()
	end,

	["ArmoredConduit never leaks and blends only head-on"] = function()
		build()
		local pipe = ArmoredConduit.new("armorpipe")
		assert.truthy(ArmoredConduit.instanceOf(pipe))
		assert.truthy(Conduit.instanceOf(pipe))
		assert.equal(pipe.leaks, false)
		assert.equal(pipe.padCorners, true, "Conduit's, kept")

		local tile: any = { x = 0, y = 0 }
		assert.equal(pipe:blends(tile, 0, 1, 0, 0, fakeOther(true)), true, "facing the other head-on")
		assert.equal(
			pipe:blendsArmored(tile, 0, -1, 0, 0, fakeOther(true)),
			true,
			"the other outputs to its rotation, at this one"
		)
		assert.equal(
			pipe:blendsArmored(tile, 0, -1, 0, 2, fakeOther(true)),
			false,
			"the other outputs away from this one"
		)
		local shut = fakeOther(true)
		shut.rotate = false
		local restoreWorld = grantWorld({ { -1, 0 } })
		assert.equal(
			pipe:blendsArmored(tile, 0, -1, 0, 0, shut),
			true,
			"a non-rotating block behind: its facing edge is beside this one, at its rotation"
		)
		local junction = LiquidJunction.new("crossish")
		assert.equal(pipe:blends(tile, 0, -1, 0, 0, junction), true, "a junction beside it always blends")
		restoreWorld()
	end,

	["LiquidRouter is a floating tank; LiquidJunction holds nothing and drops the liquid bar"] = function()
		build()
		local router = LiquidRouter.new("tankish")
		assert.truthy(LiquidRouter.instanceOf(router))
		assert.truthy(LiquidBlock.instanceOf(router))
		assert.equal(router.liquidPadding, f32(0))
		assert.equal(router.solid, true)
		assert.equal(router.noUpdateDisabled, true)
		assert.equal(router.canOverdrive, false)
		assert.equal(router.floating, true)

		router.bottomRegion = {}
		router.region = {}
		local icons = router:icons()
		assert.truthy(rawequal(icons[1], router.bottomRegion))
		assert.truthy(rawequal(icons[2], router.region))

		router.liquidCapacity = f32(10)
		router:setBars()
		assert.equal(router.barMap:containsKey("liquid"), true, "a tank shows its liquid")

		local junction = LiquidJunction.new("junctionish")
		assert.truthy(LiquidJunction.instanceOf(junction))
		assert.truthy(LiquidBlock.instanceOf(junction))
		assert.equal(junction.floating, true)
		assert.equal(junction.destructible, true)
		assert.equal(junction.update, false)
		assert.equal(junction.drawCached, true)
		assert.equal(junction.drawDynamic, false)
		junction:setStats()
		assert.equal(junction.stats.useCategories, true, "setStats runs")

		junction.liquidCapacity = f32(10)
		junction:setBars()
		assert.equal(junction.barMap:containsKey("health"), true)
		assert.equal(junction.barMap:containsKey("liquid"), false, "setBars removes it: it holds nothing")

		junction.region = {}
		assert.truthy(rawequal(junction:icons()[1], junction.region))
	end,

	["LiquidBridge is the item bridge for liquids, in any environment"] = function()
		build()
		local bridge = LiquidBridge.new("bridgepipe")
		assert.truthy(LiquidBridge.instanceOf(bridge))
		assert.truthy(ItemBridge.instanceOf(bridge))
		assert.equal(bridge.hasItems, false, "past ItemBridge's true")
		assert.equal(bridge.hasLiquids, true)
		assert.equal(bridge.outputsLiquid, true)
		assert.equal(bridge.canOverdrive, false)
		assert.truthy(rawequal(bridge.group, BlockGroup.liquids))
		assert.equal(bridge.envEnabled, Env.any)
		assert.equal(bridge.itemCapacity, 10, "ItemBridge's, kept")
		assert.equal(bridge:positionsValid(0, 0, 0, 3, 4), true, "the bridge's link read, inherited")
	end,

	["every liquid block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose liquid blocks this test holds to the dump.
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
			["mindustry.world.blocks.liquid.ArmoredConduit"] = true,
			["mindustry.world.blocks.liquid.Conduit"] = true,
			["mindustry.world.blocks.liquid.LiquidBlock"] = true,
			["mindustry.world.blocks.liquid.LiquidBridge"] = true,
			["mindustry.world.blocks.liquid.LiquidJunction"] = true,
			["mindustry.world.blocks.liquid.LiquidRouter"] = true,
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
		-- init's wiring is real: conduit's replacements are the liquid junction and the
		-- bridge conduit, and the reinforced conduit keeps the ones its values set.
		local content = Vars.content
		assert.truthy(Conduit.instanceOf(content:block("conduit")))
		assert.truthy(Conduit.instanceOf(content:block("pulse-conduit")))
		assert.truthy(ArmoredConduit.instanceOf(content:block("plated-conduit")))
		assert.truthy(ArmoredConduit.instanceOf(content:block("reinforced-conduit")))
		assert.truthy(LiquidRouter.instanceOf(content:block("liquid-router")))
		assert.truthy(LiquidRouter.instanceOf(content:block("liquid-tank")))
		assert.truthy(LiquidJunction.instanceOf(content:block("liquid-junction")))
		assert.truthy(LiquidBridge.instanceOf(content:block("bridge-conduit")))
		assert.truthy(LiquidBridge.instanceOf(content:block("phase-conduit")))
		local pipe = content:block("conduit") :: any
		assert.truthy(rawequal(pipe.junctionReplacement, content:block("liquid-junction")), "init ran")
		assert.truthy(rawequal(pipe.bridgeReplacement, content:block("bridge-conduit")))
		local reinforced = content:block("reinforced-conduit") :: any
		assert.truthy(rawequal(reinforced.junctionReplacement, content:block("reinforced-liquid-junction")))
		assert.truthy(rawequal(reinforced.rotBridgeReplacement, content:block("reinforced-bridge-conduit")))
		assert.equal(
			(content:block("liquid-junction") :: any).barMap:containsKey("liquid"),
			false,
			"setBars ran without the liquid bar"
		)
		local names = {
			"conduit",
			"pulse-conduit",
			"plated-conduit",
			"liquid-router",
			"liquid-container",
			"liquid-tank",
			"liquid-junction",
			"bridge-conduit",
			"phase-conduit",
			"reinforced-conduit",
			"reinforced-liquid-junction",
			"reinforced-liquid-router",
			"reinforced-liquid-container",
			"reinforced-liquid-tank",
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

	["LiquidJunction's setStats drops the liquid capacity Block's adds"] = function()
		build()
		-- Vectors.java's blockstats setup, as DistributionBlocks.spec's case mirrors it.
		local junction = LiquidJunction.new("statshape-liquid-junction")
		junction.size = 2
		junction.update = false
		junction.destructible = false
		junction.requirements = {}
		junction.consumers = {}
		junction.hasItems = true
		junction.itemCapacity = 10
		junction.hasLiquids = true
		junction.liquidCapacity = 20
		junction.instantTransfer = false
		junction:setStats()
		local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
		local want = nil
		for _, case in vectors.blockstats do
			if case.name == "liquidJunction" then
				want = case
			end
		end
		assert.truthy(want ~= nil, "the liquidJunction case")
		assert.equal(statshape.shape(junction.stats), want.shape, "liquidJunction")
	end,
}
