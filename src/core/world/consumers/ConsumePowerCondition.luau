--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/consumers/ConsumePowerCondition.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the Boolf is a Luau function.

-- A power consumer that only activates sometimes.
local ConsumePower = require("./ConsumePower")

local ConsumePowerCondition = setmetatable({}, ConsumePower)
ConsumePowerCondition.__index = ConsumePowerCondition

export type ConsumePowerCondition = any

function ConsumePowerCondition.construct(self: ConsumePowerCondition, usage: number?, consume: ((any) -> boolean)?)
	ConsumePower.construct(self, usage, 0, false)
	-- Java's private final Boolf<Building> consume. ContentData has no form for a dumped condition (its lambda
	-- has no body to translate), so new() without one leaves it nil and requestedPower errors, never guessing.
	self.consume = consume
end

function ConsumePowerCondition.new(usage: number?, consume: ((any) -> boolean)?): ConsumePowerCondition
	local self = setmetatable({}, ConsumePowerCondition)
	ConsumePowerCondition.construct(self, usage, consume)
	return self
end

function ConsumePowerCondition.requestedPower(self: ConsumePowerCondition, entity: any): number
	return if self.consume(entity) then self.usage else 0
end

function ConsumePowerCondition.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ConsumePowerCondition then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ConsumePowerCondition
