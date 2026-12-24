--!strict
-- Rodustry: original file (GPL-3.0).
-- The player's computer that tools/play/client's measure stands for with FPS=real: how fast it is, and what Roblox itself takes of each
-- frame. And what a player feels of a slow one: how late a press is, and whether the game's clock keeps up.
--
--   SLOW=3     a phone three times as slow as the laptop that was measured in Studio (docs/lanes/phones.md). 1 is that laptop itself.
--              How fast this machine is just now is timed between the frames, so that two runs can be compared.
--   SPEED=2    or: twice as fast as this machine, whatever that is
--   ROBLOX=8   what Roblox takes in ms, with nothing of the game's moving
--
-- With SLOW, each part that is moved costs Roblox MOVED ms on the laptop, and as many times as much as the phone is slower: 1,700 of them
-- took 4.6 ms in Studio (docs/lanes/pace.md). The 8 aren't more on a phone, since most of what that laptop had was Studio's.
local process = require("@lune/process") :: any

local meter = require("./meter")

local device = {}

local MOVED = 0.0027
-- What meter's yardstick takes on the laptop, in seconds: the fight's script has Studio's length so.
local YARD = 0.00055

local slow = tonumber(process.env.SLOW)
-- Of how many frames' yardsticks the middle one says how fast this machine is.
local LOOKED = 21
local yards: { number } = {}

-- How many times as fast as this machine it is. With SLOW that is timed anew all through a measure: a machine's speed can change by half
-- from one minute to the next.
device.speed = tonumber(process.env.SPEED) or 1

-- What time it is on the player's computer, which goes on evenly as that changes.
local from, at = os.clock(), 0
function device.clock(): number
	return at + (os.clock() - from) / device.speed
end

-- So many seconds of this machine weren't the player's computer's.
function device.stood(seconds: number)
	from += seconds
end

local function set(speed: number)
	at, from = device.clock(), os.clock()
	device.speed = speed
end

-- After each frame that is measured.
function device.look()
	if slow == nil then
		return
	end
	table.insert(yards, meter.yardstick())
	if #yards > LOOKED then
		table.remove(yards, 1)
	end
	local all = table.clone(yards)
	table.sort(all)
	set(all[(#all + 1) // 2] / YARD / slow)
end
for _ = 1, LOOKED do
	device.look()
end

local base = (tonumber(process.env.ROBLOX) or 8) / 1000
local counted = 0

-- What Roblox takes of the frame that was just run, in seconds.
function device.roblox(): number
	local moved = if meter.told ~= nil then meter.told["parts moved"] or 0 else 0
	local more = if moved >= counted then moved - counted else moved
	counted = moved
	return base + more * MOVED / 1000 * (slow or 0)
end

-- When each of the game's frames began, and by when the world and all that it changed was shown, by the player's clock.
local begins: { number }, ends: { number } = {}, {}
local ticksFrom, timeFrom = 0, 0

function device.begin(time: number, ticks: number)
	begins, ends = {}, {}
	timeFrom, ticksFrom = time, ticks
end

-- After one of Roblox's frames, at `time`, which takes `took` until it is seen. began: when the game's frame that is under way, or the
-- last, began. over: whether none is under way.
function device.frame(time: number, took: number, began: number, over: boolean)
	if #begins == 0 or began > begins[#begins] then
		if #begins > #ends then
			-- The one before ended in this frame too.
			table.insert(ends, time + took)
		end
		table.insert(begins, began)
	end
	if over and #begins > #ends then
		table.insert(ends, time + took)
	end
end

-- A press at any time waits for the beginning of the game's next frame, and is seen at that one's end, at the earliest.
function device.finish(time: number, ticks: number)
	local heard, seen, whole, most = 0, 0, 0, 0
	for i = 2, math.min(#begins, #ends) do
		local apart = begins[i] - begins[i - 1]
		whole += apart
		heard += apart * apart / 2
		seen += apart * (apart / 2 + ends[i] - begins[i])
		most = math.max(most, apart + ends[i] - begins[i])
	end
	if whole == 0 then
		return
	end
	print(
		string.format(
			"  a press is heard after %.0f ms on average, and what it does is seen after %.0f, at most %.0f",
			heard / whole * 1000,
			seen / whole * 1000,
			most * 1000
		)
	)
	print(string.format("  the game's clock went %.2f of the time", (ticks - ticksFrom) / 60 / (time - timeFrom)))
end

return device
