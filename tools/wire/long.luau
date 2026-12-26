--!strict
-- Rodustry: original file (GPL-3.0).
-- How long a server's updates are, by the clock, everything interpreted: those that write a snapshot, which are the longest, and the others. And how long a
-- client takes to read one. A scene of tools/wire/share is played anew for each way, in turns:
--
--   SCENE=walk LENGTH=2 lune run tools/wire/long [updates] [runs]
--
-- plain   each unit's fields are written one by one, and all units in each snapshot
-- quick   a unit is written in one go (UnitSync.write)
-- steady  and those that a client works out by itself aren't (net/Steady), from FROM units on: 100
-- parts   and each snapshot is written in three parts, one update after another (Connections.PARTS)
-- WAYS    which of them, with commas
--
-- Run nothing else meanwhile. The hash is of the server's world. With READS=1 the client's units take ids and chances of the same process, so then only ways that
-- send a unit's first snapshot in the same update have the same.
local process = require("@lune/process") :: any
local Loader = require("../../bench/loader") :: any

local UPDATES, RUNS = tonumber(process.args[1]) or 90, tonumber(process.args[2]) or 3
local WAYS = string.split(process.env.WAYS or "plain,quick,steady,parts", ",")

type Times = { snapshot: { number }, other: { number }, read: { number }, bytes: number, snapshots: number }

local function run(way: string): (Times, string)
	local load = Loader.new("none")
	local UnitSync, Steady = load("src/core/entities/UnitSync"), load("src/net/Steady")
	local share = load("tools/wire/share")
	if way == "plain" then
		UnitSync.write = function(): boolean
			return false
		end
	end
	load("src/api/Connections").PARTS = if way == "parts" then 3 else 1
	Steady.FROM = if way == "steady" or way == "parts" then tonumber(process.env.FROM or "") or 100 else math.huge
	local world = share.start(1)
	local times: Times = { snapshot = {}, other = {}, read = {}, bytes = 0, snapshots = 0 }
	local provider = load("src/core/Vars").net.provider
	for i = 1, UPDATES do
		share.act(world, i)
		local before, reads, bytes = provider.passes, share.spent.reads, share.spent.bytes
		local began = os.clock()
		world.step()
		local read = share.spent.reads - reads
		local took = os.clock() - began - read
		times.bytes += share.spent.bytes - bytes
		if provider.passes ~= before then
			table.insert(times.snapshot, took * 1000)
			table.insert(times.read, read * 1000)
		else
			table.insert(times.other, took * 1000)
		end
	end
	local hash = world.hash()
	world.close()
	return times, hash
end

local function mean(values: { number }): number
	local all = 0
	for _, value in values do
		all += value
	end
	return all / math.max(#values, 1)
end

local function middle(values: { number }): number
	table.sort(values)
	return values[(#values + 1) // 2] or 0
end

local found: { [string]: { [string]: { number } } } = {}
local names = { "update", "with a snapshot", "without", "a client reads", "KB each" }
for i = 1, RUNS do
	for _, way in WAYS do
		local times, hash = run(way)
		local all = table.move(times.other, 1, #times.other, #times.snapshot + 1, table.clone(times.snapshot))
		local row = {
			mean(all),
			mean(times.snapshot),
			mean(times.other),
			mean(times.read),
			times.bytes / 1000 / math.max(#times.snapshot, 1),
		}
		found[way] = found[way] or {}
		for k, name in names do
			found[way][name] = found[way][name] or {}
			table.insert(found[way][name], row[k])
		end
		print(
			string.format(
				"%d %-7s %6.2f %6.2f %6.2f %6.2f %6.2f  %s",
				i,
				way,
				row[1],
				row[2],
				row[3],
				row[4],
				row[5],
				string.sub(hash, 1, 14)
			)
		)
	end
end
print(`{process.env.SCENE or "walk"}: ms, the middle of {RUNS} runs`)
for _, name in names do
	local row = {}
	for _, way in WAYS do
		table.insert(row, string.format("%s %.2f", way, middle(found[way][name])))
	end
	print(string.format("  %-16s %s", name, table.concat(row, "   ")))
end
