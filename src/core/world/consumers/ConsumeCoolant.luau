--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeCoolant.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: its three constructors are one new with the same defaults.

-- A ConsumeLiquidFilter that consumes specific coolant, selected based on stats.
--
-- The translation: new(amount, allowLiquid, allowGas), new(amount) and new() are one
-- new(amount?, allowLiquid?, allowGas?) with upstream's chain (1, then liquids but not gases). The filter it
-- installs reads this instance's fields as it runs, as upstream's lambda reads this.allowLiquid and the rest,
-- so a later field change changes what passes. installFilter is port-only: a dumped coolant consumer's filter
-- is the dump's $lambda marker naming this class, and Block's convertConsumers reinstalls the constructor's
-- lambda over the adopted instance with it, since this class's filter is always that lambda.
local ConsumeLiquidFilter = require("./ConsumeLiquidFilter")
local Num = require("../../java/Num")

local f32 = Num.f32

local ConsumeCoolant = setmetatable({}, ConsumeLiquidFilter)
ConsumeCoolant.__index = ConsumeCoolant

export type ConsumeCoolant = any

-- The constructor's filter lambda, over this instance (the header says why this is its own function).
function ConsumeCoolant.installFilter(self: ConsumeCoolant)
	self.filter = function(liquid: any): boolean
		return liquid.coolant
			and ((self.allowLiquid and not liquid.gas) or (self.allowGas and liquid.gas))
			and liquid.temperature <= self.maxTemp
			and liquid.flammability < self.maxFlammability
	end
end

function ConsumeCoolant.construct(self: ConsumeCoolant, amount: number?, allowLiquid: boolean?, allowGas: boolean?)
	ConsumeLiquidFilter.construct(self)
	self.maxTemp = f32(0.5)
	self.maxFlammability = f32(0.1)
	self.allowLiquid = if allowLiquid ~= nil then allowLiquid else true
	self.allowGas = if allowGas ~= nil then allowGas else false

	ConsumeCoolant.installFilter(self)
	self.amount = f32(amount or 1)
end

function ConsumeCoolant.new(amount: number?, allowLiquid: boolean?, allowGas: boolean?): ConsumeCoolant
	local self = setmetatable({}, ConsumeCoolant)
	ConsumeCoolant.construct(self, amount, allowLiquid, allowGas)
	return self
end

function ConsumeCoolant.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeCoolant then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeCoolant
