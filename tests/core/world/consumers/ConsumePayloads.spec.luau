--!strict
-- Rodustry: original file (GPL-3.0).
-- The payload consumers (src/core/world/consumers/ConsumePayloads, ConsumePayloadFilter and
-- ConsumePayloadDynamic) against their Java classes: the rounded amounts, the fitting cache's order, the
-- dynamic stacks read per building, and a real Building's nil payloads, over a real PayloadSeq. No ported
-- block class carries these consumers yet (UnitAssembler and PayloadAmmoTurret do), so no dumped one rides
-- a Block's init here, as the item consumers' spec notes of its own slice.

local assert = require("../../../assert")
local statshape = require("../../../statshape")
local Blocks = require("../../../../src/core/content/Blocks")
local Building = require("../../../../src/core/entities/Building")
local Consume = require("../../../../src/core/world/consumers/Consume")
local ConsumePayloadDynamic = require("../../../../src/core/world/consumers/ConsumePayloadDynamic")
local ConsumePayloadFilter = require("../../../../src/core/world/consumers/ConsumePayloadFilter")
local ConsumePayloads = require("../../../../src/core/world/consumers/ConsumePayloads")
local PayloadSeq = require("../../../../src/core/type/PayloadSeq")
local PayloadStack = require("../../../../src/core/type/PayloadStack")
local Stats = require("../../../../src/core/world/meta/Stats")
local Vars = require("../../../../src/core/Vars")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

local function fakeBuild(): any
	local fake: any = { payloads = PayloadSeq.new() }
	function fake.getPayloads(self: any): any
		return self.payloads
	end
	return fake
end

return {
	["ConsumePayloads takes its stacks on a trigger, at the rounded multiplier"] = function()
		build()
		local router = Blocks.router
		local wall = Vars.content:block("copper-wall")
		local consumer = ConsumePayloads.new(PayloadStack.list(router, 2, wall, 3))
		assert.equal(consumer.payloads.size, 2)
		assert.equal(ConsumePayloads.new().payloads.size, 0, "the form the dump takes holds an empty Seq")
		assert.truthy(Consume.instanceOf(consumer))

		local fake = fakeBuild()
		assert.equal(consumer:efficiency(fake), 0, "nothing held")
		fake.payloads:add(router, 2)
		assert.equal(consumer:efficiency(fake), 0, "the walls are still missing")
		fake.payloads:add(wall, 3)
		assert.equal(consumer:efficiency(fake), 1)
		consumer:trigger(fake)
		assert.equal(fake.payloads:total(), 0)

		consumer.multiplier = function(_b: any): number
			return 1.5
		end
		fake.payloads:add(router, 3)
		fake.payloads:add(wall, 5)
		assert.equal(consumer:efficiency(fake), 1, "2 * 1.5 rounds to 3 and 3 * 1.5 to 5, ties up")
		consumer:trigger(fake)
		assert.equal(fake.payloads:get(router), 0)
		assert.equal(fake.payloads:get(wall), 0, "the trigger took the rounded amounts")

		assert.equal(ConsumePayloads.new():efficiency(fake), 1, "no stacks, nothing missing")
		local stats = Stats.new()
		consumer:display(stats)
		assert.equal(statshape.shape(stats), "crafting>input:2", "one entry a stack")
		assert.errors(function()
			consumer:build(fake, nil)
		end, "not yet ported")
	end,

	["ConsumePayloadFilter takes the first fitting content held, blocks before units"] = function()
		build()
		local wall = Vars.content:block("copper-wall")
		local stell = Vars.content:unit("stell")
		assert.equal(#ConsumePayloadFilter.new().fitting, 0, "the form the dump takes fits nothing")
		local consumer = ConsumePayloadFilter.new(function(c: any): boolean
			return c == stell or c == wall or c == Blocks.router
		end)
		assert.equal(#consumer.fitting, 3)
		assert.truthy(rawequal(consumer.fitting[#consumer.fitting], stell), "the units cache after the blocks")

		local fake = fakeBuild()
		assert.equal(consumer:efficiency(fake), 0)
		consumer:trigger(fake)
		assert.equal(fake.payloads:total(), 0, "a trigger with nothing fitting held takes nothing")
		fake.payloads:add(stell, 2)
		assert.equal(consumer:efficiency(fake), 1)
		fake.payloads:add(wall, 1)
		consumer:trigger(fake)
		assert.equal(fake.payloads:get(wall), 0, "the wall fits first, so it goes first")
		assert.equal(fake.payloads:get(stell), 2, "a trigger takes one")
		consumer:trigger(fake)
		assert.equal(fake.payloads:get(stell), 1)
		local stats = Stats.new()
		consumer:display(stats)
		assert.equal(statshape.shape(stats), "crafting>input:1")
		assert.errors(function()
			consumer:build(fake, nil)
		end, "not yet ported")
	end,

	["ConsumePayloadDynamic reads its stacks from the building each time"] = function()
		build()
		local router = Blocks.router
		local stacks = PayloadStack.list(router, 2)
		local consumer = ConsumePayloadDynamic.new(function(_b: any): any
			return stacks
		end)
		local fake = fakeBuild()
		assert.equal(consumer:efficiency(fake), 0)
		fake.payloads:add(router, 3)
		assert.equal(consumer:efficiency(fake), 1)
		consumer:trigger(fake)
		assert.equal(fake.payloads:get(router), 1)
		stacks = PayloadStack.list(router, 5)
		assert.equal(consumer:efficiency(fake), 0, "the new stacks rule at once")
		consumer:display(nil)
		assert.errors(function()
			consumer:build(fake, nil)
		end, "not yet ported")
	end,

	["a real Building holds no payloads until a block's building overrides getPayloads"] = function()
		build()
		local entity = Building.new()
		assert.equal(entity:getPayloads(), nil, "BuildingComp's default, as upstream's returns null")
	end,
}
