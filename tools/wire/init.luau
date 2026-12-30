--!strict
-- Rodustry: original file (GPL-3.0).
-- What a server sends its players, by kind of packet, and what that takes (docs/lanes/network.md):
--
--   lune run tools/wire [base|large|sector|fight|hex|hex16|tower|units300|units600|show|watch] [--seconds 12] [--settle 3]
--                       [--as server|none|native] [--delay 0] [--loss 0] [--entities 1] [--host 1] [--from build/before]
--                       [--client none|native] [--hold 0]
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
-- --host 0 leaves out what the demo place's server sets for its world: that units are passed over from 60 on (src/net/Steady), and that
-- snapshots are further apart when a client gets too much (roblox/server/Game, pace): more than --most bytes a second.
-- --entities 1 says of which kinds of entity the entity snapshots are, before what hasn't changed is left out.
-- --client has a client's game take in what came (client.luau), interpreted as a player's computer has it with none, and --hold has what
-- comes in so many ticks come all at once in the last of them, as after a connection that stood still.
-- --from is another checkout inside of this one, for the same numbers of older code (tools/bases/pair says how to make one).
local process = require("@lune/process")
local client = require("@self/client")
local Line = require("@self/line")
local loader = require("../bench/loader")
local parts = require("@self/parts")
local stats = require("../bench/stats")
local worlds = require("@self/worlds")

local options: { [string]: string } = {
	seconds = "12",
	settle = "3",
	as = "server",
	delay = "0",
	loss = "0",
	entities = "0",
	host = "1",
	most = "40000",
	client = "",
	hold = "0",
	from = "",
}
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
load("bench/players").join = function(world: any, id: string, team: string?, watches: any)
	-- nil in older code
	local names = Api.packetReader().names
	local began = os.clock()
	assert(
		world:join({ id = id, name = id, team = team, client = true, deltas = true, names = names, watches = watches })
	)
	local took = (os.clock() - began) * 1000
	local bytes = 0
	local came: { client.Came } = {}
	for _, sent in world:packets(id) do
		bytes += buffer.len(sent.data)
		table.insert(came, { tick = 1, data = sent.data })
	end
	table.insert(joins, { bytes = bytes, took = took })
	assert(world:apply(id, { type = "connectConfirm" }))
	table.insert(
		lines,
		Line.new(world, id, load, { delay = number("delay"), loss = number("loss") / 100, hold = number("hold") })
	)
	if options.client ~= "" then
		lines[#lines].came = came
	end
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
-- Of units, how many bytes of each field are others than when the unit was last written: by the field's place (UnitSync's form).
local fields: { [string]: number } = {}
local lastBytes: { [number]: string } = {}
local FIELDS = {
	{ "aimX, aimY", 8 },
	{ "baseRotation", 4 },
	{ "controller", 1 },
	{ "elevation", 4 },
	{ "flag", 8 },
	{ "health", 4 },
	{ "isShooting, mineTile", 5 },
	{ "mounts", 1 },
	{ "plans", 4 },
	{ "rotation", 4 },
	{ "shield", 4 },
	{ "spawnedByCore, stack", 7 },
	{ "statuses", 4 },
	{ "team, type, updateBuilding", 4 },
	{ "vel", 8 },
	{ "x, y", 8 },
}
local function changedFields(entity: any, now: string)
	local before = lastBytes[entity.id]
	lastBytes[entity.id] = now
	local mech, size = entity.syncForm() == "mech", #now
	if before == nil or #before ~= size then
		fields["another length"] = (fields["another length"] or 0) + size
		return
	end
	local first = 1 + #entity.abilities * 4
	-- A CommandAI's orders are longer than another AI's (UnitSync), and the statuses are what is left.
	local kind = first + 8 + if mech then 4 else 0
	local orders = if string.byte(now, kind + 1) ~= 9 then 1 elseif string.byte(now, kind + 3) == 1 then 14 else 6
	local statuses = size - (first + 73 + #entity.mounts * 9 + if mech then 4 else 0) - orders
	local at = first
	for _, field in FIELDS do
		local called, long = field[1] :: string, field[2] :: number
		if called == "baseRotation" and not mech then
			continue
		elseif called == "mounts" then
			long += #entity.mounts * 9
		elseif called == "controller" then
			long = orders
		elseif called == "statuses" then
			long += statuses
		end
		for i = at + 1, at + long do
			if string.byte(before, i) ~= string.byte(now, i) then
				fields[called] = (fields[called] or 0) + 1
			end
		end
		at += long
	end
end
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
		if entity.type ~= nil and entity.mounts ~= nil then
			local bytes = server.syncStream:toByteArray()
			changedFields(entity, buffer.readstring(bytes, at + 5, buffer.len(bytes) - at - 5))
		end
	end
end

local made = os.clock()
if options.host == "1" then
	load("src/net/Steady").FROM = 60
end
local it = worlds.make(load, name)
for _, id in it.players or {} do
	table.insert(
		lines,
		Line.new(it.world, id, load, { delay = number("delay"), loss = number("loss") / 100, hold = number("hold") })
	)
end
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

-- As roblox/server/Game's pace: the next snapshots wait as long as these, of so many bytes to one player, take of a second's (SNAPSHOT_BYTES).
local Administration, Vars = load("src/core/net/Administration"), load("src/core/Vars")
local interval = Administration.Config.snapshotInterval
local synced, loose = 0, 0
local intervals: { number } = {}
local function pace(most: number)
	loose += most
	if Vars.netServer.snapshotSyncTime ~= synced then
		synced = Vars.netServer.snapshotSyncTime
		interval:set(math.clamp(math.ceil(loose / number("most") * 1000), interval.defaultValue, 1000))
		table.insert(intervals, interval:num())
		loose = 0
	end
end

local tick = 0
local function run(ticks: number)
	for _ = 1, ticks do
		tick += 1
		it.act(tick)
		it.world:step()
		local most = 0
		for _, line in lines do
			most = math.max(most, line:update(tick))
		end
		if options.host == "1" then
			pace(most)
		end
	end
end
run(number("settle") * 60)
for _, line in lines do
	line:reset()
end
entities = {}
table.clear(fields)
table.clear(intervals)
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
for _, other in lines do
	if other.id == it.measured then
		line = other
	end
end
line:print(seconds)
if #intervals > 0 then
	print(string.format("  a snapshot every %.0f ms, in the middle", stats.percentile(intervals, 0.5)))
end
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
	local names = {}
	for field in fields do
		table.insert(names, field)
	end
	table.sort(names, function(a, b)
		return fields[a] > fields[b]
	end)
	print("\nof the units, bytes a second that are others than the time before, by field:")
	for _, field in names do
		print(string.format("  %-32s %8.0f", field, fields[field] / seconds))
	end
end

local sizes, times = {}, {}
for _, join in joins do
	table.insert(sizes, join.bytes)
	table.insert(times, join.took)
end
if #joins > 0 then
	print(
		string.format(
			"\njoining as the world began: %.0f bytes, %.1f ms",
			stats.percentile(sizes, 0.5),
			stats.percentile(times, 0.5)
		)
	)
end
if options.client ~= "" then
	assert(line.came ~= nil, "nothing has this world's first packets")
	local between = if #intervals > 0 then stats.percentile(intervals, 0.5) else interval.defaultValue
	client.play(options.client, from, line.came, number("settle") * 60, between)
end
if #it.world:players() > 0 then
	parts.print(load)
end
print(`the world after it: {it.world:hash()}`)
it.stop()
