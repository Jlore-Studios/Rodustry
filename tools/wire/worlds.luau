--!strict
-- Rodustry: original file (GPL-3.0).
-- The worlds that tools/wire measures, each with players whose clients are served as the demo place's are (deltas):
-- base     what one or two players have after an hour: 100 by 100 tiles, one base, 20 units, 2 players
-- sector   sector 27 of Serpulo, the largest base there is, with 2 players
-- fight    the bench's large map of Serpulo: sixteen bases, 316 units that attack and hold, 4 players
-- hex      the bench's round of Hex PvP, with 8 players
-- hex16    the same with 16
-- large    a base of 2,000 buildings: eight of base's side by side, one team, 160 units, 2 players
-- tower    Tower Defense at wave 40, 8 players (bench/scenarios/tower40)
-- units300 a fight of 300 units (bench/crowd), 6 players
-- units600 a fight of 600, 12 players
-- show     the world behind a menu (bench/scenarios/show): two who watch all of it, each looking at one of its battles
-- watch    hex, and one more who only watches, following its first player: that one is measured
-- measured is the player to print, the middle one if nil. players are those who came without bench/players.
export type World = { world: any, act: (tick: number) -> (), stop: () -> (), measured: string?, players: { string }? }
type Load = (path: string) -> any

local process = require("@lune/process") :: any

local worlds = {}

worlds.NAMES = { "base", "large", "sector", "fight", "hex", "hex16", "tower", "units300", "units600", "show", "watch" }

local function bots(load: Load, world: any, count: number, x: number, y: number, team: string?): (number) -> ()
	local players = load("bench/players")
	local all = {}
	for i = 1, count do
		local id = `player {i}`
		players.join(world, id, team)
		local plans = {}
		for k = 0, 9 do
			table.insert(plans, { block = "copper-wall", x = x + 24 + i, y = y - 10 + k * 2 })
		end
		table.insert(all, { id = id, x = (x + i * 4) * 8, y = y * 8, plans = plans, shoots = true })
	end
	return function(tick: number)
		players.act(world, all, tick)
	end
end

-- A base, or `across` by `down` of them side by side, with 20 units each.
local function small(load: Load, across: number, down: number): World
	local base, Vars = load("bench/base"), load("src/core/Vars")
	local width, height = 100 * across, 100 * down
	local canvas = load("bench/Canvas").new(width, height)
	local rand = load("src/core/arc/math/Rand").new(7)
	local ground = { { x = 0, y = 0, x2 = width - 1, y2 = height - 1, floor = "stone" } }
	local team = "sharded"
	local places = {}
	for row = 0, down - 1 do
		for column = 0, across - 1 do
			table.insert(places, { x = 50 + column * 100, y = 50 + row * 100 })
		end
	end
	for _, place in places do
		local x, y = place.x, place.y
		canvas:put(team, "core-shard", x - 1, y - 1, 0, base.stock({ copper = 2000, lead = 2000, silicon = 1000 }))
		base.ring(canvas, team, x, y, 22, { "duo", "hail", "lancer", "wave" }, rand)
		for rotation = 0, 3 do
			base.mine(canvas, team, x, y, rotation, 2, 14, function(ax: number, ay: number, bx: number, by: number)
				table.insert(
					ground,
					{ x = ax, y = ay, x2 = bx, y2 = by, overlay = "ore-copper", floor = "stone" } :: any
				)
			end)
		end
		base.power(canvas, team, x + 4, y + 4, 12)
		base.belts(canvas, team, x - 16, y + 4, 12, 8)
		base.smelters(canvas, team, x - 15, y - 16, 4, false)
	end
	local world = load("src/api").createWorld({
		map = { width = width, height = height, ground = ground, blocks = canvas.blocks },
		rules = { canGameOver = false },
		planets = { "serpulo" },
		seed = 7,
	})
	canvas:finish()
	for _, place in places do
		for i = 1, 20 do
			local kind = Vars.content:unit(({ "mono", "poly", "dagger", "nova" })[i % 4 + 1])
			kind:spawn(base.teamOf(team), (place.x - 10 + i) * 8, (place.y - 26) * 8)
		end
	end
	local act = bots(load, world, 2, places[1].x, places[1].y, team)
	return {
		world = world,
		act = act,
		stop = function()
			world:close()
		end,
	}
end

local function bench(load: Load, name: string, among: number?): World
	local scenario = load(`bench/scenarios/{name}`)
	local world = scenario.start(scenario.seed, among)
	return {
		world = world,
		act = function(tick)
			scenario.act(world, tick)
		end,
		stop = function()
			scenario.stop(world)
		end,
	}
end

local function sector(load: Load): World
	local host = load("tests/hostcampaign")
	load("src/api").useFiles(host.read)
	load("tools/bases/landing").open(load("src/core/ui/dialogs/PlanetDialog"))
	local world = host.create({ campaign = { sector = { planet = "serpulo", id = 27 } } })
	local core = host.core()
	local act = bots(load, world, 2, core.tile.x, core.tile.y)
	return {
		world = world,
		act = act,
		stop = function()
			world:close()
		end,
	}
