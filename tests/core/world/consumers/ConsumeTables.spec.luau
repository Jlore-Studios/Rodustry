--!strict
-- Rodustry: original file (GPL-3.0).
-- What a building's consumers show of themselves, and a water extractor's own bar, against liquids-tables.json
-- (tools/extract/VectorsLiquidsTables.java, which says what its steps are): the whole tree after each.
local fs = require("@lune/fs")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local screens = require("../../../screens")
local Blocks: any = require("../../../../src/core/content/Blocks")
local ConsumeItemDynamic = require("../../../../src/core/world/consumers/ConsumeItemDynamic")
local ConsumeItemFilter = require("../../../../src/core/world/consumers/ConsumeItemFilter")
local ConsumeItems = require("../../../../src/core/world/consumers/ConsumeItems")
local ConsumeLiquid = require("../../../../src/core/world/consumers/ConsumeLiquid")
local ConsumeLiquidFilter = require("../../../../src/core/world/consumers/ConsumeLiquidFilter")
local ConsumeLiquids = require("../../../../src/core/world/consumers/ConsumeLiquids")
local ConsumeLiquidsDynamic = require("../../../../src/core/world/consumers/ConsumeLiquidsDynamic")
local ConsumePayloadDynamic = require("../../../../src/core/world/consumers/ConsumePayloadDynamic")
local ConsumePayloadFilter = require("../../../../src/core/world/consumers/ConsumePayloadFilter")
local ConsumePayloads = require("../../../../src/core/world/consumers/ConsumePayloads")
local Core: any = require("../../../../src/core/arc/Core")
local Fonts = require("../../../../src/core/ui/Fonts")
local GameState: any = require("../../../../src/core/core/GameState")
local ItemModule = require("../../../../src/core/world/modules/ItemModule")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Items: any = require("../../../../src/core/content/Items")
local LiquidModule = require("../../../../src/core/world/modules/LiquidModule")
local LiquidStack = require("../../../../src/core/type/LiquidStack")
local Liquids: any = require("../../../../src/core/content/Liquids")
local Num = require("../../../../src/core/java/Num")
local PayloadSeq = require("../../../../src/core/type/PayloadSeq")
local PayloadStack = require("../../../../src/core/type/PayloadStack")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Stats = require("../../../../src/core/world/meta/Stats")
local Team = require("../../../../src/core/game/Team")
local UnitTypes: any = require("../../../../src/core/content/UnitTypes")
local Vars: any = require("../../../../src/core/Vars")

local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-tables.json"))
local toInt = Num.toInt

local BUNDLE = {
	["bar.pumpspeed"] = "abc {0}",
	["unit.thousands"] = "k",
	["unit.millions"] = "m",
	["unit.billions"] = "b",
}

local multiplier, which = 1, 0

local function hosted(run: () -> ())
	screens.hosted(java, function()
		for _, font in { (Fonts :: any).def, (Fonts :: any).outline } do
			local data = font:getData()
			for _, ch in utf8.codes("0123456789.-") do
				data:setGlyph(ch, data:getGlyph(string.byte(if ch % 2 == 0 then "b" else "a")))
			end
		end
		Vars.state = GameState.new()
		local had: { [any]: { any } } = {}
		for _, list in { Vars.content:liquids(), Vars.content:blocks(), Vars.content:units() } do
			for _, content in list do
				had[content] = { content.uiIcon, content.localizedName }
				content.uiIcon = Core.atlas:find("made-" .. content.name)
				content.localizedName = content.name
			end
		end
		local ok, why = pcall(run)
		for content, was in had do
			content.uiIcon, content.localizedName = was[1], was[2]
		end
		if not ok then
			error(why, 0)
		end
	end, BUNDLE)
end

