--!strict
-- Rodustry: original file (GPL-3.0).
-- What a server allocates and throws away, and what Luau's collector takes for it (docs/lanes/garbage.md):
--
--   lune run tools/garbage hex                       KB a tick, what the collector takes for them, and who makes them
--   lune run tools/garbage serpulo-27 --by most      the same of the one tick that made most
--   lune run tools/garbage/pair hex --ticks 1400     how long a tick is with the collector working and with it stopped (pair.luau)
--
-- A world is one of the bench's (bench/scenarios), a sector of a campaign (tools/bases), or place, place-hexPvp and place-towerDefense: the
-- demo place's own server with 30 players (tools/place).
--
-- --ticks 120, --warm (ticks before that, 60 in the bench's worlds) and --rows 40. --as none|server|native is how modules are compiled:
-- what is allocated is the same, and what a tick takes isn't.
--
-- The collector stands meanwhile (still.luau), so nothing is missed. A client has the same: BY=memory with tools/play/run.sh, and
-- COLLECTOR=stopped or =cost for whole frames (tools/frame/meter.luau).
local fs = require("@lune/fs")
local net = require("@lune/net")
local process = require("@lune/process")
local heap = require("./memory/heap")
local loader = require("../bench/loader")
local Profiler = require("../bench/Profiler")
local stats = require("../bench/stats")
local still = require("@self/still")

local options: { [string]: string } = {
	ticks = "120",
	warm = "",
	rows = "40",
	as = "none",
	by = "function",
	collector = "working",
	out = "",
	turns = "",
	side = "",
}
local name = "fight"
do
	local i = 1
	while i <= #process.args do
		local option = string.match(process.args[i], "^%-%-(%l+)$")
		if option == nil then
			name = process.args[i]
		else
			i += 1
			assert(options[option], `no option --{option}`)
			options[option] = assert(process.args[i], `--{option} takes a value`)
		end
		i += 1
	end
end
local ticks = assert(tonumber(options.ticks), "--ticks takes a number")
local rows = assert(tonumber(options.rows), "--rows takes a number")

loader.keeps = false
local profiler = Profiler.new("memory")
local load = loader.new(
	options.as :: any,
	if options.by == "time"
		then nil
		else function(file: string, module: any)
			profiler:watch(file, module)
		end
)
local pulse: () -> number = loader.new("none")("bench/pulse")

local function printRows(count: number)
	for _, by in { "own", "total" } do
		print(string.format("  by %s:  own KB  total KB     calls", by))
		for _, row in profiler:top(by :: any, rows) do
			if row.calls > 0 then
				print(
					string.format(
						"  %15.3f %9.3f %9.1f  %s",
						row.own / count,
						row.total / count,
						row.calls / count,
						row.name
					)
				)
			end
		end
	end
end

local function kilobytes(made: { number }): string
	return string.format(
		"%.1f KB made a tick, the middle one %.1f, 95 in 100 within %.1f, the most %.1f",
		stats.mean(made),
		stats.percentile(made, 0.5),
		stats.percentile(made, 0.95),
		stats.percentile(made, 1)
	)
end

local function byFunction(step: () -> ())
	local cost = still.cost()
	local made: { number } = {}
	local most, worst = 0, {} :: { Profiler.Row }
	for tick = 1, ticks do
		if options.by == "most" or tick == 1 then
			profiler:start()
		end
		local bytes = still.bytes()
		step()
		local took = (still.bytes() - bytes) / 1024
		assert(took >= 0, "the collector freed something")
		table.insert(made, took)
		if options.by == "most" and took > most then
			most = took
			for i, row in profiler.rows do
				worst[i] = table.clone(row)
			end
		end
	end
	profiler:stop()
	print(kilobytes(made))
	print(
		string.format(
			"%.0f MB are in use. For each MB of garbage the collector takes %.2f ms here, and making it %.2f: %.3f ms a tick for both",
			cost.live,
			cost.each,
			cost.making,
			(cost.each + cost.making) * stats.mean(made) / 1024
		)
	)
	print(string.format("The longest that the collector worked in one piece: %.1f ms", cost.longest))
	if options.by == "most" then
		profiler.rows = worst
		printRows(1)
	else
		printRows(ticks)
	end
end

-- The collector goes over everything once for each time that as much was allocated as is in use, and rests in between. So only some
-- thousand ticks say what it takes of one.
local function byTime(step: () -> ())
	-- Both begin with what is in use and no garbage.
	heap.collect()
	if options.collector == "stopped" then
		still.stop()
	end
	local times, pulses = table.create(ticks), {}
	for tick = 1, ticks do
		if options.turns ~= "" then
			-- pair.luau answers when it is this one's turn.
			net.request(`http://127.0.0.1:{options.turns}/{options.side}`)
		end
		local began = os.clock()
		step()
		times[tick] = (os.clock() - began) * 1000
		if tick % 10 == 0 then
			table.insert(pulses, pulse())
		end
	end
	if options.out ~= "" then
		fs.writeFile(options.out, table.concat(times, "\n"))
	end
	local middle = stats.percentile(pulses, 0.5)
	print(
		string.format(
			"the collector %s: %.3f ms a tick, %.2f pulses, the middle one %.3f, 95 in 100 within %.2f, 99 within %.2f, the longest %.2f",
			options.collector,
			stats.mean(times),
			stats.mean(times) / middle,
			stats.percentile(times, 0.5),
			stats.percentile(times, 0.95),
			stats.percentile(times, 0.99),
			stats.percentile(times, 1)
		)
	)
end

local function measure(step: () -> (), warm: number, status: () -> string, hash: () -> string)
	for _ = 1, tonumber(options.warm) or warm do
		step()
	end
	print(`{name}: {status()}`)
	if options.by == "time" then
		byTime(step)
		print(`the world after them: {hash()}`)
	else
		byFunction(step)
	end
end

local function statusOf(world: any): () -> string
	return function()
		local status = world:status()
		return `{status.units} units, {status.buildings} buildings`
	end
end

local function hashOf(world: any): () -> string
	return function()
		return world:hash()
	end
end

if string.sub(name, 1, 5) == "place" then
	-- The place's own scripts come from Roblox's side of the specs. Who plays is in tests/, and counts as crowd.
	local host = load("tests/roblox/host")
	local run = host.run
	function host.run(path: string, ...: any): any
		local module = run(path, ...)
		if options.by ~= "time" then
			profiler:watch(`{path}.luau`, module)
		end
		return module
	end
	local crowd = load("tests/roblox/crowd").new({
		players = 30,
		seed = 1,
		-- They are all there soon.
		arrive = 300,
		army = 20,
		troll = 6,
		mode = string.match(name, "^place%-(.+)$") or "survival",
		settle = true,
		look = false,
		strangers = false,
	})
	-- What the players do is in the bytes too: the rows tell it apart. This one is the server's part of a tick, without what they send.
	crowd.heartbeat.fire = profiler:wrap("the server's Heartbeat", crowd.heartbeat.fire)
	measure(
		function()
			crowd:tick()
		end,
		600,
		function()
			return `{crowd:inside()} players`
		end,
		function()
			return "a crowd's"
		end
	)
	crowd:close()
elseif string.find(name, "-", 1, true) ~= nil then
	local host, landing = load("tests/hostcampaign"), load("tools/bases/landing")
	host.closing(function()
		landing.open(load("src/core/ui/dialogs/PlanetDialog"))
		local world = host.create({ campaign = { sector = landing.sector(name) } })
		load("src/api").settleClasses()
		measure(function()
			world:step()
		end, 150, statusOf(world), hashOf(world))
		world:close()
	end)()
else
	local scenario = load(`bench/scenarios/{name}`)
	local world = scenario.start(scenario.seed)
	load("src/api").settleClasses()
	local at = 0
	measure(function()
		at += 1
		scenario.act(world, at)
		world:step()
	end, scenario.warm, statusOf(world), hashOf(world))
	scenario.stop(world)
end
