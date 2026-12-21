--!strict
-- Rodustry: original file (GPL-3.0).
-- The sandbox blocks (src/core/world/blocks/sandbox: ItemSource, ItemVoid,
-- LiquidSource, LiquidVoid, PowerSource and PowerVoid): their defaults and
-- constructors, the sources' live configs (a removed item or liquid
-- configures as none), the bar removals, the power void's Float.MAX_VALUE
-- consumer, each setStats override held to Java's blockstats vectors
-- (stats.json), the paths that error until the buildings and rendering
-- land, and every sandbox block in a content build held to Java's
-- initialized content dump through the content check's compare
-- (tools/content/parity.luau), which "block" pending whole would otherwise
-- skip.

local Block = require("../../../../../src/core/world/Block")
local BlockGroup = require("../../../../../src/core/world/meta/BlockGroup")
local ConsumePower = require("../../../../../src/core/world/consumers/ConsumePower")
local ContentData = require("../../../../../src/core/content/ContentData")
local Env = require("../../../../../src/core/world/meta/Env")
local Item = require("../../../../../src/core/type/Item")
local ItemSource = require("../../../../../src/core/world/blocks/sandbox/ItemSource")
local ItemVoid = require("../../../../../src/core/world/blocks/sandbox/ItemVoid")
local Items = require("../../../../../src/core/content/Items")
local Liquid = require("../../../../../src/core/type/Liquid")
local LiquidSource = require("../../../../../src/core/world/blocks/sandbox/LiquidSource")
local LiquidVoid = require("../../../../../src/core/world/blocks/sandbox/LiquidVoid")
local Liquids = require("../../../../../src/core/content/Liquids")
local Num = require("../../../../../src/core/java/Num")
local PowerBlock = require("../../../../../src/core/world/blocks/power/PowerBlock")
local PowerNode = require("../../../../../src/core/world/blocks/power/PowerNode")
local PowerSource = require("../../../../../src/core/world/blocks/sandbox/PowerSource")
local PowerVoid = require("../../../../../src/core/world/blocks/sandbox/PowerVoid")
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
	["ItemSource has upstream's defaults, config, output read and no items bar"] = function()
		build()
		local source = ItemSource.new("itemsourceish")
		assert.truthy(ItemSource.instanceOf(source))
		assert.truthy(Block.instanceOf(source))
		assert.equal(source.itemsPerSecond, 100)
		assert.equal(source.hasItems, true)
		assert.equal(source.update, true)
		assert.equal(source.solid, true)
		assert.truthy(rawequal(source.group, BlockGroup.transportation))
		assert.equal(source.configurable, true)
		assert.equal(source.saveConfig, true)
		assert.equal(source.noUpdateDisabled, true)
		assert.equal(source.envEnabled, Env.any)
		assert.equal(source.clearOnDoubleTap, true)
		assert.equal(source.drawCached, true)
		assert.equal(source.drawDynamic, false)

		assert.equal(source:outputsItems(), true)
		source.hasItems = false
		assert.equal(source:outputsItems(), true, "upstream's returns true outright, past Block's hasItems read")
		source.hasItems = true

		local fakeBuild: any = {}
		source.configurations:get(Item)(fakeBuild, Items.copper)
		assert.truthy(rawequal(fakeBuild.outputItem, Items.copper))
		source.configurations:get(Item)(fakeBuild, { removed = true })
		assert.equal(fakeBuild.outputItem, nil, "a removed item configures as none")
		source.configurations:get(Item)(fakeBuild, Items.lead)
		source.configurations:get(Block.VOID)(fakeBuild, nil)
		assert.equal(fakeBuild.outputItem, nil, "cleared")

		source:setBars()
		assert.equal(source.barMap:containsKey("health"), true)
		assert.equal(source.barMap:containsKey("items"), false, "setBars removes it: it shows nothing held")

		assert.errors(function()
			source:icons()
		end, "not yet ported (rendering)")
		assert.errors(function()
			source:drawPlanConfig({}, nil)
		end, "not yet ported (rendering)")
	end,

	["ItemVoid accepts items but holds none"] = function()
		build()
		local void = ItemVoid.new("itemvoidish")
		assert.truthy(ItemVoid.instanceOf(void))
		assert.truthy(Block.instanceOf(void))
		assert.truthy(rawequal(void.group, BlockGroup.transportation))
		assert.equal(void.update, true)
		assert.equal(void.solid, true)
		assert.equal(void.acceptsItems, true)
		assert.equal(void.envEnabled, Env.any)
		assert.equal(void.hasItems, false, "its building counts flow through a fake module instead")
		assert.equal(void:outputsItems(), false, "Block's read, over no items")
	end,

	["LiquidSource has upstream's defaults, config, icons and no liquid bar"] = function()
		build()
		local source = LiquidSource.new("liquidsourceish")
		assert.truthy(LiquidSource.instanceOf(source))
		assert.truthy(Block.instanceOf(source))
		assert.equal(source.crossRegion, nil)
		assert.equal(source.bottomRegion, nil)
		assert.equal(source.update, true)
		assert.equal(source.solid, true)
		assert.equal(source.hasLiquids, true)
		assert.equal(source.liquidCapacity, 10000)
		assert.equal(source.configurable, true)
		assert.equal(source.outputsLiquid, true)
		assert.equal(source.saveConfig, true)
		assert.equal(source.noUpdateDisabled, true)
		assert.equal(source.displayFlow, false)
		assert.truthy(rawequal(source.group, BlockGroup.liquids))
		assert.equal(source.envEnabled, Env.any)
		assert.equal(source.clearOnDoubleTap, true)

		local fakeBuild: any = {}
		source.configurations:get(Liquid)(fakeBuild, Liquids.water)
		assert.truthy(rawequal(fakeBuild.source, Liquids.water))
		source.configurations:get(Liquid)(fakeBuild, { removed = true })
		assert.equal(fakeBuild.source, nil, "a removed liquid configures as none")
		source.configurations:get(Liquid)(fakeBuild, Liquids.oil)
		source.configurations:get(Block.VOID)(fakeBuild, nil)
		assert.equal(fakeBuild.source, nil, "cleared")

		source.bottomRegion = "bottomish"
		source.region = "regionish"
		local icons = source:icons()
		assert.equal(icons[1], "bottomish", "the bottom under the region, upstream's order")
		assert.equal(icons[2], "regionish")

		source:setBars()
		assert.equal(source.barMap:containsKey("health"), true)
		assert.equal(source.barMap:containsKey("liquid"), false, "setBars removes the bar Block's added")

		assert.errors(function()
			source:drawPlanConfig({}, nil)
		end, "not yet ported (rendering)")
	end,

	["LiquidVoid holds a bottomless tank and no liquid bar"] = function()
		build()
		local void = LiquidVoid.new("liquidvoidish")
		assert.truthy(LiquidVoid.instanceOf(void))
		assert.truthy(Block.instanceOf(void))
		assert.equal(void.hasLiquids, true)
		assert.equal(void.solid, true)
		assert.equal(void.update, true)
		assert.truthy(rawequal(void.group, BlockGroup.liquids))
		assert.equal(void.envEnabled, Env.any)
		assert.equal(void.liquidCapacity, 10000)

		void:setBars()
		assert.equal(void.barMap:containsKey("health"), true)
		assert.equal(void.barMap:containsKey("liquid"), false, "setBars removes the bar Block's added")
	end,

	["PowerSource is a free-feeding node of a hundred links"] = function()
		build()
		local source = PowerSource.new("powersourceish")
		assert.truthy(PowerSource.instanceOf(source))
		assert.truthy(PowerNode.instanceOf(source))
		assert.truthy(PowerBlock.instanceOf(source))
		assert.truthy(Block.instanceOf(source))
		assert.equal(source.powerProduction, 10000, "the class default; the content source's is a million a second")
		assert.equal(source.maxNodes, 100, "past a node's 3")
		assert.equal(source.outputsPower, true)
		assert.equal(source.consumesPower, false)
		assert.equal(source.drawDisabled, true, "past PowerNode's false")
		assert.equal(source.envEnabled, Env.any, "Env.any outright, not PowerNode's extra space bit")
		assert.equal(source.laserRange, 6, "a node's, untouched")
		assert.equal(source.update, false, "a node's: nodes do not even need to update")
		assert.equal(source.hasPower, true, "PowerBlock's")
	end,

	["PowerVoid drinks a whole float of power and hides its status"] = function()
		build()
		local void = PowerVoid.new("powervoidish")
		assert.truthy(PowerVoid.instanceOf(void))
		assert.truthy(PowerBlock.instanceOf(void))
		assert.truthy(Block.instanceOf(void))
		assert.equal(void.envEnabled, Env.any)
		assert.equal(void.enableDrawStatus, false)
		assert.truthy(ConsumePower.instanceOf(void.consPower))
		assert.equal(void.consPower.usage, f32(3.4028234663852886e38), "Float.MAX_VALUE a tick")
		assert.equal(void.consPower.capacity, 0)
		assert.equal(void.consPower.buffered, false, "unbuffered: consumePower, not the buffered form")
		assert.equal(void.hasPower, true, "PowerBlock's")
	end,

	["each block's setStats adds and removes Java's entries"] = function()
		build()
		-- Vectors.java's blockstats: each block allocated with what Block.setStats reads set the
		-- same way (size 2, no requirements or consumers, items and liquids held, not synthetic).
		-- The powered void keeps a power consumer, so Block's powerUse entry lands first and the
		-- void's removal of it shows, as Java's case holds it.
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
		local source = statBlock(ItemSource.new("statshape-item-source"))
		source.itemsPerSecond = 100
		byName.itemSource = source
		byName.powerVoid = statBlock(PowerVoid.new("statshape-power-void"))
		local powered = statBlock(PowerVoid.new("statshape-power-void-powered"))
		powered.consumers = { ConsumePower.new(2, 0, false) }
		byName.powerVoidPowered = powered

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
		assert.equal(seen, 3, "every Java sandbox case replayed")
		assert.truthy(
			string.find(statshape.shape(powered.stats), "powerUse", 1, true) == nil,
			"the powered void's powerUse was removed"
		)
	end,

	["every sandbox block is upstream's after a content build"] = function()
		parity.build()
		-- Every type but block, whose sandbox blocks this test holds to the dump.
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
			["mindustry.world.blocks.sandbox.ItemSource"] = true,
			["mindustry.world.blocks.sandbox.ItemVoid"] = true,
			["mindustry.world.blocks.sandbox.LiquidSource"] = true,
			["mindustry.world.blocks.sandbox.LiquidVoid"] = true,
			["mindustry.world.blocks.sandbox.PowerSource"] = true,
			["mindustry.world.blocks.sandbox.PowerVoid"] = true,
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
		-- init's wiring is real: the sources' and voids' missing bars, and the content power
		-- source's million a second from its Blocks init block.
		local content = Vars.content
		assert.truthy(ItemSource.instanceOf(content:block("item-source")))
		assert.truthy(ItemVoid.instanceOf(content:block("item-void")))
		assert.truthy(LiquidSource.instanceOf(content:block("liquid-source")))
		assert.truthy(LiquidVoid.instanceOf(content:block("liquid-void")))
		assert.truthy(PowerSource.instanceOf(content:block("power-source")))
		assert.truthy(PowerVoid.instanceOf(content:block("power-void")))
		assert.equal((content:block("item-source") :: any).barMap:containsKey("items"), false, "setBars ran in init")
		assert.equal((content:block("liquid-source") :: any).barMap:containsKey("liquid"), false, "setBars ran")
		assert.equal((content:block("liquid-void") :: any).barMap:containsKey("liquid"), false, "setBars ran")
		local powerSource = content:block("power-source") :: any
		assert.equal(powerSource.powerProduction, initializedBlock("power-source").powerProduction)
		assert.truthy(powerSource.powerProduction > 16000, "a million a second, not the class's 10000")
		assert.equal((content:block("item-source") :: any):outputsItems(), true)
		local names = {
			"item-source",
			"item-void",
			"liquid-source",
			"liquid-void",
			"power-source",
			"power-void",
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
}
