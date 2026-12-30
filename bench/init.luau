--!strict
-- Rodustry: original file (GPL-3.0).
-- The benchmarks (docs/PLAN.md, M17; bench/README.md):
--   lune run bench [name ...]              each scenario once, against bench/baseline.json
--   lune run bench save [name ...]         writes the baseline, the run in the middle of three
--   lune run bench profile <name>          where a scenario's time goes, by function (allocations <name>: its garbage)
--   lune run bench kinds <name>            the same by kind of building, and how many of each rest
--   lune run bench check <name>            holds each update that is passed over to what is made up for it (tools/bases/check)
--   lune run bench clients [name ...]      what clients cost: a late join, and the bytes each is sent (joins <name>: a
--                                          join's profile)
--   lune run bench steps [name ...]        what longer steps cost: 1 to 4 ticks at once, as a server takes that is late
--   lune run bench compare <folder> [name ...]   this checkout against another one, tick by tick
-- Options: --runs <n>, how many runs to take the middle of; --as server|native|none, how modules are compiled (loader).
-- Fails on a world that ends another way than the baseline's, and on more than twice its time. Run nothing else
-- meanwhile. Each run is a process of its own.
local fs = require("@lune/fs")
local process = require("@lune/process")
local check = require("./tools/bases/check")
local clients = require("@self/clients")
local json = require("./tools/json")
local kinds = require("./tools/bases/kinds")
local loader = require("@self/loader")
local Profiler = require("@self/Profiler")
local stats = require("@self/stats")

local SCENARIOS = { "serpulo", "hex", "tower", "logic", "factory", "ducts", "fight", "tower60", "works" }
-- Those that run only when they are named: earlier waves of a round of Tower Defense (docs/lanes/tdserver.md), and a round of Hex PvP after
-- so many minutes (docs/lanes/hexserver.md), and what plays behind a menu, with somebody at one of its battles in show1.
local MORE = { "tower20", "tower40", "hex5", "hex15", "hex30", "show", "show1" }
local BASELINE = "bench/baseline.json"

type Scenario = {
	about: string,
	seed: number,
	warm: number,
	ticks: number,
	start: (seed: number) -> any,
	stop: (world: any) -> (),
	standing: () -> number,
	act: (world: any, tick: number) -> (),
	-- Of what a scenario does outside of the world, to go with the world's hash.
	hash: (() -> string)?,
}

local function fail(message: string): never
	print(`bench: {message}`)
	return process.exit(2)
end

--#region one run

-- Ticks between two speed tests.
local PULSE_EVERY = 5

-- As a server does once it has a world. A checkout to compare with may not have it yet.
local function settle(load: (path: string) -> any)
	local settleClasses = load("src/api").settleClasses
	if settleClasses ~= nil then
		settleClasses()
	end
end

-- With what each step took, those of the opening included. A step is one tick, or `length` of them at once.
local function measure(name: string, kind: loader.Kind, length: number): (stats.Run, { number })
	local pulse: () -> number = loader.new("none")("bench/pulse")
	local load = loader.new(kind)
	local scenario: Scenario = load(`bench/scenarios/{name}`)
	local began = os.clock()
	local world = scenario.start(scenario.seed)
	settle(load)
	local start = os.clock() - began

	local times: { number } = table.create(scenario.ticks)
	local every: { number } = table.create(scenario.warm + scenario.ticks)
	local pulses: { number } = {}
	local opening, memory = 0, 0
	for tick = length, scenario.warm + scenario.ticks, length do
		local started = os.clock()
		for i = tick - length + 1, tick do
			scenario.act(world, i)
		end
		if length == 1 then
			-- Also a checkout to compare with that has no longer steps.
			world:step()
		else
			world:step(length, length)
		end
		local took = (os.clock() - started) * 1000
		table.insert(every, took)
		if tick <= scenario.warm then
			opening = math.max(opening, took)
		else
			table.insert(times, took)
			if #times % PULSE_EVERY == 0 then
				table.insert(pulses, pulse())
			end
		end
		memory = math.max(memory, collectgarbage("count") / 1024)
	end
	local run: stats.Run = {
		mean = stats.mean(times),
		p95 = stats.percentile(times, 0.95),
		worst = stats.percentile(times, 1),
		over = stats.over(times),
		opening = opening,
		memory = memory,
		start = start,
		buildings = scenario.standing(),
		units = world:status().units,
		hash = world:hash() .. (if scenario.hash ~= nil then `-{scenario.hash()}` else ""),
		speed = stats.percentile(pulses, 0.5),
	}
	scenario.stop(world)
	return run, every
end

--#endregion
--#region the baseline

local function readBaseline(): { [string]: stats.Run }
	return if fs.isFile(BASELINE) then json.decode(fs.readFile(BASELINE)) else {}
end

local FIELDS = { "mean", "p95", "worst", "over", "opening", "memory", "start", "buildings", "units", "speed" }

local function writeBaseline(baseline: { [string]: stats.Run })
	local parts: { string } = {}
	local names = table.clone(SCENARIOS)
	table.move(MORE, 1, #MORE, #names + 1, names)
	for _, name in names do
		local run: any = baseline[name]
		if run == nil then
			continue
		end
		local fields: { string } = {}
		for _, field in FIELDS do
			table.insert(fields, string.format('\t\t"%s": %.3f,', field, run[field]))
		end
		table.insert(parts, `\t"{name}": \{\n{table.concat(fields, "\n")}\n\t\t"hash": "{run.hash}"\n\t}`)
	end
	fs.writeFile(BASELINE, `\{\n{table.concat(parts, ",\n")}\n}\n`)
end

--#endregion

local COLUMNS = "%-9s %8s %8s %8s %7s %9s %8s %7s %10s %6s  %s"

local function row(name: string, run: stats.Run, change: string): string
	return string.format(
		COLUMNS,
		name,
		string.format("%.1f", run.mean),
		string.format("%.1f", run.p95),
		string.format("%.1f", run.worst),
		string.format("%.0f%%", run.over * 100),
		string.format("%.0f", run.opening),
		string.format("%.0f", run.memory),
		string.format("%.1f", run.start),
		tostring(run.buildings),
		tostring(run.units),
		change
	)
end

-- One run in a process of its own, of the port and the scenarios in `folder`, by this bench.
local function spawnRun(name: string, kind: string, folder: string, length: number?): stats.Run & { ticks: { number } }
	local args = { "run", `{process.cwd}/bench`, "one", name, "--as", kind, "--length", tostring(length or 1) }
	local result = process.exec("lune", args, { cwd = folder })
	local line = string.match(result.stdout, "RUN (%b{})")
	if not result.ok or line == nil then
		fail(`{name} broke\n{result.stdout}{result.stderr}`)
	end
	return json.decode(line :: string)
end

-- The run in the middle of `count`, one after another. They must all end in one world.
local function runs(name: string, kind: string, count: number): stats.Run
	local all: { stats.Run } = {}
	for i = 1, count do
		all[i] = spawnRun(name, kind, process.cwd)
		if all[i].hash ~= all[1].hash then
			fail(`{name} ended in two worlds, {all[1].hash} and {all[i].hash}: it isn't the same every time`)
		end
	end
	return stats.median(all)
end

-- A profile's rows by their own time and in total, for each of `count` ticks or joins.
local function printProfile(profiler: Profiler.Profiler, title: string, each: string, count: number, memory: boolean)
	local scale = (if memory then 1 else 1000) / count
	for _, by in { "own", "total" } do
		print(`\n{title}, by {by}. For each {each}:`)
		print(if memory then "   own KB  total KB      calls" else "   own ms  total ms      calls")
		for _, one in profiler:top(by :: any, if by == "own" then 50 else 60) do
			print(
				string.format("%9.3f %9.3f %10.1f  %s", one.own * scale, one.total * scale, one.calls / count, one.name)
			)
		end
	end
end

local command = "run"
local names: { string } = {}
local kind = "server"
local other = ""
local count: number? = nil
-- Ticks in a step, for `one`.
local length = 1
do
	local args = process.args
	local i = 1
	while i <= #args do
		local arg = args[i]
		if arg == "--runs" then
			i += 1
			count = tonumber(args[i])
			if count == nil or count < 1 or count % 1 ~= 0 then
				fail("--runs takes a whole number from 1")
			end
		elseif arg == "--length" then
			i += 1
			length = tonumber(args[i]) or 0
			if length < 1 or length % 1 ~= 0 then
				fail("--length takes a whole number from 1")
			end
		elseif arg == "--as" then
			i += 1
			kind = args[i]
			if kind ~= "server" and kind ~= "native" and kind ~= "none" then
				fail("--as takes server, native or none")
			end
		elseif
			i == 1
			and table.find(
				{ "save", "profile", "allocations", "kinds", "check", "clients", "joins", "steps", "one" },
				arg
			)
		then
			command = arg
		elseif i == 1 and arg == "compare" then
			command = arg
			i += 1
			other = args[i] or ""
			if not fs.isDir(`{other}/bench/scenarios`) then
				fail("compare takes the folder of another checkout, one that has the bench")
			end
		elseif table.find(SCENARIOS, arg) or table.find(MORE, arg) then
			table.insert(names, arg)
		else
			fail(`no scenario "{arg}". There are {table.concat(SCENARIOS, ", ")}, and {table.concat(MORE, ", ")}`)
		end
		i += 1
	end
end
if #names == 0 then
	-- `logic` and `factory` have no players.
	names = if command == "clients" then { "serpulo", "hex", "tower" } else SCENARIOS
end

if command == "save" and kind ~= "server" then
	fail("a baseline is of --as server")
end

if command == "one" then
	local run: any, every = measure(names[1], kind :: loader.Kind, length)
	local fields: { string } = {}
	for _, field in FIELDS do
		table.insert(fields, string.format('"%s": %.17g', field, run[field]))
	end
	for i, took in every do
		(every :: { any })[i] = string.format("%.4f", took)
	end
	print(`RUN \{{table.concat(fields, ", ")}, "hash": "{run.hash}", "ticks": [{table.concat(every, ", ")}]}`)
elseif command == "compare" then
	-- Every run does the same work in the same tick, so what a tick takes at least is what other processes cost it least.
	-- In turn, so that both checkouts see the machine in the same moods.
	local folders = { other, process.cwd }
	local different = false
	print("ms/tick     opening before   after        mean before   after")
	for _, name in names do
		local least: { { number } } = {}
		local hashes: { string } = {}
		for _ = 1, count or 3 do
			for which, folder in folders do
				local run = spawnRun(name, kind, folder)
				hashes[which] = run.hash
				least[which] = if least[which] == nil then run.ticks else stats.least(least[which], run.ticks)
			end
		end
		local means, openings = {}, {}
		for which, ticks in least do
			openings[which] = ticks[1]
			means[which] = stats.mean(table.move(ticks, 2, #ticks, 1, {}))
		end
		local same = hashes[1] == hashes[2]
		different = different or not same
		print(
			string.format(
				"%-9s %16.1f %7.1f %18.2f %7.2f  %.2f times%s",
				name,
				openings[1],
				openings[2],
				means[1],
				means[2],
				means[2] / means[1],
				if same then "" else ", ANOTHER WORLD"
			)
		)
	end
	process.exit(if different then 1 else 0)
elseif command == "steps" then
	print("ticks a step       ms a step      p95    has ms   of it")
	for _, name in names do
		-- In turn, so that every length sees the machine in the same moods.
		local all: { { stats.Run } } = table.create(stats.LONGEST)
		for _ = 1, count or 3 do
			for ticks = 1, stats.LONGEST do
				all[ticks] = all[ticks] or {}
				table.insert(all[ticks], spawnRun(name, kind, process.cwd, ticks))
			end
		end
		for ticks, each in all do
			local run = stats.median(each)
			local has = stats.BUDGET * ticks
			print(
				string.format(
					"%-9s %d %15.1f %8.1f %9.1f %6.0f%%",
					name,
					ticks,
					run.mean,
					run.p95,
					has,
					run.mean / has * 100
				)
			)
		end
	end
elseif command == "clients" then
	for _, name in names do
		-- A clock on what sends the snapshots, and on nothing else.
		local profiler = Profiler.new()
		local load = loader.new(kind :: loader.Kind, function(file, value)
			if file == "src/core/core/NetServer.luau" then
				profiler:watch(file, value)
			end
		end)
		local scenario: Scenario = load(`bench/scenarios/{name}`)
		local world = scenario.start(scenario.seed)
		settle(load)
		for tick = 1, scenario.warm do
			scenario.act(world, tick)
			world:step()
		end
		local result = clients.measure(world, load("src/api").readPacket, scenario.act, scenario.warm + 1, profiler)
		local seconds = clients.TICKS / 60
		print(
			string.format(
				"%s: a join stops the server for %.0f ms (at least %.0f) and sends %.0f KB. Snapshots for %d clients take "
					.. "%.2f ms a tick, %.1f KB/s to each:",
				name,
				stats.percentile(result.joins, 0.5),
				math.min(table.unpack(result.joins)),
				result.world / 1000,
				clients.COUNT,
				result.sync,
				result.bytes / 1000 / seconds
			)
		)
		for i = 1, math.min(8, #result.sent) do
			local sent = result.sent[i]
			print(
				string.format(
					"%9.1f KB/s %7.1f packets/s  %s",
					sent.bytes / 1000 / seconds,
					sent.packets / seconds,
					sent.name
				)
			)
		end
		scenario.stop(world)
	end
elseif command == "joins" then
	local profiler = Profiler.new()
	local load = loader.new(kind :: loader.Kind, function(file, value)
		profiler:watch(file, value)
	end)
	local scenario: Scenario = load(`bench/scenarios/{names[1]}`)
	local world = scenario.start(scenario.seed)
	settle(load)
	for tick = 1, scenario.warm do
		scenario.act(world, tick)
		world:step()
	end
	-- The first has what a server does once.
	clients.join(world, "first")
	profiler:start()
	for i = 1, clients.COUNT do
		clients.join(world, `client {i}`)
	end
	profiler:stop()
	printProfile(profiler, `{names[1]}, a late join`, "join", clients.COUNT, false)
	scenario.stop(world)
elseif command == "kinds" or command == "check" then
	local load = loader.new(kind :: loader.Kind)
	local scenario: Scenario = load(`bench/scenarios/{names[1]}`)
	local world = scenario.start(scenario.seed)
	settle(load)
	local builds = load("src/core/gen/Groups").build
	local at = 0
	local function play(ticks: number)
		for _ = 1, ticks do
			at += 1
			scenario.act(world, at)
			world:step()
		end
	end
	play(scenario.warm)
	if command == "check" then
		local checked = check(load)
		play(40)
		checked:print()
		scenario.stop(world)
		process.exit(if next(checked.wrong) == nil then 0 else 1)
	end
	local rest, all = {} :: { [string]: number }, {} :: { [string]: number }
	for place, build in builds.array.items do
		local name = build.block.name
		all[name] = (all[name] or 0) + 1
		if builds.idle.untils[place] > builds.idle.clock then
			rest[name] = (rest[name] or 0) + 1
		end
	end
	local parts = {}
	for name, resting in rest do
		table.insert(parts, `{name} {resting} of {all[name]}`)
	end
	table.sort(parts)
	print(`{names[1]}, after {at} ticks, {builds:size()} buildings are updated. At rest: {table.concat(parts, ", ")}`)
	kinds.print(
		kinds.measure(builds, function()
			play(60)
		end),
		60,
		32
	)
	scenario.stop(world)
elseif command == "profile" or command == "allocations" then
	local memory = command == "allocations"
	local profiler = Profiler.new(if memory then "memory" else "time")
	local load = loader.new(kind :: loader.Kind, function(file, value)
		profiler:watch(file, value)
	end)
	local scenario: Scenario = load(`bench/scenarios/{names[1]}`)
	local world = scenario.start(scenario.seed)
	settle(load)
	-- A pass of the pathfinder's rests inside a call when its searches used up a tick. The profiler can't tell that from
	-- work, so here a pass does all of it at once, and the world isn't quite the bench's.
	load("src/core/ai/PathClock").maxSearch = -1
	-- The first second apart from the rest: it has what a game does once.
	for _, part in { { 1, scenario.warm }, { scenario.warm + 1, scenario.warm + scenario.ticks } } do
		profiler:start()
		for tick = part[1], part[2] do
			scenario.act(world, tick)
			world:step()
		end
		profiler:stop()
		printProfile(profiler, `{names[1]}, ticks {part[1]} to {part[2]}`, "tick", part[2] - part[1] + 1, memory)
	end
	scenario.stop(world)
else
	local baseline = readBaseline()
	local problems: { string } = {}
	print(
		string.format(
			COLUMNS,
			"ms/tick",
			"mean",
			"p95",
			"worst",
			"over",
			"opening",
			"MB",
			"start",
			"buildings",
			"units",
			""
		)
	)
	for _, name in names do
		local run = runs(name, kind, count or (if command == "save" then 3 else 1))
		local before = baseline[name]
		local change = if before == nil
			then "no baseline"
			else string.format("%.2f times the baseline's time", stats.ratio(run, before))
		print(row(name, run, change))
		if command == "save" then
			baseline[name] = run
		else
			local problem = stats.problem(run, before)
			if problem ~= nil then
				table.insert(problems, `{name} {problem}`)
			end
		end
	end
	if command == "save" then
		writeBaseline(baseline)
	end
	for _, problem in problems do
		print(`FAIL {problem}`)
	end
	process.exit(if #problems == 0 then 0 else 1)
end
