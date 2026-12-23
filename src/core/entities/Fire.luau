--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/FireComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but the client's sound; assembled by EntityProcess from its comps.

-- mindustry.gen.Fire, assembled from FireComp and what it depends on (docs/ENTITY_COMPONENTS.md). The tracker records it
-- under FireComp's entry.
local EntityProcess = require("./EntityProcess")
local FireComp = require("./comp/FireComp")

return EntityProcess.define({
	name = "Fire",
	value = { FireComp },
	classId = 10,
	pooled = true,
})
