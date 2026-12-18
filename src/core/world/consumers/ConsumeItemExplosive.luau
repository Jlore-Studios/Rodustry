--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeItemExplosive.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: display waits for Stats, as ConsumeItemEfficiency's does.

-- A consumer of items at least minExplosiveness explosive, each worth its explosiveness as a multiplier.
-- The filter reads minExplosiveness live, as upstream's lambda does.
local ConsumeItemEfficiency = require("./ConsumeItemEfficiency")
local Num = require("../../java/Num")

local f32 = Num.f32

local ConsumeItemExplosive = setmetatable({}, ConsumeItemEfficiency)
ConsumeItemExplosive.__index = ConsumeItemExplosive

export type ConsumeItemExplosive = any

-- The constructor's filter lambda, over this instance: port-only installFilter, as ConsumeCoolant's
-- header says, since this class's filter is always that lambda.
function ConsumeItemExplosive.installFilter(self: ConsumeItemExplosive)
	self.filter = function(item: any): boolean
		return item.explosiveness >= self.minExplosiveness
	end
end

-- new(minExplosiveness) and new(), whose minimum is 0.2. Upstream's parameter is named minCharge.
function ConsumeItemExplosive.construct(self: ConsumeItemExplosive, minExplosiveness: number?)
	ConsumeItemEfficiency.construct(self)
	self.minExplosiveness = f32(if minExplosiveness ~= nil then minExplosiveness else 0.2)
	ConsumeItemExplosive.installFilter(self)
end

function ConsumeItemExplosive.new(minExplosiveness: number?): ConsumeItemExplosive
	local self = setmetatable({}, ConsumeItemExplosive)
	ConsumeItemExplosive.construct(self, minExplosiveness)
	return self
end

function ConsumeItemExplosive.itemEfficiencyMultiplier(_self: ConsumeItemExplosive, item: any): number
	return item.explosiveness
end

function ConsumeItemExplosive.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeItemExplosive then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeItemExplosive
