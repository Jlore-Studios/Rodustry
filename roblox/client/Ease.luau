--!strict
-- Rodustry: original file (GPL-3.0).
-- How much the interface may take its time while the client has a lot to do: 0, and all of it is as exact and as soon as ever, or a step up to
-- Ease.MOST, which the host sets. Screen says what each step means. Everywhere the game leaves room, as with few things on the screen or on
-- a fast computer, it is 0.
--
-- One step at a time, after a second in which the game had much of the time or frames came late for it, and one back after some seconds with
-- room. What it spares is a tenth of the game's part at most, and far more than that is between what has it begin and what ends it: so it
-- doesn't go back and forth.
--
--   Ease.frame(took, typical, apart)     a frame of the screen, as Slow.frame
--   Ease.level()                         0 to MOST
local Ease = {}

-- The last step. 0 has the interface as it always was, at once and while the game runs too.
Ease.MOST = 0
-- The step that it is at though there is nothing to do, to see or measure one: 2 on a fast computer.
Ease.LEAST = 0

-- How long frames are looked at before anything is decided, in seconds, and the longest that one counts for.
local LOOKED, LONGEST = 1, 0.25
-- There is much to do if the game would have this part of the time with 60 of its frames a second at most, or if fewer frames than that come, the
-- screen's or its own, and it has that part: in slices (Pace) it never has much more. Where Roblox has most of the time, or the screen shows no
-- more, the interface needn't spare anything.
local MOSTLY, MUCH, LATE, SOME = 60, 0.6, 46, 0.3
-- There is room if it has less than this, and that many of both come, or less than that part.
local ROOM, FINE, LITTLE = 0.45, 54, 0.2
-- For how many seconds there has to be room for a step back.
local WAITS = 3

local level, seconds, frames, room = 0, 0, 0, 0

function Ease.reset()
	level, seconds, frames, room = 0, 0, 0, 0
end

-- took: how long it was. typical: what a frame of the game's costs of late, and apart: how far apart they are (Pace), all in seconds.
function Ease.frame(took: number, typical: number, apart: number)
	seconds += math.min(took, LONGEST)
	frames += 1
	if seconds < LOOKED then
		return
	end
	local rate, looked = frames / seconds, seconds
	seconds, frames = 0, 0
	-- Pace doesn't count more than so much for one.
	local own = 1 / math.max(apart, typical, 0.001)
	local part = typical * math.min(own, MOSTLY)
	rate = math.min(rate, own)
	if part >= MUCH or (rate < LATE and part >= SOME) then
		room = 0
		level = math.min(level + 1, Ease.MOST)
	elseif part < LITTLE or (rate > FINE and part < ROOM) then
		room += looked
		if room >= WAITS then
			room = 0
			level = math.max(level - 1, 0)
		end
	else
		room = 0
	end
end

function Ease.level(): number
	return math.min(math.max(level, Ease.LEAST), Ease.MOST)
end

return Ease
