--!strict
-- Rodustry: original file (GPL-3.0).
-- How late a client is, from 0 for one with time to spare to 1: how rough what is unimportant may be (Sparing). It goes up while frames
-- come late, and down again, slowly, once they are fast, so that no step of it can be seen.
--
--   Load.frame(seconds, apart)   a frame of the screen: how long it took, and how far apart the game's own frames are of late
--   Load.level                   what it is now. While Load.on is false it is 0
--   Load.forced                  a level that it has whatever the frames do, to compare: Load.forced = 1. nil: as the frames are
--   Load.least                   the level that it has at the least: a host's whose world is only looked at (roblox/client/Backdrop)
--
-- The game's frames count too: its work is cut in slices (Pace), so the screen can have 60 while the world has 15.
local Load = {}

-- The host turns it on. It can change while the game runs.
Load.on = false
Load.forced = nil :: number?
Load.least = 0
Load.level = 0

-- With frames longer than LATE it goes up, and with ones shorter than FINE down, and it stays between them. In seconds, for the screen's
-- frames and for the game's.
local LATE, FINE = 1 / 50, 1 / 56
local LATE_APART, FINE_APART = 1 / 27, 1 / 36
-- How long, in seconds, it takes from 0 to 1 at least, and back.
local UP, DOWN = 4, 16
-- How long the frames have to be fast before it goes down. Each time that they are late again soon after, it is twice as long, up to LONGEST.
local WAIT, LONGEST = 2, 32
-- After how many seconds without a late frame it is WAIT again.
local FORGOTTEN = 60
-- How long the frames are looked at, and the longest that one counts for: a world that loads isn't late.
local LOOKED, MOST = 1, 0.1
Load.UP, Load.DOWN, Load.WAIT, Load.LONGEST = UP, DOWN, WAIT, LONGEST

-- A frame's length of late, how long the frames have been fast, and how long they have to be. own: the level by the frames alone.
local length, fast, waits, own = 1 / 60, 0, WAIT, 0
-- Whether it went down since it last went up.
local fell = false

function Load.reset()
	length, fast, waits, own, fell = 1 / 60, 0, WAIT, 0, false
	Load.level = 0
end

function Load.frame(seconds: number, apart: number?)
	seconds = math.min(seconds, MOST)
	length += (seconds - length) * math.min(seconds / LOOKED, 1)
	local between = apart or 0
	if length > LATE or between > LATE_APART then
		if fell then
			waits, fell = math.min(waits * 2, LONGEST), false
		end
		fast = 0
		own = math.min(own + seconds / UP, 1)
	elseif length < FINE and between < FINE_APART then
		fast += seconds
		if fast > waits and own > 0 then
			own, fell = math.max(own - seconds / DOWN, 0), true
		end
		if fast > FORGOTTEN then
			waits, fell = WAIT, false
		end
	else
		fast = 0
	end
	Load.level = if not Load.on then 0 else Load.forced or math.max(own, Load.least)
end

return Load
