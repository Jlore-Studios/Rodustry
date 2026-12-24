--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeItemFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: update(build) is updateBuilding.

-- A consumer of one of whichever items its filter passes, taken when triggered.
--
-- The translation: filter (a Boolf<Item>) is a Luau function, and update(build) is updateBuilding, as
-- Consume's is. A dumped one's filter is the dump's marker rather than a function, so it errors where it is
-- called instead of filtering by a guess (ConsumeLiquidFilter's does the same).
local Consume = require("./Consume")
local MultiReqImage = require("../../ui/MultiReqImage") :: any
local ReqImage = require("../../ui/ReqImage") :: any
local Stat = require("../meta/Stat")
local StatValues = require("../meta/StatValues")
local Vars = require("../../Vars")

local ConsumeItemFilter = setmetatable({}, Consume)
ConsumeItemFilter.__index = ConsumeItemFilter

export type ConsumeItemFilter = any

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

function ConsumeItemFilter.build(self: ConsumeItemFilter, build: any, table_: any)
	local image = MultiReqImage.new()
	Vars.content:items():each(function(i: any): boolean
		return self.filter(i) and i:unlockedNow() and not i.hidden
	end, function(item: any)
		image:add(ReqImage.new(StatValues.stack(item, 1), function(): boolean
			return build.items:has(item)
		end))
	end)

	table_:add(image):size(8 * 4)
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
	-- The amounts straight from the module: most are 0, and none of those needs a call.
	for i, amount in build.items.items do
		if amount > 0 then
			local item = Vars.content:item(i - 1)
			if self.filter(item) then
				return item
			end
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
