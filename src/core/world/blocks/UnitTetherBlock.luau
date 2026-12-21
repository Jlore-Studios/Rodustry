--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/UnitTetherBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: translated to Luau.

-- A building that owns a tethered unit: when the block makes that unit (a cargo loader's drone, a
-- target dummy's), the tether point looks the building up through this interface and tells it the
-- new unit's id, so the building can hold onto its unit across saves. The translation: the
-- interface has no default methods, so its module is its type. A building that implements it (a
-- unit cargo loader's, a target dummy's) defines spawned itself; the buildings come with the
-- entities.
local UnitTetherBlock = {}

export type UnitTetherBlock = {
	spawned: (self: any, id: number) -> (),
}

return table.freeze(UnitTetherBlock)
