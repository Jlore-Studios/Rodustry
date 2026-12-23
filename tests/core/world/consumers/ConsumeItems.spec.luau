--!strict
-- Rodustry: original file (GPL-3.0).
-- The item consumers (src/core/world/consumers/ConsumeItems, ConsumeItemFilter and its subclasses, and
-- ConsumeItemDynamic) against their Java classes: construction, apply's filters, the triggered removal, the
-- efficiencies and multipliers, and ConsumeItemExplode's blast, over a real ItemModule; and Block's
-- getDependencies over a ConsumeItems.

local assert = require("../../../assert")
local keep = require("../../../keep")
local statshape = require("../../../statshape")
local Block = require("../../../../src/core/world/Block")
local Consume = require("../../../../src/core/world/consumers/Consume")
local ConsumeItemCharged = require("../../../../src/core/world/consumers/ConsumeItemCharged")
local ConsumeItemDynamic = require("../../../../src/core/world/consumers/ConsumeItemDynamic")
local ConsumeItemEfficiency = require("../../../../src/core/world/consumers/ConsumeItemEfficiency")
local ConsumeItemExplode = require("../../../../src/core/world/consumers/ConsumeItemExplode")
local ConsumeItemExplosive = require("../../../../src/core/world/consumers/ConsumeItemExplosive")
local ConsumeItemFilter = require("../../../../src/core/world/consumers/ConsumeItemFilter")
local ConsumeItemFlammable = require("../../../../src/core/world/consumers/ConsumeItemFlammable")
local ConsumeItemList = require("../../../../src/core/world/consumers/ConsumeItemList")
local ConsumeItemRadioactive = require("../../../../src/core/world/consumers/ConsumeItemRadioactive")
local ConsumeItems = require("../../../../src/core/world/consumers/ConsumeItems")
local Events = require("../../../../src/core/arc/Events")
local EventType = require("../../../../src/core/game/EventType")
local Items = require("../../../../src/core/content/Items")
local ItemModule = require("../../../../src/core/world/modules/ItemModule")
local ItemStack = require("../../../../src/core/type/ItemStack")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local Num = require("../../../../src/core/java/Num")
local Rules = require("../../../../src/core/game/Rules")
local Stats = require("../../../../src/core/world/meta/Stats")
local Vars = require("../../../../src/core/Vars")

local f32 = Num.f32

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

local function fakeBuild(triggerValid: boolean?): any
	local fake: any = { items = ItemModule.new() }
	function fake.consumeTriggerValid(_self: any): boolean
		return triggerValid == true
	end
	return fake
end

local function filterBlock(): any
	return {
		hasItems = false,
		acceptsItems = false,
		itemFilter = table.create(Vars.content:items().size, false),
	}
end

