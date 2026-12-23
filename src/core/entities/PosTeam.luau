--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PosTeamDef.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- A position with a team, for code that needs a target that isn't there: mindustry.gen.PosTeam, assembled from TeamComp
-- and what it depends on (docs/ENTITY_COMPONENTS.md). The tracker records it under PosTeamDef's entry.
local EntityProcess = require("./EntityProcess")
local TeamComp = require("./comp/TeamComp")

return EntityProcess.define({
	name = "PosTeam",
	value = { TeamComp },
	classId = 28,
	genio = false,
})
