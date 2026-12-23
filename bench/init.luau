--!strict
-- Rodustry: original file (GPL-3.0).
-- The benchmarks (docs/PLAN.md, M17; bench/README.md):
--   lune run bench [name ...]              each scenario once, against bench/baseline.json
--   lune run bench save [name ...]         writes the baseline, the run in the middle of three
--   lune run bench profile <name>          where a scenario's time goes, by function
-- Options: --runs <n>, how many runs to take the middle of; --as server|native|none, how modules are compiled (loader).
-- Fails on a world that ends another way than the baseline's, and on more than twice its time. Run nothing else
-- meanwhile. Each run is a process of its own.
local fs = require("@lune/fs")
local process = require("@lune/process")
local json = require("./tools/json")
local loader = require("@self/loader")
local Profiler = require("@self/Profiler")
local stats = require("@self/stats")

local SCENARIOS = { "serpulo", "hex", "tower" }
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
}

local function fail(message: string): never
	print(`bench: {message}`)
	return process.exit(2)
end

--#region one run

-- A fixed piece of work of the port's kind, interpreted: calls, tables, buffers and floats. How long it takes says how
-- fast this machine is now, so that runs on two can be compared.
local function speedTest(): number
	local scratch = buffer.create(4)
	local function f32(x: number): number
		buffer.writef32(scratch, 0, x)
		return buffer.readf32(scratch, 0)
	end
	local best = math.huge
	for _ = 1, 5 do
		local started = os.clock()
		local list: { { x: number, y: number, next: number } } = {}
		for i = 1, 20000 do
			list[i] = { x = i, y = 0, next = i * 7 % 20000 + 1 }
		end
		local at = list[1]
		for _ = 1, 400000 do
			at.y = f32(at.y + at.x * 0.5)
			at = list[at.next]
		end
		best = math.min(best, (os.clock() - started) * 1000)
	end
	return best
end

local function measure(name: string, kind: loader.Kind): stats.Run
	local speed = speedTest()
	local load = loader.new(kind)
	local scenario: Scenario = load(`bench/scenarios/{name}`)
	local began = os.clock()
	local world = scenario.start(scenario.seed)
	local start = os.clock() - began

	local times: { number } = table.create(scenario.ticks)
	local opening, memory = 0, 0
	for tick = 1, scenario.warm + scenario.ticks do
		local started = os.clock()
		scenario.act(world, tick)
		world:step()
		local took = (os.clock() - started) * 1000
		if tick <= scenario.warm then
			opening = math.max(opening, took)
		else
			table.insert(times, took)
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
		hash = world:hash(),
		speed = speed,
	}
	scenario.stop(world)
	return run
end

--#endregion
--#region the baseline

local function readBaseline(): { [string]: stats.Run }
	return if fs.isFile(BASELINE) then json.decode(fs.readFile(BASELINE)) else {}
end

local FIELDS = { "mean", "p95", "worst", "over", "opening", "memory", "start", "buildings", "units", "speed" }

local function writeBaseline(baseline: { [string]: stats.Run })
	local parts: { string } = {}
	for _, name in SCENARIOS do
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

-- The run in the middle of `count`, each in a process of its own, one after another. They must all end in one world.
local function runs(name: string, kind: string, count: number): stats.Run
	local all: { stats.Run } = {}
	for i = 1, count do
		local result = process.exec("lune", { "run", "bench", "one", name, "--as", kind })
		local line = string.match(result.stdout, "RUN (%b{})")
		if not result.ok or line == nil then
			fail(`{name} broke\n{result.stdout}{result.stderr}`)
		end
		all[i] = json.decode(line :: string)
		if all[i].hash ~= all[1].hash then
			fail(`{name} ended in two worlds, {all[1].hash} and {all[i].hash}: it isn't the same every time`)
		end
	end
	return stats.median(all)
end

local command = "run"
local names: { string } = {}
local kind = "server"
local count: number? = nil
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
		elseif arg == "--as" then
			i += 1
			kind = args[i]
			if kind ~= "server" and kind ~= "native" and kind ~= "none" then
				fail("--as takes server, native or none")
			end
		elseif i == 1 and (arg == "save" or arg == "profile" or arg == "one") then
			command = arg
		elseif table.find(SCENARIOS, arg) then
			table.insert(names, arg)
		else
			fail(`no scenario "{arg}". There are {table.concat(SCENARIOS, ", ")}`)
		end
		i += 1
	end
end
if #names == 0 then
	names = SCENARIOS
end

if command == "save" and kind ~= "server" then
	fail("a baseline is of --as server")
end

if command == "one" then
	local run: any = measure(names[1], kind :: loader.Kind)
	local fields: { string } = {}
	for _, field in FIELDS do
		table.insert(fields, string.format('"%s": %.17g', field, run[field]))
	end
	print(`RUN \{{table.concat(fields, ", ")}, "hash": "{run.hash}"}`)
elseif command == "profile" then
	local profiler = Profiler.new()
	local load = loader.new(kind :: loader.Kind, function(file, value)
		profiler:watch(file, value)
	end)
	local scenario: Scenario = load(`bench/scenarios/{names[1]}`)
	local world = scenario.start(scenario.seed)
	-- The first second apart from the rest: it has what a game does once.
	for _, part in { { 1, scenario.warm }, { scenario.warm + 1, scenario.warm + scenario.ticks } } do
		profiler:start()
		for tick = part[1], part[2] do
			scenario.act(world, tick)
			world:step()
		end
		profiler:stop()
		local ticks = part[2] - part[1] + 1
		for _, by in { "own", "total" } do
			print(`\n{names[1]}, ticks {part[1]} to {part[2]}, by {by} time. For each tick:`)
			print("   own ms  total ms      calls")
			for _, one in profiler:top(by :: any, if by == "own" then 50 else 60) do
				print(
					string.format(
						"%9.3f %9.3f %10.1f  %s",
						one.own * 1000 / ticks,
						one.total * 1000 / ticks,
						one.calls / ticks,
						one.name
					)
				)
			end
		end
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
