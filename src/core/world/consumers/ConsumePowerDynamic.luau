--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumePowerDynamic.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the Floatf is a Luau function.

-- A power consumer that uses a dynamic amount of power.
--
-- The Floatf<Building> usage is a Luau function kept in the usageFunc field, beside ConsumePower's usage
-- number (Java keeps both: the superclass's float and this class's function, under one name each in its own
-- class). ContentData makes a dumped one with new() and no function, so requestedPower errors there rather
-- than guessing an amount.
local ConsumePower = require("./ConsumePower")
local Num = require("../../java/Num")
local Stat = require("../meta/Stat")
local StatUnit = require("../meta/StatUnit")

local f32 = Num.f32

local ConsumePowerDynamic = setmetatable({}, ConsumePower)
ConsumePowerDynamic.__index = ConsumePowerDynamic

export type ConsumePowerDynamic = any

-- new(usage) and new(displayed, usage): the two constructors, told apart by the first argument's type.
function ConsumePowerDynamic.construct(self: ConsumePowerDynamic, a: any?, b: any?)
	ConsumePower.construct(self, 0, 0, false)
	if type(a) == "function" then
		self.usageFunc = a
		self.displayedPowerUsage = 0
	else
		self.displayedPowerUsage = f32(a or 0)
		self.usageFunc = b
	end
end

function ConsumePowerDynamic.new(a: any?, b: any?): ConsumePowerDynamic
	local self = setmetatable({}, ConsumePowerDynamic)
	ConsumePowerDynamic.construct(self, a, b)
	return self
end

function ConsumePowerDynamic.requestedPower(self: ConsumePowerDynamic, entity: any): number
	return f32(self.usageFunc(entity))
end

function ConsumePowerDynamic.display(self: ConsumePowerDynamic, stats: any)
	if self.displayedPowerUsage ~= 0 then
		stats:add(Stat.powerUse, f32(self.displayedPowerUsage * 60), StatUnit.powerSecond)
	end
end

function ConsumePowerDynamic.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumePowerDynamic then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumePowerDynamic
