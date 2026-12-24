--!strict
-- Rodustry: original file (GPL-3.0).
-- The same fight at one size after another, and how each part of a tick or a frame grows with it (docs/lanes/crowds.md):
--
--   lune run tools/crowds                          a server's ticks with 100, 300, 500 and 800 units. A minute
--   lune run tools/crowds --by function            the same by function: which grow faster than the crowd
--   lune run tools/crowds client                   a client's frames, the whole demo place's, interpreted. Three minutes
--   lune run tools/crowds client --by function
--
-- --units     the sizes: 100,300,500,800
-- --turrets   as many at each size; without it one for four units
-- --players   as many at each size; without it one for fifty units, 16 at most
-- --teams     2 is a late wave against turrets, and more a round of PvP, each with a camp
-- --room      tiles of ground for each unit, 70. With `--field 300` it is the field of 300 units at each size, so the crowd gets denser
-- --warm      ticks before that, in which they meet: 120. With 900 all have come who can, and stand close
-- --ticks     how many are timed: 120
-- --as        server (what says --!native is native), none (all interpreted, as in Studio) or native
-- --runs      how many times each size is played, one after another, of which the one in the middle counts: 1
-- --served 0  players without a client, who are sent nothing
-- --zoom      of a client's camera: how many times it is scrolled out, 1.
-- --fps       of a client: 60
-- --rows      of a table by function: 40
--
-- Growth is the exponent between the smallest size and the largest: 1.0 is as much more as there are more units, 0 not at all, 2 their
-- square. Each run is a process of its own. Run nothing else meanwhile.
local process = require("@lune/process") :: any

local serde = require("@lune/serde") :: any

local loader = require("../bench/loader")
local parts = require("@self/parts")
local Profiler = require("../bench/Profiler")
local stats = require("../bench/stats")

local command = "server"
local given: { [string]: string } = {
	units = "100,300,500,800",
	turrets = "",
	players = "",
	teams = "2",
	room = "70",
	field = "",
	warm = "120",
	ticks = "120",
	as = "server",
	by = "part",
	runs = "1",
	served = "1",
	zoom = "1",
	fps = "60",
	rows = "40",
}
do
	local i = 1
	while i <= #process.args do
		local name = string.match(process.args[i], "^%-%-(%l+)$")
		if name == nil then
			command = process.args[i]
		else
			i += 1
			assert(given[name], `no option --{name}`)
			given[name] = assert(process.args[i], `--{name} takes a value`)
		end
		i += 1
	end
end
local function number(name: string): number
	return (assert(tonumber(given[name]), `--{name} takes a number`))
end

-- What one size came to: ms of each part, or KB, by name.
type Run = {
	units: number,
	bullets: number,
	mean: number,
	middle: number,
	most: number,
	longest: number,
	-- the longest of a server's ticks before those that are timed
	opening: number?,
	parts: { { name: string, ms: number, calls: number } },
	hash: string?,
	told: { [string]: number }?,
}

--#region one run of a server, in a process of its own

