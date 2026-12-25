--!strict
-- Rodustry: original file (GPL-3.0).
-- How long the steps are that a slow client's game goes in. A frame of the game's costs hardly more if more time went by in it, and a late
-- phone's hold four ticks, as many as an upstream client's may. If they cost more than that time, its clock falls behind the server's: all
-- that moves is slow, and jumps where the server puts it right. So in a server's game a late client has fewer and longer ones, by steps:
-- its clock keeps up, and each of them has more of Roblox's frames to be done in (Pace), which come sooner for it. What moves glides on
-- in those (Stage.between), the player's own unit and the belts are worked out in short parts all the same (src/view/LongFrames), and
-- while the player drags something or has pressed a button the game's frames are as quick as ever (Pace.hurry).
--
-- A step is taken if frames were late for a second and the game had much of their time, and taken back once there is room. If that was wrong, the
-- next try comes after twice the time.
--
-- A world of one's own, which nobody puts right, has none of it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Pace = require("./Pace")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Vars = require(core:WaitForChild("Vars")) :: any

local Longer = {}

-- How far apart the game's frames may be on average, in seconds, by step.
Longer.STEPS = { 0.085, 0.11, 0.13 }
-- How much time one of them may hold then, in seconds: twice that, since they aren't all alike.
Longer.LONGEST = 16 / 60

-- For how long frames are looked at before anything is decided, in seconds, and the longest that one counts for: one that loads isn't late.
local LOOKED, LONGEST = 1, 0.25
-- Fewer frames a second than that are late, by the step that is taken then, if the game has at least that part of their time. The first step
-- costs a press a thirtieth of a second and gives a phone half as many frames again. The others are for one that has fewer than 30 with it.
local LATE, MUCH = { 40, 29, 29 }, 0.35
-- More than that leave room, by the step that is taken back then, or a smaller part.
local FINE, LITTLE = { 57, 45, 45 }, 0.25
-- A game whose frames are so far apart has no time to spare: it misses some of it whenever one is longer.
local TIGHT = 0.045
-- For how long there has to be room before a step is taken back, at first and at most, in seconds, and how soon after that a late client
-- shows that it was wrong.
local SOON, SELDOM, WRONG = 3, 60, 20

local step = 0
local tight = false
local seconds, frames, room = 0, 0, 0
local patience, since = SOON, math.huge

function Longer.reset()
	step, tight, seconds, frames, room, patience, since = 0, false, 0, 0, 0, SOON, math.huge
end

-- A frame of the screen's took so long. typical: what a frame of the game's costs of late, and apart: how far apart they are (Pace).
function Longer.frame(took: number, typical: number, apart: number)
	if Vars.net == nil or not Vars.net:client() then
		Longer.reset()
		return
	end
	seconds += math.min(took, LONGEST)
	frames += 1
	if seconds < LOOKED then
		return
	end
	local rate, looked, part = frames / seconds, seconds, typical / apart
	seconds, frames = 0, 0
	since += looked
	tight = apart > TIGHT
	if rate < LATE[math.min(step + 1, #LATE)] and part >= MUCH then
		room = 0
		if step < #Longer.STEPS then
			if since < WRONG then
				patience = math.min(patience * 2, SELDOM)
			elseif step == 0 then
				patience = SOON
			end
			since = math.huge
			step += 1
		end
	elseif step > 0 and (rate > FINE[step] or part < LITTLE) then
		room += looked
		if room >= patience then
			step -= 1
			room, since = 0, 0
		end
	else
		room = 0
	end
end

function Longer.step(): number
	return step
end

-- Pace's limit and longest.
function Longer.limit(): number
	return if step == 0 then Pace.LIMIT else Longer.STEPS[step]
end

function Longer.longest(): number
	return if step > 0 or tight then Longer.LONGEST else Pace.LONGEST
end

return Longer
