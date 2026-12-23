--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/BoostAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Moves a unit as commanded while it hovers over obstacles. Not meant to be used outside RTS-AI-controlled units.
local AIController = require("../../entities/units/AIController")
local CommandAI = require("./CommandAI")
local UnitCommand = require("../UnitCommand")

local BoostAI = setmetatable({}, AIController)
BoostAI.__index = BoostAI

function BoostAI.new(): any
	local self = setmetatable({}, BoostAI)
	AIController.construct(self)
	return self
end

function BoostAI.instanceOf(x: any): boolean
	return AIController.isA(x, BoostAI)
end

function BoostAI.updateUnit(self: any)
	local unit = self.unit
	local ai = unit:controller()
	if CommandAI.instanceOf(ai) then
		ai:defaultBehavior()
		unit:updateBoosting(true, true)

		-- auto land when near target
		if ai.attackTarget ~= nil and unit:within(ai.attackTarget, unit:range()) then
			unit:command():command(UnitCommand.moveCommand)
		end
	else
		unit:updateBoosting(true, true)
	end
end

return BoostAI
