--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/ConsumeGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: init puts the dumped consumers back in their classes.

-- A generator that just takes in certain items or liquids: each item burns for itemDuration
-- ticks, and an output liquid, if any, is produced as it runs.
--
-- init reads its consumers (the item and liquid filters) before Block's init runs, so it first
-- puts each dumped consumer back in its class (Block.convertConsumers), as BaseTurret's init
-- does for its coolant lookup, and the dumped multipliers back in their map, as Drill's does.
local Block = require("../../Block")
local Color = require("../../../arc/graphics/Color")
local ConsumeItemEfficiency = require("../../consumers/ConsumeItemEfficiency")
local ConsumeItemFilter = require("../../consumers/ConsumeItemFilter")
local ConsumeLiquidFilter = require("../../consumers/ConsumeLiquidFilter")
local Drawf = require("../../../graphics/Drawf")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fx = require("../../../content/Fx")
local Idle = require("../../../entities/Idle")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local ObjectFloatMap = require("../../../arc/struct/ObjectFloatMap")
local PowerGenerator = require("./PowerGenerator")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Time = require("../../../arc/util/Time")
local WorkFlow = require("../production/WorkFlow")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local ConsumeGenerator = setmetatable({}, PowerGenerator)
ConsumeGenerator.__index = ConsumeGenerator

export type ConsumeGenerator = any

-- The multipliers ContentData decoded as a plain table of pairs, back in an ObjectFloatMap.
local function adoptMultipliers(self: ConsumeGenerator)
	local multipliers = self.itemDurationMultipliers
	if getmetatable(multipliers) == nil and multipliers["$map"] ~= nil then
		local map = ObjectFloatMap.new()
		for _, pair in multipliers["$map"] do
			map:put(pair[1], pair[2])
		end
		self.itemDurationMultipliers = map
	end
end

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
	adoptMultipliers(self)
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

-- Upstream's inner class ConsumeGeneratorBuild. Its field warmup shares its name with the
-- method warmup(), so the field is warmupField.
local ConsumeGeneratorBuild: any = setmetatable({}, PowerGenerator.GeneratorBuild)
ConsumeGeneratorBuild.__index = ConsumeGeneratorBuild
ConsumeGenerator.ConsumeGeneratorBuild = ConsumeGeneratorBuild
ConsumeGenerator.buildClass = ConsumeGeneratorBuild

function ConsumeGeneratorBuild.construct(self: any, block: any)
	PowerGenerator.GeneratorBuild.construct(self, block)
	self.warmupField = 0
	self.totalTime = 0
	self.efficiencyMultiplier = 1
	self.itemDurationMultiplier = 1
end

function ConsumeGeneratorBuild.updateEfficiencyMultiplier(self: any)
	local block = self.block
	if block.filterItem ~= nil then
		local m = block.filterItem:efficiencyMultiplier(self)
		if m > 0 then
			self.efficiencyMultiplier = m
		end
	elseif block.filterLiquid ~= nil then
		local m = block.filterLiquid:efficiencyMultiplier(self)
		if m > 0 then
			self.efficiencyMultiplier = m
		end
	end
end

function ConsumeGeneratorBuild.updateTile(self: any)
	local block = self.block
	local valid = self.efficiency > 0

	self.warmupField = Mathf.lerpDelta(self.warmupField, if valid then 1 else 0, block.warmupSpeed)

	self.productionEfficiency = f32(self.efficiency * self.efficiencyMultiplier)
	self.totalTime = f32(self.totalTime + f32(self.warmupField * Time.delta))

	--randomly produce the effect
	local range = block.generateEffectRange
	if valid and Mathf.chanceDelta(block.effectChance) then
		local ex = f32(self.x + Mathf.range(range))
		block.generateEffect:at(ex, f32(self.y + Mathf.range(range)))
	end

	--make sure the multiplier doesn't change when there is nothing to consume while it's still running
	if
		block.filterItem ~= nil
		and valid
		and block.itemDurationMultipliers.size > 0
		and block.filterItem:getConsumed(self) ~= nil
	then
		self.itemDurationMultiplier = block.itemDurationMultipliers:get(block.filterItem:getConsumed(self), 1)
	end

	--take in items periodically
	if block.hasItems and valid and self.generateTime <= 0 then
		self:consume()
		local ex = f32(self.x + Mathf.range(range))
		block.consumeEffect:at(ex, f32(self.y + Mathf.range(range)))
		self.generateTime = 1
	end

	local output = block.outputLiquid
	if output ~= nil then
		local added = Num.min(
			f32(f32(self.productionEfficiency * self:delta()) * output.amount),
			f32(block.liquidCapacity - self.liquids:get(output.liquid))
		)
		self.liquids:add(output.liquid, added)
		self:dumpLiquid(output.liquid)

		if block.explodeOnFull and self.liquids:get(output.liquid) >= f32(block.liquidCapacity - f32(0.01)) then
			self:kill()
			Events.fire(EventType.GeneratorPressureExplodeEvent.new(self))
		end
	end

	--generation time always goes down, but only at the end so consumeTriggerValid doesn't assume fake items
	self.generateTime =
		f32(self.generateTime - f32(self:delta() / f32(block.itemDuration * self.itemDurationMultiplier)))
