--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/units/UnitController.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the interface's default methods, for a class to copy.

-- What controls a unit: a player or an AI. A class that implements it copies the defaults it doesn't define
-- (CLAUDE.md, rule 3).
--
-- Java's unit(Unit) and unit() are abstract, and share their name with the field every implementation keeps. Here the
-- field is `unit`, reading it is unit(), and unit(Unit) is setUnit(unit), which each implementation defines.
local UnitController = {}

export type UnitController = any

function UnitController.hit(_self: UnitController, _bullet: any) end

function UnitController.isValidController(_self: UnitController): boolean
	return true
end

-- Whether logic AI can take over.
function UnitController.isLogicControllable(_self: UnitController): boolean
	return false
end

function UnitController.updateUnit(_self: UnitController) end

function UnitController.removed(_self: UnitController, _unit: any) end

function UnitController.afterRead(_self: UnitController, _unit: any) end

return UnitController
