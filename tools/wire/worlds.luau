--!strict
-- Rodustry: original file (GPL-3.0).
-- The worlds that tools/wire measures, each with players whose clients are served as the demo place's are (deltas):
-- base     what one or two players have after an hour: 100 by 100 tiles, one base, 20 units, 2 players
-- sector   sector 27 of Serpulo, the largest base there is, with 2 players
-- fight    the bench's large map of Serpulo: sixteen bases, 316 units that attack and hold, 4 players
-- hex      the bench's round of Hex PvP, with 8 players
export type World = { world: any, act: (tick: number) -> (), stop: () -> () }
type Load = (path: string) -> any

local worlds = {}

worlds.NAMES = { "base", "sector", "fight", "hex" }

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

local function small(load: Load): World
	local base, Vars = load("bench/base"), load("src/core/Vars")
	local canvas = load("bench/Canvas").new(100, 100)
	local rand = load("src/core/arc/math/Rand").new(7)
	local ground = { { x = 0, y = 0, x2 = 99, y2 = 99, floor = "stone" } }
	local team, x, y = "sharded", 50, 50
	canvas:put(team, "core-shard", x - 1, y - 1, 0, base.stock({ copper = 2000, lead = 2000, silicon = 1000 }))
	base.ring(canvas, team, x, y, 22, { "duo", "hail", "lancer", "wave" }, rand)
	for rotation = 0, 3 do
		base.mine(canvas, team, x, y, rotation, 2, 14, function(ax: number, ay: number, bx: number, by: number)
			table.insert(ground, { x = ax, y = ay, x2 = bx, y2 = by, overlay = "ore-copper", floor = "stone" } :: any)
		end)
	end
	base.power(canvas, team, x + 4, y + 4, 12)
	base.belts(canvas, team, x - 16, y + 4, 12, 8)
	base.smelters(canvas, team, x - 15, y - 16, 4, false)
	local world = load("src/api").createWorld({
		map = { width = 100, height = 100, ground = ground, blocks = canvas.blocks },
		rules = { canGameOver = false },
		planets = { "serpulo" },
		seed = 7,
	})
	canvas:finish()
	for i = 1, 20 do
		local kind = Vars.content:unit(({ "mono", "poly", "dagger", "nova" })[i % 4 + 1])
		kind:spawn(base.teamOf(team), (x - 10 + i) * 8, (y - 26) * 8)
	end
	local act = bots(load, world, 2, x, y, team)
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

-- Makes the world. Its players join as they are, by bench/players, which has to have them served already (Wire).
function worlds.make(load: Load, name: string): World
	if name == "base" then
		return small(load)
	elseif name == "sector" then
		return sector(load)
	elseif name == "fight" then
		return bench(load, "serpulo")
	elseif name == "hex" then
		return bench(load, "hex", 8)
	end
	return error(`no world is called {name}: {table.concat(worlds.NAMES, ", ")}`, 0)
end

return table.freeze(worlds)
