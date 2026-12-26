--!strict
-- Rodustry: original file (GPL-3.0).
-- Every number of Tower Defense but its maps (TowerMaps). TowerDefense.new takes changes to it:
-- TowerConfig.with({ waveSpacing = 600 }).

-- A group of enemies: a SpawnGroup's fields. Waves count from 0 here, as they do there. `amount` come in wave `begin`,
-- then every `spacing` waves until `last`, one more for each `scaling` of those times, up to `max`. Their shields grow by
-- `shieldScaling` a wave.
export type Group = {
	unit: string,
	begin: number,
	last: number?,
	spacing: number?,
	amount: number?,
	scaling: number?,
	max: number?,
	shields: number?,
	shieldScaling: number?,
	boss: boolean?,
}

-- At most `count` in any `ticks`.
export type Rate = { count: number, ticks: number }

export type TowerConfig = {
	-- Ticks between waves, and before the first.
	waveSpacing: number,
	firstWave: number,
	waves: { Group },

	core: string,
	loadout: { { item: string, amount: number } },
	planet: string,
	-- What an enemy takes from the core on reaching it, for each unit of its size (UnitType.hitSize).
	coreDamage: number,

	-- The path's floor, which nothing can be built on, and how many tiles it reaches to each side of its middle line.
	pathFloor: string,
	pathReach: number,
	-- The rock along both sides of the path and around its start, one tile wide: nothing can be built on it, and who walks stays on his side of
	-- it. It ends before the core. "air" for none.
	pathWall: string,
	-- Whether the path ends at the core's edge, so that the core's other three sides are free to build at. Else its floor
	-- goes on around the core. The enemies stop before that edge either way.
	coreSides: boolean,
	wall: string,
	-- An enemy walks to a point this far ahead of it on the path, in world units. One that gets less than stuckDistance
	-- further along in stuckTicks is put on the path where it is.
	lookAhead: number,
	stuckDistance: number,
	stuckTicks: number,

	-- How many blocks one player may begin to place, and to take down.
	placeRate: Rate,
	breakRate: Rate,
	-- How long a vote to deconstruct another's block is open, in ticks. It passes with more than half of the players.
	voteTicks: number,
}

local TowerConfig = {}

local defaults: TowerConfig = {
	waveSpacing = 45 * 60,
	firstWave = 90 * 60,
	waves = {
		{ unit = "dagger", begin = 0, last = 12, amount = 4, scaling = 1, max = 14 },
		{ unit = "crawler", begin = 3, spacing = 3, amount = 8, scaling = 0.5, max = 30, shieldScaling = 4 },
		{ unit = "mace", begin = 6, last = 30, spacing = 2, amount = 2, scaling = 1, max = 12, shieldScaling = 10 },
		{ unit = "atrax", begin = 9, spacing = 3, amount = 2, scaling = 1, max = 12, shieldScaling = 10 },
		{ unit = "dagger", begin = 13, amount = 10, scaling = 1, max = 30, shields = 40, shieldScaling = 15 },
		{ unit = "fortress", begin = 14, spacing = 2, amount = 2, scaling = 1, max = 16, shieldScaling = 20 },
		{ unit = "spiroct", begin = 21, spacing = 3, amount = 2, scaling = 1, max = 10, shieldScaling = 25 },
		{
			unit = "scepter",
			begin = 24,
			spacing = 5,
			amount = 1,
			scaling = 1,
			max = 8,
			shieldScaling = 40,
			boss = true,
		},
		{ unit = "arkyid", begin = 34, spacing = 5, amount = 1, scaling = 1, max = 6, shieldScaling = 60, boss = true },
		{ unit = "reign", begin = 44, spacing = 5, amount = 1, scaling = 1, max = 6, shieldScaling = 100, boss = true },
	},

	core = "core-foundation",
	loadout = {
		{ item = "copper", amount = 1500 },
		{ item = "lead", amount = 1000 },
		{ item = "graphite", amount = 300 },
		{ item = "silicon", amount = 200 },
	},
	planet = "serpulo",
	coreDamage = 10,

	pathFloor = "metal-floor",
	pathReach = 2,
	pathWall = "dark-metal",
	coreSides = false,
	wall = "stone-wall",
	lookAhead = 24,
	stuckDistance = 8,
	stuckTicks = 5 * 60,

	placeRate = { count = 60, ticks = 10 * 60 },
	breakRate = { count = 20, ticks = 10 * 60 },
	voteTicks = 30 * 60,
}

-- The defaults with some fields changed. A field that isn't one errors.
function TowerConfig.with(changes: { [string]: any }?): TowerConfig
	local config: any = table.clone(defaults)
	for field, value in (changes or {}) :: { [string]: any } do
		if config[field] == nil then
			error(`TowerConfig: no field "{field}"`, 2)
		end
		config[field] = value
	end
	return table.freeze(config)
end

return table.freeze(TowerConfig)
