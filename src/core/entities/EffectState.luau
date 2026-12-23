--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/EffectStateComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- An effect in the world: mindustry.gen.EffectState, assembled from EffectStateComp and ChildComp and what they
-- depend on (docs/ENTITY_COMPONENTS.md). The tracker records it under EffectStateComp's entry.
local ChildComp = require("./comp/ChildComp")
local EffectStateComp = require("./comp/EffectStateComp")
local EntityProcess = require("./EntityProcess")

return EntityProcess.define({
	name = "EffectState",
	value = { EffectStateComp, ChildComp },
	classId = 9,
	pooled = true,
	serialize = false,
})
