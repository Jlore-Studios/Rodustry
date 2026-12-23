--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/types/NoAI.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A controller that does nothing.
local AIController = require("../../entities/units/AIController")
local UnitController = require("../../entities/units/UnitController")

local NoAI = {}
NoAI.__index = NoAI

NoAI.hit = UnitController.hit
NoAI.isLogicControllable = UnitController.isLogicControllable
NoAI.afterRead = UnitController.afterRead

function NoAI.new(): any
	local self: any = setmetatable({}, NoAI)
	self.unit = nil
	return self
end

function NoAI.instanceOf(x: any): boolean
	return AIController.isA(x, NoAI)
end

-- Java's unit(Unit).
function NoAI.setUnit(self: any, unit: any)
	self.unit = unit
end

function NoAI.isValidController(_self: any): boolean
	return true
end

function NoAI.updateUnit(_self: any) end

function NoAI.removed(_self: any, _unit: any) end

return NoAI
