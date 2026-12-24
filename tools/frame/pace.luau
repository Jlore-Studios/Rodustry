--!strict
-- Rodustry: original file (GPL-3.0).
-- What the slices of the game's frame (roblox/client/Pace) make of clients of all speeds, by a clock of its own: the same costs each time, in
-- a few seconds for half an hour of play. So two checkouts (tools/before.sh) can be compared, which runs of the game here can hardly be.
--
--   lune run tools/frame/pace [folder ...]     the Pace of this checkout, and then those of others
--
-- A game's frame is that of the fight (tools/play/fight.txt) at speed 1: logic, then the world or, in the next one, the interface, each drawn
-- in small pieces and shown in one. Some cost more, as when much explodes. Roblox's own part of a frame comes on top.
local process = require("@lune/process")
local host = require("../../tests/roblox/host")

local Rand = require("../../src/core/arc/math/Rand")

-- In milliseconds, at speed 1.
local LOGIC, DRAWN, SHOWN, INTERFACE, PANES, GLIDE = 5, 10, 6, 4, 2.5, 1
local PIECE = 0.15
local SPEEDS = { 2.8, 2.3, 2, 1.4, 1, 0.7, 0.55, 0.45, 0.35, 0.25 }

type Got = { fps: number, games: number, pictures: number, within: number, longest: number, lost: number }

local function simulate(speed: number, roblox: number, vsync: boolean): Got
	local world = host.new()
	local clock = 0
	world.os = {
		clock = function(): number
			return clock
		end,
	}
	local Pace, Breaks = world.load("roblox/client/Pace"), world.load("roblox/client/Breaks")
	local rand = Rand.new(7)
	local function work(ms: number)
		clock += ms / 1000 / speed
	end
	local function pieces(ms: number)
		for _ = 1, math.ceil(ms / PIECE) do
			Breaks.slice()
			work(PIECE)
		end
	end
	local games, pictures, given = 0, 0, 0
	local pace = Pace.new(function(seconds: number)
		games += 1
		given += math.min(seconds, Pace.LONGEST)
		local more = 0.85 + rand:random(0.3)
		if rand:chance(0.06) then
			more += rand:random(1)
		end
		pieces(LOGIC * more)
		if games % 2 == 0 then
			pieces(DRAWN * more)
			Breaks.slice("the world")
			work(SHOWN * more)
			pictures += 1
		else
			pieces(INTERFACE * more)
			Breaks.slice("the interface")
			work(PANES * more)
		end
		Breaks.slice()
	end, function(_seconds: number, _at: number)
		work(GLIDE)
	end)
	local seconds, time = 1 / 60, 0
	local frames: { number } = {}
	local SKIP, LONG = 5, 125
	local skipped = false
	while time < LONG do
		if time > SKIP and not skipped then
			skipped, games, pictures, given = true, 0, 0, 0
		end
		local since = clock
		pace:step(seconds)
		seconds = clock - since + roblox / 1000
		seconds = if vsync then math.ceil(seconds * 60 - 0.05) / 60 else math.max(seconds, 1 / 240)
		time += seconds
		if time > SKIP then
			table.insert(frames, seconds)
		end
	end
	table.sort(frames)
	local span = LONG - SKIP
	return {
		fps = #frames / span,
		games = games / span,
		pictures = pictures / span,
		within = frames[math.ceil(#frames * 0.95)] * 1000,
		longest = frames[math.ceil(#frames * 0.99)] * 1000,
		lost = (1 - given / span) * 100,
	}
end

-- The last one is what Studio has in the fight today, at a speed of some 2.3 (docs/lanes/sixty.md).
for _, case in { { 5, false }, { 8, true }, { 12, false } } do
	local roblox, vsync = case[1] :: number, case[2] :: boolean
	print(`Roblox's own {roblox} ms{if vsync then ", and a picture each 60th of a second or later" else ""}:`)
	for _, speed in SPEEDS do
		local got = simulate(speed, roblox, vsync)
		print(
			string.format(
				"  speed %.2f: %5.1f frames a second, %4.1f of the game's; 95 in 100 within %5.1f ms, 99 within %5.1f; clock %4.1f%% behind",
				speed,
				got.fps,
				got.games,
				got.within,
				got.longest,
				got.lost
			)
		)
	end
end
-- Each in its own checkout: what it requires is its own then.
for _, folder in process.args do
	print(`{folder}:`)
	local result = process.exec("lune", { "run", "tools/frame/pace" }, { cwd = folder })
	print(result.stdout .. result.stderr)
end
