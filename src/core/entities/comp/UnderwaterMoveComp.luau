--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/UnderwaterMoveComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: draw waits for rendering.

-- A unit that moves under water, where nothing targets or hits it.
--
-- Partial (port/status.json): draw() is not yet ported.
local PhysicsProcess = require("../../async/PhysicsProcess")
local WaterMoveComp = require("./WaterMoveComp")

local UnderwaterMoveComp = {}

UnderwaterMoveComp.fields = {}

UnderwaterMoveComp.component = {
	name = "UnderwaterMoveComp",
	depends = { WaterMoveComp } :: { any },
	replace = { draw = true },
	priority = { draw = 10 },
}

function UnderwaterMoveComp.draw(_entity: any)
	error("UnderwaterMoveComp: not yet ported (Drawf)", 2)
end

function UnderwaterMoveComp.collisionLayer(_entity: any): number
	return PhysicsProcess.layerUnderwater
end

function UnderwaterMoveComp.hittable(_entity: any): boolean
	return false
end

function UnderwaterMoveComp.targetable(_entity: any, _targeter: any): boolean
	return false
end

return UnderwaterMoveComp
