--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/LaunchCoreComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- A core on its way up: mindustry.gen.LaunchCore, assembled from LaunchCoreComp and what it depends on
-- (docs/ENTITY_COMPONENTS.md). The tracker records it under LaunchCoreComp's entry.
local LaunchCoreComp = require("./comp/LaunchCoreComp")
local EntityProcess = require("./EntityProcess")

return EntityProcess.define({
	name = "LaunchCore",
	value = { LaunchCoreComp },
	classId = 11,
	serialize = false,
})
