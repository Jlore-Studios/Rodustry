--!strict
-- Rodustry: original file (GPL-3.0).
-- A full round of Hex PvP on a server: what a tick takes, by part, by player and by how many there are, and what it takes to let one
-- more player in (docs/lanes/hexserver.md).
--
--   lune run tools/hexserver [full-15] [--ticks 240] [--as server|none|native] [--among 16] [--clients 1] [--idle 0]
--                            [--parts 1] [--joins 0] [--from build/before]
--
-- The world is one of bench/rounds, which tools/hexserver/play kept from a round that was really played: `full` has 16 who build and
-- fight, `mix` all kinds, some of whom are out by the 15th minute.
-- --among leaves only the first so many players, with their bases and armies. --clients 0 has them play without being sent anything,
-- and --idle 1 has them do nothing. --parts 1 puts a clock on each part of a tick, which costs next to nothing.
-- --joins N lets in N more, one every two seconds, who watch since no hex is free, and prints how long the server stood still for each.
-- --from is another checkout inside of this one (tools/before.sh) that has bench/round too.
local process = require("@lune/process")
local loader = require("../bench/loader")
local Profiler = require("../bench/Profiler")
local stats = require("../bench/stats")

local options: { [string]: string } =
	{ ticks = "240", as = "server", among = "16", clients = "1", idle = "0", parts = "1", joins = "0", from = "" }
local name = "full-15"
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

-- The parts of a tick, each a function that only the tick calls. EntityGroup.update is told apart by its group.
local PARTS = {
	["NetServer.sync"] = "what clients are sent",
	["AsyncCore.begin"] = "units that push each other",
	["Teams.updateTeamStats"] = "teams' statistics",
	["HexPvp.update"] = "the mode",
	["Pathfinder.run"] = "fields of the way",
	["ControlPathfinder.run"] = "units' own ways",
	["EntityGroup.updatePhysics"] = "trees of units and bullets",
	["EntityGroup.collide"] = "bullets that hit",
	["World.apply"] = "what players ask",
	["World.packets"] = "packets taken",
}
local GROUPS = {
	unit = "units",
	build = "buildings",
	bullet = "bullets",
	powerGraph = "power",
	player = "players",
	all = "all others",
	effect = "effects",
}
local only: { [string]: boolean } = {}
for part in PARTS do
	only[part] = true
end

local profiler = Profiler.new()
local own = loader.new(options.as :: any, function(file, value)
	if options.parts == "1" then
		profiler:watch(file, value, only)
	end
end)
local from = if options.from == "" then "" else `{options.from}/`
local function load(path: string): any
	return own(from .. path)
end

local began = os.clock()
local round = load("bench/round").start(name, {
	among = number("among"),
	clients = options.clients == "1",
	idle = options.idle == "1",
})
load("src/api").settleClasses()
local world = round.world

local byGroup: { [any]: { name: string, time: number } } = {}
if options.parts == "1" then
	local Groups, EntityGroup = load("src/core/gen/Groups"), load("src/core/entities/EntityGroup")
	for field, title in GROUPS do
		if Groups[field] ~= nil then
			byGroup[Groups[field]] = { name = title, time = 0 }
		end
	end
	local update = EntityGroup.update
	EntityGroup.update = function(group: any, ...: any)
		local at = byGroup[group]
		if at == nil then
			return update(group, ...)
		end
		local started = os.clock()
		update(group, ...)
		at.time += os.clock() - started
		return nil
	end
end

local function status(when: string)
	local now = world:status()
	print(`{when}: {now.units} units, {now.buildings} buildings, {load("src/core/gen/Groups").bullet:size()} bullets`)
end
status(string.format("%s, made in %.1f s", name, os.clock() - began))

local pulse: () -> number = loader.new("none")("bench/pulse")
local tick = 0
local acted = 0
local function step(): number
	tick += 1
	local started = os.clock()
	round.act(tick)
	acted += os.clock() - started
	world:step()
	return (os.clock() - started) * 1000
end
for _ = 1, 60 do
	step()
end

local ticks = number("ticks")
local times: { number }, pulses: { number } = {}, {}
for i in round.bytes do
	round.bytes[i] = 0
end
for _, at in byGroup do
	at.time = 0
end
acted = 0
if options.parts == "1" then
	profiler:start()
end
for i = 1, ticks do
	table.insert(times, step())
	if i % 5 == 0 then
		table.insert(pulses, pulse())
	end
end
profiler:stop()
status("after them")

local mean, speed = stats.mean(times), stats.percentile(pulses, 0.5)
print(
	string.format(
		"a tick takes %.2f ms, the middle one %.2f, 95 in 100 within %.1f, 99 within %.1f, the longest %.1f. %.1f pulses of %.2f ms",
		mean,
		stats.percentile(times, 0.5),
		stats.percentile(times, 0.95),
		stats.percentile(times, 0.99),
		stats.percentile(times, 1),
		mean / speed,
		speed
	)
)
if options.clients == "1" then
	print(string.format("each client is sent %.1f KB/s", stats.mean(round.bytes) / 1000 / (ticks / 60)))
end
if options.parts == "1" then
	local rows: { { name: string, time: number } } = {}
	local all = acted * 1000 / ticks
	for _, at in byGroup do
		table.insert(rows, { name = at.name, time = at.time * 1000 / ticks })
	end
	for _, row in profiler.rows do
		if string.sub(row.name, 1, 6) ~= "World." then
			table.insert(rows, { name = PARTS[row.name], time = row.total * 1000 / ticks })
		end
	end
	table.insert(rows, { name = "what players ask", time = all })
	table.sort(rows, function(a, b)
		return a.time > b.time
	end)
	local left = mean
	for _, row in rows do
		left -= row.time
		print(string.format("%8.2f ms %5.1f%%  %s", row.time, row.time / mean * 100, row.name))
	end
	print(string.format("%8.2f ms %5.1f%%  %s", left, left / mean * 100, "the rest"))
end

local joins = number("joins")
if joins > 0 then
	local took: { number } = {}
	for i = 1, joins do
		local id = `late {i}`
		local started = os.clock()
		assert(world:join({
			id = id,
			name = id,
			client = true,
			deltas = true,
			names = load("src/api").packetReader().names,
		}))
		local join = (os.clock() - started) * 1000
		local size = 0
		for _, sent in world:packets(id) do
			size += buffer.len(sent.data)
		end
		started = os.clock()
		assert(world:apply(id, { type = "connectConfirm" }))
		local confirm = (os.clock() - started) * 1000
		table.insert(took, join)
		print(string.format("  joining %.1f ms, %.1f KB; its client ready: %.1f ms", join, size / 1000, confirm))
		for _ = 1, 30 do
			step()
			world:packets(id)
		end
	end
	print(string.format("a player who joins stops the server for %.1f ms, the middle one", stats.percentile(took, 0.5)))
end
print(`the world after it: {world:hash()}`)
round.stop()
