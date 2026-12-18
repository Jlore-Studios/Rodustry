--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeItemFlammable.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: display waits for Stats, as ConsumeItemEfficiency's does.

-- A consumer of items at least minFlammability flammable, each worth its flammability as a multiplier.
-- The filter reads minFlammability live, as upstream's lambda does.
local ConsumeItemEfficiency = require("./ConsumeItemEfficiency")
local Num = require("../../java/Num")

local f32 = Num.f32

local ConsumeItemFlammable = setmetatable({}, ConsumeItemEfficiency)
ConsumeItemFlammable.__index = ConsumeItemFlammable

export type ConsumeItemFlammable = any

-- The constructor's filter lambda, over this instance: port-only installFilter, as ConsumeCoolant's
-- header says, since this class's filter is always that lambda.
function ConsumeItemFlammable.installFilter(self: ConsumeItemFlammable)
	self.filter = function(item: any): boolean
		return item.flammability >= self.minFlammability
	end
end

-- new(minFlammability) and new(), whose minimum is 0.2.
function ConsumeItemFlammable.construct(self: ConsumeItemFlammable, minFlammability: number?)
	ConsumeItemEfficiency.construct(self)
	self.minFlammability = f32(if minFlammability ~= nil then minFlammability else 0.2)
	ConsumeItemFlammable.installFilter(self)
end

function ConsumeItemFlammable.new(minFlammability: number?): ConsumeItemFlammable
	local self = setmetatable({}, ConsumeItemFlammable)
	ConsumeItemFlammable.construct(self, minFlammability)
	return self
end

function ConsumeItemFlammable.itemEfficiencyMultiplier(_self: ConsumeItemFlammable, item: any): number
	return item.flammability
end

function ConsumeItemFlammable.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeItemFlammable then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeItemFlammable
