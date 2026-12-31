--!strict
-- Rodustry: original file (GPL-3.0).
-- How often a slow client draws its world. Drawing it is half of what a frame costs, and it is drawn in every other of the game's
-- frames (Turns). A phone that is late has it drawn less often still, by steps, and as often as ever once there is time again. The
-- camera and what goes glide on in each frame meanwhile (Stage.between), so they are smoother for it. What else changes in the
-- world, as an effect or a turret that turns, does so when it is drawn: some four times a second.
--
-- Whoever handles something in the world, as plans of blocks, has it drawn as often as ever (waits).
--
-- A crowd (src/view/CrowdUnits) waits before that, since nobody looks at a single unit's legs in it: the longer the more units there are, up to
-- CROWD ticks, and no longer than ACTIVE while the player shoots or turns, who is to see that at once. How much of that it is goes by the load
-- (src/view/Load), from none for a client with time to spare. That begins while the screen still has all of its frames, once the game's own are far
-- apart.
--
-- A step is taken after frames were late for a while, and only if it saves something: what a frame of the game's that draws the world
-- costs over one that doesn't says how much (cost). Who looks away from a large fight is late as well, but not for the picture. It is
-- taken back once frames come so fast, or the game has so small a part of them, that there is room for what it spares, or once it spares
-- nothing. If that was wrong, the next try comes after twice the time: so nothing goes back and forth.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core = rodustry:WaitForChild("core")
local view = rodustry:WaitForChild("view")
local CrowdUnits = require(view:WaitForChild("CrowdUnits")) :: any
local Load = require(view:WaitForChild("Load")) :: any
local PlaceMode = require(core:WaitForChild("input"):WaitForChild("PlaceMode")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Slow = {}

-- For how many ticks at most the world isn't drawn, by step. A late client's frames have four ticks, so that is every third one and
-- every fourth.
Slow.STEPS = { 9, 13 }
-- And in a crowd at most. 0: as ever. It can change while the game runs. A late client's frames are so far apart that 6 would be every other one.
Slow.CROWD, Slow.ACTIVE = 9, 6
-- For how many ticks the world waits whatever the client has time for: a world that is only looked at (Backdrop). 0: as said above.
Slow.least = 0
-- By how many degrees the player's unit has turned since the last picture if it is turning.
local TURNS = 3
-- Every other of the game's frames draws the world at least so often, in ticks: a shorter wait is none.
local OTHER = 2

-- How long frames are looked at before anything is decided, in seconds, and the longest that one counts for: one that loads isn't late.
local LOOKED, LONGEST = 1, 0.25
-- Fewer frames a second than that are late, by the step that it takes then, if the game has at least that part of their time: where Roblox
-- has most of it, or the screen has no more, drawing less helps nobody. The first step has most of what both gain, so only a client that is
-- far too late with it takes the second.
local LATE, MUCH = { 28, 20 }, 0.35
-- More frames than that leave room, by the step that is taken back then, or a smaller part.
local FINE, LITTLE = { 45, 25 }, 0.25
-- The least that all steps together have to save, as a part of the time, for one to be taken, and for one to stay.
local GAINS, STILL = 0.04, 0.015
-- Of how many of the game's frames of a kind the mean cost is, and with how many it says something. One often costs twice as much as the
-- next: with a mean of 8, chance alone gave a step now and then.
local MEAN, LEAST = 32, 16
-- For how long there has to be room before a step is taken back, at first and at most, in seconds, and how soon after that a late
-- client shows that it was wrong.
local SOON, SELDOM, WRONG = 3, 60, 20

local step = 0
-- What was looked at so far, and for how long there was room.
local seconds, frames, room = 0, 0, 0
local patience = SOON
-- How long ago a step was taken back.
local since = math.huge
-- What one of the game's frames costs of late in seconds, if it draws the world and if it doesn't.
local drew, rested = 0, 0
-- How many of each there were.
local drawings, rests = 0, 0

function Slow.reset()
	step, seconds, frames, room, patience, since = 0, 0, 0, 0, SOON, math.huge
	drew, rested, drawings, rests = 0, 0, 0, 0
end

-- A frame of the game's is over, which drew the world or didn't, and cost so many seconds.
function Slow.cost(draws: boolean, cost: number)
	if draws then
		drawings += 1
		drew += (cost - drew) / math.min(drawings, MEAN)
	else
		rests += 1
		rested += (cost - rested) / math.min(rests, MEAN)
	end
end

-- What all steps together save, of a frame of the game's in seconds: as ever every second one draws the world, and with them every fourth.
function Slow.saves(): number
	if drawings < LEAST or rests < LEAST then
		return 0
	end
	return (drew - rested) * (1 / 2 - 1 / (#Slow.STEPS + 2))
end

-- A frame of the screen's took so long. typical: what a frame of the game's costs of late, and apart: how far apart they are (Pace).
function Slow.frame(took: number, typical: number, apart: number)
	seconds += math.min(took, LONGEST)
	frames += 1
	if seconds < LOOKED then
		return
	end
	local rate, looked = frames / seconds, seconds
	seconds, frames = 0, 0
	since += looked
	-- Pace doesn't count more than so much for one.
	local part, saves = typical / apart, Slow.saves() / math.max(apart, typical)
	local late = LATE[math.min(step + 1, #LATE)]
	if rate < late and part >= MUCH and saves >= (if step == 0 then GAINS else STILL) then
		room = 0
		if step < #Slow.STEPS then
			if step == 0 or since < WRONG then
				patience = if since < WRONG then math.min(patience * 2, SELDOM) else SOON
			end
			since = math.huge
			step += 1
		end
	elseif step > 0 and (rate > FINE[step] or part < LITTLE or saves < STILL) then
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
function Slow.handles(): boolean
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

-- Whether what the player does is to be seen as soon as can be: they have something in hand, or hold a button or a finger down (held) to drag
-- something, as the camera, a list or a slider. Who shoots holds one too, and for long, but nothing is dragged by it.
function Slow.busy(held: boolean): boolean
	local player = Vars.player
	return Slow.handles() or (held and not (player ~= nil and player.shooting))
end

-- How the player's unit was turned in the last picture.
local faced = 0

-- The world is drawn in this frame.
function Slow.pictured()
	local player = Vars.player
	local unit = if player ~= nil then player.unit else nil
	faced = if unit ~= nil then unit.rotation or 0 else 0
end

local function active(): boolean
	local player = Vars.player
	if player == nil or player:dead() then
		return false
	end
	return player.shooting or math.abs((player.unit.rotation - faced + 180) % 360 - 180) > TURNS
end

-- For how many ticks the world may wait now. 0: for its turn only.
function Slow.waits(): number
	if Slow.handles() then
		return 0
	end
	local waits, much =
		math.max(if step == 0 then 0 else Slow.STEPS[step], Slow.least),
		if Vars.net:client() then CrowdUnits.much() else nil
	local load = Load.level
	if much == nil or load == 0 or Slow.CROWD <= waits then
		return waits
	end
	local least = math.min(Slow.ACTIVE, Slow.CROWD)
	local crowd = (if active() then least else least + (Slow.CROWD - least) * much) * load
	return if crowd <= OTHER then waits else math.max(waits, crowd)
end

return Slow
