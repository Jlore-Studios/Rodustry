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
-- world of one's own. Buildings that aren't turrets are src/view/FarBuildings' to say, and so are turrets that reach nothing in view.
-- Which buildings are updated at all is src/view/Horizon's.
--
-- A turret looks through all enemies in its range for a better target every 20 ticks, 30 or 40, though it has a good one. In a crowd that is most of
-- what it costs. On a late client (the host says so) one that has a target looks again after LOOK ticks: upstream's newTargetInterval says how long
-- that is, by block. One whose target dies, hides or goes out of range looks for another as soon as ever, and what is hit the server says.
--
-- In a frame of more than PART ticks (src/view/LongFrames) belts and the like have passes of their own before that, so that they pass on as
-- much as ever, and the last one is everybody's.
local FarBuildings = require("./FarBuildings")
local Groups = require("../core/gen/Groups") :: any
local Horizon = require("./Horizon")
local Idle = require("../core/entities/Idle") :: any
local LongFrames = require("./LongFrames")
local Threads = require("../core/arc/util/Threads") :: any
local Time = require("../core/arc/util/Time") :: any
local Turret = require("../core/world/blocks/defense/turrets/Turret") :: any
local Vars = require("../core/Vars") :: any

local Turrets = {}

-- The least reload, in ticks, of a turret that waits. Two frames are 8 ticks at most (Vars.maxDeltaClient is 4), and with
-- coolant and good ammo a turret reloads up to twice as fast.
Turrets.LEAST_RELOAD = 18

-- After how many ticks a late client's turret looks for a better target than the one that it has.
Turrets.LOOK = 60
-- Whether the client is late. The host sets it.
Turrets.late = false
-- For a comparison in one running game: true has them look as seldom as on a late client, false as often as ever. nil: as `late` says.
Turrets.seldom = nil :: boolean?

-- By block, how often its turrets look otherwise, of those that look less often now. false: it has no such interval.
local intervals: { [any]: number | false } = {}

local function lookLess(block: any)
	local own = Turret.instanceOf(block) and block.newTargetInterval
	intervals[block] = own
	if own then
		block.newTargetInterval = math.max(own, Turrets.LOOK)
	end
end

local function lookAsEver()
	for block, own in intervals do
		if own then
			block.newTargetInterval = own
		end
	end
	table.clear(intervals)
end

-- Whether the turrets of a block may wait, by block.
local waiting: { [any]: boolean } = {}
local rested = false
-- Whether those of a block have every update, by block: neither a turret nor of a kind that waits while it is far. Groups.build goes on to
-- the next one without asking for each of them, which was most of what the belts of a factory took here.
local always: { [any]: boolean } = {}

local function mayWait(build: any): boolean
	local block = build.block
	return Turret.instanceOf(block)
		and block.reload >= Turrets.LEAST_RELOAD
		and build.updateTile == Turret.TurretBuild.updateTile
end

-- What the passes before a frame's last one are for.
local function carries(build: any, roused: boolean?, owed: number?): (boolean, number?, any)
	Threads.slice()
	-- One whose rest is over by its own clock does at once what it does now.
	if not roused and not FarBuildings.passesOne(build) then
		return false
	end
	Time.delta += owed or 0
	return true
end

-- Logic.updateBuildings: Groups.build:update(), but for the turrets of a client. waits: whether they wait for the next frame.
-- None does twice in a row.
--
-- spares: the host has a client do less for all others too. What may wait while it is far (src/view/FarBuildings) waits for the frame that draws
-- in view too, but for liquids and overdrive projectors: what an update of theirs does is seen in the next picture, too, and with the time of two frames it does as much. And those
-- that never wait aren't asked for one by one.
function Turrets.update(waits: boolean?, spares: boolean?)
	local builds = Groups.build
	if not Vars.net:client() then
		rested = false
		Horizon.none()
		lookAsEver()
		builds:update()
		return
	end
	local seldom: boolean = Turrets.late
	if Turrets.seldom ~= nil then
		seldom = Turrets.seldom
	end
	if not seldom and next(intervals) ~= nil then
		lookAsEver()
	end
	local delta = Time.delta
	-- Two frames that are longer than a reload would swallow shots.
	local rests = waits == true and not rested and delta * 2 <= Turrets.LEAST_RELOAD
	rested = rests
	local count, part = LongFrames.parts(delta)
	local moved = FarBuildings.begin(delta, part)
	Horizon.begin(moved)
	if moved then
		Idle.release()
	end
	Time.delta = part
	local idle = builds.idle
	if count > 1 then
		if idle ~= nil then
			idle.always = nil
		end
		for _ = 2, count do
			builds:update(carries)
		end
	end
	if idle ~= nil then
		idle.always = if spares then always else nil
	end
	builds:update(function(build: any, roused: boolean?, owed: number?): (boolean, number?, any)
		-- No building is half updated here.
		Threads.slice()
		local block = build.block
		if seldom and intervals[block] == nil then
			lookLess(block)
		end
		local may = waiting[block]
		if may == nil then
			may = mayWait(build)
			waiting[block] = may
		end
		if not may then
			local has, pause, after = FarBuildings.turn(build, roused, owed, rests and spares)
			if always[block] == nil then
				always[block] = FarBuildings.never(block) and not Turret.instanceOf(block)
			end
			return has, pause, after
		end
		local pause: number? = nil
		if not build:controlled() then
			-- One that is out of reach goes by its own time alone: that might always come in a frame in which the others wait.
			if FarBuildings.HANDS > delta and FarBuildings.beyond(build) then
				local has
				has, pause = FarBuildings.takes(build, FarBuildings.HANDS)
				if not has and not roused then
					return false, pause
				end
			elseif rests then
				return false
			end
		end
		Time.delta = part + (owed or 0)
		return true, pause
	end)
	Time.delta = delta
end

return Turrets
