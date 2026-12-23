--!strict
-- Rodustry: original file (GPL-3.0).
-- Whose turn a frame is. Drawing the world and drawing the interface are each a large part of a frame, and neither has to
-- be done in every one: Stage has the world glide in every other frame, and Screen has the interface stand. Each has its
-- turn while the other rests, so that all frames take about as long. In a server's game, what nobody misses for one frame
-- waits too when the world is drawn: what else than its place changes in a unit, and what a team counts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core = rodustry:WaitForChild("core")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local FarUnits = require(rodustry:WaitForChild("view"):WaitForChild("FarUnits")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Turns = {}

-- The longest that either rests, in seconds: with fewer than 8 frames a second both have each. A device that slow needs the
-- rest most, and what moves glides in every frame.
Turns.LONGEST = 1 / 4

-- Whether a key, a button or a finger went down or up, or a wheel turned, in this frame. Then nothing waits.
function Turns.pressed(): boolean
	local keyboard = Core.input:getKeyboard()
	return keyboard.justPressed.size > 0 or keyboard.justReleased.size > 0 or keyboard.axes.size > 0
end

-- Whether this frame draws the world, as far as that is known before it does: the last one had it rest.
Turns.draws = false

-- What the statistics were of last, and whether they waited in the last frame.
local counted: any = nil
local waited = false

-- Whether something waits that may, for a frame.
local function waits(): boolean
	return Turns.draws and Core.graphics:getDeltaTime() * 2 <= Turns.LONGEST
end

-- Logic.updateUnits.
function Turns.updateUnits()
	FarUnits.update(waits())
end

-- Logic.updateTeamStats. It never waits twice in a row, nor for the first ones of a world.
function Turns.updateTeamStats(teams: any)
	waited = not waited and teams == counted and Vars.net:client() and waits()
	if not waited then
		counted = teams
		teams:updateTeamStats()
	end
end

return Turns
