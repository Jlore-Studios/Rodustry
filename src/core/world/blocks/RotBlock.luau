--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/RotBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- Any block that has 360-degree rotation. The translation: RotBlock has no default
-- methods, so its module is its type. A building that implements it (a mass driver's)
-- defines buildRotation itself.
local RotBlock = {}

export type RotBlock = {
	buildRotation: (self: any) -> number,
}

return table.freeze(RotBlock)