return keep({}, {
	["ConsumeItems takes its stacks on a trigger: apply's filter, the rounded removal and the efficiency"] = function()
		build()
		local consumer = ConsumeItems.new({
			ItemStack.new(Items.copper, 2),
			ItemStack.new(Items.lead, 3),
		})
		assert.equal(#consumer.items, 2)
		assert.equal(#ConsumeItems.new().items, 0, "the protected form the dump takes is ItemStack.empty")
		assert.truthy(Consume.instanceOf(consumer))

		local block = filterBlock()
		consumer:apply(block)
		assert.equal(block.hasItems, true)
		assert.equal(block.acceptsItems, true)
		assert.equal(block.itemFilter[Items.copper.id + 1], true)
		assert.equal(block.itemFilter[Items.lead.id + 1], true)
		assert.equal(block.itemFilter[Items.sand.id + 1], false)

		local fake = fakeBuild()
		assert.equal(consumer:efficiency(fake), 0, "nothing held")
		fake.items:set(Items.copper, 2)
		assert.equal(consumer:efficiency(fake), 0, "the lead is still missing")
		fake.items:set(Items.lead, 3)
		assert.equal(consumer:efficiency(fake), 1)
		consumer:trigger(fake)
		assert.equal(fake.items:get(Items.copper), 0)
		assert.equal(fake.items:get(Items.lead), 0)

		assert.equal(consumer:efficiency(fakeBuild(true)), 1, "a burning trigger consumer is valid empty")

		consumer.multiplier = function(_b: any): number
			return 1.5
		end
		fake.items:set(Items.copper, 3)
		fake.items:set(Items.lead, 5)
		assert.equal(consumer:efficiency(fake), 1, "2 * 1.5 rounds to 3 and 3 * 1.5 to 5, ties up")
		consumer:trigger(fake)
		assert.equal(fake.items:get(Items.copper), 0)
		assert.equal(fake.items:get(Items.lead), 0, "the trigger took the rounded amounts")

		local stats = Stats.new()
		consumer:display(stats)
		assert.equal(statshape.shape(stats), "crafting>input:1")
		assert.errors(function()
			consumer:build(fake, nil)
		end, "not yet ported")
	end,

	["ConsumeItemFilter takes the first held item its filter passes, in content order"] = function()
		build()
		assert.equal(ConsumeItemFilter.new():getConsumed(fakeBuild()), nil, "the default filter passes nothing")
		local consumer = ConsumeItemFilter.new(function(i: any): boolean
			return i == Items.coal or i == Items.pyratite
		end)
		assert.equal(consumer:itemEfficiencyMultiplier(Items.coal), 1)

		local block = filterBlock()
		consumer:apply(block)
		assert.equal(block.itemFilter[Items.coal.id + 1], true)
		assert.equal(block.itemFilter[Items.pyratite.id + 1], true)
		assert.equal(block.itemFilter[Items.copper.id + 1], false)

		local fake = fakeBuild()
		assert.equal(consumer:efficiency(fake), 0)
		assert.equal(consumer:efficiencyMultiplier(fake), 0, "no item, no multiplier")
		fake.items:set(Items.pyratite, 2)
		assert.truthy(consumer:getConsumed(fake) == Items.pyratite)
		fake.items:set(Items.coal, 1)
		assert.truthy(consumer:getConsumed(fake) == Items.coal, "coal comes first in content order")
		assert.equal(consumer:efficiency(fake), 1)
		assert.equal(consumer:efficiencyMultiplier(fake), 1)
		consumer:trigger(fake)
		assert.equal(fake.items:get(Items.coal), 0, "a trigger takes one")
		assert.equal(fake.items:get(Items.pyratite), 2)
		consumer:updateBuilding(fake)
		assert.equal(fake.items:get(Items.pyratite), 2, "update is upstream's empty override")
	end,

	["ConsumeItemList's filter is its multiplier map, read live"] = function()
		build()
		local consumer = ConsumeItemList.new({ Items.coal, Items.pyratite })
		assert.equal(consumer.itemMultipliers:get(Items.coal, 0), 1)
		assert.equal(consumer.itemMultipliers:get(Items.pyratite, 0), 1)
		consumer:setMultipliers({ Items.coal, 2, Items.pyratite, f32(0.5) })

		local fake = fakeBuild()
		assert.equal(consumer:efficiencyMultiplier(fake), 1, "nothing held reads the default")
		fake.items:set(Items.copper, 4)
		assert.equal(consumer:getConsumed(fake), nil, "copper is not listed")
		fake.items:set(Items.pyratite, 1)
		assert.equal(consumer:efficiencyMultiplier(fake), f32(0.5))
		fake.items:set(Items.coal, 1)
		assert.equal(consumer:efficiencyMultiplier(fake), 2)

		local bare = ConsumeItemList.new()
		assert.equal(bare:getConsumed(fake), nil)
		bare.itemMultipliers:put(Items.copper, 3)
		assert.truthy(bare:getConsumed(fake) == Items.copper, "an item put later is consumed too")
		assert.equal(bare:efficiencyMultiplier(fake), 3)
		assert.truthy(ConsumeItemFilter.instanceOf(consumer))
	end,

	["the property filters gate on their item field and multiply by it"] = function()
		build()
		local flammable = ConsumeItemFlammable.new()
		assert.equal(flammable.minFlammability, f32(0.2))
		assert.equal(flammable:itemEfficiencyMultiplier(Items.pyratite), Items.pyratite.flammability)
		local fake = fakeBuild()
		fake.items:set(Items.plastanium, 1)
		assert.equal(flammable:getConsumed(fake), nil, "plastanium burns at 0.1, under the minimum")
		fake.items:set(Items.coal, 1)
		assert.truthy(flammable:getConsumed(fake) == Items.coal)
		assert.equal(flammable:efficiencyMultiplier(fake), 1, "coal's flammability")
		flammable.minFlammability = f32(1.1)
		assert.truthy(flammable:getConsumed(fake) == nil, "the filter reads the minimum live")

		assert.equal(ConsumeItemFlammable.new(1).minFlammability, 1)
		assert.equal(ConsumeItemExplosive.new().minExplosiveness, f32(0.2))
		assert.equal(
			ConsumeItemExplosive.new():itemEfficiencyMultiplier(Items.blastCompound),
			Items.blastCompound.explosiveness
		)
		assert.equal(ConsumeItemRadioactive.new().minRadioactivity, f32(0.2))
		assert.equal(ConsumeItemRadioactive.new():itemEfficiencyMultiplier(Items.thorium), 1)
		assert.equal(ConsumeItemCharged.new().minCharge, f32(0.2))
		assert.equal(ConsumeItemCharged.new():itemEfficiencyMultiplier(Items.surgeAlloy), f32(0.75))

		local charged = ConsumeItemCharged.new()
		assert.truthy(ConsumeItemEfficiency.instanceOf(charged))
		fake.items:set(Items.surgeAlloy, 1)
		assert.truthy(charged:getConsumed(fake) == Items.surgeAlloy)
		assert.equal(charged.itemDurationMultipliers, nil, "the stat-only map starts unset")
		local chargedStats = Stats.new()
		charged:display(chargedStats)
		assert.equal(statshape.shape(chargedStats), "crafting>input:1", "an efficiency filter shows as an input")
	end,

	["ConsumeItemDynamic reads its stacks from the building each time"] = function()
		build()
		local stacks = { ItemStack.new(Items.sand, 2) }
		local consumer = ConsumeItemDynamic.new(function(_b: any): { any }
			return stacks
		end)
		local block = filterBlock()
		consumer:apply(block)
		assert.equal(block.hasItems, true)
		assert.equal(block.acceptsItems, true)
		assert.equal(block.itemFilter[Items.sand.id + 1], false, "a dynamic consumer filters nothing in apply")

		local fake = fakeBuild()
		assert.equal(consumer:efficiency(fake), 0)
		fake.items:set(Items.sand, 3)
		assert.equal(consumer:efficiency(fake), 1)
		consumer:trigger(fake)
		assert.equal(fake.items:get(Items.sand), 1)
		stacks = { ItemStack.new(Items.sand, 5) }
		assert.equal(consumer:efficiency(fake), 0, "the new stacks rule at once")
		assert.errors(function()
			consumer:build(fake, nil)
		end, "not yet ported")
	end,

	["ConsumeItemExplode consumes nothing, and blasts only under the rule and the roll"] = function()
		build()
		local consumer = ConsumeItemExplode.new()
		assert.equal(consumer.threshold, f32(0.5))
		assert.equal(consumer.damage, 4)
		assert.equal(consumer.baseChance, f32(0.06))
		assert.equal(ConsumeItemExplode.new(0.25).threshold, f32(0.25))
		assert.truthy(consumer.explodeEffect ~= nil, "Fx.generatespark by default")

		local block = filterBlock()
		consumer:apply(block)
		assert.equal(block.hasItems, false, "apply is upstream's empty override")

		local fake = fakeBuild()
		fake.x, fake.y = 10, 20
		fake.block = { size = 2 }
		local damage, sparks = 0, 0
		function fake.delta(_self: any): number
			return 1
		end
		function fake.damage(_self: any, amount: number)
			damage += amount
		end
		consumer.explodeEffect = {
			at = function(_self: any, _x: number, _y: number)
				sparks += 1
			end,
		}
		local blasts = 0
		Events.run(EventType.Trigger.blastGenerator, function()
			blasts += 1
		end)

		assert.equal(consumer:efficiency(fake), 1, "always valid: it consumes nothing")
		consumer:trigger(fake)
		consumer:updateBuilding(fake)
		assert.equal(damage, 0, "nothing explosive held")

		fake.items:set(Items.blastCompound, 1)
		consumer.baseChance = 1
		Vars.state.rules.reactorExplosions = false
		consumer:updateBuilding(fake)
		assert.equal(damage, 0, "the rule keeps it quiet however the roll lands")
		Vars.state.rules.reactorExplosions = true
		-- The chance is 0.7: blast compound's explosiveness, 1.2, less the threshold. The rolls are seeded, so
		-- they land alike whatever ran before.
		Mathf.rand:setSeed(10)
		consumer:updateBuilding(fake)
		assert.equal(damage, 0, "a roll of 0.717 misses")
		Mathf.rand:setSeed(4)
		consumer:updateBuilding(fake)
		assert.equal(damage, 4, "a roll of 0.454 lands")
		assert.equal(sparks, 1)
		assert.equal(blasts, 1)
		assert.equal(fake.items:get(Items.blastCompound), 1, "the item stays: nothing is consumed")
		assert.equal(Rules.new().reactorExplosions, true, "upstream's default, before this case flipped it")
	end,

	["a dumped ConsumeItems is its class again through a Block's init"] = function()
		-- The additive reconstructor before init: Reconstructor is ported now, so its own
		-- initCapacities adopts its consumer (as the graphite-press's did before it), and
		-- the case takes the dumped table between createBaseContent and init instead.
		Vars.init()
		Vars.content:createBaseContent()
		local reconstructor: any = Vars.content:block("additive-reconstructor")
		local dumped = reconstructor.consumeBuilder:get(1)
		assert.equal(dumped["$class"], "mindustry.world.consumers.ConsumeItems", "the dump's plain table")
		local block = Block.new("adoption-spec-block")
		block.consumeBuilder:add(dumped)
		block:init()
		assert.truthy(ConsumeItems.instanceOf(dumped), "init put it back in its class, in place")
		assert.truthy(rawequal(block.consumers[1], dumped))
		assert.equal(#dumped.items, 2)
		assert.truthy(rawequal(dumped.items[1].item, Items.silicon), "Java's 40 silicon")
		assert.equal(dumped.items[1].amount, 40)
		assert.equal(block.hasItems, true, "apply ran")
		assert.equal(block.itemFilter[Items.silicon.id + 1], true)
		assert.equal(block.itemFilter[Items.copper.id + 1], false)
	end,

	["Block's getDependencies names requirements, then a non-optional ConsumeItems' items"] = function()
		build()
		local block = Block.new("dependency-spec-block")
		block.requirements = { ItemStack.new(Items.copper, 10) }
		block:consumeItems({ ItemStack.new(Items.lead, 1), ItemStack.new(Items.sand, 1) })
		local optional = block:consumeItem(Items.coal)
		optional:optionalBool(true, false)
		local seen = {}
		block:getDependencies(function(content: any)
			table.insert(seen, content)
		end)
		assert.equal(seen, { Items.copper, Items.lead, Items.sand }, "the optional consumer's coal is skipped")
	end,
})
