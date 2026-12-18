--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/heat/HeatConsumer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: translated to Luau.

-- A building that takes heat in from its sides: BuildingComp's calculateHeat fills
-- sideHeat (a float array of four, here a Luau array) toward heatRequirement. The
-- translation: HeatConsumer has no default methods, so its module is its type. A
-- building that implements it (a heat crafter's, a conductor's) defines both itself;
-- the buildings come with the entities.
local HeatConsumer = {}

export type HeatConsumer = {
	sideHeat: (self: any) -> { number },
	heatRequirement: (self: any) -> number,
}

return table.freeze(HeatConsumer)
