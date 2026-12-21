--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeLiquidFlammable.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- A consumer of liquids at least minFlammability flammable, each worth its flammability as a multiplier.
-- The filter reads minFlammability live, as upstream's lambda does.
local ConsumeLiquidFilter = require("./ConsumeLiquidFilter")
local Num = require("../../java/Num")
local Stat = require("../meta/Stat")
local StatValues = require("../meta/StatValues")

local f32 = Num.f32

local ConsumeLiquidFlammable = setmetatable({}, ConsumeLiquidFilter)
ConsumeLiquidFlammable.__index = ConsumeLiquidFlammable

export type ConsumeLiquidFlammable = any

-- The constructor's filter lambda, over this instance: port-only installFilter, as ConsumeCoolant's
-- header says, since this class's filter is always that lambda.
function ConsumeLiquidFlammable.installFilter(self: ConsumeLiquidFlammable)
	self.filter = function(liquid: any): boolean
		return liquid.flammability >= self.minFlammability
	end
end

-- new(minFlammability, amount), new(amount) and new(): one new(a?, b?) told apart by its arguments, the
-- minimum defaulting to 0.2 (and through it the amount to 0.2, upstream's new() being this(0.2f)).
function ConsumeLiquidFlammable.construct(self: ConsumeLiquidFlammable, a: number?, b: number?)
	local minFlammability, amount = a, b
	if b == nil then
		minFlammability, amount = 0.2, if a ~= nil then a else 0.2
	end
	ConsumeLiquidFilter.construct(self, nil, amount)
	self.minFlammability = f32(minFlammability :: number)
	ConsumeLiquidFlammable.installFilter(self)
end

function ConsumeLiquidFlammable.new(a: number?, b: number?): ConsumeLiquidFlammable
	local self = setmetatable({}, ConsumeLiquidFlammable)
	ConsumeLiquidFlammable.construct(self, a, b)
	return self
end

function ConsumeLiquidFlammable.display(self: ConsumeLiquidFlammable, stats: any)
	stats:add(
		if self.booster then Stat.booster else Stat.input,
		StatValues.liquidEffMultiplier(function(liquid: any): number
			return liquid.flammability
		end, f32(self.amount * 60), self.filter)
	)
end

function ConsumeLiquidFlammable.liquidEfficiencyMultiplier(_self: ConsumeLiquidFlammable, liquid: any): number
	return liquid.flammability
end

function ConsumeLiquidFlammable.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeLiquidFlammable then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeLiquidFlammable
