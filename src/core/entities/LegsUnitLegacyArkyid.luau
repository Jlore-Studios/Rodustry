--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/UnitTypes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- LegsUnit under the save id arkyid had of its own: mindustry.gen.LegsUnitLegacyArkyid (docs/ENTITY_COMPONENTS.md). The tracker
-- records it under UnitTypes' entry.
local EntityProcess = require("./EntityProcess")
local LegsComp = require("./comp/LegsComp")
local UnitComp = require("./comp/UnitComp")

return EntityProcess.define({
	name = "LegsUnitLegacyArkyid",
	value = { UnitComp, LegsComp },
	classId = 29,
})
