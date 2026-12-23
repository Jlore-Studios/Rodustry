--!strict
-- Rodustry: original file (GPL-3.0).
-- A full place, measured: the demo place's server with players who come, play, misbehave, leave and come back
-- (tests/roblox/crowd.luau), over several rounds.
--
--   lune run tools/place                       an hour of the game with 30 players, in 4 rounds
--   lune run tools/place minutes=5 rounds=1 as=server
--
-- It prints, for each round, the milliseconds a tick takes the server, those that what the players send takes besides, how
-- many of a tick's the snapshots take (sync, to write them, and send), the bytes a second to each player, and the memory
-- after the round, once collected. "worst" is the longest tick, and "begin" the one that began the round. In the end:
-- what was sent, either way, by its kind.
--
-- as      native (the default) compiles every module to native code, which takes the least time to run through. "server"
--         compiles as a Roblox server does (bench/loader.luau): only then do the milliseconds say something of one.
-- players, seed, minutes, rounds
-- mode    what the place plays: survival, hexPvp, towerDefense (roblox/server/Playlist)
-- arrive  over how many minutes the players come (3)
-- army    how many units their team has besides their own (20)
-- look=1  counts what the entity snapshots are made of too, by the class of the entity. The milliseconds are too many then.
-- strangers=1  every visit is another person's
local process = require("@lune/process")
local collected = require("../tests/collected")
local loader = require("../bench/loader")

local given: { [string]: string } = {
	as = "native",
	players = "30",
	seed = "1",
	minutes = "60",
	rounds = "4",
	mode = "survival",
	arrive = "3",
	army = "20",
	look = "0",
	strangers = "0",
}
for _, arg in process.args do
	local name, value = string.match(arg, "^(%w+)=(%w+)$")
	if name == nil or given[name] == nil then
		error(`{arg} is none of what this file's header lists`, 0)
	end
	given[name] = value
end
local function number(name: string): number
	return tonumber(given[name]) or error(`{name} is a number`, 0)
end

local load = loader.new(given.as :: any)
local Crowd = load("tests/roblox/crowd")
local crowd = Crowd.new({
	players = number("players"),
	seed = number("seed"),
	arrive = number("arrive") * 3600,
	army = number("army"),
	troll = 6,
	mode = given.mode,
	settle = true,
	look = number("look") == 1,
	strangers = number("strangers") == 1,
})

local ticks = number("minutes") * 3600
local rounds = number("rounds")
local began = os.clock()
print(`{given.players} players, {given.minutes} minutes, {given.rounds} rounds, {given.mode}, compiled as {given.as}`)
print("round  minutes  players  server ms  intents ms  sync ms  send ms  worst  begin  KB/s each  peak KB/s  memory MB")

local last = { ticks = 0, server = 0, intents = 0, sync = 0, send = 0, seconds = 0, bytes = 0 }
local ended, worst, begin, inside = 0, 0, 0, 0

local function bytesSent(): number
	local all = 0
	for name, tally in crowd.sent do
		all += if name == "WorldStream" then 0 else tally.bytes
	end
	return all
end

local function report(round: number)
	local memory = collected() / 1024
	local took = crowd.took
	local count = math.max(1, crowd.ticks - last.ticks)
	local bytes = bytesSent()
	print(
		string.format(
			"%5d %8.1f %8.1f %10.2f %11.2f %8.2f %8.2f %6.1f %6.0f %10.1f %10.1f %10.2f",
			round,
			count / 3600,
			inside / count,
			(took.server - last.server) / count * 1000,
			(took.intents - last.intents) / count * 1000,
			(took.sync - last.sync) / count * 1000,
			(took.send - last.send) / count * 1000,
			worst * 1000,
			begin * 1000,
			(bytes - last.bytes) / math.max(1, crowd.seconds - last.seconds) / 1000,
			crowd.peak / 1000,
			memory
		)
	)
	last = {
		ticks = crowd.ticks,
		server = took.server,
		intents = took.intents,
		sync = took.sync,
		send = took.send,
		seconds = crowd.seconds,
		bytes = bytes,
	}
	crowd.peak, worst, begin, inside = 0, 0, 0, 0
end

local ok, problem = xpcall(function()
	for tick = 1, ticks do
		local round, server = crowd.round, crowd.took.server
		crowd:tick()
		inside += crowd:inside()
		if crowd.round ~= round then
			-- The new world has just been made and sent to everyone, and the old one is gone.
			local took = crowd.took.server - server
			report(round)
			begin = took
		else
			worst = math.max(worst, crowd.took.server - server)
		end
		if tick < ticks and ended < rounds - 1 and tick % (ticks // rounds) == 0 then
			ended += 1
			crowd:endRound()
		end
	end
	report(crowd.round)
end, debug.traceback)
local entities = crowd.entities
crowd:close()
if not ok then
	error(problem, 0)
end

local seconds = math.max(1, crowd.seconds)
local names: { string } = {}
for name in crowd.sent do
	table.insert(names, name)
end
table.sort(names, function(a, b)
	return crowd.sent[a].bytes > crowd.sent[b].bytes
end)
print(`\n{crowd.visits} visits, {crowd.refused} texts refused, {math.floor(os.clock() - began)} s to run`)
print("\nwhat the players sent: how many each second, the milliseconds of each, and of the worst")
local types: { string } = {}
for name in crowd.intents do
	table.insert(types, name)
end
table.sort(types, function(a, b)
	return crowd.intents[a].took > crowd.intents[b].took
end)
for _, name in types do
	local tally = crowd.intents[name]
	print(
		string.format(
			"%-28s %8.2f %10.3f %8.1f",
			name,
			tally.count / crowd.ticks * 60,
			tally.took / tally.count * 1000,
			tally.worst * 1000
		)
	)
end
print("\nto each player, each second: packets, bytes")
for _, name in names do
	local tally = crowd.sent[name]
	local way = if tally.reliable then "reliable" else ""
	print(string.format("%-28s %8.2f %10.1f  %s", name, tally.packets / seconds, tally.bytes / seconds, way))
end
if entities ~= nil then
	print(
		"\nthe entity snapshots by what they are of: how many, bytes of each, the part of the bytes that was the same in the"
	)
	print("snapshot before, the part that was in the first one of that second, and those that were all the same")
	for name, tally in entities do
		print(
			string.format(
				"%-28s %8d %8.1f %6.0f%% %6.0f%% %6.0f%%",
				name,
				tally.count,
				tally.bytes / tally.count,
				100 * tally.same / tally.bytes,
				100 * tally.second / tally.bytes,
				100 * tally.still / tally.count
			)
		)
	end
end
for _, list in { crowd.failures, crowd.errors, crowd.place.server.warnings } do
	for i = 1, math.min(#list, 5) do
		print(`\nproblem {i} of {#list}: {list[i]}`)
	end
end
if #crowd.failures + #crowd.place.server.warnings > 0 or not crowd.closed then
	process.exit(1)
end