local function measure()
	local profiler = Profiler.new()
	local byFunction = given.by == "function"
	local load = loader.new(given.as :: any, function(file: string, module: any)
		profiler:watch(file, module, if byFunction then nil else parts.CLOCKED)
	end)
	local lines: { any } = {}
	if given.served ~= "0" then
		-- They are served as the demo place serves its players, and answer what they got.
		local Line = require("./wire/line")
		local Api = load("src/api")
		load("bench/players").join = function(world: any, id: string, team: string?)
			local names = Api.packetReader().names
			assert(world:join({ id = id, name = id, team = team, client = true, deltas = true, names = names }))
			world:packets(id)
			assert(world:apply(id, { type = "connectConfirm" }))
			table.insert(lines, Line.new(world, id, load, { delay = 0, loss = 0 }))
		end
	end
	local scenario = load("bench/crowd")
	local world = scenario.start(scenario.seed)
	load("src/api").settleClasses()
	if byFunction then
		-- As the bench's profile: a pass of the pathfinder's does all of its work at once, since one that rests inside a call can't be told
		-- from one that works. The world isn't quite the same then.
		load("src/core/ai/PathClock").maxSearch = -1
	else
		parts.split(load, profiler)
	end

	local times: { number } = {}
	local opening = 0
	local at = 0
	local function play(ticks: number, timed: boolean)
		for _ = 1, ticks do
			at += 1
			local began = os.clock()
			scenario.act(world, at)
			world:step()
			local took = (os.clock() - began) * 1000
			if timed then
				table.insert(times, took)
				profiler.on = false
			else
				opening = math.max(opening, took)
			end
			for _, line in lines do
				line:update(at)
			end
			profiler.on = timed
		end
	end
	play(scenario.warm, false)
	local ticks = number("ticks")
	profiler:start()
	play(ticks, true)
	profiler:stop()

	local rows = {}
	for _, row in profiler.rows do
		if row.calls > 0 then
			table.insert(rows, {
				name = row.name,
				ms = (if byFunction then row.own else row.total) * 1000 / ticks,
				calls = row.calls / ticks,
			})
		end
	end
	local Groups = load("src/core/gen/Groups")
	local run: Run = {
		units = Groups.unit:size(),
		bullets = Groups.bullet:size(),
		mean = stats.mean(times),
		middle = stats.percentile(times, 0.5),
		most = stats.percentile(times, 0.95),
		longest = stats.percentile(times, 1),
		opening = opening,
		parts = rows,
		hash = world:hash(),
	}
	scenario.stop(world)
	print(`RUN {serde.encode("json", run)}`)
end

--#endregion
--#region all sizes

local function environment(units: number): { [string]: string }
	local env = table.clone(process.env)
	env.UNITS = tostring(units)
	env.TURRETS = given.turrets
	env.PLAYERS = given.players
	env.WARM = given.warm
	env.TEAMS = given.teams
	-- the same field for each size, or as much ground for each unit
	env.ROOM = if given.field ~= "" then string.format("%.4f", number("room") * number("field") / units) else given.room
	env.CROWD_ZOOM, env.CROWD_FRAMES = given.zoom, given.ticks
	return env
end

local function fail(units: number, result: any): never
	print(`crowds: {units} units broke\n{result.stdout}{result.stderr}`)
	return process.exit(1)
end

local function server(units: number): Run
	local args = { "run", "tools/crowds", "one" }
	for name, value in given do
		table.insert(args, `--{name}`)
		table.insert(args, value)
	end
	local result = process.exec("lune", args, { env = environment(units) })
	local line = string.match(result.stdout, "RUN (%b{})")
	if not result.ok or line == nil then
		fail(units, result)
	end
	return serde.decode("json", line)
end

local function client(units: number): Run
	local env = environment(units)
	env.FRAME, env.MODE, env.FPS = "1", "crowd", given.fps
	env.WINDOW = env.WINDOW or "911x416"
	env.ROWS = "400"
	if given.by == "function" then
		env.BY = "function"
	end
	if given.as == "none" or given.as == "server" and process.env.KIND == nil then
		-- a player's computer interprets everything
		env.KIND = "none"
	end
	local result = process.exec("sh", { "tools/play/run.sh", "tools/crowds/client.txt" }, { env = env })
	if not result.ok then
		fail(units, result)
	end
	local run = parts.read(result.stdout, given.by == "function")
	return if run ~= nil then run else fail(units, result)
end

if command == "one" then
	measure()
	return
end
assert(command == "server" or command == "client", `{command} is neither server nor client`)
local sizes: { number } = {}
for _, text in string.split(given.units, ",") do
	local size: number = assert(tonumber(text), "--units takes numbers with commas between them")
	table.insert(sizes, size)
end
local all: { { Run } } = {}
-- In turn, so that each size sees the machine in the same moods.
for i = 1, number("runs") do
	for k, units in sizes do
		all[k] = all[k] or {}
		all[k][i] = if command == "client" then client(units) else server(units)
	end
end
local runs: { Run } = {}
for k, each in all do
	table.sort(each, function(a, b)
		return a.mean < b.mean
	end)
	runs[k] = each[(#each + 1) // 2]
	for _, run in each do
		assert(run.hash == each[1].hash, `{sizes[k]} units ended in two worlds`)
	end
end
parts.print(sizes, runs, command == "client", given.by == "function", number("rows"))

--#endregion
