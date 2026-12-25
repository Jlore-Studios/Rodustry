--!strict
-- Rodustry: original file (GPL-3.0).
-- A frame of a late client's game holds all the time that went by (roblox/client/Longer). It costs hardly more for it, and the clock keeps up with
-- the server's. Where a unit of others is, and what a crafter has made, is as well worked out in one step of twelve ticks as in three
-- of four. But not where the player's own unit goes and what it does, nor how many items a belt passes, which is one in an update at most.
-- Those have the time of a long frame in parts of PART ticks at most, as long as an upstream client's longest frame.
--
--   LongFrames.parts(delta)          in how many parts it goes, and how long each is
--   LongFrames.own(unit, delta)      an update of the player's unit in all parts (src/view/FarUnits). Between two the player's input moves it,
--                                    as it does once in each frame
--   Input.updateMovement = LongFrames.moves(Input.updateMovement)      which has one part of that then
--
-- Belts are src/view/Turrets', whose passes over the buildings go by the same parts.
local Core = require("../core/arc/Core") :: any
local Time = require("../core/arc/util/Time") :: any
local Vars = require("../core/Vars") :: any

local LongFrames = {}

-- Vars.maxDeltaClient, in ticks.
LongFrames.PART = 4

-- Whether the input has moved the player's unit since its last update: it doesn't while the player is in a menu or watches a cutscene.
local moved = false
-- Whether it does so now for another part of a frame.
local within = false

function LongFrames.parts(delta: number): (number, number)
	if delta <= LongFrames.PART then
		return 1, delta
	end
	local count = math.ceil(delta / LongFrames.PART - 1e-6)
	return count, delta / count
end

type Moves = (input: any, unit: any) -> ()

function LongFrames.moves(move: Moves): Moves
	return function(input: any, unit: any)
		if within then
			move(input, unit)
			return
		end
		moved = true
		local delta = Time.delta
		if delta <= LongFrames.PART or not Vars.net:client() then
			move(input, unit)
			return
		end
		-- The last part of the frame that is over, or the first of this one: each has one.
		local _, part = LongFrames.parts(delta)
		Time.delta = part
		move(input, unit)
		Time.delta = delta
	end
end

local function never(): boolean
	return false
end

-- What a frame's key is pressed for happens once in it.
local function moves(player: any, unit: any)
	local keys, input = Core.input, Vars.control.input
	local taps = rawget(keys, "keyTap")
	keys.keyTap, within = never, true
	local ok, fault = pcall(input.updateMovement, input, unit)
	keys.keyTap, within = taps, false
	if not ok then
		error(fault, 0)
	end
	-- PlayerComp.update
	player:set(unit)
end

function LongFrames.own(unit: any, delta: number)
	local count, part = LongFrames.parts(delta)
	local player = Vars.player
	local input = moved and player ~= nil and Vars.control ~= nil and Vars.control.input ~= nil
	moved = false
	Time.delta = part
	-- What it went in the last frame is what others go by in this one, and its legs by a part of it.
	local deltaX, deltaY, x, y = unit.deltaX, unit.deltaY, unit.lastX, unit.lastY
	unit.deltaX, unit.deltaY = deltaX / count, deltaY / count
	unit:update()
	for _ = 2, count do
		if unit.dead or not unit:isAdded() or not unit:isLocal() then
			break
		end
		if input then
			moves(player, unit)
		end
		unit:updateLastPosition()
		unit:update()
	end
	unit.deltaX, unit.deltaY, unit.lastX, unit.lastY = deltaX, deltaY, x, y
	Time.delta = delta
end

return LongFrames
