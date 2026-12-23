--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/UnitTypes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- A drone that a building keeps: mindustry.gen.BuildingTetherPayloadUnit, assembled from UnitComp and BuildingTetherComp and PayloadComp and what they
-- depend on (docs/ENTITY_COMPONENTS.md). The tracker records it under UnitTypes' entry, which declares it.
local BuildingTetherComp = require("./comp/BuildingTetherComp")
local EntityProcess = require("./EntityProcess")
local PayloadComp = require("./comp/PayloadComp")
local UnitComp = require("./comp/UnitComp")

return EntityProcess.define({
	name = "BuildingTetherPayloadUnit",
	value = { UnitComp, BuildingTetherComp, PayloadComp },
	classId = 36,
})
