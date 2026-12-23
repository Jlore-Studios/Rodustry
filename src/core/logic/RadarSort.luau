--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/logic/RadarSort.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants, each with its function.

-- What a radar instruction ranks units by: func(pos, other), higher first. all is values(), by ordinal.
-- Each reads the unit through its component's methods, which come with the units (M9).
export type RadarSort = { name: string, ordinal: number, func: (pos: any, other: any) -> number }

local all: { RadarSort } = {}
local RadarSort: { [string]: any } = {}

local function add(name: string, func: (pos: any, other: any) -> number)
	local sort: RadarSort = table.freeze({ name = name, ordinal = #all, func = func })
	table.insert(all, sort)
	RadarSort[name] = sort
end

add("distance", function(pos, other)
	return -pos:dst2(other)
end)
add("health", function(_pos, other)
	return other.health
end)
add("shield", function(_pos, other)
	return other.shield
end)
add("armor", function(_pos, other)
	return other.armor
end)
add("maxHealth", function(_pos, other)
	return other.maxHealth
end)

RadarSort.all = table.freeze(all)

return table.freeze(RadarSort)