end

-- While it rests, its power graph doesn't ask what it makes: catchUp leaves productionEfficiency as it is.
ConsumeGeneratorBuild.steadyPower = PowerGenerator.GeneratorBuild.getPowerProduction

-- What burns one item, and gives no liquid, rests until that is burnt.
function ConsumeGeneratorBuild.idleFor(self: any): (number, number?)
	local block = self.block
	local valid = self.efficiency > 0
	if
		getmetatable(self).updateTile ~= ConsumeGeneratorBuild.updateTile
		or block.outputLiquid ~= nil
		or (not self.enabled and valid)
		or self.productionEfficiency ~= f32(self.efficiency * self.efficiencyMultiplier)
		-- while an item burns it may go on at any time, unless it is turned off
		or (not valid and self.enabled and self.generateTime > 0)
	then
		return 0
	end
	local most = Idle.steady(self, false, true)
	if not valid then
		return most
	end
	if block.hasItems then
		local ticks = self.generateTime * block.itemDuration * self.itemDurationMultiplier / self.timeScale
		most = math.min(most, ticks - 0.5)
	end
	return most, block.effectChance
end

-- One that takes a liquid has its updates done from a list (WorkFlow.luau).
function ConsumeGeneratorBuild.flowFor(self: any): { any }?
	local class = getmetatable(self)
	if
		not self.block.hasLiquids
		or class.updateTile ~= ConsumeGeneratorBuild.updateTile
		or class.updateEfficiencyMultiplier ~= ConsumeGeneratorBuild.updateEfficiencyMultiplier
		or class.consumeTriggerValid ~= ConsumeGeneratorBuild.consumeTriggerValid
	then
		return nil
	end
	return WorkFlow.ofGenerator(self)
end

function ConsumeGeneratorBuild.catchUp(self: any, idle: any, from: number, to: number)
	local block, scale = self.block, self.timeScale
	local speed, target = block.warmupSpeed, if self.efficiency > 0 then 1 else 0
	local whole = f32(block.itemDuration * self.itemDurationMultiplier)
	local warmup, total, left = self.warmupField, self.totalTime, self.generateTime
	local deltas, kept = idle.deltas, Idle.KEPT
	-- the longest delta that didn't move the warmup any more
	local still = 0
	for pass = from + 1, to do
		local delta = deltas[pass % kept + 1]
		if warmup ~= target and delta > still then
			local before = warmup
			warmup = Idle.lerps(idle, warmup, target, speed, pass - 1, pass)
			if warmup == before then
				still = delta
			end
		end
		total = f32(total + f32(warmup * delta))
		left = f32(left - f32(f32(delta * scale) / whole))
	end
	self.warmupField, self.totalTime, self.generateTime = warmup, total, left
end

function ConsumeGeneratorBuild.consumeTriggerValid(self: any): boolean
	return self.generateTime > 0
end

function ConsumeGeneratorBuild.warmup(self: any): number
	Idle.settled(self)
	return self.warmupField
end

function ConsumeGeneratorBuild.totalProgress(self: any): number
	Idle.settled(self)
	return self.totalTime
end

function ConsumeGeneratorBuild.drawLight(self: any)
	Idle.settled(self)
	--???
	self.block.drawer:drawLight(self)
	--TODO hard coded
	Drawf.light(
		self.x,
		self.y,
		f32(f32(60 + Mathf.absin(10, 5)) * self.block.size),
		Color.orange,
		f32(0.5 * self.warmupField)
	)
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