-- VectorsLiquidsTables.table.
local function play(name: string, make: () -> any)
	hosted(function()
		local consumer = make()
		local build: any = { items = ItemModule.new(), liquids = LiquidModule.new(), payloads = PayloadSeq.new() }
		function build.getPayloads(self: any): any
			return self.payloads
		end
		consumer.multiplier = function(b: any): number
			assert(b == build, "another building's multiplier")
			return multiplier
		end
		multiplier, which = Num.f32(if name == "manyItems" then 1.4 elseif name == "manyPayloads" then 2.6 else 1), 0
		screens.play(java.cases[name], function(root)
			consumer:build(build, root)
			root:add("after")
		end, {
			item = function(v)
				build.items:set(Vars.content:item(toInt(v) // 1000), toInt(v) % 1000)
			end,
			liquid = function(v)
				build.liquids:set(Vars.content:liquid(toInt(v) // 1000), v % 1000)
			end,
			payload = function(v)
				local block = Vars.content:block(toInt(v) // 1000)
				build.payloads:remove(block, build.payloads:get(block))
				build.payloads:add(block, toInt(v) % 1000)
			end,
			multiplier = function(v)
				multiplier = v
			end,
			stacks = function(v)
				which = v
			end,
			lost = function()
				build.items, build.liquids = nil, nil
			end,
		})
	end)
end

-- The list there is now, or a copy of it.
local function pick(lists: { any }, copy: (any) -> any): (any) -> any
	return function(_b: any): any
		return if which < 0 then copy(lists[1 - which]) else lists[which + 1]
	end
end

local cases: { [string]: () -> any } = {
	items = function()
		return ConsumeItems.new(
			ItemStack.with(Items.copper, 2, Items.lead, 3, Items.sand, 1, Items.coal, 1200, Items.titanium, 1)
		)
	end,
	manyItems = function()
		return ConsumeItems.new(ItemStack.with(Items.copper, 2, Items.lead, 15, Items.titanium, 40))
	end,
	manyPayloads = function()
		return ConsumePayloads.new(PayloadStack.list(Blocks.router, 2, Blocks.duo, 4))
	end,
	none = function()
		return ConsumeItems.new(ItemStack.empty)
	end,
	liquid = function()
		return ConsumeLiquid.new(Liquids.oil, 0.5)
	end,
	liquids = function()
		return ConsumeLiquids.new(
			LiquidStack.with(
				Liquids.water,
				0.5,
				Liquids.slag,
				1,
				Liquids.oil,
				1,
				Liquids.cryofluid,
				1,
				Liquids.ozone,
				2
			)
		)
	end,
	itemFilter = function()
		return ConsumeItemFilter.new(function(i: any): boolean
			return i.flammability > Num.f32(0.2)
		end)
	end,
	liquidFilter = function()
		return ConsumeLiquidFilter.new(function(l: any): boolean
			return l.temperature <= 0.5 and not l.gas
		end, 0.5)
	end,
	dynamicItems = function()
		return ConsumeItemDynamic.new(pick({
			ItemStack.with(Items.copper, 2, Items.lead, 3),
			ItemStack.with(Items.sand, 1, Items.coal, 2, Items.titanium, 3, Items.thorium, 4, Items.scrap, 5),
			{},
		}, table.clone))
	end,
	dynamicLiquids = function()
		return ConsumeLiquidsDynamic.new(pick({
			LiquidStack.with(Liquids.water, 0.5),
			LiquidStack.with(
				Liquids.slag,
				1,
				Liquids.oil,
				1,
				Liquids.cryofluid,
				1,
				Liquids.arkycite,
				1,
				Liquids.ozone,
				1
			),
			{},
		}, table.clone))
	end,
	payloads = function()
		return ConsumePayloads.new(
			PayloadStack.list(
				Blocks.router,
				2,
				Blocks.duo,
				1,
				Blocks.junction,
				2,
				UnitTypes.dagger,
				1,
				Blocks.conveyor,
				6
			)
		)
	end,
	payloadFilter = function()
		return ConsumePayloadFilter.new(function(u: any): boolean
			return u == Blocks.router or u == Blocks.duo or u == UnitTypes.dagger
		end)
	end,
	dynamicPayloads = function()
		return ConsumePayloadDynamic.new(pick({
			PayloadStack.list(Blocks.router, 2),
			PayloadStack.list(
				Blocks.duo,
				1,
				Blocks.junction,
				2,
				Blocks.conveyor,
				3,
				Blocks.copperWall,
				4,
				UnitTypes.dagger,
				5
			),
			Seq.new(),
		}, function(list: any): any
			return list:copy()
		end))
	end,
}

local tests: { [string]: () -> () } = {}

for name, make in cases do
	tests[`a consumer's table: {name}`] = function()
		-- One of what a filter passes is hidden.
		local hides = name == "itemFilter" or name == "liquidFilter"
		play(name, function()
			Items.coal.hidden, Liquids.oil.hidden = hides, hides
			return make()
		end)
		Items.coal.hidden, Liquids.oil.hidden = false, false
	end
end

tests["what payloads and liquids a block needs, in its stats"] = function()
	hosted(function()
		screens.play(java.cases.displayed, function(root)
			local stats = Stats.new()
			ConsumePayloads.new(PayloadStack.list(Blocks.router, 2, UnitTypes.dagger, 13)):display(stats)
			ConsumeLiquidFilter.new(function(l: any): boolean
				return l.temperature <= 0.5 and not l.gas
			end, 0.125):display(stats)
			for _, category in stats:toMap():entries() do
				for _, stat in category.value:entries() do
					for _, value in stat.value do
						value(root)
						root:row()
					end
				end
			end
		end, {})
	end)
end

tests["a water extractor's own bar"] = function()
	hosted(function()
		local pump = Blocks.waterExtractor
		local build = pump:newBuilding()
		screens.play(java.cases.bar, function(root)
			pump:setBars()
			build:create(pump, Team.sharded)
			root:add(pump.barMap:get("efficiency")(build)):size(200, 18):pad(4):row()
		end, {
			pumped = function(v)
				build.lastPump = v
			end,
			warm = function(v)
				build.warmupField = v
			end,
			efficient = function(v)
				build.efficiency = v
			end,
		})
	end)
end

return keep({ Core, Vars }, tests)
