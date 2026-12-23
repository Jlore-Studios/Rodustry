--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeLiquidFilter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: update(build) is updateBuilding.

-- A consumer of whichever liquids its filter passes, at a fixed rate: the building's current liquid first.
--
-- The translation: filter (a Boolf<Liquid>) is a Luau function, and update(build) is updateBuilding, as
-- Consume's is. A dumped one's filter is the dump's marker rather than a function, so it errors where it is
-- called instead of filtering by a guess (ConsumePowerDynamic's lambda does the same).
local ConsumeLiquidBase = require("./ConsumeLiquidBase")
local MultiReqImage = require("../../ui/MultiReqImage") :: any
local Num = require("../../java/Num")
local ReqImage = require("../../ui/ReqImage") :: any
local Stat = require("../meta/Stat")
local StatValues = require("../meta/StatValues")
local Vars = require("../../Vars")

local f32 = Num.f32

local ConsumeLiquidFilter = setmetatable({}, ConsumeLiquidBase)
ConsumeLiquidFilter.__index = ConsumeLiquidFilter

export type ConsumeLiquidFilter = any

local function none(_liquid: any): boolean
	return false
end

-- new(filter, amount) and new(), whose filter passes nothing.
function ConsumeLiquidFilter.construct(self: ConsumeLiquidFilter, filter: ((any) -> boolean)?, amount: number?)
	ConsumeLiquidBase.construct(self, amount)
	self.filter = if filter ~= nil then filter else none
end

function ConsumeLiquidFilter.new(filter: ((any) -> boolean)?, amount: number?): ConsumeLiquidFilter
	local self = setmetatable({}, ConsumeLiquidFilter)
	ConsumeLiquidFilter.construct(self, filter, amount)
	return self
end

function ConsumeLiquidFilter.apply(self: ConsumeLiquidFilter, block: any)
	block.hasLiquids = true
	Vars.content:liquids():each(self.filter, function(item: any)
		if item.id < #block.liquidFilter then
			block.liquidFilter[item.id + 1] = true
		end
	end)
end

function ConsumeLiquidFilter.build(self: ConsumeLiquidFilter, build: any, table_: any)
	local list = Vars.content:liquids():select(function(l: any): boolean
		return not l:isHidden() and self.filter(l)
	end)
	local image = MultiReqImage.new()
	list:each(function(liquid: any)
		image:add(ReqImage.new(liquid.uiIcon, function(): boolean
			return self:getConsumed(build) == liquid
		end))
	end)

	table_:add(image):size(8 * 4)
end

function ConsumeLiquidFilter.updateBuilding(self: ConsumeLiquidFilter, build: any)
	local liq = self:getConsumed(build)
	if liq ~= nil then
		build.liquids:remove(liq, f32(f32(self.amount * build:edelta()) * self.multiplier(build)))
	end
end

function ConsumeLiquidFilter.efficiency(self: ConsumeLiquidFilter, build: any): number
	local liq = self:getConsumed(build)
	local ed = build:edelta()
	if ed <= f32(0.00000001) then
		return 0
	end
	return if liq ~= nil
		then Num.min(f32(build.liquids:get(liq) / f32(f32(self.amount * ed) * self.multiplier(build))), 1)
		else 0
end

function ConsumeLiquidFilter.efficiencyMultiplier(self: ConsumeLiquidFilter, build: any): number
	local liq = self:getConsumed(build)
	return if liq == nil then 0 else self:liquidEfficiencyMultiplier(liq)
end

function ConsumeLiquidFilter.getConsumed(self: ConsumeLiquidFilter, build: any): any?
	if self.filter(build.liquids:current()) and build.liquids:currentAmount() > 0 then
		return build.liquids:current()
	end

	local liqs = Vars.content:liquids()

	for i = 0, liqs.size - 1 do
		local liq = liqs:get(i)
		if self.filter(liq) and build.liquids:get(liq) > 0 then
			return liq
		end
	end
	return nil
end

function ConsumeLiquidFilter.display(self: ConsumeLiquidFilter, stats: any)
	stats:add(
		if self.booster then Stat.booster else Stat.input,
		StatValues.liquids(self.filter, f32(self.amount * 60), true)
	)
end

function ConsumeLiquidFilter.consumes(self: ConsumeLiquidFilter, liquid: any): boolean
	return self.filter(liquid)
end

function ConsumeLiquidFilter.liquidEfficiencyMultiplier(_self: ConsumeLiquidFilter, _liquid: any): number
	return 1
end

function ConsumeLiquidFilter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeLiquidFilter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeLiquidFilter
