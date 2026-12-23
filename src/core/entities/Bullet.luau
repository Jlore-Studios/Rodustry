--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/BulletComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but drawing; the generated entity as an assembly.

-- mindustry.gen.Bullet, assembled from BulletComp and what it depends on (docs/ENTITY_COMPONENTS.md). The tracker records it
-- under BulletComp's entry.
local BulletComp = require("./comp/BulletComp")
local EntityProcess = require("./EntityProcess")

return EntityProcess.define({
	name = "Bullet",
	value = { BulletComp },
	classId = 7,
	pooled = true,
	serialize = false,
})
