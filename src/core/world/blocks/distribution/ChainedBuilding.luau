--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/ChainedBuilding.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- A building in a chain, one that hands its items to the next. The translation:
-- ChainedBuilding has no default methods, so its module is its type. A building that
-- implements it (a conveyor's) defines next itself.
local ChainedBuilding = {}

export type ChainedBuilding = {
	next: (self: any) -> any,
}

return table.freeze(ChainedBuilding)
