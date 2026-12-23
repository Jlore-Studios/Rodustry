--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/DecalComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- A mark on the ground: mindustry.gen.Decal, assembled from DecalComp and what it depends on
-- (docs/ENTITY_COMPONENTS.md). The tracker records it under DecalComp's entry.
local DecalComp = require("./comp/DecalComp")
local EntityProcess = require("./EntityProcess")

return EntityProcess.define({
	name = "Decal",
	value = { DecalComp },
	classId = 8,
	pooled = true,
	serialize = false,
})
