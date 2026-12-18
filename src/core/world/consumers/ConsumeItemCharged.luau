--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeItemCharged.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: display waits for Stats, as ConsumeItemEfficiency's does.

-- For mods. I don't use this (yet).
--
-- A consumer of items charged at least minCharge, each worth its charge as a multiplier. The filter reads
-- minCharge live, as upstream's lambda does.
local ConsumeItemEfficiency = require("./ConsumeItemEfficiency")
local Num = require("../../java/Num")

local f32 = Num.f32

local ConsumeItemCharged = setmetatable({}, ConsumeItemEfficiency)
ConsumeItemCharged.__index = ConsumeItemCharged

export type ConsumeItemCharged = any

-- The constructor's filter lambda, over this instance: port-only installFilter, as ConsumeCoolant's
-- header says, since this class's filter is always that lambda.
function ConsumeItemCharged.installFilter(self: ConsumeItemCharged)
	self.filter = function(item: any): boolean
		return item.charge >= self.minCharge
	end
end

-- new(minCharge) and new(), whose minimum is 0.2.
function ConsumeItemCharged.construct(self: ConsumeItemCharged, minCharge: number?)
	ConsumeItemEfficiency.construct(self)
	self.minCharge = f32(if minCharge ~= nil then minCharge else 0.2)
	ConsumeItemCharged.installFilter(self)
end

function ConsumeItemCharged.new(minCharge: number?): ConsumeItemCharged
	local self = setmetatable({}, ConsumeItemCharged)
	ConsumeItemCharged.construct(self, minCharge)
	return self
end

function ConsumeItemCharged.itemEfficiencyMultiplier(_self: ConsumeItemCharged, item: any): number
	return item.charge
end

function ConsumeItemCharged.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeItemCharged then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeItemCharged
