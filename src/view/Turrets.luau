--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's turrets, updated in every other frame: Logic.updateBuildings on a client that is in a server's game. The
-- server decides what a turret hits and what that does. What the client's own update does is for the eye and the ear: it turns
-- the turret, and shows its shots. The turn is seen only when the world is drawn, so a turret has its update in the frame that
-- draws, with Time.delta that of both frames, and none in the frame between. A shot that would have come in that one comes
-- as the world is next drawn, which is when it would have been seen first.
--
-- Always updated: a turret that a player controls, one with an updateTile of its own (a beam, which must follow it), and one
-- that reloads so fast that a long frame would swallow shots. A turret fires once in an update at most and keeps the rest of
-- its reload, so it fires as often as before while an update is shorter than a reload. So are all turrets of a server or of a
-- world of one's own. Buildings that aren't turrets are src/view/FarBuildings' to say.
local FarBuildings = require("./FarBuildings")
local Groups = require("../core/gen/Groups") :: any
local Idle = require("../core/entities/Idle") :: any
local Time = require("../core/arc/util/Time") :: any
local Turret = require("../core/world/blocks/defense/turrets/Turret") :: any
local Vars = require("../core/Vars") :: any

local Turrets = {}

-- The least reload, in ticks, of a turret that waits. Two frames are 8 ticks at most (Vars.maxDeltaClient is 4), and with
-- coolant and good ammo a turret reloads up to twice as fast.
Turrets.LEAST_RELOAD = 18

-- Whether the turrets of a block may wait, by block.
local waiting: { [any]: boolean } = {}
-- How long each has waited, in ticks.
local owes: { [any]: number } = setmetatable({}, { __mode = "k" }) :: any
local rested = false

local function mayWait(build: any): boolean
	local block = build.block
	return Turret.instanceOf(block)
		and block.reload >= Turrets.LEAST_RELOAD
		and build.updateTile == Turret.TurretBuild.updateTile
end

-- Logic.updateBuildings: Groups.build:update(), but for the turrets of a client. waits: whether they wait for the next frame.
-- None does twice in a row.
function Turrets.update(waits: boolean?)
	local builds = Groups.build
	if not Vars.net:client() then
		rested = false
		builds:update()
		return
	end
	local rests = waits == true and not rested
	rested = rests
	local delta = Time.delta
	if FarBuildings.begin(delta) then
		Idle.release()
	end
	builds:update(function(build: any, roused: boolean?): (boolean, number?)
		local block = build.block
		local may = waiting[block]
		if may == nil then
			may = mayWait(build)
			waiting[block] = may
		end
		if not may then
			return FarBuildings.turn(build, roused)
		end
		if rests and not build.unitField:isPlayer() then
			owes[build] = delta
			return false
		end
		local owed = owes[build] or 0
		if owed > 0 then
			owes[build] = 0
		end
		Time.delta = delta + owed
		return true
	end)
	Time.delta = delta
end

return Turrets
