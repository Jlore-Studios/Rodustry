--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/BlockGroup.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: translated to Luau.

-- A JavaEnum whose constants also carry anyReplace: if true, any block in this category replaces any other block in
-- this category.
local JavaEnum = require("../../java/JavaEnum")

export type BlockGroup = JavaEnum.Value & { anyReplace: boolean }

local function value(name: string, ordinal: number, anyReplace: boolean?): BlockGroup
	return table.freeze({ name = name, ordinal = ordinal, anyReplace = anyReplace == true })
end

local BlockGroup = table.freeze({
	none = value("none", 0),
	walls = value("walls", 1, true),
	projectors = value("projectors", 2, true),
	turrets = value("turrets", 3, true),
	transportation = value("transportation", 4, true),
	power = value("power", 5),
	liquids = value("liquids", 6, true),
	drills = value("drills", 7),
	units = value("units", 8),
	logic = value("logic", 9, true),
	payloads = value("payloads", 10, true),
	heat = value("heat", 11, true),
})

return BlockGroup
