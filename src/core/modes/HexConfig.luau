--!strict
-- Rodustry: original file (GPL-3.0).
-- Every number of Hex PvP. HexPvp.new takes changes to it: HexConfig.with({ rings = 1 }).

-- What a hex has on its ground: `count` round patches, each `radius` tiles wide from its middle. `kind` says where
-- the block goes: a "floor", an "ore" on top of the floor, or a "wall".
export type Patch = { kind: string, block: string, count: number, radius: number }

export type HexConfig = {
	-- The round's length in ticks, from its first player's joining.
	roundTicks: number,
	-- Rings of hexes around the middle one: 3 * rings * (rings + 1) + 1 hexes.
	rings: number,
	-- Tiles from one hex's middle to the next's.
	spacing: number,
	-- How thick the wall between two hexes is, and how wide the opening in the middle of each, in tiles.
	wallThickness: number,
	gapWidth: number,
	-- Tiles of plain wall around the outermost hexes.
	border: number,

	-- The core of every hex, by name, and what a player's first one holds.
	core: string,
	loadout: { { item: string, amount: number } },
	-- For how many ticks nothing harms the core in the hex that a player begins with. 0 for no such time: then one can be
	-- out within the first minute, since hails at the edge of the next hex reach their core (docs/lanes/modes.md).
	newcomerTicks: number,
	-- The planet whose content the round allows, by name.
	planet: string,
	-- The id of the team that holds the hexes no player does. Players' teams start at firstTeam, past upstream's own six.
	neutralTeam: number,
	firstTeam: number,

	-- The ground, by name: noise picks one of these for each tile. None gives an item or helps a building, so that where a
	-- player starts doesn't matter. floorScale is the noise's, in tiles, and floorSpread
	-- how far its values are pulled from their middle, where most of them are.
	floors: { string },
	floorScale: number,
	floorSpread: number,
	wall: string,
	-- The patches' middles are this far from the hex's, in tiles. Each round lays them out once, and turns the layout by
	-- some multiple of 60 degrees for each hex, so that every hex has the same.
	patchNear: number,
	patchFar: number,
	-- How far noise moves a patch's edge, in tiles, and that noise's scale.
	patchWobble: number,
	patchWobbleScale: number,
	patches: { Patch },
}

local HexConfig = {}

local defaults: HexConfig = {
	roundTicks = 45 * 60 * 60,
	rings = 3,
	spacing = 44,
	wallThickness = 3,
	gapWidth = 10,
	border = 4,

	core = "core-shard",
	loadout = {
		{ item = "copper", amount = 2000 },
		{ item = "lead", amount = 1500 },
		{ item = "graphite", amount = 400 },
		{ item = "silicon", amount = 400 },
	},
	newcomerTicks = 0,
	planet = "serpulo",
	neutralTeam = 5,
	firstTeam = 6,

	floors = { "stone", "craters", "basalt", "dacite" },
	floorScale = 30,
	floorSpread = 2.5,
	wall = "stone-wall",
	patchNear = 11,
	patchFar = 15,
	patchWobble = 1,
	patchWobbleScale = 6,
	patches = {
		{ kind = "ore", block = "ore-copper", count = 2, radius = 3 },
		{ kind = "ore", block = "ore-lead", count = 2, radius = 3 },
		{ kind = "floor", block = "sand-floor", count = 2, radius = 3 },
		{ kind = "ore", block = "ore-coal", count = 1, radius = 3 },
		{ kind = "ore", block = "ore-titanium", count = 1, radius = 3 },
		{ kind = "ore", block = "ore-scrap", count = 1, radius = 2 },
		{ kind = "ore", block = "ore-thorium", count = 1, radius = 2 },
		{ kind = "floor", block = "shallow-water", count = 1, radius = 3 },
		{ kind = "wall", block = "stone-wall", count = 1, radius = 2 },
	},
}

-- The defaults with some fields changed. A field that isn't one errors.
function HexConfig.with(changes: { [string]: any }?): HexConfig
	local config: any = table.clone(defaults)
	for field, value in (changes or {}) :: { [string]: any } do
		if config[field] == nil then
			error(`HexConfig: no field "{field}"`, 2)
		end
		config[field] = value
	end
	return table.freeze(config)
end

return table.freeze(HexConfig)
