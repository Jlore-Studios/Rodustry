--!strict
-- Rodustry: original file (GPL-3.0).
-- Every consumer's display(stats) against Java: data/upstream/vectors/stats.json's displays, written by
-- tools/extract/Vectors.java's stats() with the real Consume classes. Each case is a display onto a fresh
-- Stats, held by the map's shape, as Stats.spec.luau holds the script. The stacks' items, liquids and
-- payload contents are plain tables here, as they are null in Java's run: display only captures them into
-- StatValues closures, so the shape is everything either side can see of them.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local statshape = require("../../../statshape")
local ConsumeItemEfficiency = require("../../../../src/core/world/consumers/ConsumeItemEfficiency")
local ConsumeItemFilter = require("../../../../src/core/world/consumers/ConsumeItemFilter")
local ConsumeItems = require("../../../../src/core/world/consumers/ConsumeItems")
local ConsumeLiquid = require("../../../../src/core/world/consumers/ConsumeLiquid")
local ConsumeLiquidFilter = require("../../../../src/core/world/consumers/ConsumeLiquidFilter")
local ConsumeLiquidFlammable = require("../../../../src/core/world/consumers/ConsumeLiquidFlammable")
local ConsumeLiquids = require("../../../../src/core/world/consumers/ConsumeLiquids")
local ConsumePayloadFilter = require("../../../../src/core/world/consumers/ConsumePayloadFilter")
local ConsumePayloads = require("../../../../src/core/world/consumers/ConsumePayloads")
local ConsumePower = require("../../../../src/core/world/consumers/ConsumePower")
local ConsumePowerDynamic = require("../../../../src/core/world/consumers/ConsumePowerDynamic")
local ItemStack = require("../../../../src/core/type/ItemStack")
local LiquidStack = require("../../../../src/core/type/LiquidStack")
local PayloadStack = require("../../../../src/core/type/PayloadStack")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Stats = require("../../../../src/core/world/meta/Stats")

local vectors = json.decode(fs.readFile("data/upstream/vectors/stats.json"))
local shape = statshape.shape

local fakeItem: any = {}
local fakeLiquid: any = {}

local function itemStacks(): { any }
	return { ItemStack.new(fakeItem, 2), ItemStack.new(fakeItem, 1) }
end

local function liquidStacks(): { any }
	return { LiquidStack.new(fakeLiquid, 0.5), LiquidStack.new(fakeLiquid, 0.25) }
end

local function boosted(consumer: any): any
	consumer:boost()
	return consumer
end

local function one(_build: any): number
	return 1
end

local function always(_content: any): boolean
	return true
end

-- Each case's consumer and the Stats timePeriod it displays onto, Vectors.java's Cases in order.
local function cases(): { [string]: { any } }
	return {
		items = { ConsumeItems.new(itemStacks()), -1 },
		itemsPeriod = { ConsumeItems.new(itemStacks()), 120 },
		itemsBoost = { boosted(ConsumeItems.new(itemStacks())), -1 },
		liquid = { ConsumeLiquid.new(fakeLiquid, 0.25), -1 },
		liquidBoost = { boosted(ConsumeLiquid.new(fakeLiquid, 0.25)), -1 },
		liquids = { ConsumeLiquids.new(liquidStacks()), -1 },
		liquidsBoost = { boosted(ConsumeLiquids.new(liquidStacks())), -1 },
		powerBuffered = { ConsumePower.new(0, 100, true), -1 },
		powerUsage = { ConsumePower.new(2, 0, false), -1 },
		powerZero = { ConsumePower.new(0, 0, false), -1 },
		powerNegative = { ConsumePower.new(-1, 0, false), -1 },
		powerDynamicHidden = { ConsumePowerDynamic.new(one), -1 },
		powerDynamicShown = { ConsumePowerDynamic.new(2, one), -1 },
		powerDynamicNegZero = { ConsumePowerDynamic.new(-0, one), -1 },
		powerDynamicNegative = { ConsumePowerDynamic.new(-3, one), -1 },
		itemFilter = { ConsumeItemFilter.new(always), -1 },
		itemFilterBoost = { boosted(ConsumeItemFilter.new(always)), -1 },
		itemEfficiency = { ConsumeItemEfficiency.new(always), -1 },
		liquidFilter = { ConsumeLiquidFilter.new(always, 0.5), -1 },
		liquidFlammable = { ConsumeLiquidFlammable.new(0.5, 0.25), -1 },
		payloads0 = { ConsumePayloads.new(Seq.new()), -1 },
		payloads3 = {
			ConsumePayloads.new(Seq.with(PayloadStack.new({}, 1), PayloadStack.new({}, 2), PayloadStack.new({}, 1))),
			-1,
		},
		payloadFilter = { ConsumePayloadFilter.new(), -1 },
		payloadFilterBoost = { boosted(ConsumePayloadFilter.new()), -1 },
	}
end

return {
	["each consumer's display adds Java's entries: input or booster, power capacity or use"] = function()
		local byName = cases()
		local seen = 0
		for _, want in vectors.displays do
			if want.name == "combined" then
				continue
			end
			local case = byName[want.name]
			assert.truthy(case ~= nil, want.name)
			local stats = Stats.new()
			stats.timePeriod = case[2]
			case[1]:display(stats)
			assert.equal(shape(stats), want.shape, want.name)
			seen += 1
		end
		assert.equal(seen, 24, "every Java case but the combined one replayed")
	end,

	["three displays onto one Stats accumulate in Java's order"] = function()
		local want = vectors.displays[#vectors.displays]
		assert.equal(want.name, "combined")
		local stats = Stats.new()
		ConsumeItems.new(itemStacks()):display(stats)
		ConsumePower.new(2, 0, false):display(stats)
		ConsumeItems.new(itemStacks()):display(stats)
		assert.equal(shape(stats), want.shape, "combined")
	end,

	["a payload stack's display value waits for the UI tables, as a StatValue does"] = function()
		local stats = Stats.new()
		ConsumePayloads.new(Seq.with(PayloadStack.new({}, 1))):display(stats)
		local values = nil
		for _, entry in stats:toMap():entries() do
			for _, inner in entry.value:entries() do
				values = inner.value
			end
		end
		assert.truthy(values ~= nil)
		assert.errors(function()
			values:get(0)({})
		end, "not yet ported (UI)", "the stack's display value")
	end,
}
