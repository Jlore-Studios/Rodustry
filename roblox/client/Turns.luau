--!strict
-- Rodustry: original file (GPL-3.0).
-- Whose turn a frame is. Drawing the world and drawing the interface are each a large part of a frame, and neither has to
-- be done in every one: Stage has the world glide in every other frame, and Screen has the interface stand. Each has its
-- turn while the other rests, so that all frames take about as long. In a server's game, what nobody misses for one frame
-- waits too when the world is drawn: what else than its place changes in a unit, and what a team counts. The turrets, the
-- bullets and the effects wait in the frames between.
--
-- None of it asks how long a frame takes. Resting halves a frame, so with a limit below which nothing rests, a client that
-- falls under it once does all of the work, takes twice as long for it, and never gets back. And no slow client needs one:
-- drawing in every frame would hardly draw the world more often, and what moves would move half as often.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core = rodustry:WaitForChild("core")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local FarUnits = require(rodustry:WaitForChild("view"):WaitForChild("FarUnits")) :: any
local Shots = require(rodustry:WaitForChild("view"):WaitForChild("Shots")) :: any
local Turrets = require(rodustry:WaitForChild("view"):WaitForChild("Turrets")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Turns = {}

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

-- Logic.updateUnits.
function Turns.updateUnits()
	FarUnits.update(Turns.draws)
end

-- Logic.updateBuildings. What a turret shows is seen when the world is drawn, so it is then that they have their turn.
function Turns.updateBuildings()
	Turrets.update(not Turns.draws)
end

-- Logic.updateBullets, updateEffects and updateAll: as the world is drawn, so that what a bullet hits, and how old an effect
-- is, is right in each picture.
function Turns.updateBullets()
	Shots.updateBullets(not Turns.draws)
end

function Turns.updateEffects()
	Shots.updateEffects(not Turns.draws)
end

function Turns.updateAll()
	Shots.updateAll(not Turns.draws)
end

-- Logic.updateTeamStats. It never waits twice in a row, nor for the first ones of a world.
function Turns.updateTeamStats(teams: any)
	waited = not waited and teams == counted and Vars.net:client() and Turns.draws
	if not waited then
		counted = teams
		teams:updateTeamStats()
	end
end

return Turns
