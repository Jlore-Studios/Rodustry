--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/UnitTypes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- A ship: mindustry.gen.UnitWaterMove, assembled from UnitComp and WaterMoveComp and what they
-- depend on (docs/ENTITY_COMPONENTS.md). The tracker records it under UnitTypes' entry, which declares it.
local EntityProcess = require("./EntityProcess")
local UnitComp = require("./comp/UnitComp")
local WaterMoveComp = require("./comp/WaterMoveComp")

return EntityProcess.define({
	name = "UnitWaterMove",
	value = { UnitComp, WaterMoveComp },
	classId = 20,
})
