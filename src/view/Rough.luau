--!strict
-- Rodustry: original file (GPL-3.0).
-- Whether there is more in view than a client can show in time, so that a crowd is drawn more roughly (Wholes) until there isn't. A few units, or
-- frames that come fast enough, are drawn as ever.
--
-- A client's work is cut in slices (roblox/client/Pace), so the screen can have 60 frames a second while the game has 15: either can be late.
-- It begins after a second of late frames, with so many units of crowds in view, if the game has at least a part of the frames' time: where the screen
-- has no more frames, or Roblox has most of the time, it would help nobody. It ends once there are far fewer units, or if frames come fast and the
-- game has so small a part of them that all would fit again. If that was wrong, the next try comes after twice the time, so nothing goes to and fro.
local Rough = {}

-- For how long frames are looked at before anything is decided, in seconds, and the longest that one counts for.
local LOOKED, LONGEST = 1, 0.25
-- Fewer frames of the screen's a second than the first of each, or of the game's than the second, are late with at least so many units in view. And what
-- part of its frames' time the game has then.
Rough.LATE = { { 40, 20, 20 }, { 56, 28, 40 } }
local MUCH = 0.3
-- It ends with less than this part of those units, or with more frames than FINE and FINE_GAME and less than LITTLE of their time.
local FEWER, FINE, FINE_GAME, LITTLE = 0.5, 57, 40, 0.45
-- For how long that has to be so, for units and for time, at first and at most, and how soon after that a late client shows that it was wrong.
local GONE, SOON, SELDOM, WRONG = 2, 5, 80, 20

-- How many units the crowds in the last picture had, and those of the one under way so far (Pictures.spread says it, and there are several in a picture).
Rough.units, Rough.counted = 0, 0
-- Whether it is so now.
Rough.now = false
-- Whether it could soon be: a crowd takes much of the time. What it needs can be made then (Wholes).
Rough.soon = false

local seconds, frames = 0, 0
local least = 0
local few, room, patience, since = 0, 0, SOON, math.huge

-- A new picture (Wholes.begin).
function Rough.begin()
	Rough.units, Rough.counted = Rough.counted, 0
end

function Rough.reset()
	Rough.units, Rough.counted, Rough.now = 0, 0, false
	Rough.soon = false
	seconds, frames, least = 0, 0, 0
	few, room, patience, since = 0, 0, SOON, math.huge
end

-- A frame of the screen's took so many seconds. part: what part of its own frames' time the game has of late, and apart: how far apart those are, in
-- seconds.
function Rough.frame(took: number, part: number, apart: number)
	seconds += math.min(took, LONGEST)
	frames += 1
	if seconds < LOOKED then
		return
	end
	local rate, games, looked, units = frames / seconds, 1 / apart, seconds, Rough.units
	seconds, frames = 0, 0
	since += looked
	Rough.soon = Rough.now or part >= MUCH and units >= Rough.LATE[1][3]
	if not Rough.now then
		if part < MUCH then
			return
		end
		for _, late in Rough.LATE do
			if (rate < late[1] or games < late[2]) and units >= late[3] then
				patience = if since < WRONG then math.min(patience * 2, SELDOM) else SOON
				Rough.now, least, few, room = true, late[3] * FEWER, 0, 0
				return
			end
		end
		return
	end
	few = if units < least then few + looked else 0
	room = if rate > FINE and games > FINE_GAME and part < LITTLE then room + looked else 0
	if few >= GONE or room >= patience then
		Rough.now = false
		-- That there were fewer units says nothing of the time there is.
		since = if few >= GONE then math.huge else 0
	end
end

return Rough
