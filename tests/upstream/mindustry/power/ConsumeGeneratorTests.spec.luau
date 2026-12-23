--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/power/ConsumeGeneratorTests.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: JUnit's dynamic tests are tables of cases, and each test runs under the fixture's atDelta.

-- This tests generators which can process items, liquids or both. All tests run with a fixed delta of 0.5, so delta
-- considerations are tested as well. Any expected power amount (produced, consumed, buffered) is affected by the
-- delta, but status is not.

local assert = require("../../../assert")
local ConsumeGenerator = require("../../../../src/core/world/blocks/power/ConsumeGenerator")
local ConsumeItemFlammable = require("../../../../src/core/world/consumers/ConsumeItemFlammable")
local ConsumeLiquidFlammable = require("../../../../src/core/world/consumers/ConsumeLiquidFlammable")
local Fixture = require("./PowerTestFixture")
local GameState = require("../../../../src/core/core/GameState")
local Items = require("../../../../src/core/content/Items")
local Liquids = require("../../../../src/core/content/Liquids")
local Num = require("../../../../src/core/java/Num")
local Rules = require("../../../../src/core/game/Rules")
local Time = require("../../../../src/core/arc/util/Time")
local Vars = require("../../../../src/core/Vars")

local f32 = Num.f32

local fakeItemDuration = 60 --ticks
local maximumLiquidUsage = 1
local generators = 0

type InputType = "items" | "liquids"

local function createGenerator(inputType: InputType): any
	Vars.state = GameState.new()
	Vars.state.rules = Rules.new()
	generators += 1
	local generator = ConsumeGenerator.new("fakegen-consume" .. generators)
	generator.powerProduction = f32(0.1)
	generator.itemDuration = fakeItemDuration
	generator.liquidCapacity = 100

	if inputType ~= "liquids" then
		generator:consume(ConsumeItemFlammable.new())
	end

	if inputType ~= "items" then
		generator:consume(ConsumeLiquidFlammable.new(maximumLiquidUsage))
	end

	generator:init()
	return Fixture.createFakeTile(0, 0, generator).build
end

local function simulateLiquidConsumption(
	delta: number,
	inputType: InputType,
	liquid: any,
	availableLiquidAmount: number,
	parameterDescription: string
)
	Time.setDeltaProvider(function(): number
		return delta
	end)

	local expectedConsumptionPerTick = math.min(maximumLiquidUsage * Time.delta, availableLiquidAmount)
	local expectedEfficiency = f32(expectedConsumptionPerTick / (maximumLiquidUsage * Time.delta))
	local expectedOutputEfficiency = f32(expectedEfficiency * liquid.flammability)
	--it should either consume:
	--- the maximum amount used (maximumLiquidUsage) multiplied by speed (delta), or
	--- the maximum available amount (availableLiquidAmount), since that's a hard cap
	local expectedRemainingLiquidAmount = math.max(0, availableLiquidAmount - expectedConsumptionPerTick)

	local at = `delta {delta}, {inputType} | {parameterDescription}`
	local build = createGenerator(inputType)
	assert.truthy(
		build:acceptLiquid(nil, liquid),
		at .. ": Liquids which will be declined by the generator don't need to be tested"
	)

	build.liquids:add(liquid, availableLiquidAmount)

	-- Perform an update on the generator once - This should use up any resource up to the maximum liquid usage
	build:update()

	--reset
	Time.setDeltaProvider(function(): number
		return 0.5
	end)

	assert.equal(build.efficiency, expectedEfficiency, at .. ": Base input efficiency mismatch.")
	assert.equal(build.liquids:get(liquid), expectedRemainingLiquidAmount, at .. ": Remaining liquid amount mismatch.")
	assert.equal(build.productionEfficiency, expectedOutputEfficiency, at .. ": Output production efficiency mismatch.")
end

local function simulateItemConsumption(inputType: InputType, item: any, amount: number, parameterDescription: string)
	local expectedEfficiency = if amount > 0 then item.flammability else 0
	local expectedRemainingItemAmount = math.max(0, amount - 1)

	local at = `{inputType} | {parameterDescription}`
	local build = createGenerator(inputType)
	assert.truthy(
		build:acceptItem(nil, item),
		at .. ": Items which will be declined by the generator don't need to be tested"
	)

	if amount > 0 then
		build.items:add(item, amount)
	end

	-- Perform an update on the generator once - This should use up one or zero items - dependent on if the item is
	-- accepted and available or not.
	build:update()

	assert.equal(build.items:get(item), expectedRemainingItemAmount, at .. ": Remaining item amount mismatch.")
	assert.equal(build.productionEfficiency, expectedEfficiency, at .. ": Efficiency mismatch.")
end

local function testItemDuration(inputType: InputType)
	local build = createGenerator(inputType)

	-- Burn a single coal and test for the duration
	build.items:add(Items.coal, 1)
	--first frame update for some setup (consume checking is delayed)
	build:update()

	local expectedEfficiency = build.productionEfficiency

	local currentDuration = 0
	while true do
		currentDuration += Time.delta
		if currentDuration > fakeItemDuration then
			break
		end
		build:update()
		assert.equal(build.productionEfficiency, expectedEfficiency, "Duration: " .. currentDuration)
	end
	build:update()
	assert.equal(build.productionEfficiency, 0, "Duration: " .. currentDuration)
end

return {
	-- Tests the consumption and efficiency when being supplied with liquids.
	generatorWorksProperlyWithLiquidInput = function()
		Fixture.atDelta(function()
			for _, d in { 2, 1, 0.5 } do
				simulateLiquidConsumption(d, "liquids", Liquids.oil, 0, "No liquids provided")
				simulateLiquidConsumption(d, "liquids", Liquids.oil, maximumLiquidUsage / 4, "Low oil provided")
				simulateLiquidConsumption(d, "liquids", Liquids.oil, maximumLiquidUsage * 1, "Sufficient oil provided")
				simulateLiquidConsumption(d, "liquids", Liquids.oil, maximumLiquidUsage * 2, "Excess oil provided")
				-- Note: The generator will decline any other liquid since it's not flammable
			end
		end)
	end,

	-- Tests the consumption and efficiency when being supplied with items.
	generatorWorksProperlyWithItemInput = function()
		Fixture.atDelta(function()
			simulateItemConsumption("items", Items.coal, 0, "No items provided")
			simulateItemConsumption("items", Items.coal, 1, "Sufficient coal provided")
			simulateItemConsumption("items", Items.coal, 10, "Excess coal provided")
			simulateItemConsumption("items", Items.blastCompound, 1, "Blast compound provided")
			simulateItemConsumption("items", Items.sporePod, 1, "Biomatter provided")
			simulateItemConsumption("items", Items.pyratite, 1, "Pyratite provided")
		end)
	end,

	-- Makes sure the efficiency stays equal during the item duration.
	efficiencyRemainsConstantWithinItemDuration_ItemsOnly = function()
		Fixture.atDelta(function()
			testItemDuration("items")
		end)
	end,
}
