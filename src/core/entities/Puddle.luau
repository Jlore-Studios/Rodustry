--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PuddleComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but drawing; the generated entity as an assembly.

-- mindustry.gen.Puddle, assembled from PuddleComp and what it depends on (docs/ENTITY_COMPONENTS.md). The tracker records it
-- under PuddleComp's entry.
local EntityProcess = require("./EntityProcess")
local PuddleComp = require("./comp/PuddleComp")

return EntityProcess.define({
	name = "Puddle",
	value = { PuddleComp },
	classId = 13,
	pooled = true,
})
