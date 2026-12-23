--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/power/DirectConsumerTests.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: each test runs under the fixture's atDelta.

-- Tests for direct power consumers.

local assert = require("../../../assert")
local Fixture = require("./PowerTestFixture")
local GenericCrafter = require("../../../../src/core/world/blocks/production/GenericCrafter")
local Items = require("../../../../src/core/content/Items")
local ItemStack = require("../../../../src/core/type/ItemStack")
local PowerGraph = require("../../../../src/core/world/blocks/power/PowerGraph")

local createFakeTile = Fixture.createFakeTile
local createFakeProducerBlock = Fixture.createFakeProducerBlock

local fakes = 0

local function testUnitFactory(
	siliconAmount: number,
	leadAmount: number,
	producedPower: number,
	requestedPower: number,
	expectedSatisfaction: number
)
	local factory = GenericCrafter.new("fakefactory" .. fakes)
	fakes += 1
	factory.hasPower = true
	factory.hasItems = true
	factory:consumePower(requestedPower)
	factory:consumeItems({ ItemStack.new(Items.silicon, 30), ItemStack.new(Items.lead, 30) })

	local ct = createFakeTile(0, 0, factory)
	ct:block():init()
	ct.build.items:add(Items.silicon, siliconAmount)
	ct.build.items:add(Items.lead, leadAmount)

	local producerTile = createFakeTile(2, 0, createFakeProducerBlock(producedPower))
	producerTile.build.productionEfficiency = 1

	local graph = PowerGraph.new()
	graph:add(producerTile.build)
	graph:add(ct.build)

	ct.build:update()
	graph:update()

	assert.equal(ct.build.power.status, expectedSatisfaction)
end

return {
	noPowerRequestedWithNoItems = function()
		Fixture.atDelta(function()
			testUnitFactory(0, 0, 0.08, 0.08, 1)
		end)
	end,

	noPowerRequestedWithInsufficientItems = function()
		Fixture.atDelta(function()
			testUnitFactory(30, 0, 0.08, 0.08, 1)
			testUnitFactory(0, 30, 0.08, 0.08, 1)
		end)
	end,

	powerRequestedWithSufficientItems = function()
		Fixture.atDelta(function()
			testUnitFactory(30, 30, 0.08, 0.08, 1)
		end)
	end,
}
