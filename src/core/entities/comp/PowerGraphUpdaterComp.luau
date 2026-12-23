--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/PowerGraphUpdaterComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the comp as a mixin (docs/ENTITY_COMPONENTS.md).

-- The entity that ticks one PowerGraph (docs/ENTITY_COMPONENTS.md): its graph field and update(), which updates
-- the graph. The @EntityDef (serialize = false, genio = false) assembles in entities/PowerGraphUpdater.luau.
local EntityComp = require("./EntityComp")

local PowerGraphUpdaterComp = {}

export type Fields = {
	graph: any,
}

PowerGraphUpdaterComp.fields = {}

PowerGraphUpdaterComp.component = {
	name = "PowerGraphUpdaterComp",
	depends = { EntityComp } :: { any },
	nulls = { "graph" },
}

function PowerGraphUpdaterComp.update(entity: any)
	entity.graph:update()
end

return PowerGraphUpdaterComp
