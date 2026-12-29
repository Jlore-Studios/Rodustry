--!strict
-- Rodustry: original file (GPL-3.0).
-- What the mode "show" shows (Show): stretches of ground with a base on each, and who comes at it. Positions are tiles from a
-- scene's middle. Every gun has what it needs as a player's would: belts from a core or from drills, and lines of power.

-- A block of a scene, in the order that a player would place them. `config` names an item or a unit: "item:graphite". A gun is `loaded` with what
-- its belt brings as the show begins: the last of a long line would wait for minutes.
export type Placed = {
	block: string,
	x: number,
	y: number,
	rotation: number,
	config: string?,
	loaded: string?,
	team: string,
}

-- Round patches: an "ore" on the ground, a "floor", or a "wall".
export type Patch = { kind: string, block: string, x: number, y: number, radius: number }

-- Who comes: so many of each unit, every so many ticks from the first on, at the places in turn. They go for the nearest core of another team,
-- or with `walks` along the scene's path. No more come while `most` of this attack live.
export type Attack = {
	team: string,
	every: number,
	first: number,
	units: { { unit: string, count: number } },
	from: { { number } },
	walks: boolean?,
	most: number,
}

export type Scene = {
	name: string,
	-- Where the camera is, and how many tiles are to be seen from left to right and from top to bottom, at least.
	view: { x: number, y: number, width: number, height: number },
	floors: { string },
	wall: string,
	patches: { Patch },
	-- For enemies that walk: the path's corners.
	path: { { number } }?,
	blocks: { Placed },
	-- Units that are there from the start, and come again if they are lost.
	crew: { { unit: string, team: string, x: number, y: number } },
	attacks: { Attack },
}

local OWN = "sharded"
local ENEMY = "crux"

-- How large the blocks are that the designs below place beside a belt.
local SIZES: { [string]: number } = {
	duo = 1,
	hail = 1,
	arc = 1,
	mender = 1,
	battery = 1,
	["combustion-generator"] = 1,
	lancer = 2,
	salvo = 2,
	wave = 2,
	ripple = 3,
	cyclone = 3,
	spectre = 4,
}

-- `brings` is what the belts of the guns that come next bring.
type Design = { blocks: { Placed }, team: string, brings: string }

local function put(d: Design, block: string, x: number, y: number, rotation: number?, config: string?): Placed
	local placed: Placed = {
		block = block,
		x = x,
		y = y,
		rotation = rotation or 0,
		config = config,
		loaded = nil,
		team = d.team,
	}
	table.insert(d.blocks, placed)
	return placed
end

-- A straight belt from one tile to another, both of them included.
local function belt(d: Design, x: number, y: number, x2: number, y2: number, block: string?)
	local dx, dy = math.sign(x2 - x), math.sign(y2 - y)
	local rotation = if dx > 0 then 0 elseif dy > 0 then 1 elseif dx < 0 then 2 else 3
	for i = 0, math.max(math.abs(x2 - x), math.abs(y2 - y)) do
		put(d, block or "titanium-conveyor", x + dx * i, y + dy * i, rotation)
	end
end

-- Puts a block so that it touches a tile on one side of it: 0 right, 1 above, 2 left, 3 below.
local function beside(d: Design, block: string, x: number, y: number, side: number)
	local size = SIZES[block] or 1
	-- How far a block reaches from its own tile: down and left, and up and right.
	local low, high = (size - 1) // 2, size // 2
	local placed: Placed
	if side == 0 then
		placed = put(d, block, x + 1 + low, y)
	elseif side == 1 then
		placed = put(d, block, x, y + 1 + low)
	elseif side == 2 then
		placed = put(d, block, x - 1 - high, y)
	else
		placed = put(d, block, x, y - 1 - high)
	end
	placed.loaded = d.brings
end

