--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/ConsumeGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init, setStats and the output liquid's bar slot; no building.

-- A generator that just takes in certain items or liquids: each item burns for itemDuration
-- ticks, and an output liquid, if any, is produced as it runs.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ConsumeGeneratorBuild, upstream's inner class, comes with the buildings.
--   - UI: the output liquid's bar is stored by Block's addLiquidBar, its contents error,
--     as every bar's do.
-- init reads its consumers (the item and liquid filters) before Block's init runs, so it first
-- puts each dumped consumer back in its class (Block.convertConsumers), as BaseTurret's init
-- does for its coolant lookup.
local Block = require("../../Block")
local ConsumeItemEfficiency = require("../../consumers/ConsumeItemEfficiency")
local ConsumeItemFilter = require("../../consumers/ConsumeItemFilter")
local ConsumeLiquidFilter = require("../../consumers/ConsumeLiquidFilter")
local Fx = require("../../../content/Fx")
local Num = require("../../../java/Num")
local ObjectFloatMap = require("../../../arc/struct/ObjectFloatMap")
local PowerGenerator = require("./PowerGenerator")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")

local f32 = Num.f32

local ConsumeGenerator = setmetatable({}, PowerGenerator)
ConsumeGenerator.__index = ConsumeGenerator

export type ConsumeGenerator = any

function ConsumeGenerator.construct(self: ConsumeGenerator, name: string)
	PowerGenerator.construct(self, name)
	-- The time in number of ticks during which a single item will produce power.
	self.itemDuration = 120

	self.warmupSpeed = f32(0.05)
	self.effectChance = f32(0.01)
	self.generateEffect = Fx.none
	self.consumeEffect = Fx.none
	self.generateEffectRange = 3
	self.baseLightRadius = 65

	self.outputLiquid = nil
	-- If true, this block explodes when outputLiquid exceeds capacity.
	self.explodeOnFull = false

	self.filterItem = nil
	self.filterLiquid = nil
	-- Multiplies the itemDuration for a given item.
	self.itemDurationMultipliers = ObjectFloatMap.new()
end

function ConsumeGenerator.new(name: string): ConsumeGenerator
	local self = setmetatable({}, ConsumeGenerator)
	ConsumeGenerator.construct(self, name)
	return self
end

function ConsumeGenerator.setBars(self: ConsumeGenerator)
	PowerGenerator.setBars(self)

	if self.outputLiquid ~= nil then
		self:addLiquidBar(self.outputLiquid.liquid)
	end
end

function ConsumeGenerator.init(self: ConsumeGenerator)
	self:convertConsumers()
	self.filterItem = self:findConsumer(function(c: any): boolean
		return ConsumeItemFilter.instanceOf(c)
	end)
	self.filterLiquid = self:findConsumer(function(c: any): boolean
		return ConsumeLiquidFilter.instanceOf(c)
	end)

	--pass along the duration multipliers to the consumer, so it can display them properly
	if ConsumeItemEfficiency.instanceOf(self.filterItem) then
		self.filterItem.itemDurationMultipliers = self.itemDurationMultipliers
	end

	if self.outputLiquid ~= nil then
		self.outputsLiquid = true
		self.hasLiquids = true
	end

	if self.explodeOnFull and self.outputLiquid ~= nil and self.explosionPuddleLiquid == nil then
		self.explosionPuddleLiquid = self.outputLiquid.liquid
	end

	self.emitLight = true
	self.lightRadius = f32(self.baseLightRadius * self.size)
	Block.init(self)
end

function ConsumeGenerator.afterPatch(self: ConsumeGenerator)
	Block.afterPatch(self)

	self.filterItem = self:findConsumer(function(c: any): boolean
		return ConsumeItemFilter.instanceOf(c)
	end)
	self.filterLiquid = self:findConsumer(function(c: any): boolean
		return ConsumeLiquidFilter.instanceOf(c)
	end)
	if ConsumeItemEfficiency.instanceOf(self.filterItem) then
		self.filterItem.itemDurationMultipliers = self.itemDurationMultipliers
	end
end

function ConsumeGenerator.setStats(self: ConsumeGenerator)
	self.stats.timePeriod = self.itemDuration
	PowerGenerator.setStats(self)

	if self.hasItems then
		self.stats:add(Stat.productionTime, f32(self.itemDuration / 60), StatUnit.seconds)
	end

	if self.outputLiquid ~= nil then
		self.stats:add(
			Stat.output,
			StatValues.liquid(self.outputLiquid.liquid, f32(self.outputLiquid.amount * 60), true)
		)
	end
end

-- Whether x is a ConsumeGenerator: its class, or a superclass of its class, is ConsumeGenerator.
function ConsumeGenerator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeGenerator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeGenerator
