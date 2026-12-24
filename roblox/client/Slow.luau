--!strict
-- Rodustry: original file (GPL-3.0).
-- How often a slow client draws its world. Drawing it is half of what a frame costs, and it is drawn in every other of the game's
-- frames (Turns). A phone that is late has it drawn less often still, by steps, and as often as ever once there is time again. The
-- camera and what goes glide on in each frame meanwhile (Stage.between), so they are smoother for it. What else changes in the
-- world, as an effect or a turret that turns, does so when it is drawn: four times a second at the least.
--
-- Whoever handles something in the world, as plans of blocks, has it drawn as often as ever (waits).
--
-- A step is taken after frames were late for a while, and taken back only once they come so fast, or the game has so small a part of
-- them, that there is room for what the step spares. If that was wrong, the next try comes after twice the time: so nothing goes back
-- and forth.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local PlaceMode = require(core:WaitForChild("input"):WaitForChild("PlaceMode")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Slow = {}

-- For how many ticks at most the world isn't drawn, by step. A late client's frames have four ticks, so that is every third one and
-- every fourth.
Slow.STEPS = { 9, 13 }

-- How long frames are looked at before anything is decided, in seconds, and the longest that one counts for: one that loads isn't late.
local LOOKED, LONGEST = 1.5, 0.1
-- Fewer frames a second than that are late, if the game has at least that part of their time: where Roblox has most of it, or the
-- screen has no more, drawing less helps nobody.
local LATE, MUCH = 28, 0.35
-- More frames than that, or a smaller part, leave room.
local FINE, LITTLE = 45, 0.25
-- For how long there has to be room before a step is taken back, at first and at most, in seconds, and how soon after that a late
-- client shows that it was wrong.
local SOON, SELDOM, WRONG = 3, 60, 20

local step = 0
-- What was looked at so far, and for how long there was room.
local seconds, frames, room = 0, 0, 0
local patience = SOON
-- How long ago a step was taken back.
local since = math.huge

function Slow.reset()
	step, seconds, frames, room, patience, since = 0, 0, 0, 0, SOON, math.huge
end

-- A frame of the screen's took so long. part: how much of the time the game has of late.
function Slow.frame(took: number, part: number)
	seconds += math.min(took, LONGEST)
	frames += 1
	if seconds < LOOKED then
		return
	end
	local rate, looked = frames / seconds, seconds
	seconds, frames = 0, 0
	since += looked
	if rate < LATE and part >= MUCH then
		room = 0
		if step < #Slow.STEPS then
			if step == 0 or since < WRONG then
				patience = if since < WRONG then math.min(patience * 2, SELDOM) else SOON
			end
			since = math.huge
			step += 1
		end
	elseif step > 0 and (rate > FINE or part < LITTLE) then
		room += looked
		if room >= patience then
			step -= 1
			room, since = 0, 0
		end
	else
		room = 0
	end
end

function Slow.step(): number
	return step
end

-- Whether the player has something in hand that is drawn with the world: a block, plans, an area.
local function handles(): boolean
	local control = Vars.control
	local input = if control ~= nil then control.input else nil
	return input ~= nil
		and (
			input.block ~= nil
			or input.commandRect
			or (input.mode ~= nil and input.mode ~= PlaceMode.none)
			or input.selectPlans.size > 0
			or input.linePlans.size > 0
		)
end

-- For how many ticks the world may wait now. 0: for its turn only.
function Slow.waits(): number
	return if step == 0 or handles() then 0 else Slow.STEPS[step]
end

return Slow