-- A line of routers three tiles apart, from a router that is there, with a gun on each side of every one: `one` above or right of the
-- line, `other` below or left of it. "" leaves a side free.
local function line(d: Design, x: number, y: number, dx: number, dy: number, one: { string }, other: { string })
	for i = 1, math.max(#one, #other) do
		local atX, atY = x + dx * 3 * i, y + dy * 3 * i
		belt(d, atX - dx * 2, atY - dy * 2, atX - dx, atY - dy)
		put(d, "router", atX, atY)
		local first, second = if dx ~= 0 then 1 else 0, if dx ~= 0 then 3 else 2
		if (one[i] or "") ~= "" then
			beside(d, one[i], atX, atY, first)
		end
		if (other[i] or "") ~= "" then
			beside(d, other[i], atX, atY, second)
		end
	end
end

-- Generators along a belt with coal, and batteries between them, which join them all. x, y is the belt's first tile.
local function generators(d: Design, x: number, y: number, dx: number, dy: number, count: number)
	belt(d, x, y, x, y)
	-- One tile has no direction of its own.
	d.blocks[#d.blocks].rotation = if dx > 0 then 0 elseif dy > 0 then 1 elseif dx < 0 then 2 else 3
	for i = 1, count do
		local atX, atY = x + dx * (2 * i - 1), y + dy * (2 * i - 1)
		put(d, "router", atX, atY)
		put(d, "combustion-generator", atX + dy, atY + dx)
		put(d, "combustion-generator", atX - dy, atY - dx)
		if i < count then
			put(
				d,
				"titanium-conveyor",
				atX + dx,
				atY + dy,
				if dx > 0 then 0 elseif dy > 0 then 1 elseif dx < 0 then 2 else 3
			)
			put(d, "battery", atX + dx + dy, atY + dy + dx)
			put(d, "battery", atX + dx - dy, atY + dy - dx)
		else
			put(d, "combustion-generator", atX + dx, atY + dy)
		end
	end
end

local function walls(d: Design, x: number, y: number, x2: number, y2: number, block: string)
	for atX = x, x2, 2 do
		for atY = y, y2, 2 do
			put(d, block, atX, atY)
		end
	end
end

local function ore(name: string, x: number, y: number, radius: number): Patch
	return { kind = "ore", block = `ore-{name}`, x = x, y = y, radius = radius }
end

local function floor(name: string, x: number, y: number, radius: number): Patch
	return { kind = "floor", block = name, x = x, y = y, radius = radius }
end

local function rock(name: string, x: number, y: number, radius: number): Patch
	return { kind = "wall", block = name, x = x, y = y, radius = radius }
end

--#region the campaign: two outposts side by side, with their drills, a factory, and a front that raiders come at from the north

local function campaign(): Scene
	local d: Design = { blocks = {}, team = OWN, brings = "graphite" }
	-- West. Graphite goes from the core up to the front.
	put(d, "core-shard", -24, -9)
	put(d, "unloader", -24, -7, 0, "item:graphite")
	belt(d, -24, -6, -24, 1)
	put(d, "router", -24, 2)
	put(d, "duo", -24, 3)
	line(d, -24, 2, -1, 0, { "salvo", "duo", "duo", "salvo" }, { "hail", "ripple", "hail", "hail" })
	line(d, -24, 2, 1, 0, { "duo", "salvo", "duo", "duo" }, { "hail", "ripple", "hail", "hail" })
	-- Copper from the west and lead from the south.
	belt(d, -38, -9, -26, -9, "conveyor")
	for x = -38, -32, 2 do
		put(d, "mechanical-drill", x, -8)
		put(d, "mechanical-drill", x, -11)
	end
	belt(d, -24, -20, -24, -11, "conveyor")
	for y = -20, -16, 2 do
		put(d, "mechanical-drill", -26, y)
		put(d, "mechanical-drill", -23, y)
	end
	put(d, "unloader", -22, -9, 0, "item:coal")
	generators(d, -21, -9, 1, 0, 4)
	-- East.
	put(d, "core-shard", 24, -9)
	put(d, "unloader", 24, -7, 0, "item:graphite")
	belt(d, 24, -6, 24, 1)
	put(d, "router", 24, 2)
	put(d, "duo", 24, 3)
	line(d, 24, 2, -1, 0, { "salvo", "duo", "duo", "duo" }, { "hail", "hail", "ripple", "hail" })
	line(d, 24, 2, 1, 0, { "duo", "duo", "salvo", "duo" }, { "hail", "ripple", "hail", "hail" })
	belt(d, 38, -9, 26, -9, "conveyor")
	for x = 31, 37, 2 do
		put(d, "pneumatic-drill", x, -8)
		put(d, "pneumatic-drill", x, -11)
	end
	put(d, "unloader", 22, -9, 0, "item:coal")
	generators(d, 21, -9, -1, 0, 4)
	-- The factory takes its silicon and lead right from the core.
	put(d, "unloader", 23, -11, 0, "item:silicon")
	put(d, "unloader", 25, -11, 0, "item:lead")
	put(d, "ground-factory", 24, -13, 3, "unit:dagger")
	-- What stands before the guns, and mends.
	walls(d, -39, 9, -11, 9, "titanium-wall-large")
	walls(d, 11, 9, 39, 9, "titanium-wall-large")
	for _, x in { -33, -21, -15, 15, 21, 33 } do
		put(d, "mender", x, 6)
	end
	for _, x in { -30, -18, 18, 30 } do
		put(d, "lancer", x, 6)
	end
	for _, x in { -27, -16, 16, 27 } do
		put(d, "power-node-large", x, -4)
	end
	return {
		name = "campaign",
		view = { x = 0, y = -1, width = 74, height = 38 },
		floors = { "stone", "craters", "sand-floor", "darksand", "stone" },
		wall = "stone-wall",
		patches = {
			ore("copper", -35, -9, 5),
			ore("lead", -24, -18, 5),
			ore("titanium", 34, -9, 5),
			ore("scrap", -44, 14, 4),
			ore("coal", 43, -20, 4),
			ore("copper", 6, 16, 4),
			floor("sand-floor", 10, -20, 5),
			rock("stone-wall", 0, 5, 3),
			rock("stone-wall", -3, -20, 4),
			rock("stone-wall", 47, 6, 4),
			rock("stone-wall", -47, 2, 4),
		},
		blocks = d.blocks,
		crew = {
			{ unit = "poly", team = OWN, x = -28, y = -5 },
			{ unit = "poly", team = OWN, x = 28, y = -5 },
			{ unit = "mono", team = OWN, x = -22, y = -6 },
			{ unit = "mono", team = OWN, x = 22, y = -6 },
			{ unit = "mono", team = OWN, x = -26, y = -6 },
		},
		attacks = {
			{
				team = ENEMY,
				every = 420,
				first = 60,
				units = { { unit = "dagger", count = 5 }, { unit = "mace", count = 1 } },
				from = { { -30, 26 }, { 28, 26 }, { -18, 26 }, { 34, 26 }, { 16, 26 } },
				most = 34,
			},
			{
				team = ENEMY,
				every = 700,
				first = 300,
				units = { { unit = "flare", count = 6 } },
				from = { { -46, 26 }, { 46, 26 } },
				most = 12,
			},
			{
				team = ENEMY,
				every = 1500,
				first = 900,
				units = { { unit = "fortress", count = 2 }, { unit = "mace", count = 3 } },
				from = { { 26, 26 }, { -26, 26 } },
				most = 10,
			},
		},
	}
end

--#endregion
--#region survival: a fortress with a front on each side, and large waves from both

local function survival(): Scene
	local d: Design = { blocks = {}, team = OWN, brings = "graphite" }
	put(d, "core-foundation", 0, 0)
	for _, side in { 1, -1 } do
		-- The core's own tiles are from -1 to 2.
		local from = if side > 0 then 3 else -2
		put(d, "unloader", from, 0, 0, "item:graphite")
		belt(d, from + side, 0, 17 * side, 0)
		put(d, "router", 18 * side, 0)
		local outer, inner = { "salvo", "ripple", "salvo", "ripple" }, { "duo", "hail", "duo", "hail" }
		for _, dy in { 1, -1 } do
			line(d, 18 * side, 0, 0, dy, if side > 0 then outer else inner, if side > 0 then inner else outer)
		end
		if side > 0 then
			beside(d, "spectre", 18, 0, 0)
		else
			beside(d, "ripple", -18, 0, 2)
		end
		walls(d, if side > 0 then 28 else -29, -14, if side > 0 then 28 else -29, 14, "thorium-wall-large")
		for _, y in { -11, -5, 4, 10 } do
			put(d, "lancer", if side > 0 then 24 else -25, y)
		end
		for _, y in { -8, -2, 7, 13 } do
			put(d, "mender", 25 * side, y)
		end
		put(d, "force-projector", 12 * side, 8 * side)
		put(d, "power-node-large", if side > 0 then 13 else -14, 3)
		put(d, "power-node-large", if side > 0 then 22 else -23, 9)
		put(d, "power-node-large", if side > 0 then 22 else -23, -8)
	end
	-- Coal goes up and down between the shields.
	put(d, "unloader", 0, 3, 0, "item:coal")
	generators(d, 0, 4, 0, 1, 8)
	put(d, "unloader", 0, -2, 0, "item:coal")
	generators(d, 0, -3, 0, -1, 8)
	put(d, "power-node-large", 4, 9)
	put(d, "power-node-large", -5, 9)
	put(d, "power-node-large", 4, -9)
	put(d, "power-node-large", -5, -9)
	return {
		name = "survival",
		view = { x = 0, y = 0, width = 84, height = 42 },
		floors = { "darksand", "basalt", "dacite", "darksand" },
		wall = "dacite-wall",
		patches = {
			ore("titanium", -44, -18, 4),
			ore("thorium", 44, 18, 4),
			ore("scrap", 40, -20, 4),
			floor("shallow-water", -38, 20, 5),
			rock("dacite-wall", 0, 24, 5),
			rock("dacite-wall", 0, -24, 5),
			rock("dune-wall", 16, 22, 3),
			rock("dune-wall", -17, -22, 3),
		},
		blocks = d.blocks,
		crew = {
			{ unit = "mega", team = OWN, x = -8, y = 4 },
			{ unit = "poly", team = OWN, x = 8, y = -4 },
			{ unit = "poly", team = OWN, x = -8, y = -4 },
		},
		attacks = {
			{
				team = ENEMY,
				every = 300,
				first = 30,
				units = {
					{ unit = "dagger", count = 4 },
					{ unit = "mace", count = 3 },
					{ unit = "fortress", count = 1 },
				},
				from = { { 50, 4 }, { -50, -4 }, { 50, -14 }, { -50, 12 }, { 50, 14 }, { -50, -14 } },
				most = 44,
			},
			{
				team = ENEMY,
				every = 900,
				first = 400,
				units = { { unit = "horizon", count = 6 }, { unit = "zenith", count = 1 } },
				from = { { 52, 20 }, { -52, -20 } },
				most = 12,
			},
			{
				team = ENEMY,
				every = 2700,
				first = 1500,
				units = { { unit = "scepter", count = 1 }, { unit = "quasar", count = 2 } },
				from = { { 50, 0 }, { -50, 0 } },
				most = 5,
			},
		},
	}
end

--#endregion
--#region hex: two players' hexes, and what their factories send at each other

-- A fort round a core, turned the same way for everyone.
local function fort(blocks: { Placed }, x: number, team: string)
	local d: Design = { blocks = {}, team = team, brings = "graphite" }
	put(d, "core-shard", 0, 0)
	for _, side in { 1, -1 } do
		put(d, "unloader", 2 * side, 0, 0, "item:graphite")
		belt(d, 3 * side, 0, 6 * side, 0)
		put(d, "router", 7 * side, 0)
		local outer, inner = { "ripple", "duo" }, { "hail", "duo" }
		for _, dy in { 1, -1 } do
			line(d, 7 * side, 0, 0, dy, if side > 0 then outer else inner, if side > 0 then inner else outer)
		end
		beside(d, "salvo", 7 * side, 0, if side > 0 then 0 else 2)
		walls(d, if side > 0 then 12 else -13, -8, if side > 0 then 12 else -13, 8, "titanium-wall-large")
	end
	put(d, "unloader", 0, 2, 0, "item:coal")
	generators(d, 0, 3, 0, 1, 4)
	put(d, "force-projector", 4, 6)
	put(d, "lancer", -5, 9)
	put(d, "lancer", 4, 9)
	put(d, "lancer", -5, 4)
	put(d, "unloader", -1, -2, 0, "item:silicon")
	put(d, "unloader", 1, -2, 0, "item:lead")
	put(d, "ground-factory", 0, -4, 3, "unit:dagger")
	-- Copper from below, past the factory.
	belt(d, -3, -15, -3, -2, "conveyor")
	belt(d, -3, -1, -2, -1, "conveyor")
	for y = -15, -11, 2 do
		put(d, "pneumatic-drill", -5, y)
		put(d, "pneumatic-drill", -2, y)
	end
	put(d, "lancer", 4, -9)
	put(d, "mender", 3, -4)
	put(d, "mender", 3, 3)
	put(d, "mender", -3, 3)
	put(d, "power-node-large", -5, 6)
	put(d, "power-node-large", 4, -7)
	for _, one in d.blocks do
		one.x += x
		table.insert(blocks, one)
	end
end

local function hex(): Scene
	local blocks: { Placed } = {}
	fort(blocks, -27, "blue")
	fort(blocks, 27, "green")
	local function squad(team: string, first: number, from: { { number } }): Attack
		return {
			team = team,
			every = 840,
			first = first,
			units = {
				{ unit = "dagger", count = 7 },
				{ unit = "mace", count = 3 },
				{ unit = "fortress", count = 1 },
				{ unit = "nova", count = 2 },
			},
			from = from,
			most = 30,
		}
	end
	return {
		name = "hex",
		view = { x = 0, y = -1, width = 80, height = 40 },
		floors = { "stone", "craters", "basalt", "dacite" },
		wall = "stone-wall",
		patches = {
			ore("copper", -30, -13, 5),
			ore("copper", 24, -13, 5),
			ore("lead", -40, 12, 4),
			ore("titanium", 40, 12, 4),
			ore("thorium", 0, 20, 3),
			floor("sand-floor", 42, -14, 4),
			floor("shallow-water", -43, -14, 4),
			-- The wall between the two hexes, with openings north, south and in its middle.
			rock("stone-wall", 0, 10, 3),
			rock("stone-wall", 0, -10, 3),
			rock("stone-wall", 0, 28, 5),
			rock("stone-wall", 0, -28, 5),
		},
		blocks = blocks,
		crew = {
			{ unit = "mono", team = "blue", x = -30, y = -7 },
			{ unit = "mono", team = "green", x = 30, y = -7 },
		},
		attacks = {
			squad("blue", 60, { { -16, 15 }, { -16, -16 }, { -15, 12 } }),
			squad("green", 480, { { 16, -16 }, { 16, 15 }, { 15, -13 } }),
			{
				team = "blue",
				every = 1700,
				first = 700,
				units = { { unit = "flare", count = 5 }, { unit = "horizon", count = 3 } },
				from = { { -34, 14 } },
				most = 10,
			},
			{
				team = "green",
				every = 1700,
				first = 1500,
				units = { { unit = "flare", count = 5 }, { unit = "horizon", count = 3 } },
				from = { { 34, 14 } },
				most = 10,
			},
		},
	}
end

--#endregion
--#region Tower Defense: a path from one side to the other and back, walls along it, and towers between its turns

local function towers(): Scene
	local d: Design = { blocks = {}, team = OWN, brings = "graphite" }
	put(d, "core-shard", 38, -13)
	-- Between the lower two runs: graphite from the core, all along.
	put(d, "unloader", 38, -11, 0, "item:graphite")
	belt(d, 38, -10, 38, -7)
	belt(d, 38, -6, 33, -6)
	put(d, "router", 32, -6)
	line(d, 32, -6, -1, 0, {
		"ripple",
		"",
		"salvo",
		"hail",
		"",
		"duo",
		"ripple",
		"",
		"duo",
		"salvo",
		"",
		"hail",
		"ripple",
		"",
		"duo",
		"salvo",
		"",
		"ripple",
		"hail",
		"salvo",
	}, {
		"duo",
		"hail",
		"",
		"duo",
		"ripple",
		"",
		"duo",
		"salvo",
		"",
		"ripple",
		"duo",
		"",
		"hail",
		"duo",
		"salvo",
		"",
		"ripple",
		"",
		"duo",
		"hail",
	})
	-- Between the upper two: copper, right from the drills in the west.
	d.brings = "copper"
	belt(d, -47, 6, -31, 6, "conveyor")
	for x = -47, -41, 2 do
		put(d, "pneumatic-drill", x, 7)
		put(d, "pneumatic-drill", x, 4)
	end
	put(d, "router", -30, 6)
	line(d, -30, 6, 1, 0, {
		"duo",
		"salvo",
		"",
		"duo",
		"duo",
		"",
		"salvo",
		"",
		"duo",
		"",
		"duo",
		"salvo",
		"",
		"duo",
		"",
		"salvo",
		"duo",
		"",
		"duo",
	}, {
		"duo",
		"",
		"duo",
		"salvo",
		"",
		"duo",
		"",
		"duo",
		"salvo",
		"",
		"duo",
		"",
		"duo",
		"",
		"salvo",
		"duo",
		"",
		"duo",
		"duo",
	})
	-- Coal from the core for the lancers.
	put(d, "unloader", 40, -13, 0, "item:coal")
	generators(d, 41, -13, 1, 0, 5)
	put(d, "unloader", 38, -15, 0, "item:coal")
	generators(d, 38, -16, 0, -1, 4)
	for _, x in { -24, -12, 0, 12, 24 } do
		put(d, "lancer", x, 9)
	end
	put(d, "power-node-large", 41, -9)
	put(d, "power-node-large", 36, 3)
	put(d, "power-node-large", 22, 3)
	put(d, "power-node-large", 11, 3)
	put(d, "power-node-large", 0, 3)
	put(d, "power-node-large", -14, 3)
	put(d, "power-node-large", -26, 3)
	return {
		name = "towers",
		view = { x = 0, y = 0, width = 80, height = 40 },
		floors = { "grass", "stone", "grass", "dirt" },
		wall = "stone-wall",
		patches = {
			ore("copper", -44, 6, 5),
			ore("lead", 46, 6, 4),
			ore("titanium", -44, -20, 4),
			floor("sand-floor", 44, -22, 5),
			rock("pine", 0, 24, 3),
			rock("stone-wall", -20, 22, 4),
			rock("stone-wall", 20, -24, 4),
		},
		path = { { -52, 14 }, { 33, 14 }, { 33, 0 }, { -33, 0 }, { -33, -13 }, { 38, -13 } },
		blocks = d.blocks,
		crew = {},
		attacks = {
			{
				team = ENEMY,
				every = 240,
				first = 0,
				units = { { unit = "dagger", count = 4 } },
				from = { { -52, 14 } },
				walks = true,
				most = 40,
			},
			{
				team = ENEMY,
				every = 700,
				first = 200,
				units = { { unit = "mace", count = 4 }, { unit = "crawler", count = 6 } },
				from = { { -52, 14 } },
				walks = true,
				most = 24,
			},
			{
				team = ENEMY,
				every = 1300,
				first = 600,
				units = { { unit = "fortress", count = 3 }, { unit = "atrax", count = 2 } },
				from = { { -52, 14 } },
				walks = true,
				most = 12,
			},
		},
	}
end

--#endregion

return table.freeze({ campaign(), survival(), hex(), towers() })