end

-- A fight of so many units, which bench/crowd takes from the environment as it is loaded.
local function crowd(load: Load, units: number): World
	process.env.UNITS = tostring(units)
	local scenario = load("bench/crowd")
	local world = scenario.start(scenario.seed)
	return {
		world = world,
		act = function(tick)
			scenario.act(world, tick)
		end,
		stop = function()
			scenario.stop(world)
		end,
	}
end

-- The bench lets its players in by itself and drops what they are sent. Here they come as the others do, and what they are sent is theirs.
local function tower(load: Load): World
	local scenario = load("bench/scenarios/tower40")
	local Api, players = load("src/api"), load("bench/players")
	local world: any
	-- The world as the scenario is to see it.
	local seen = setmetatable({
		join = function(_: any, options: any): boolean
			players.join(world, options.id)
			return true
		end,
		packets = function(): { any }
			return {}
		end,
		apply = function(_: any, id: string, intent: any): (boolean, string?)
			if intent.type == "connectConfirm" then
				-- players.join has said it
				return true
			end
			return world:apply(id, intent)
		end,
		step = function(_: any, ...: any)
			world:step(...)
		end,
	}, {})
	local create = Api.createWorld
	local made = table.clone(Api)
	made.createWorld = function(options: any): any
		world = create(options)
		return seen
	end
	local _ = made
	return {
		world = world,
		act = function(tick)
			scenario.act(seen, tick)
		end,
		stop = function()
			scenario.stop(world)
		end,
	}
end

-- A fight of so many units, which bench/crowd takes from the environment as it is loaded.
local function crowd(load: Load, units: number): World
	process.env.UNITS = tostring(units)
	local scenario = load("bench/crowd")
	local world = scenario.start(scenario.seed)
	return {
		world = world,
		act = function(tick)
			scenario.act(world, tick)
		end,
		stop = function()
			scenario.stop(world)
		end,
	}
end

-- The bench lets its players in by itself, and drops what they are sent. From here on they get it.
local function tower(load: Load): World
	local scenario = load("bench/scenarios/tower40")
	local world = scenario.start(scenario.seed)
	local seen = {
		apply = function(_: any, id: string, intent: any): any
			return world:apply(id, intent)
		end,
		packets = function(): { any }
			return {}
		end,
	}
	local ids = {}
	for _, player in world:players() do
		table.insert(ids, player.id)
	end
	return {
		world = world,
		act = function(tick)
			scenario.act(seen, tick)
		end,
		stop = function()
			scenario.stop(world)
		end,
		players = ids,
	}
end

-- One who only watches says where they look, as every client.
local function looks(world: any, id: string, x: number, y: number, width: number, height: number)
	assert(world:apply(id, {
		type = "clientSnapshot",
		x = x * 8,
		y = y * 8,
		viewX = x * 8,
		viewY = y * 8,
		viewWidth = width * 8,
		viewHeight = height * 8,
	}))
end

local function show(load: Load): World
	local it = bench(load, "show")
	local ids = {}
	for i, view in it.world:views() do
		if i > 2 then
			break
		end
		local id = `looks at {view.name}`
		load("bench/players").join(it.world, id, nil, { everything = true })
		looks(it.world, id, view.x, view.y, view.width, view.height)
		table.insert(ids, id)
	end
	it.measured = ids[1]
	return it
end

local function watch(load: Load): World
	local it = bench(load, "hex", 8)
	local act = it.act
	load("bench/players").join(it.world, "watcher", nil, { player = "player 1" })
	it.act = function(tick)
		act(tick)
		if tick % 4 == 0 then
			local one = it.world:players()[1]
			looks(it.world, "watcher", one.x / 8, one.y / 8, 88, 50)
		end
	end
	it.measured = "watcher"
	return it
end

-- Makes the world. Its players join as they are, by bench/players, which has to have them served already (Wire).
function worlds.make(load: Load, name: string): World
	if name == "base" then
		return small(load, 1, 1)
	elseif name == "large" then
		return small(load, 4, 2)
	elseif name == "sector" then
		return sector(load)
	elseif name == "fight" then
		return bench(load, "serpulo")
	elseif name == "hex" then
		return bench(load, "hex", 8)
	elseif name == "hex16" then
		return bench(load, "hex", 16)
	elseif name == "tower" then
		return tower(load)
	elseif name == "units300" then
		return crowd(load, 300)
	elseif name == "units600" then
		return crowd(load, 600)
	elseif name == "show" then
		return show(load)
	elseif name == "watch" then
		return watch(load)
	end
	return error(`no world is called {name}: {table.concat(worlds.NAMES, ", ")}`, 0)
end

return table.freeze(worlds)
