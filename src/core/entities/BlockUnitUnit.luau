--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/content/UnitTypes.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the generated entity as an assembly.

-- The unit of a block that can be controlled: mindustry.gen.BlockUnitUnit, assembled from UnitComp and BlockUnitComp and what they
-- depend on (docs/ENTITY_COMPONENTS.md). The tracker records it under UnitTypes' entry, which declares it.
local BlockUnitComp = require("./comp/BlockUnitComp")
local EntityProcess = require("./EntityProcess")
local UnitComp = require("./comp/UnitComp")

return EntityProcess.define({
	name = "BlockUnitUnit",
	value = { UnitComp, BlockUnitComp },
	classId = 2,
	-- It is in no group, and is only what a player sits in: a turret's hardly ever differs from a new one.
	still = true,
})
