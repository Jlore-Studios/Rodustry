--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/UnitTypes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- A unit that hovers: mindustry.gen.ElevationMoveUnit, assembled from UnitComp and ElevationMoveComp and what they
-- depend on (docs/ENTITY_COMPONENTS.md). The tracker records it under UnitTypes' entry, which declares it.
local ElevationMoveComp = require("./comp/ElevationMoveComp")
local EntityProcess = require("./EntityProcess")
local UnitComp = require("./comp/UnitComp")

return EntityProcess.define({
	name = "ElevationMoveUnit",
	value = { UnitComp, ElevationMoveComp },
	classId = 45,
})
