--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/UnitTypes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- UnitEntity under the save id gamma had of its own: mindustry.gen.UnitEntityLegacyGamma (docs/ENTITY_COMPONENTS.md). The tracker
-- records it under UnitTypes' entry.
local EntityProcess = require("./EntityProcess")
local UnitComp = require("./comp/UnitComp")

return EntityProcess.define({
	name = "UnitEntityLegacyGamma",
	value = { UnitComp },
	classId = 31,
})
