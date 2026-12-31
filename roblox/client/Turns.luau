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

-- Whether units in view that are calm (FarUnits) go without their update in this frame: they have one for each picture, in the last frame before
-- it, as far as that is known. nil: every other frame draws the world, and they have it in those between as the others do.
Turns.rests = nil :: boolean?
-- Whether they had it since the last picture.
local had = false
-- Whether this frame draws the world, as far as that is known, where not every other one does. nil: as `draws` says.
Turns.pictures = nil :: boolean?

-- After a frame: what the next one is. rested: whether the world wasn't drawn in this one, and ticks: for how long it hasn't been. delta: how long the
-- next frame is taken to be, and waits: for how long the world may go undrawn, or 0 if every other frame draws it.
function Turns.next(rested: boolean, ticks: number, delta: number, waits: number)
	if waits <= 0 then
		Turns.rests, Turns.pictures, had = nil, nil, false
		return
	end
	-- A picture that came sooner, as after a press, may have been without. Then they have it at once.
	local missed = not rested and not had
	if not rested then
		had = false
	end
	-- As Stage's canRest has it, for the next frame and the one after.
	local draws = rested and ticks + delta >= waits
	local eve = not draws and ticks + 2 * delta >= waits
	Turns.rests, Turns.pictures = had or not (missed or eve or draws), draws
end

-- What the statistics were of last, and whether they waited in the last frame.
local counted: any = nil
local waited = false

-- Logic.updateUnits.
function Turns.updateUnits()
	FarUnits.update(Turns.draws, Turns.rests, Turns.pictures)
	had = had or not Turns.rests
end

-- Whether crafters, drills, unloaders and the like have theirs then too, and belts none of the asking (src/view/Turrets). Off to compare.
Turns.spares = true

-- Logic.updateBuildings. What a turret shows is seen when the world is drawn, so it is then that they have their turn.
function Turns.updateBuildings()
	Turrets.update(not Turns.draws, Turns.spares)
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
