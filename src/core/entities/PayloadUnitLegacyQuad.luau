--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/UnitTypes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- PayloadUnit under the save id quad had of its own: mindustry.gen.PayloadUnitLegacyQuad (docs/ENTITY_COMPONENTS.md). The tracker
-- records it under UnitTypes' entry.
local EntityProcess = require("./EntityProcess")
local PayloadComp = require("./comp/PayloadComp")
local UnitComp = require("./comp/UnitComp")

return EntityProcess.define({
	name = "PayloadUnitLegacyQuad",
	value = { UnitComp, PayloadComp },
	classId = 23,
})
