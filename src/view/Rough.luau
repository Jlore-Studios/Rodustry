--!strict
-- Rodustry: original file (GPL-3.0).
-- Whether there is more in view than a client can show in time, so that a crowd is drawn more roughly (Wholes) until there isn't. A few units, or
-- frames that come fast enough, are drawn as ever.
--
-- It begins after a second of late frames, with so many units of crowds in view, if the game has at least a part of the frames' time: where the screen
-- has no more frames, or Roblox has most of the time, it would help nobody. It ends once there are far fewer units, or if frames come fast and the
-- game has so small a part of them that all would fit again. If that was wrong, the next try comes after twice the time, so nothing goes to and fro.
local Rough = {}

-- For how long frames are looked at before anything is decided, in seconds, and the longest that one counts for.
local LOOKED, LONGEST = 1, 0.25
-- Fewer frames a second than the first of each are late with at least so many units in view, and what part of their time the game has then.
Rough.LATE = { { 40, 20 }, { 56, 40 } }
local MUCH = 0.3
-- It ends with less than this part of those units, or with more frames than FINE and less than LITTLE of their time.
local FEWER, FINE, LITTLE = 0.5, 57, 0.45
-- For how long that has to be so, for units and for time, at first and at most, and how soon after that a late client shows that it was wrong.
local GONE, SOON, SELDOM, WRONG = 2, 5, 80, 20

-- How many units the crowds in the last picture had (Pictures.spread says it).
Rough.units = 0
-- Whether it is so now.
Rough.now = false

local seconds, frames = 0, 0
local least = 0
local few, room, patience, since = 0, 0, SOON, math.huge

function Rough.reset()
	Rough.units, Rough.now = 0, false
	seconds, frames, least = 0, 0, 0
	few, room, patience, since = 0, 0, SOON, math.huge
end

-- A frame of the screen's took so many seconds. part: what part of its frames' time the game has of late.
function Rough.frame(took: number, part: number)
	seconds += math.min(took, LONGEST)
	frames += 1
	if seconds < LOOKED then
		return
	end
	local rate, looked, units = frames / seconds, seconds, Rough.units
	seconds, frames = 0, 0
	since += looked
	if not Rough.now then
		if part < MUCH then
			return
		end
		for _, late in Rough.LATE do
			if rate < late[1] and units >= late[2] then
				patience = if since < WRONG then math.min(patience * 2, SELDOM) else SOON
				Rough.now, least, few, room = true, late[2] * FEWER, 0, 0
				return
			end
		end
		return
	end
	few = if units < least then few + looked else 0
	room = if rate > FINE and part < LITTLE then room + looked else 0
	if few >= GONE or room >= patience then
		Rough.now = false
		-- That there were fewer units says nothing of the time there is.
		since = if few >= GONE then math.huge else 0
	end
end

return Rough
