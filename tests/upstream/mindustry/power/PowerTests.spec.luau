--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/power/PowerTests.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: JUnit's dynamic tests are tables of cases; the fixture's fake buildings stand in for tiles.

-- Upstream's tests of the power system in general, each under its Java name (the @Nested PowerGraphTests class
-- flattens into this spec). Like upstream's, every test runs at the fixture's fixed delta of 0.5, amounts are
-- affected by it and statuses are not, and statuses are held within Mathf.FLOAT_ROUNDING_ERROR. The scenario
-- tables moved here from PowerGraph.spec.luau, which held them until this port; that spec keeps its own graph
-- tests (merge, reflow, removal and the consumers).

local assert = require("../../../assert")
local Fixture = require("./PowerTestFixture")
local GameState = require("../../../../src/core/core/GameState")
local Mathf = require("../../../../src/core/arc/math/Mathf")
local PowerGraph = require("../../../../src/core/world/blocks/power/PowerGraph")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")

local createFakeTile = Fixture.createFakeTile
local createFakeProducerBlock = Fixture.createFakeProducerBlock
local createFakeBattery = Fixture.createFakeBattery
local createFakeDirectConsumer = Fixture.createFakeDirectConsumer

-- PowerTests.init(), the @BeforeAll, run before each test here.
local function init()
	Vars.state = GameState.new()
end

local function simulateDirectConsumption(
	producedPower: number,
	requiredPower: number,
	expectedSatisfaction: number,
	parameterDescription: string
)
	local producerTile = createFakeTile(0, 0, createFakeProducerBlock(producedPower))
	producerTile.build.productionEfficiency = 1
	local directConsumerTile = createFakeTile(0, 1, createFakeDirectConsumer(requiredPower))

	local powerGraph = PowerGraph.new()
	powerGraph:add(producerTile.build)
	powerGraph:add(directConsumerTile.build)

	for _, build in powerGraph.all do
		build:updateConsumption()
	end

	assert.near(powerGraph:getPowerProduced(), producedPower * Time.delta, Mathf.FLOAT_ROUNDING_ERROR)
	assert.near(powerGraph:getPowerNeeded(), requiredPower * Time.delta, Mathf.FLOAT_ROUNDING_ERROR)

	powerGraph:update()
	assert.near(
		directConsumerTile.build.power.status,
		expectedSatisfaction,
		Mathf.FLOAT_ROUNDING_ERROR,
		parameterDescription .. ": Satisfaction of direct consumer did not match"
	)
end

local function simulateDirectConsumptionWithBattery(
	producedPower: number,
	requestedPower: number,
	initialBatteryCapacity: number,
	expectedBatteryCapacity: number,
	expectedSatisfaction: number,
	parameterDescription: string
)
	local powerGraph = PowerGraph.new()

	if producedPower > 0 then
		local producerTile = createFakeTile(0, 0, createFakeProducerBlock(producedPower))
		producerTile.build.productionEfficiency = 1
		powerGraph:add(producerTile.build)
	end
	local directConsumerTile = nil
	if requestedPower > 0 then
		directConsumerTile = createFakeTile(0, 1, createFakeDirectConsumer(requestedPower))
		powerGraph:add(directConsumerTile.build)
	end
	local maxCapacity = 100
	local batteryTile = createFakeTile(0, 2, createFakeBattery(maxCapacity))
	batteryTile.build.power.status = initialBatteryCapacity / maxCapacity

	powerGraph:add(batteryTile.build)

	for _, build in powerGraph.all do
		build:updateConsumption()
	end

	powerGraph:update()

	assert.near(
		batteryTile.build.power.status,
		expectedBatteryCapacity / maxCapacity,
		Mathf.FLOAT_ROUNDING_ERROR,
		parameterDescription .. ": Expected battery status did not match"
	)
	if directConsumerTile ~= nil then
		assert.near(
			directConsumerTile.build.power.status,
			expectedSatisfaction,
			Mathf.FLOAT_ROUNDING_ERROR,
			parameterDescription .. ": Satisfaction of direct consumer did not match"
		)
	end
end

return {
	-- The status of a single consumer after one update of a graph holding a single producer. When the
	-- consumer requests zero power, its status does not change; the default is 0.
	directConsumerSatisfactionIsAsExpected = function()
		Fixture.atDelta(function()
			init()
			simulateDirectConsumption(0, 1, 0, "0.0 produced, 1.0 consumed (no power available)")
			simulateDirectConsumption(0, 0, 0, "0.0 produced, 0.0 consumed (no power anywhere)")
			simulateDirectConsumption(1, 0, 1, "1.0 produced, 0.0 consumed (no power requested)")
			simulateDirectConsumption(1, 1, 1, "1.0 produced, 1.0 consumed (stable consumption)")
			simulateDirectConsumption(0.5, 1, 0.5, "0.5 produced, 1.0 consumed (power shortage)")
			simulateDirectConsumption(1, 0.5, 1, "1.0 produced, 0.5 consumed (power excess)")
			simulateDirectConsumption(
				0.09,
				0.09 - Mathf.FLOAT_ROUNDING_ERROR / 10,
				1,
				"floating point inaccuracy (stable consumption)"
			)
		end)
	end,

	-- The status of a single direct consumer after one update of a graph holding a single producer and a
	-- battery of capacity 100. Expected capacities are upstream's, adjusted to the delta of 0.5.
	batteryCapacityIsAsExpected = function()
		Fixture.atDelta(function()
			init()
			simulateDirectConsumptionWithBattery(10, 0, 0, 5, 0, "Empty battery, no consumer")
			simulateDirectConsumptionWithBattery(
				10,
				0,
				94.999,
				99.999,
				0,
				"Battery almost full after update, no consumer"
			)
			simulateDirectConsumptionWithBattery(10, 0, 100, 100, 0, "Full battery, no consumer")
			simulateDirectConsumptionWithBattery(0, 0, 0, 0, 0, "No producer, no consumer, empty battery")
			simulateDirectConsumptionWithBattery(0, 0, 100, 100, 0, "No producer, no consumer, full battery")
			simulateDirectConsumptionWithBattery(0, 10, 0, 0, 0, "No producer, empty battery")
			simulateDirectConsumptionWithBattery(0, 10, 100, 95, 1, "No producer, full battery")
			simulateDirectConsumptionWithBattery(0, 10, 2.5, 0, 0.5, "No producer, low battery")
			simulateDirectConsumptionWithBattery(5, 10, 5, 2.5, 1, "Producer + Battery = Consumed")
		end)
	end,

	-- A direct consumer stops working after power production is set to zero.
	directConsumptionStopsWithNoPower = function()
		Fixture.atDelta(function()
			init()
			local producerTile = createFakeTile(0, 0, createFakeProducerBlock(10))
			producerTile.build.productionEfficiency = 1
			local consumerTile = createFakeTile(0, 1, createFakeDirectConsumer(5))

			local powerGraph = PowerGraph.new()
			powerGraph:add(producerTile.build)
			powerGraph:add(consumerTile.build)
			powerGraph:update()

			assert.near(consumerTile.build.power.status, 1, Mathf.FLOAT_ROUNDING_ERROR)

			powerGraph:removeList(producerTile.build)
			powerGraph:add(consumerTile.build)
			powerGraph:update()

			assert.near(consumerTile.build.power.status, 0, Mathf.FLOAT_ROUNDING_ERROR)
			if consumerTile:block().consPower ~= nil then
				assert.equal(consumerTile:block().consPower:efficiency(consumerTile.build), 0)
			end
		end)
	end,
}
