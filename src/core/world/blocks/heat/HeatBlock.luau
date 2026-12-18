--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/heat/HeatBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- Basic interface for any block that produces heat. The translation: HeatBlock has no
-- default methods, so its module is its type. A building that implements it (a heater's,
-- a conductor's) defines heat and heatFrac itself; the buildings come with the entities.
local HeatBlock = {}

export type HeatBlock = {
	heat: (self: any) -> number,
	-- heat as a fraction of max heat
	heatFrac: (self: any) -> number,
}

return table.freeze(HeatBlock)
