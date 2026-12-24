--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's turrets, updated in every other frame: Logic.updateBuildings on a client that is in a server's game. The
-- server decides what a turret hits and what that does. What the client's own update does is for the eye and the ear: it turns
-- the turret, and shows its shots. The turn is seen only when the world is drawn, so a turret has its update in the frame that
-- draws, with Time.delta that of both frames, and none in the frame between. A shot that would have come in that one comes
-- as the world is next drawn, which is when it would have been seen first.
--
-- So it is with what else follows units and bullets: tractor beams and point defense. A shield has every update.
--
-- Always updated: a turret that a player controls, one with an updateTile of its own (a beam, which must follow it), and one
-- that reloads so fast that a long frame would swallow shots. A turret fires once in an update at most and keeps the rest of
-- its reload, so it fires as often as before while an update is shorter than a reload. Point defense keeps no rest, so two
-- frames are half of its reload at most. So are all turrets of a server or of a
-- world of one's own. Buildings that aren't turrets are src/view/FarBuildings' to say, and so are turrets that reach nothing in view.
-- Which buildings are updated at all is src/view/Horizon's.
--
-- One that isn't in the view itself has its update every FarBuildings.HANDS ticks, or every SLOW if it reloads slowly: only its
-- shots can come into it, and there are as many, from a place that nobody sees.
--
-- And one that has a target in its range looks half as often for a better one (Turret.patience), since a look goes through
-- the units and buildings around. Without a target it looks as often as ever.
local FarBuildings = require("./FarBuildings")
local Groups = require("../core/gen/Groups") :: any
local Horizon = require("./Horizon")
local Idle = require("../core/entities/Idle") :: any
local PointDefenseTurret = require("../core/world/blocks/defense/turrets/PointDefenseTurret") :: any
local Time = require("../core/arc/util/Time") :: any
local TractorBeamTurret = require("../core/world/blocks/defense/turrets/TractorBeamTurret") :: any
local Turret = require("../core/world/blocks/defense/turrets/Turret") :: any
local Vars = require("../core/Vars") :: any

local Turrets = {}

-- The least reload, in ticks, of a turret that waits. Two frames are 8 ticks at most (Vars.maxDeltaClient is 4), and with
-- coolant and good ammo a turret reloads up to twice as fast.
Turrets.LEAST_RELOAD = 18
-- In ticks, for a turret out of the view whose reload is SLOW_RELOAD or more. With a frame it is 20 at most, and 1.5 times as
-- fast, with coolant or good ammo, such a turret still loses no shot.
local SLOW, SLOW_RELOAD = 16, 30
-- Turret.patience on a client.
Turrets.PATIENCE = 2

-- What else may wait, by updateTile: how many ticks two frames are at most, by block.
local others: { [any]: (block: any) -> number } = {
	[TractorBeamTurret.TractorBeamBuild.updateTile] = function()
		return math.huge
	end,
	[PointDefenseTurret.PointDefenseBuild.updateTile] = function(block: any)
		return block.reload / 2
	end,
}

-- Whether the turrets of a block may wait, by block, and what others says.
local waiting: { [any]: boolean } = {}
local most: { [any]: number } = {}
local rested = false

local function mayWait(build: any): boolean
	local block = build.block
	return Turret.instanceOf(block)
		and block.reload >= Turrets.LEAST_RELOAD
		and build.updateTile == Turret.TurretBuild.updateTile
end

-- The loop that a tractor beam's update plays. SoundControl fades one that isn't asked for in each frame.
local function hum(build: any)
	local block, target = build.block, build.target
	if
		build.any
		and target ~= nil
		and target.team ~= build.team
		and build.efficiency > 0.02
		and target:within(build, block.range + target.hitSize / 2)
	then
		Vars.control.sound:loop(block.shootSound, build, block.shootSoundVolume)
	end
end

-- Logic.updateBuildings: Groups.build:update(), but for the turrets of a client. waits: whether they wait for the next frame.
-- None does twice in a row.
function Turrets.update(waits: boolean?)
	local builds = Groups.build
	if not Vars.net:client() then
		rested = false
		Horizon.none()
		builds:update()
		return
	end
	local rests = waits == true and not rested
	rested = rests
	local delta = Time.delta
	local moved = FarBuildings.begin(delta)
	Horizon.begin(moved)
	if moved then
		Idle.release()
	end
	Turret.patience = Turrets.PATIENCE
	builds:update(function(build: any, roused: boolean?, owed: number?): (boolean, number?, any)
		local block = build.block
		local may = waiting[block]
		if may == nil then
			may = mayWait(build)
			waiting[block] = may
			local other = others[build.updateTile]
			most[block] = if other ~= nil then other(block) else 0
		end
		if not may then
			if rests and most[block] >= delta * 2 then
				-- Far from the view or not: a bullet that point defense misses out there may fly into it.
				if build.any and not Vars.headless and Vars.control ~= nil then
					hum(build)
				end
				return false
			end
			return FarBuildings.turn(build, roused, owed)
		end
		local pause: number? = nil
		if not build.unitField:isPlayer() then
			-- One that is out of the view goes by its own time alone: that might always come in a frame in which the others wait.
			if FarBuildings.HANDS > delta and FarBuildings.far(build, block.clipSize / 2) then
				local has
				has, pause = FarBuildings.takes(
					build,
					if block.reload >= SLOW_RELOAD * build.timeScale then SLOW else FarBuildings.HANDS
				)
				if not has and not roused then
					return false, pause
				end
			elseif rests then
				return false
			end
		end
		Time.delta = delta + (owed or 0)
		return true, pause
	end)
	Turret.patience = 1
	Time.delta = delta
end

return Turrets
