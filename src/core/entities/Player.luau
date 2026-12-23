--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PlayerComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: the generated entity as an assembly; no names or chat drawn.

-- A player: mindustry.gen.Player, assembled from PlayerComp and what it depends on
-- (docs/ENTITY_COMPONENTS.md). The tracker records it under PlayerComp's entry.
local PlayerComp = require("./comp/PlayerComp")
local EntityProcess = require("./EntityProcess")

return EntityProcess.define({
	name = "Player",
	value = { PlayerComp },
	classId = 12,
	serialize = false,
})
