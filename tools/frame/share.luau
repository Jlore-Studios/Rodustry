--!strict
-- Rodustry: original file (GPL-3.0).
-- What a client gives back of the game's part of a frame (roblox/client/Share), by a clock of its own and with frames as uneven as Studio's were:
-- what the game costs jumps from frame to frame, and so does Roblox's part. A few seconds for some hours of play.
--
--   lune run tools/frame/share [folder ...]     the Share of this checkout, and then those of others
--
-- The scenes are Studio's of 2026-12-24 (docs/lanes/sixty.md): the usual fight, sector 27's core, which has time to spare but a long frame now
-- and then, and a fight that begins there. tools/frame/pace has frames that are all alike, on computers of all speeds.
local process = require("@lune/process")
local host = require("../../tests/roblox/host")

local Rand = require("../../src/core/arc/math/Rand")

-- What cuts can't be made in is LUMP ms of a frame that draws the world and half of it of the next one, and the rest is in pieces.
local LUMP, PIECE = 1.6, 0.15
-- What moves between two pictures, in ms.
local GLIDE = 0.35

-- What a frame of the game's costs on average and Roblox's part, in ms, and how many seconds lie between two long frames.
-- `jumps`: how far the cost's level strays, as a part of it: it takes another every 0.3 to 1.5 seconds (Studio's went from 4 to 17 ms).
type Scene = { cost: number, roblox: number, long: number?, jumps: number? }
local FIGHT: Scene = { cost = 8.4, roblox = 13.1 }
local JUMPS: Scene = { cost = 8.4, roblox = 13.1, jumps = 0.4 }
local CORE: Scene = { cost = 3.5, roblox = 9, long = 12 }

-- Runs scenes one after the other, each for so many seconds of which the first `skip` aren't counted, and hears of each frame counted.
local function run(
	seed: number,
	parts: { { scene: Scene, seconds: number, skip: number } },
	each: (part: number, at: number, took: number, script: number, games: number, spared: number) -> (),
	-- Of a press: how long after it a frame of the game's began, and how long until that one was seen. There is one every second or so.
	press: ((heard: number, seen: number) -> ())?
)
	local world = host.new()
	local clock = 0
	world.os = {
		clock = function(): number
			return clock
		end,
	}
	local Pace, Breaks = world.load("roblox/client/Pace"), world.load("roblox/client/Breaks")
	local rand = Rand.new(seed)
	local scene, games = FIGHT, 0
	local level, changes = 1, 0
	-- When the player pressed, when it was heard, and what time it is for them.
	local pressed: number?, heard: number?, time, nextPress = nil, nil, 0, 5
	local over = false
	local pace = Pace.new(function()
		games += 1
		local mine = pressed ~= nil and heard == nil
		if mine then
			heard = time
		end
		local draws = games % 2 == 0
		if scene.jumps ~= nil and clock >= changes then
			level = 1 + (rand:random(2) - 1) * scene.jumps :: number
			changes = clock + 0.1 + rand:random(0.4)
		end
		local cost = scene.cost * level * (if draws then 1.3 else 0.7) * (0.75 + rand:random(0.5))
		if rand:chance(0.05) then
			cost *= 1 + rand:random(0.8)
		end
		local lump = if draws then LUMP else LUMP / 2
		for _ = 1, math.ceil((cost - lump) / PIECE) do
			Breaks.slice()
			clock += PIECE / 1000
		end
		Breaks.slice("the world")
		clock += lump / 1000
		Breaks.slice()
		over = over or mine
	end, function()
		clock += GLIDE / 1000
	end)
	local seconds = 1 / 60
	for i, part in parts do
		scene = part.scene
		local at, long = 0, 0
		while at < part.seconds do
			local since, before = clock, games
			if press ~= nil and time >= nextPress and pressed == nil then
				-- At some time in the last frame.
				pressed = time - rand:random(seconds)
				nextPress = time + 0.5 + rand:random(1)
				if pace.hurry ~= nil then
					pace:hurry()
				end
			end
			pace:step(seconds)
			local script = clock - since
			local roblox = scene.roblox * (0.85 + rand:random(0.3))
			if rand:chance(0.04) then
				roblox *= 1 + rand:random(0.6)
			end
			long += seconds
			if scene.long ~= nil and long > scene.long :: number then
				long = 0
				roblox += 45
			end
			seconds = math.max(script + roblox / 1000, 1 / 60)
			at += seconds
			time += seconds
			if over and press ~= nil then
				press((heard :: number) - pressed :: number, time - pressed :: number)
				pressed, heard, over = nil, nil, false
			end
			if at > part.skip then
				each(i, at, seconds, script, games - before, if pace.share ~= nil then pace.share.spared else 0)
			end
		end
	end
end

local function row(name: string, scene: Scene)
	local frames: { number } = {}
	local time, script, games, spared, most = 0, 0, 0, 0, 0
	for seed = 1, 10 do
		run(seed, { { scene = scene, seconds = 124, skip = 4 } }, function(_part, _at, took, ours, ended, gives)
			table.insert(frames, took)
			time += took
			script += ours
			games += ended
			spared += gives
			most = math.max(most, gives)
		end)
	end
	table.sort(frames)
	print(
		string.format(
			"  %-24s %5.1f frames a second, %4.1f of the game's, script %4.2f ms, 95 in 100 within %4.1f, 99 within %4.1f; given back %4.2f ms, %4.2f at most",
			name,
			#frames / time,
			games / time,
			script / #frames * 1000,
			frames[math.ceil(#frames * 0.95)] * 1000,
			frames[math.ceil(#frames * 0.99)] * 1000,
			spared / #frames * 1000,
			most * 1000
		)
	)
end

row("the usual fight", FIGHT)
row("the fight, costs jump", JUMPS)
row("time to spare", CORE)
-- What a press takes. tools/frame/client's line on that is for one that the game doesn't know of, and has no Pace.hurry.
local presses, heard, seen = 0, 0, {} :: { number }
for seed = 1, 10 do
	run(seed, { { scene = JUMPS, seconds = 120, skip = 120 } }, function() end, function(after, until_)
		presses += 1
		heard += after
		table.insert(seen, until_)
	end)
end
table.sort(seen)
local sum = 0
for _, one in seen do
	sum += one
end
print(
	string.format(
		"  a press there: heard after %.1f ms, seen after %.1f, 95 in 100 within %.1f (%d)",
		heard / presses * 1000,
		sum / presses * 1000,
		seen[math.ceil(presses * 0.95)] * 1000,
		presses
	)
)
-- A fight begins: how many frames a second there are in each of its seconds.
local counts: { number } = table.create(8, 0)
local RUNS = 40
for seed = 1, RUNS do
	run(
		seed,
		{ { scene = CORE, seconds = 30, skip = 30 }, { scene = FIGHT, seconds = 8, skip = 0 } },
		function(part, at)
			if part == 2 and at < 8 then
				counts[at // 1 + 1] += 1 / RUNS
			end
		end
	)
end
local text = ""
for _, count in counts do
	text ..= string.format(" %4.1f", count)
end
print(`  a fight begins, by second:{text}`)

-- Each in its own checkout: what it requires is its own then.
for _, folder in process.args do
	print(`{folder}:`)
	local result = process.exec("lune", { "run", "tools/frame/share" }, { cwd = folder })
	print(result.stdout .. result.stderr)
end
