--!strict
-- Rodustry: original file (GPL-3.0).
-- Tower Defense's maps, in the order the rounds take them. Positions are tiles, from 0.

-- Round patches of something on the ground. `kind` says where the block goes: a "floor", an "ore" on top of the floor, or
-- a "wall".
export type Patch = { kind: string, block: string, x: number, y: number, radius: number }

export type TowerMap = {
	name: string,
	width: number,
	height: number,
	floor: string,
	-- The path's corners. Enemies come at the first, and the core stands at the last.
	path: { { number } },
	patches: { Patch },
}

local function ore(name: string, x: number, y: number, radius: number): Patch
	return { kind = "ore", block = `ore-{name}`, x = x, y = y, radius = radius }
end

local function sand(x: number, y: number, radius: number): Patch
	return { kind = "floor", block = "sand-floor", x = x, y = y, radius = radius }
end

local function water(x: number, y: number, radius: number): Patch
	return { kind = "floor", block = "shallow-water", x = x, y = y, radius = radius }
end

local function rock(x: number, y: number, radius: number): Patch
	return { kind = "wall", block = "stone-wall", x = x, y = y, radius = radius }
end

local maps: { TowerMap } = {
	{
		name = "Switchback",
		width = 90,
		height = 70,
		floor = "stone",
		path = { { 6, 60 }, { 76, 60 }, { 76, 45 }, { 14, 45 }, { 14, 29 }, { 76, 29 }, { 76, 12 }, { 40, 12 } },
		patches = {
			ore("copper", 28, 12, 4),
			ore("lead", 28, 21, 4),
			sand(52, 20, 4),
			ore("coal", 62, 20, 3),
			ore("titanium", 8, 8, 4),
			ore("scrap", 18, 6, 3),
			ore("copper", 40, 52, 3),
			ore("lead", 56, 37, 3),
			water(40, 37, 3),
			ore("thorium", 84, 52, 3),
			rock(24, 53, 2),
			rock(64, 53, 2),
		},
	},
	{
		name = "Spiral",
		width = 84,
		height = 84,
		floor = "craters",
		path = {
			{ 6, 76 },
			{ 76, 76 },
			{ 76, 8 },
			{ 8, 8 },
			{ 8, 60 },
			{ 58, 60 },
			{ 58, 24 },
			{ 26, 24 },
			{ 26, 42 },
			{ 42, 42 },
		},
		patches = {
			ore("copper", 42, 32, 3),
			ore("lead", 50, 50, 4),
			sand(34, 50, 4),
			ore("coal", 17, 50, 3),
			ore("titanium", 67, 42, 4),
			water(17, 32, 4),
			ore("scrap", 42, 16, 3),
			ore("copper", 67, 16, 4),
			ore("lead", 17, 16, 3),
			ore("thorium", 67, 67, 3),
			rock(30, 68, 2),
			rock(50, 16, 2),
		},
	},
	{
		name = "Longshore",
		width = 110,
		height = 56,
		floor = "basalt",
		path = {
			{ 6, 28 },
			{ 22, 28 },
			{ 22, 46 },
			{ 44, 46 },
			{ 44, 10 },
			{ 66, 10 },
			{ 66, 46 },
			{ 86, 46 },
			{ 86, 22 },
			{ 100, 22 },
		},
		patches = {
			ore("copper", 98, 36, 4),
			ore("lead", 94, 10, 4),
			sand(76, 34, 4),
			ore("coal", 76, 22, 3),
			ore("titanium", 55, 34, 4),
			water(55, 46, 5),
			ore("scrap", 34, 34, 3),
			ore("copper", 33, 20, 4),
			ore("lead", 12, 42, 4),
			sand(12, 14, 4),
			ore("thorium", 76, 8, 3),
			rock(55, 22, 3),
		},
	},
}

return table.freeze(maps)
