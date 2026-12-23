--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/UnderwaterMoveComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A unit that moves under water, where nothing targets or hits it.
local Drawf = require("../../graphics/Drawf")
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

function UnderwaterMoveComp.draw(entity: any)
	--TODO draw status effects?

	Drawf.underwater(function()
		entity.type:draw(entity)
	end)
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
