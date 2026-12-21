--!strict
-- Rodustry: original file (GPL-3.0).
-- The liquid consumers (src/core/world/consumers/ConsumeLiquidBase, ConsumeLiquid, ConsumeLiquidFilter and
-- ConsumeCoolant) against their Java classes: construction, apply's filters, the per-tick removal, the
-- efficiencies and the coolant choice, over a real LiquidModule; and build-tower's dumped consumers adopted
-- into their classes by Block's init, consPower's identity kept.

local assert = require("../../../assert")
local statshape = require("../../../statshape")
local Blocks = require("../../../../src/core/content/Blocks")
local Consume = require("../../../../src/core/world/consumers/Consume")
local ConsumeCoolant = require("../../../../src/core/world/consumers/ConsumeCoolant")
local ConsumeLiquid = require("../../../../src/core/world/consumers/ConsumeLiquid")
local ConsumeLiquidBase = require("../../../../src/core/world/consumers/ConsumeLiquidBase")
local ConsumeLiquidFilter = require("../../../../src/core/world/consumers/ConsumeLiquidFilter")
local ConsumePower = require("../../../../src/core/world/consumers/ConsumePower")
local LiquidModule = require("../../../../src/core/world/modules/LiquidModule")
local Liquids = require("../../../../src/core/content/Liquids")
local Num = require("../../../../src/core/java/Num")
local Stats = require("../../../../src/core/world/meta/Stats")
local Vars = require("../../../../src/core/Vars")

local f32 = Num.f32

local function build()
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
end

local function fakeBuild(edelta: number, scale: number?): any
	local fake: any = { liquids = LiquidModule.new() }
	function fake.edelta(_self: any): number
		return edelta
	end
	function fake.efficiencyScale(_self: any): number
		return scale or 1
	end
	return fake
end

