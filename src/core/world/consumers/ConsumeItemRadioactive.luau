--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumeItemRadioactive.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: display waits for Stats, as ConsumeItemEfficiency's does.

-- A consumer of items at least minRadioactivity radioactive, each worth its radioactivity as a multiplier.
-- The filter reads minRadioactivity live, as upstream's lambda does.
local ConsumeItemEfficiency = require("./ConsumeItemEfficiency")
local Num = require("../../java/Num")

local f32 = Num.f32

local ConsumeItemRadioactive = setmetatable({}, ConsumeItemEfficiency)
ConsumeItemRadioactive.__index = ConsumeItemRadioactive

export type ConsumeItemRadioactive = any

-- The constructor's filter lambda, over this instance: port-only installFilter, as ConsumeCoolant's
-- header says, since this class's filter is always that lambda.
function ConsumeItemRadioactive.installFilter(self: ConsumeItemRadioactive)
	self.filter = function(item: any): boolean
		return item.radioactivity >= self.minRadioactivity
	end
end

-- new(minRadioactivity) and new(), whose minimum is 0.2.
function ConsumeItemRadioactive.construct(self: ConsumeItemRadioactive, minRadioactivity: number?)
	ConsumeItemEfficiency.construct(self)
	self.minRadioactivity = f32(if minRadioactivity ~= nil then minRadioactivity else 0.2)
	ConsumeItemRadioactive.installFilter(self)
end

function ConsumeItemRadioactive.new(minRadioactivity: number?): ConsumeItemRadioactive
	local self = setmetatable({}, ConsumeItemRadioactive)
	ConsumeItemRadioactive.construct(self, minRadioactivity)
	return self
end

function ConsumeItemRadioactive.itemEfficiencyMultiplier(_self: ConsumeItemRadioactive, item: any): number
	return item.radioactivity
end

function ConsumeItemRadioactive.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumeItemRadioactive then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumeItemRadioactive
