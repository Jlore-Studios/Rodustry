--!strict
-- Rodustry: original file (GPL-3.0).
-- What a server's snapshots and packets take of its time, by part, and how many of what it does for each: tools/wire/share's scenes, compiled as a
-- Roblox server does. From the root, or from a checkout that tools/before.sh made, to compare:
--
--   SCENE=crowd UNITS=300 STEADY=60 PLAYERS=8 lune run tools/wire/server
--
-- SCENE, PLAYERS, STEADY, PARTS, LENGTH and SETTLE are share's, and UNITS and TEAMS bench/crowd's.
-- TICKS   how many are measured: 240
-- FOG     1: with fog, where each team gets a snapshot of its own
-- AS      server, or native (bench/loader)
--
-- The times are for each snapshot, and hold what the clock itself takes. A part that calls another has it in its first number, and not in `own`.
local process = require("@lune/process") :: any
local loader = require("../../bench/loader")

local own = loader.new((process.env.AS or "server") :: any)
local share: any = own("tools/wire/share")
local Vars: any = own("src/core/Vars")
local TICKS = tonumber(process.env.TICKS or "") or 240

type Row = { name: string, calls: number, seconds: number, own: number, most: number }
local rows: { Row } = {}
local stack: { { inside: number } } = {}
local on = false

-- Measures of[name] from here on. of is an object or its class.
local function watch(of: any, name: string, label: string)
	local run = of[name]
	local row: Row = { name = label, calls = 0, seconds = 0, own = 0, most = 0 }
	table.insert(rows, row)
	of[name] = function(...: any): ...any
		if not on then
			return run(...)
		end
		local frame = { inside = 0 }
		table.insert(stack, frame)
		local from = os.clock()
		local a, b, c = run(...)
		local took = os.clock() - from
		table.remove(stack)
		row.calls += 1
		row.seconds += took
		row.own += took - frame.inside
		row.most = math.max(row.most, took)
		if #stack > 0 then
			stack[#stack].inside += took
		end
		return a, b, c
	end
end

local function middle(of: { number }): number
	table.sort(of)
	return of[#of // 2 + 1] or 0
end

local world = share.start(1)
local server, provider = Vars.netServer, Vars.net.provider
if process.env.FOG == "1" then
	Vars.state.rules.fog = true
end
for _, name in { "sync", "writeStateSnapshot", "writeEntitySnapshotsAll", "writeEntitySnapshotsTeam", "writeEntity" } do
	watch(server, name, name)
end
local Provider, Connection = getmetatable(provider), getmetatable(provider.connections[1])
for _, name in { "gather", "entities", "writeBlocks", "take", "encode" } do
	watch(Provider, name, `Provider.{name}`)
end
watch(Connection, "send", "Connection.send")
watch(Vars.net, "send", "Net.send")
local Writer = getmetatable(provider.connections[1].deltas)
watch(Writer, "write", "Writer.write")
watch(Writer, "received", "Writer.received")
watch(getmetatable(provider.steady), "passes", "Steady.passes")

local wrote, reused, unseen = provider.wrote or 0, provider.reused or 0, provider.unseen or 0
local with, without = {}, {}
on = true
for i = 1, TICKS do
	share.act(world, i)
	local syncs = provider.syncs
	local from = os.clock()
	world.step()
	table.insert(if provider.syncs > syncs then with else without, (os.clock() - from) * 1000)
end
on = false

local snapshots = #with
print(
	string.format(
		"%d snapshots. A tick with one %.2f ms, the longest %.2f, and one without %.2f",
		snapshots,
		middle(with),
		with[snapshots] or 0,
		middle(without)
	)
)
table.sort(rows, function(a, b)
	return a.seconds > b.seconds
end)
for _, row in rows do
	if row.calls > 0 then
		print(
			string.format(
				"  %-26s %7.1f calls %8.3f ms, own %7.3f, the longest %6.2f",
				row.name,
				row.calls / snapshots,
				row.seconds / snapshots * 1000,
				row.own / snapshots * 1000,
				row.most * 1000
			)
		)
	end
end
if provider.wrote ~= nil then
	print(
		string.format(
			"for each snapshot %.1f entities written, %.1f taken from another team's, %.1f left out since nobody sees them",
			(provider.wrote - wrote) / snapshots,
			(provider.reused - reused) / snapshots,
			(provider.unseen - unseen) / snapshots
		)
	)
end
print(world.hash())
world.close()
