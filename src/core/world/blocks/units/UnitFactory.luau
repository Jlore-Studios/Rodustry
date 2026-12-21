--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitFactory.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, plans, configs, dynamic consumer, capacities and setStats; no building.

-- Builds the unit of the configured plan from the plan's items and slides
-- it out as a payload. Neither the player nor the content sets its item
-- capacity: init derives a per-item capacity from the plans, twice the
-- largest stack, and every consumer's amounts scale by the team's unit
-- cost.
--
-- The translation: Integer.class, one config key, is Block.INTEGER
-- (Block's header), UnitType.class and UnitCommand.class their modules,
-- and the handlers write the building's currentPlan, progress and command
-- as upstream's do, the Integer one's through the building's unit(). A
-- plan (UnitPlan, upstream's nested class, here UnitFactory.UnitPlan) is
-- its unit, its time and its item requirements; a content build's plans
-- are the dump's plain values of that shape. The dynamic consumer is live
-- over a fake building's currentPlan, clamped to the last plan.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: UnitFactoryBuild, upstream's inner class, comes with
--     the buildings, and with it the progress, command position and
--     command it writes.
--   - Rendering: drawPlanRegion. Stats: the output value's display needs
--     the UI tables, as every StatValue's does.
--   - UI: the progress and units bars are stored by Block's addBar, their
--     contents error, as every bar's do.
local Block = require("../../Block")
local ConsumeItemDynamic = require("../../consumers/ConsumeItemDynamic")
local ItemStack = require("../../../type/ItemStack")
local Num = require("../../../java/Num")
local Rules = require("../../../game/Rules")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local UnitBlock = require("./UnitBlock")
local UnitCommand = require("../../../ai/UnitCommand")
local UnitType = require("../../../type/UnitType")
local Vars = require("../../../Vars")

local f32 = Num.f32

local UnitFactory = setmetatable({}, UnitBlock)
UnitFactory.__index = UnitFactory

export type UnitFactory = any

local UnitPlan = {}
UnitPlan.__index = UnitPlan
UnitFactory.UnitPlan = UnitPlan

export type UnitPlan = any

function UnitPlan.new(unit: any?, planTime: number?, requirements: { any }?): UnitPlan
	local self = setmetatable({}, UnitPlan)
	self.unit = unit
	self.time = planTime
	self.requirements = requirements
	return self
end

local function notPorted(what: string): never
	error(`UnitFactory: not yet ported ({what})`, 3)
end

function UnitFactory.construct(self: UnitFactory, name: string)
	UnitBlock.construct(self, name)
	self.capacities = {}
	self.plans = Seq.new(4)
	self.createSound = nil -- Sounds.unitCreate (sounds aren't ported)
	self.createSoundVolume = 1

	self.update = true
	self.hasPower = true
	self.hasItems = true
	self.solid = true
	self.configurable = true
	self.clearOnDoubleTap = true
	self.outputsPayload = true
	self.rotate = true
	self.regionRotated1 = 1
	self.commandable = true
	self.ambientSound = nil -- Sounds.loopUnitBuilding (sounds aren't ported)
	self.ambientSoundVolume = f32(0.09)

	self:config(Block.INTEGER, function(build: any, i: number)
		if not self.configurable then
			return
		end

		if build.currentPlan == i then
			return
		end
		build.currentPlan = if i < 0 or i >= self.plans.size then -1 else i
		build.progress = 0
		if build.command ~= nil and (build:unit() == nil or not build:unit().commands:contains(build.command)) then
			build.command = nil
		end
	end)

	self:config(UnitType, function(build: any, val: any)
		if not self.configurable then
			return
		end

		local nxt = self.plans:indexOfBoolf(function(p: any): boolean
			return p.unit == val
		end)
		if build.currentPlan == nxt then
			return
		end
		build.currentPlan = nxt
		build.progress = 0
		if build.command ~= nil and not val.commands:contains(build.command) then
			build.command = nil
		end
	end)

	self:config(UnitCommand, function(build: any, command: any)
		build.command = command
	end)
	self:configClear(function(build: any)
		build.command = nil
	end)

	self:consume(ConsumeItemDynamic.new(function(e: any): { any }
		return if e.currentPlan ~= -1
			then self.plans:get(math.min(e.currentPlan, self.plans.size - 1)).requirements
			else ItemStack.empty
	end))
end

function UnitFactory.new(name: string): UnitFactory
	local self = setmetatable({}, UnitFactory)
	UnitFactory.construct(self, name)
	return self
end

function UnitFactory.init(self: UnitFactory)
	self:initCapacities()
	UnitBlock.init(self)
end

function UnitFactory.afterPatch(self: UnitFactory)
	self:initCapacities()
	UnitBlock.afterPatch(self)
end

function UnitFactory.initCapacities(self: UnitFactory)
	self.capacities = table.create(Vars.content:items().size, 0)
	--unit factories can't control their own capacity externally, setting the value does nothing
	self.itemCapacity = 10
	for _, plan in self.plans do
		for _, stack in plan.requirements do
			self.capacities[stack.item.id + 1] = math.max(self.capacities[stack.item.id + 1], stack.amount * 2)
			self.itemCapacity = math.max(self.itemCapacity, stack.amount * 2)
		end
	end

	self.consumeBuilder:each(function(c: any)
		c.multiplier = function(b: any): number
			return Rules.unitCost(Vars.state.rules, b.team)
		end
	end)
end

function UnitFactory.checkContentArrayCapacity(self: UnitFactory, items: number, liquids: number)
	UnitBlock.checkContentArrayCapacity(self, items, liquids)
	if #self.capacities ~= items then
		local copied = table.create(items, 0)
		table.move(self.capacities, 1, math.min(#self.capacities, items), 1, copied)
		self.capacities = copied
	end
end

function UnitFactory.setBars(self: UnitFactory)
	UnitBlock.setBars(self)
	self:addBar("progress", function(_entity: any): any
		return notPorted("UI")
	end)

	self:addBar("units", function(_entity: any): any
		return notPorted("UI")
	end)
end

function UnitFactory.outputsItems(_self: UnitFactory): boolean
	return false
end

function UnitFactory.setStats(self: UnitFactory)
	UnitBlock.setStats(self)

	self.stats:remove(Stat.itemCapacity)

	-- The value is a StatValue (a function) over the plans; displaying it
	-- needs the UI tables, as every StatValue's does.
	self.stats:add(Stat.output, function(_table: any)
		notPorted("UI")
	end)
end

function UnitFactory.icons(self: UnitFactory): { any }
	return { self.region, self.outRegion, self.topRegion }
end

function UnitFactory.drawPlanRegion(_self: UnitFactory, _plan: any, _list: any)
	notPorted("rendering")
end

function UnitFactory.getPlanConfigs(self: UnitFactory, options: any)
	for _, plan in self.plans do
		if not plan.unit:isBanned() then
			options:add(plan.unit)
		end
	end
end

-- Whether x is a UnitFactory: its class, or a superclass of its class, is UnitFactory.
function UnitFactory.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitFactory then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitFactory
