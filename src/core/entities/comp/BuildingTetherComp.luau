--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/BuildingTetherComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the comp as a mixin.

-- A unit that depends on a building's existence; if that building is removed, it despawns.
local Call = require("../../gen/Call")
local UnitComp = require("./UnitComp")

local BuildingTetherComp = {}

BuildingTetherComp.fields = {}

BuildingTetherComp.component = {
	name = "BuildingTetherComp",
	depends = { UnitComp } :: { any },
	nulls = { "building" },
}

function BuildingTetherComp.update(entity: any)
	local building = entity.building
	if building == nil or not building:isValid() or building.team ~= entity.team then
		Call.unitDespawn(entity)
	end
end

return BuildingTetherComp
