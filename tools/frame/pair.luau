--!strict
-- Rodustry: original file (GPL-3.0).
-- What a change saves a client: this checkout's and another one's, each in a process of its own (turn.luau), frame by frame in turn, as
-- bench/pair does for a server. pair.sh starts it, with a server for each:
--
--   FPS=20 MODE=towerDefense WINDOW=911x416 sh tools/frame/pair.sh build/before tools/play/fight.txt
--
-- `build/before` is another checkout, inside of this one (docs/lanes/costs.md). Both play the same script and are sent the same, since
-- a server plays the same each time. In what the script measures, a frame of one comes after each frame of the other, and who is first
-- alternates. A machine's moods last longer than that, so the middle one of the ratios is good to some 1 or 2%, where two runs of
-- tools/frame/client are 15% apart. SWAP=1 has this checkout begin.
-- It also says what Roblox was told in one and not in the other.
-- PARTS=OverlayRenderer.drawTop,FarUnits.update has a clock around those too, by the profiler's names: ms a frame with all they call, in both. A
-- change of 1 in 100 is lost in the noise of a whole frame, and not in that of the function that it is in.
local net = require("@lune/net") :: any
local process = require("@lune/process") :: any
local serde = require("@lune/serde") :: any
local task = require("@lune/task")

local stats = require("../../bench/stats")

local folder, script = process.args[1], process.args[2]
local ports = { process.args[3], process.args[4] }

type Client = {
	name: string,
	-- How many of the script's measures it has begun, whether it is in one, and its frames in all of them.
	measures: number,
	measuring: boolean,
	frames: number,
	-- What each took, in ms, and what Roblox was told in them.
	times: { number },
	told: { [string]: number },
	-- What each of PARTS took a frame, in ms.
	parts: { [string]: number },
	ended: boolean,
}

local clients: { Client } = {}
local pulses: { number } = {}

-- Has a client wait until its next frame is due: they have one each, and the first of the two alternates.
local function takeTurns(self: Client)
	local first = clients[1] == self
	local other = if first then clients[2] else clients[1]
	while not other.ended and other.measures <= self.measures do
		if other.measures == self.measures then
			if not other.measuring or self.frames < other.frames then
				return
			elseif self.frames == other.frames and (self.frames % 2 == 0) == first then
				return
			end
		end
		task.wait()
	end
end

for i, name in if process.env.SWAP == "1" then { "now", "before" } else { "before", "now" } do
	clients[i] =
		{ name = name, measures = 0, measuring = false, frames = 0, times = {}, told = {}, parts = {}, ended = false }
end

local turns = tonumber(ports[2]) :: number + 1
local serving = net.serve(turns, function(request: any): any
	local self = clients[if clients[1].name == request.headers.name then 1 else 2]
	if request.path == "/begin" then
		self.measures += 1
		self.measuring = true
	elseif request.path == "/end" then
		self.measuring = false
		for name, took in serde.decode("json", request.body) do
			self.parts[name] = (self.parts[name] or 0) + took / self.measures
		end
		return { status = 200 }
	else
		local frame = serde.decode("json", request.body)
		table.insert(self.times, frame.took)
		table.insert(pulses, frame.pulse)
		for name, count in frame.told do
			self.told[name] = (self.told[name] or 0) + count
		end
		self.frames += 1
	end
	takeTurns(self)
	return { status = 200 }
end)

for i, one in clients do
	local at = if one.name == "before" then `{folder}/` else ""
	task.spawn(function()
		local result =
			process.exec("lune", { "run", "tools/frame/turn", at, ports[i], script, tostring(turns), one.name })
		one.ended, one.measuring = true, false
		if not result.ok then
			print(`{one.name} failed:\n{result.stdout}{result.stderr}`)
			process.exit(1)
		end
	end)
end
while not (clients[1].ended and clients[2].ended) do
	task.wait(0.05)
end
serving.stop()

table.sort(clients, function(a: Client, _b: Client): boolean
	return a.name == "before"
end)
local before, now = clients[1], clients[2]
local most, least = math.max(#before.times, #now.times), math.min(#before.times, #now.times)
if least == 0 then
	print(`{#before.times} frames before and {#now.times} now: does the script measure?`)
	process.exit(1)
elseif least < most * 0.9 then
	-- One of the game's frames that waits (Breaks) is several here, and when it does goes by the time. Both play as many ticks.
	print(`{#before.times} frames before and {#now.times} now: only the time of all together says something`)
elseif least ~= most then
	-- A script goes on by the ticks, and work beside the frames can move those a little. The last ones have no other then.
	print(
		`{#before.times} frames before and {#now.times} now: the means are of all, and the ratios of the first {least}`
	)
end
local middle = stats.percentile(pulses, 0.5)
for _, one in { before, now } do
	print(
		string.format(
			"%-6s %.2f ms a frame, %.1f pulses, the middle one %.2f ms, 95 in 100 within %.2f",
			one.name,
			stats.mean(one.times),
			stats.mean(one.times) / middle,
			stats.percentile(one.times, 0.5),
			stats.percentile(one.times, 0.95)
		)
	)
end
-- Two frames together, one that draws the world and one that doesn't: alone, the middle ratio would be either kind's.
local ratios = {}
for i = 2, least, 2 do
	table.insert(ratios, (now.times[i - 1] + now.times[i]) / (before.times[i - 1] + before.times[i]))
end
print(
	string.format(
		"now takes %.3f of the time, by the middle one of the ratios, and %.3f by the means",
		stats.percentile(ratios, 0.5),
		stats.mean(now.times) / stats.mean(before.times)
	)
)
local function sum(times: { number }): number
	local all = 0
	for _, took in times do
		all += took
	end
	return all
end
print(
	string.format(
		"all frames together, for the same ticks: %.0f ms before and %.0f now, %.3f of it",
		sum(before.times),
		sum(now.times),
		sum(now.times) / sum(before.times)
	)
)
local parts = {}
for name in now.parts do
	table.insert(parts, name)
end
table.sort(parts)
for _, name in parts do
	local was, is = before.parts[name] or 0, now.parts[name]
	print(
		string.format(
			"  %-36s %.3f ms, was %.3f: %.2f in 100 of the frame less",
			name,
			is,
			was,
			(was - is) / stats.mean(before.times) * 100
		)
	)
end
local names = {}
for _, one in clients do
	for name in one.told do
		if table.find(names, name) == nil and before.told[name] ~= now.told[name] then
			table.insert(names, name)
		end
	end
end
table.sort(names)
print(if #names == 0 then "Roblox was told as much" else "what Roblox was told more or less often, a frame:")
for _, name in names do
	local was, is = before.told[name] or 0, now.told[name] or 0
	print(string.format("  %8.1f, was %8.1f  %s", is / #now.times, was / #now.times, name))
end
