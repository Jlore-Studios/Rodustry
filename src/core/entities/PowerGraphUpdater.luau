--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PowerGraphUpdaterComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- A power graph's ticker: mindustry.gen.PowerGraphUpdater, assembled from PowerGraphUpdaterComp and what it depends on
-- (docs/ENTITY_COMPONENTS.md). The tracker records it under PowerGraphUpdaterComp's entry.
local EntityProcess = require("./EntityProcess")
local PowerGraphUpdaterComp = require("./comp/PowerGraphUpdaterComp")

return EntityProcess.define({
	name = "PowerGraphUpdater",
	value = { PowerGraphUpdaterComp },
	classId = 42,
	serialize = false,
	genio = false,
})
