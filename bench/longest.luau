--!strict
-- Rodustry: original file (GPL-3.0).
-- What a server's longest ticks did that its others don't (docs/lanes/spikes.md; a client's frames have tools/frame/spikes.luau):
--
--   lune run bench/longest hex [--ticks 600] [--rows 6] [--clients 4] [--from build/before]
--
-- The scenario is the bench's, and its opening counts too, since players are there by then. It is played twice. The first time says how
-- long each tick takes: how many are longer than a tick may be, and the longest. The second has a clock on every function, and
-- says of each of those ticks which functions took more than they do on average: "in" with what they call, from the outermost in, and
-- "by" their own time, with how often each was called there and is on average. A tick does the same in both, so that is what made it
-- long. One that a clock finds short did nothing more than others: it was the collector of garbage, or the machine.
--
-- --clients has that many of the players' clients take their snapshots, as in a real game (bench/players joins them without).
-- --from is another checkout inside of this one (tools/before.sh).
local process = require("@lune/process") :: any

local loader = require("./loader")
local Profiler = require("./Profiler")
local stats = require("./stats")

local options = { ticks = "0", rows = "6", clients = "0", from = "" } :: { [string]: string }
local name = "hex"
do
	local i = 1
	while i <= #process.args do
		local option = string.match(process.args[i], "^%-%-(%l+)$")
		if option == nil then
			name = process.args[i]
		else
			i += 1
			assert(options[option] ~= nil, `no option --{option}`)
			options[option] = assert(process.args[i], `--{option} takes a value`)
		end
		i += 1
	end
end
local ROWS, CLIENTS = assert(tonumber(options.rows)), assert(tonumber(options.clients))
local FROM = if options.from == "" then "" else `{options.from}/`
-- How many functions of a tick to name, and the least that one took more than on average, as a part of what the tick did.
local FUNCTIONS, LEAST = 10, 0.05

-- Plays the scenario, with each tick between what `before` and `after` do.
local function play(
	watch: ((string, any) -> ())?,
	before: () -> (),
	after: (tick: number, seconds: number) -> ()
): string
	local own = loader.new("server", watch)
	local function load(path: string): any
		return own(FROM .. path)
	end
	local scenario = load(`bench/scenarios/{name}`)
	local world = scenario.start(scenario.seed)
	load("src/api").settleClasses()
	local clients = {}
	for i = 1, CLIENTS do
		local id = `watcher {i}`
		assert(world:join({
			id = id,
			name = id,
			client = true,
			deltas = true,
			names = load("src/api").packetReader().names,
		}))
		world:packets(id)
		assert(world:apply(id, { type = "connectConfirm" }))
		table.insert(clients, id)
	end
	local ticks = tonumber(options.ticks) :: number
	if ticks == 0 then
		ticks = scenario.warm + scenario.ticks
	end
	for tick = 1, ticks do
		before()
		local started = os.clock()
		scenario.act(world, tick)
		world:step()
		after(tick, os.clock() - started)
		for _, id in clients do
			world:packets(id)
		end
	end
	local hash = world:hash()
	scenario.stop(world)
	return hash
end

local times: { number } = {}
local first = play(nil, function() end, function(_, seconds)
	table.insert(times, seconds * 1000)
end)
print(
	string.format(
		"%s: %d ticks of %.1f ms on average, 95 in 100 within %.1f, 99 within %.1f, the longest %.1f. %d are over %.1f",
		name,
		#times,
		stats.mean(times),
		stats.percentile(times, 0.95),
		stats.percentile(times, 0.99),
		stats.percentile(times, 1),
		math.round(stats.over(times) * #times),
		stats.BUDGET
	)
)
local order: { number } = {}
for tick in times do
	order[tick] = tick
end
table.sort(order, function(a, b)
	return if times[a] ~= times[b] then times[a] > times[b] else a < b
end)
local wanted: { [number]: boolean } = {}
for i = 1, math.min(ROWS, #order) do
	wanted[order[i]] = true
end

type Tick = { own: { number }, total: { number }, calls: { number }, seconds: number }
local profiler = Profiler.new()
local kept: { [number]: Tick } = {}
local clocked: { number } = {}
local own: { number }, total: { number }, calls: { number } = {}, {}, {}
local second = play(function(file, value)
	profiler:watch(file, value)
end, function()
	if not profiler.on then
		profiler:start()
	end
	for i, row in profiler.rows do
		own[i], total[i], calls[i] = row.own, row.total, row.calls
	end
end, function(tick, seconds)
	clocked[tick] = seconds * 1000
	if wanted[tick] then
		local at: Tick = { own = {}, total = {}, calls = {}, seconds = seconds }
		for i, row in profiler.rows do
			at.own[i], at.total[i], at.calls[i] =
				row.own - (own[i] or 0), row.total - (total[i] or 0), row.calls - (calls[i] or 0)
		end
		kept[tick] = at
	end
end)
assert(first == second, "the two weren't the same")

for n = 1, math.min(ROWS, #order) do
	local tick = order[n]
	local at = kept[tick]
	print(
		string.format(
			"%6.1f ms in tick %d, and with a clock %.1f where the others have %.1f",
			times[tick],
			tick,
			clocked[tick],
			stats.mean(clocked)
		)
	)
	local whole = 0
	for _, value in at.own do
		whole += value
	end
	for _, by in { "in", "by" } do
		local rows: { { i: number, more: number } } = {}
		for i, row in profiler.rows do
			-- One that was loaded later wasn't there.
			local took = (if by == "in" then at.total[i] else at.own[i]) or 0
			local more = took - (if by == "in" then row.total else row.own) / #times
			if more > whole * LEAST / (if by == "in" then 1 else 2) then
				table.insert(rows, { i = i, more = more })
			end
		end
		table.sort(rows, function(a, b)
			return if a.more ~= b.more then a.more > b.more else a.i < b.i
		end)
		local out = {}
		for k = 1, math.min(#rows, FUNCTIONS * (if by == "in" then 2 else 1)) do
			local row = profiler.rows[rows[k].i]
			table.insert(
				out,
				if by == "in"
					then string.format("%s +%.1f", row.name, rows[k].more * 1000)
					else string.format(
						"%s +%.1f (%d, not %.0f)",
						row.name,
						rows[k].more * 1000,
						at.calls[rows[k].i],
						row.calls / #times
					)
			)
		end
		if #out > 0 then
			print(`      {by} {table.concat(out, ", ")}`)
		end
	end
end
