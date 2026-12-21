--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeItemFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: build waits for the UI tables.

-- A consumer of one of whichever items its filter passes, taken when triggered.
--
-- The translation: filter (a Boolf<Item>) is a Luau function, and update(build) is updateBuilding, as
-- Consume's is. A dumped one's filter is the dump's marker rather than a function, so it errors where it is
-- called instead of filtering by a guess (ConsumeLiquidFilter's does the same).
-- Not yet ported, erroring "not yet ported": build(build, table) (the UI tables).
local Consume = require("./Consume")
local Stat = require("../meta/Stat")
local StatValues = require("../meta/StatValues")
local Vars = require("../../Vars")

local ConsumeItemFilter = setmetatable({}, Consume)
ConsumeItemFilter.__index = ConsumeItemFilter

export type ConsumeItemFilter = any

local function notPorted(what: string): never
	error(`ConsumeItemFilter: not yet ported ({what})`, 3)
end

local function none(_item: any): boolean
	return false
end

-- new(filter) and new(), whose filter passes nothing.
function ConsumeItemFilter.construct(self: ConsumeItemFilter, filter: ((any) -> boolean)?)
	Consume.construct(self)
	self.filter = if filter ~= nil then filter else none
end

function ConsumeItemFilter.new(filter: ((any) -> boolean)?): ConsumeItemFilter
	local self = setmetatable({}, ConsumeItemFilter)
	ConsumeItemFilter.construct(self, filter)
	return self
end

function ConsumeItemFilter.apply(self: ConsumeItemFilter, block: any)
	block.hasItems = true
	block.acceptsItems = true
	Vars.content:items():each(self.filter, function(item: any)
		if item.id < #block.itemFilter then
			block.itemFilter[item.id + 1] = true
		end
	end)
end

function ConsumeItemFilter.build(_self: ConsumeItemFilter, _build: any, _table: any)
	notPorted("UI")
end

function ConsumeItemFilter.updateBuilding(_self: ConsumeItemFilter, _build: any) end

function ConsumeItemFilter.trigger(self: ConsumeItemFilter, build: any)
	local item = self:getConsumed(build)
	if item ~= nil then
		build.items:remove(item, 1)
	end
end

function ConsumeItemFilter.efficiency(self: ConsumeItemFilter, build: any): number
	return if build:consumeTriggerValid() or self:getConsumed(build) ~= nil then 1 else 0
end

function ConsumeItemFilter.getConsumed(self: ConsumeItemFilter, build: any): any?
	local items = Vars.content:items()
	for i = 0, items.size - 1 do
		local item = Vars.content:item(i)
		if build.items:has(item) and self.filter(item) then
			return item
		end
	end
	return nil
end

function ConsumeItemFilter.display(self: ConsumeItemFilter, stats: any)
	stats:add(if self.booster then Stat.booster else Stat.input, StatValues.items(stats.timePeriod, self.filter))
end

function ConsumeItemFilter.efficiencyMultiplier(self: ConsumeItemFilter, build: any): number
	local item = self:getConsumed(build)
	return if item == nil then 0 else self:itemEfficiencyMultiplier(item)
end

function ConsumeItemFilter.itemEfficiencyMultiplier(_self: ConsumeItemFilter, _item: any): number
	return 1
end

function ConsumeItemFilter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeItemFilter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeItemFilter
