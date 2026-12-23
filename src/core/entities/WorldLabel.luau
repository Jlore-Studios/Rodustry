--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/WorldLabelComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the generated entity as an assembly; its text isn't drawn.

-- A label in the world: mindustry.gen.WorldLabel, assembled from WorldLabelComp and what it depends on
-- (docs/ENTITY_COMPONENTS.md). The tracker records it under WorldLabelComp's entry.
local WorldLabelComp = require("./comp/WorldLabelComp")
local EntityProcess = require("./EntityProcess")

return EntityProcess.define({
	name = "WorldLabel",
	value = { WorldLabelComp },
	classId = 35,
	serialize = false,
})
