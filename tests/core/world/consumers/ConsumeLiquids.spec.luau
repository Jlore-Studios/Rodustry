--!strict
-- Rodustry: original file (GPL-3.0).
-- The liquid-list consumers (src/core/world/consumers/ConsumeLiquids, ConsumeLiquidsDynamic and
-- ConsumeLiquidFlammable) against their Java classes: construction, apply's filters, the per-tick
-- removals and the least-met efficiency, over a real LiquidModule; and a block whose only liquid
-- consumer is a ConsumeLiquids through Block's init (its capacity and its bars).

local assert = require("../../../assert")
local statshape = require("../../../statshape")
local Block = require("../../../../src/core/world/Block")
local Consume = require("../../../../src/core/world/consumers/Consume")
local ConsumeLiquidFilter = require("../../../../src/core/world/consumers/ConsumeLiquidFilter")
local ConsumeLiquidFlammable = require("../../../../src/core/world/consumers/ConsumeLiquidFlammable")
local ConsumeLiquids = require("../../../../src/core/world/consumers/ConsumeLiquids")
local ConsumeLiquidsDynamic = require("../../../../src/core/world/consumers/ConsumeLiquidsDynamic")
local LiquidModule = require("../../../../src/core/world/modules/LiquidModule")
local LiquidStack = require("../../../../src/core/type/LiquidStack")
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
	["ConsumeLiquids takes each stack at its rate, and its efficiency is the least met"] = function()
		build()
		local consumer = ConsumeLiquids.new({
			LiquidStack.new(Liquids.water, 0.5),
			LiquidStack.new(Liquids.oil, 0.25),
		})
		assert.equal(#consumer.liquids, 2)
		assert.equal(#ConsumeLiquids.new().liquids, 0, "the protected form the dump takes is LiquidStack.empty")
		assert.truthy(Consume.instanceOf(consumer))

		local block: any = {
			hasLiquids = false,
			liquidFilter = table.create(Vars.content:liquids().size, false),
		}
		consumer:apply(block)
		assert.equal(block.hasLiquids, true)
		assert.equal(block.liquidFilter[Liquids.water.id + 1], true)
		assert.equal(block.liquidFilter[Liquids.oil.id + 1], true)
		assert.equal(block.liquidFilter[Liquids.slag.id + 1], false)

		local fake = fakeBuild(1)
		assert.equal(consumer:efficiency(fake), 0)
		fake.liquids:set(Liquids.water, 0.25)
		fake.liquids:set(Liquids.oil, 0.25)
		assert.equal(consumer:efficiency(fake), 0.5, "water is half met, oil fully")
		fake.liquids:set(Liquids.water, 4)
		assert.equal(consumer:efficiency(fake), 1, "both met, capped at 1 by the least")
		assert.equal(consumer:efficiency(fakeBuild(0)), 0, "no time, no efficiency")
		consumer:updateBuilding(fake)
		assert.equal(fake.liquids:get(Liquids.water), 3.5)
		assert.equal(fake.liquids:get(Liquids.oil), 0)

		local scaled = fakeBuild(1, 0.5)
		scaled.liquids:set(Liquids.water, 0.25)
		scaled.liquids:set(Liquids.oil, 0.25)
		assert.equal(consumer:efficiency(scaled), 1, "efficiencyScale halves every need")

		local stats = Stats.new()
		consumer:display(stats)
		assert.equal(statshape.shape(stats), "crafting>input:1")
		assert.errors(function()
			consumer:build(fake, nil)
		end, "not yet ported")
	end,

	["ConsumeLiquidsDynamic reads its stacks from the building, without the efficiency scale"] = function()
		build()
		local stacks = { LiquidStack.new(Liquids.water, 0.5) }
		local consumer = ConsumeLiquidsDynamic.new(function(_b: any): { any }
			return stacks
		end)
		local block: any = { hasLiquids = false }
		consumer:apply(block)
		assert.equal(block.hasLiquids, true)

		local fake = fakeBuild(1, 0.5)
		fake.liquids:set(Liquids.water, 0.25)
		assert.equal(consumer:efficiency(fake), 0.5, "upstream's dynamic efficiency never reads the scale")
		consumer:updateBuilding(fake)
		assert.equal(fake.liquids:get(Liquids.water), 0, "the full half unit goes, capped at what is held")
		stacks = { LiquidStack.new(Liquids.oil, 1) }
		fake.liquids:set(Liquids.oil, 0.5)
		assert.equal(consumer:efficiency(fake), 0.5, "the new stacks rule at once")
		assert.errors(function()
			consumer:build(fake, nil)
		end, "not yet ported")
	end,

	["ConsumeLiquidFlammable's constructors chain upstream's, and its filter reads its live minimum"] = function()
		build()
		local plain = ConsumeLiquidFlammable.new()
		assert.equal(plain.minFlammability, f32(0.2))
		assert.equal(plain.amount, f32(0.2), "new() is upstream's this(0.2f): the amount through it")
		assert.equal(ConsumeLiquidFlammable.new(2).amount, 2)
		assert.equal(ConsumeLiquidFlammable.new(2).minFlammability, f32(0.2))
		local both = ConsumeLiquidFlammable.new(1, 3)
		assert.equal(both.minFlammability, 1)
		assert.equal(both.amount, 3)
		assert.truthy(ConsumeLiquidFilter.instanceOf(plain))
		assert.equal(plain:liquidEfficiencyMultiplier(Liquids.oil), Liquids.oil.flammability)

		assert.equal(plain:consumes(Liquids.water), false)
		assert.equal(plain:consumes(Liquids.oil), true)
		assert.equal(both:consumes(Liquids.arkycite), false, "arkycite burns at 0.4, under a minimum of 1")
		both.minFlammability = f32(0.3)
		assert.equal(both:consumes(Liquids.arkycite), true, "the filter reads the minimum live")

		local fake = fakeBuild(1)
		fake.liquids:set(Liquids.oil, 1)
		assert.equal(plain:efficiencyMultiplier(fake), Liquids.oil.flammability)
		local stats = Stats.new()
		plain:display(stats)
		assert.equal(statshape.shape(stats), "crafting>input:1")
	end,

	["a ConsumeLiquids sizes its block's liquid capacity and gives it a bar per stack in init"] = function()
		build()
		local block = Block.new("liquids-spec-block")
		block:consumeLiquids({
			LiquidStack.new(Liquids.water, f32(0.1)),
			LiquidStack.new(Liquids.oil, f32(0.05)),
		})
		block:init()
		assert.equal(block.hasLiquids, true, "apply ran")
		assert.equal(block.liquidCapacity, 60, "10 * max(1, 0.1 * 60, 0.05 * 60), rounded")
		assert.equal(block.liquidFilter[Liquids.water.id + 1], true)
		assert.equal(block.liquidFilter[Liquids.oil.id + 1], true)
		assert.truthy(block.barMap:get("liquid-" .. Liquids.water.name) ~= nil)
		assert.truthy(block.barMap:get("liquid-" .. Liquids.oil.name) ~= nil)
	end,
}
