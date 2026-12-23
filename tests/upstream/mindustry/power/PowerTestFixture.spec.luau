--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/power/PowerTestFixture.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the factories live in PowerTestFixture.luau and are proved here.

-- Upstream's fixture has no tests of its own: it is the base class PowerTests extends. Its factories live in
-- PowerTestFixture.luau (this spec's tracker `also`), since a spec's returned table is its tests; these two
-- tests hold the fixture to what upstream's builds answer, so PowerTests.spec.luau stands on a proved fixture.

local assert = require("../../../assert")
local Fixture = require("./PowerTestFixture")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")

return {
	initializeDependencies = function()
		local headless = Vars.headless
		Fixture.initializeDependencies()
		assert.equal(Time.delta, 0.5, "the fixture fixes delta at 0.5")
		assert.equal(Vars.headless, true, "and runs headless")
		Vars.headless = headless
		Fixture.atDelta(function()
			assert.equal(Time.delta, 0.5)
		end)
		assert.equal(Time.delta, 1, "atDelta puts a provider of 1 back")
		assert.equal(Vars.headless, headless, "and headless as it was")
	end,

	["the fake factories make upstream's tiles, blocks and builds"] = function()
		local producerTile = Fixture.createFakeTile(0, 0, Fixture.createFakeProducerBlock(10))
		assert.equal(producerTile.x, 0)
		assert.truthy(producerTile:block() == producerTile.build.block)
		assert.equal(producerTile:block().health, 100000)
		assert.equal(producerTile.build.health, 100000)
		assert.truthy(producerTile.build.power.graph ~= nil, "a powered build is born in a graph")
		assert.equal(
			producerTile.build:getPowerProduction(),
			0,
			"a generator build produces nothing at productionEfficiency 0"
		)
		producerTile.build.productionEfficiency = 1
		assert.equal(producerTile.build:getPowerProduction(), 10)
		producerTile.build.enabled = false
		assert.equal(producerTile.build:getPowerProduction(), 0, "a disabled generator produces nothing")

		local consumerTile = Fixture.createFakeTile(0, 1, Fixture.createFakeDirectConsumer(5))
		assert.equal(consumerTile:block().consPower.usage, 5)
		assert.equal(consumerTile:block().consPower.buffered, false)
		consumerTile.build:updateConsumption()
		assert.equal(consumerTile.build.shouldConsumePower, true, "an enabled consumer should consume power")
		consumerTile.build.enabled = false
		consumerTile.build:updateConsumption()
		assert.equal(consumerTile.build.shouldConsumePower, false, "a disabled one should not")

		local batteryTile = Fixture.createFakeTile(0, 2, Fixture.createFakeBattery(100))
		assert.equal(batteryTile:block().consPower.capacity, 100)
		assert.equal(batteryTile:block().consPower.buffered, true)
		assert.equal(batteryTile.build.power.status, 0, "a battery starts empty")
	end,
}
