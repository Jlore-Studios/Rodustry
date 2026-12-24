--!strict
-- Rodustry: original file (GPL-3.0).
-- What a server sends its players, by kind of packet, and what that takes (docs/lanes/network.md):
--
--   lune run tools/wire [base|sector|fight|hex] [--seconds 12] [--settle 3] [--as server|none|native] [--delay 0] [--loss 0]
--                       [--entities 1] [--from build/before]
--
-- One world at a time, the ones of worlds.luau, whose players say what they got as the demo place's clients do. It prints for the
-- middle player, a second: packets, bytes with what roblox/shared/Frames puts around them, and the most bytes of any one second;
-- the milliseconds that the server spends on its snapshots; those that reading each kind takes a client, without what the game
-- then does with it; what a player who joins is sent; and the world's hash, which no change here may change.
--
-- Twelve seconds have two of the server's block snapshots in them, which come every six. A world takes under a minute, and
-- --as native less, where only the bytes count.
--
-- --delay is the ticks that a packet and its answer each take, --loss the percent of the unreliable events that never come.
-- --entities 1 says of which kinds of entity the entity snapshots are, before what hasn't changed is left out.
-- --from is another checkout inside of this one, for the same numbers of older code (tools/bases/pair says how to make one).
local process = require("@lune/process")
local Line = require("@self/line")
local loader = require("../bench/loader")
local parts = require("@self/parts")
local stats = require("../bench/stats")
local worlds = require("@self/worlds")

local options: { [string]: string } =
	{ seconds = "12", settle = "3", as = "server", delay = "0", loss = "0", entities = "0", from = "" }
local name = "base"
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
local function number(option: string): number
	return assert(tonumber(options[option]), `--{option} takes a number`)
end

local own = loader.new(options.as :: any)
local from = if options.from == "" then "" else `{options.from}/`
local function load(path: string): any
	return own(from .. path)
end

local Api = load("src/api")
local NetServer = load("src/core/core/NetServer")
local lines: { Line.Line } = {}
local joins: { { bytes: number, took: number } } = {}

-- The scenarios' players are served.
load("bench/players").join = function(world: any, id: string, team: string?)
	-- nil in older code
	local names = Api.packetReader().names
	local began = os.clock()
	assert(world:join({ id = id, name = id, team = team, client = true, deltas = true, names = names }))
	local took = (os.clock() - began) * 1000
	local bytes = 0
	for _, sent in world:packets(id) do
		bytes += buffer.len(sent.data)
	end
	table.insert(joins, { bytes = bytes, took = took })
	assert(world:apply(id, { type = "connectConfirm" }))
	table.insert(lines, Line.new(world, id, load, { delay = number("delay"), loss = number("loss") / 100 }))
end

local spent = { sync = 0, worst = 0 }
local sync = NetServer.sync
function NetServer.sync(...: any)
	local began = os.clock()
	sync(...)
	local took = os.clock() - began
	spent.sync += took
	spent.worst = math.max(spent.worst, took)
end

local entities: { [string]: { count: number, bytes: number } } = {}
if options.entities == "1" then
	local write = NetServer.writeEntity
	function NetServer.writeEntity(server: any, entity: any, stream: any)
		local at = server.syncStream:size()
		write(server, entity, stream)
		local kind = if entity.type ~= nil then entity.type.name else tostring(entity.className or entity:classId())
		local tally = entities[kind] or { count = 0, bytes = 0 }
		entities[kind] = tally
		tally.count += 1
		tally.bytes += server.syncStream:size() - at
	end
end

local made = os.clock()
local it = worlds.make(load, name)
Api.settleClasses()
local status = it.world:status()
print(
	string.format(
		"%s: %d players, %d units, %d buildings, made in %.1f s",
		name,
		#lines,
		status.units,
		status.buildings,
		os.clock() - made
	)
)

local tick = 0
local function run(ticks: number)
	for _ = 1, ticks do
		tick += 1
		it.act(tick)
		it.world:step()
		for _, line in lines do
			line:update(tick)
		end
	end
end
run(number("settle") * 60)
for _, line in lines do
	line:reset()
end
entities = {}
spent.sync, spent.worst = 0, 0
local seconds = number("seconds")
local began = os.clock()
run(seconds * 60)
local took = os.clock() - began

print(
	string.format(
		"%d s of the game in %.1f s. NetServer.sync: %.3f ms a tick, of %.2f, and %.1f at most",
		seconds,
		took,
		spent.sync / seconds / 60 * 1000,
		took / seconds / 60 * 1000,
		spent.worst * 1000
	)
)
local line = lines[(#lines + 1) // 2]
line:print(seconds)
for _, other in lines do
	assert(#other.problems == 0, other.problems[1])
end
if options.entities == "1" then
	local kinds = {}
	for kind in entities do
		table.insert(kinds, kind)
	end
	table.sort(kinds, function(a, b)
		return entities[a].bytes > entities[b].bytes
	end)
	print("\nentities written whole, a second:      count    bytes  bytes each")
	for i = 1, math.min(#kinds, 20) do
		local tally = entities[kinds[i]]
		print(
			string.format(
				"  %-32s %8.1f %8.0f %8.1f",
				kinds[i],
				tally.count / seconds,
				tally.bytes / seconds,
				tally.bytes / tally.count
			)
		)
	end
end

local sizes, times = {}, {}
for _, join in joins do
	table.insert(sizes, join.bytes)
	table.insert(times, join.took)
end
print(
	string.format(
		"\njoining as the world began: %.0f bytes, %.1f ms",
		stats.percentile(sizes, 0.5),
		stats.percentile(times, 0.5)
	)
)
parts.print(load)
print(`the world after it: {it.world:hash()}`)
it.stop()