return {
	["the base holds its amount, apply turns liquids on, and consumes is abstract"] = function()
		local base = ConsumeLiquidBase.new(0.25)
		assert.equal(base.amount, f32(0.25))
		assert.equal(base.optional, false)
		assert.equal(base.update, true)
		assert.equal(ConsumeLiquidBase.new().amount, 0)
		local block: any = { hasLiquids = false }
		base:apply(block)
		assert.equal(block.hasLiquids, true)
		assert.errors(function()
			base:consumes(nil)
		end, "abstract")
		assert.truthy(Consume.instanceOf(base))
	end,

	["ConsumeLiquid takes its one liquid: apply's filter, the removal and the capped efficiency"] = function()
		build()
		local consumer = ConsumeLiquid.new(Liquids.water, 0.5)
		assert.equal(consumer.amount, 0.5)
		assert.truthy(consumer.liquid == Liquids.water)
		assert.equal(consumer:consumes(Liquids.water), true)
		assert.equal(consumer:consumes(Liquids.oil), false)
		assert.equal(ConsumeLiquid.new().liquid, nil, "the protected form the dump takes")

		local block: any = {
			hasLiquids = false,
			liquidFilter = table.create(Vars.content:liquids().size, false),
		}
		consumer:apply(block)
		assert.equal(block.hasLiquids, true)
		assert.equal(block.liquidFilter[Liquids.water.id + 1], true)
		assert.equal(block.liquidFilter[Liquids.oil.id + 1], false)

		local fake = fakeBuild(1)
		fake.liquids:set(Liquids.water, 0.25)
		assert.equal(consumer:efficiency(fake), 0.5, "a quarter against half a unit a tick")
		consumer:updateBuilding(fake)
		assert.equal(fake.liquids:get(Liquids.water), 0, "the removal caps at what is held")
		fake.liquids:set(Liquids.water, 4)
		assert.equal(consumer:efficiency(fake), 1, "more than enough caps at 1")
		assert.equal(consumer:efficiency(fakeBuild(0)), 0, "no time, no efficiency")

		local scaled = fakeBuild(1, 0.5)
		scaled.liquids:set(Liquids.water, 0.25)
		assert.equal(consumer:efficiency(scaled), 1, "efficiencyScale halves the need")
		consumer.multiplier = function(_b: any): number
			return 2
		end
		assert.equal(consumer:efficiency(scaled), 0.5, "the multiplier doubles it back")

		local stats = Stats.new()
		consumer:display(stats)
		assert.equal(statshape.shape(stats), "crafting>input:1")
		assert.errors(function()
			consumer:build(fake, nil)
		end, "not yet ported")
	end,

	["ConsumeLiquidFilter takes the current liquid first, then the first it holds in content order"] = function()
		build()
		assert.equal(ConsumeLiquidFilter.new():consumes(Liquids.water), false, "the default filter passes nothing")
		local consumer = ConsumeLiquidFilter.new(function(l: any): boolean
			return l == Liquids.water or l == Liquids.oil
		end, 0.5)
		assert.equal(consumer:liquidEfficiencyMultiplier(Liquids.water), 1)

		local block: any = {
			hasLiquids = false,
			liquidFilter = table.create(Vars.content:liquids().size, false),
		}
		consumer:apply(block)
		assert.equal(block.liquidFilter[Liquids.water.id + 1], true)
		assert.equal(block.liquidFilter[Liquids.oil.id + 1], true)
		assert.equal(block.liquidFilter[Liquids.cryofluid.id + 1], false)

		local fake = fakeBuild(1)
		assert.equal(consumer:getConsumed(fake), nil)
		assert.equal(consumer:efficiency(fake), 0)
		assert.equal(consumer:efficiencyMultiplier(fake), 0)
		fake.liquids:set(Liquids.oil, 1)
		assert.truthy(consumer:getConsumed(fake) == Liquids.oil, "oil is current")
		fake.liquids:set(Liquids.water, 1)
		assert.truthy(consumer:getConsumed(fake) == Liquids.water, "water became current at the same amount")
		fake.liquids:set(Liquids.water, 0)
		assert.truthy(consumer:getConsumed(fake) == Liquids.oil, "an empty current falls back to a scan")
		assert.equal(consumer:efficiencyMultiplier(fake), 1)
		consumer:updateBuilding(fake)
		assert.equal(fake.liquids:get(Liquids.oil), 0.5)
	end,

	["ConsumeCoolant's constructors chain upstream's, and its filter reads its live fields"] = function()
		local plain = ConsumeCoolant.new()
		assert.equal(plain.amount, 1)
		assert.equal(plain.allowLiquid, true)
		assert.equal(plain.allowGas, false)
		assert.equal(plain.maxTemp, 0.5)
		assert.equal(plain.maxFlammability, f32(0.1))
		assert.equal(ConsumeCoolant.new(2).amount, 2)

		local coolant: any = { coolant = true, gas = false, temperature = 0.4, flammability = 0 }
		assert.equal(plain:consumes(coolant), true)
		coolant.temperature = 0.6
		assert.equal(plain:consumes(coolant), false, "too hot")
		coolant.temperature = 0.4
		coolant.flammability = f32(0.1)
		assert.equal(plain:consumes(coolant), false, "flammability is a strict bound")
		coolant.flammability = 0
		coolant.gas = true
		assert.equal(plain:consumes(coolant), false, "gases need allowGas")
		assert.equal(ConsumeCoolant.new(1, false, true):consumes(coolant), true)
		assert.equal(
			ConsumeCoolant.new(1, false, true)
				:consumes({ coolant = true, gas = false, temperature = 0, flammability = 0 }),
			false
		)
		coolant.gas = false
		coolant.coolant = false
		assert.equal(plain:consumes(coolant), false, "a coolant it must be")
		coolant.coolant = true
		plain.maxTemp = 0.3
		assert.equal(plain:consumes(coolant), false, "the filter reads the fields it was made with, live")
		assert.truthy(ConsumeLiquidFilter.instanceOf(plain))
		assert.truthy(ConsumeLiquidBase.instanceOf(plain))
	end,

	["build-tower's dumped consumers are theirs again after init, the shared consPower one object"] = function()
		build()
		local tower = Blocks.buildTower
		assert.equal(tower.consumeBuilder.size, 2)
		local power = tower.consumeBuilder.items[1]
		local liquid = tower.consumeBuilder.items[2]
		assert.truthy(ConsumePower.instanceOf(power))
		assert.truthy(rawequal(tower.consPower, power), "the dump's one object stayed one object")
		assert.equal(power.usage, 3)
		assert.truthy(ConsumeLiquid.instanceOf(liquid))
		assert.truthy(rawequal(liquid.liquid, Liquids.nitrogen))
		assert.equal(liquid.amount, f32(0.05))
		assert.truthy(rawequal(tower.consumers[1], power))
		assert.truthy(rawequal(tower.consumers[2], liquid))
		assert.equal(tower.hasLiquids, true, "apply ran")
		assert.equal(tower.liquidFilter[Liquids.nitrogen.id + 1], true)
		assert.equal(tower.liquidCapacity, 30, "10 * max(1, 0.05 * 60), rounded")
		assert.truthy(tower.barMap:get("liquid-" .. Liquids.nitrogen.name) ~= nil, "its liquid bar")
	end,
}
