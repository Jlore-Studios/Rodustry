--!strict
-- Rodustry: original file (GPL-3.0).
-- A client's units, updated less often: Logic.updateUnits on a client that is in a server's game. Such a
-- client takes where a unit is, and how it is turned, from the server's snapshots (SyncComp.interpolate), and runs no AI. What
-- else a unit's update does there is for the eye and the ear: its weapons turn, its legs walk, its steps raise dust.
--
-- So each unit is where it always was in every frame, for the minimap and all that asks for what is near. In a frame whose
-- caller asks for it, those in view have no more than that, and the rest in the next frame, for both. One that is far
-- has the rest of its update once in SPAN ticks, with Time.delta and its way (deltaX, deltaY) those of all the frames since
-- its last. That is what upstream does with fewer frames a second. One that comes near has it at once, and MARGIN before it
-- is seen. The rest is src/view/UnitSteps' short way, for the kinds that have one, or upstream's update.
--
-- Where more than MANY are in view, one that only walks or flies there has the rest once in EVERY ticks: it is where it is and its feet go
-- as ever, and what waits is its statuses, its abilities, a flash that fades and its weapons at rest. One that shoots, and one with legs, has no
-- more to wait for than where there are few. That goes by how many there are, not by how late the client is.
--
-- One that shoots may wait for one frame, as a turret does (src/view/Turrets), but is never far: its shot comes in the next, and
-- it shoots as often. Always updated: what builds, mines or falls, a player's own unit, all units of a server or of a world of
-- one's own, and in view also what draws a trail, holds a beam, or reloads so fast that a long frame would swallow shots. The player's own
-- unit has a long frame in parts (src/view/LongFrames).
local Angles = require("../core/arc/math/Angles")
local Core = require("../core/arc/Core") :: any
local Groups = require("../core/gen/Groups") :: any
local LongFrames = require("./LongFrames")
local Mathf = require("../core/arc/math/Mathf")
local Rect = require("../core/arc/math/geom/Rect") :: any
local Sounds = require("../core/gen/Sounds") :: any
local Threads = require("../core/arc/util/Threads") :: any
local Time = require("../core/arc/util/Time") :: any
local UnitSteps = require("./UnitSteps")
local Vars = require("../core/Vars") :: any

local FarUnits = {}

-- How long, in ticks, a far unit goes without. With 15 frames a second it is updated in every sixth.
FarUnits.SPAN = 24
-- How far outside the view a unit is still near, in world units. A unit on foot takes a second for it.
FarUnits.MARGIN = 32

-- How many are many, and how long one of them goes without, in ticks.
FarUnits.MANY, FarUnits.EVERY = 100, 6

-- walkX, walkY: how far it went since it last walked, which it may have done since.
type Owed = { ticks: number, x: number, y: number, walkX: number, walkY: number }

-- What the far units haven't had yet, and the tables of those that have.
local owes: { [any]: Owed } = setmetatable({}, { __mode = "k" }) :: any
local view = Rect.new()
local clock = 0
-- How many were in view in the last frame, and are in this one so far.
local seen, seeing = 0, 0

local function busy(unit: any): boolean
	return unit.isShooting
		or unit.dead
		or unit.spawnedByCore
		or unit.treadTime ~= nil
		or unit:isPlayer()
		or unit:isLocal()
		or (unit.plans.size > 0 and unit:activelyBuilding())
		or (unit.mineTile ~= nil and unit:mining())
end

local function near(unit: any): boolean
	-- As EntityGroup.draw asks.
	local x, y, half = unit.x, unit.y, unit:clipSize() / 2
	return x + half > view.x
		and x - half < view.x + view.width
		and y + half > view.y
		and y - half < view.y + view.height
end

-- Whether a unit in view can't wait: it draws a trail, or a weapon of its fires by itself or has a beam.
local function eager(unit: any): boolean
	if unit.type.trailLength > 0 then
		return true
	end
	for _, mount in unit.mounts do
		if mount.shoot or mount.bullet ~= nil then
			return true
		end
	end
	return false
end

-- The loop that Weapon.update plays: a beam that mends. SoundControl fades one that isn't asked for in each frame.
local function weaponLoops(sound: any, unit: any)
	for _, mount in unit.mounts do
		local weapon = mount.weapon
		if
			weapon.activeSound ~= Sounds.none
			and mount.shoot
			and mount.warmup >= weapon.minWarmup
			and unit:canShoot()
		then
			sound:loop(weapon.activeSound, unit, weapon.activeSoundVolume)
		end
	end
end

-- And TankComp.update's.
local function rolls(sound: any, unit: any)
	local player = Vars.player
	if unit.treadTime ~= nil and unit:deltaLen() >= 0.01 and player ~= nil and not unit:inFogTo(player.team) then
		sound:loop(unit.type.tankMoveSound, unit, unit.type.tankMoveVolume)
	end
end

-- LegsComp turns them by so much an update, however long that is.
local function turnLegs(unit: any)
	if Mathf.dst(unit.deltaX, unit.deltaY) > 0.001 then
		unit.baseRotation =
			Angles.moveToward(unit.baseRotation, Mathf.angle(unit.deltaX, unit.deltaY), unit.type.rotateSpeed)
	end
end

local function owe(unit: any, delta: number)
	local owed = owes[unit]
	if owed == nil then
		owed = { ticks = 0, x = 0, y = 0, walkX = 0, walkY = 0 }
		owes[unit] = owed
	end
	local owing = owed :: Owed
	owing.ticks += delta
	owing.x += unit.deltaX
	owing.y += unit.deltaY
	owing.walkX += unit.deltaX
	owing.walkY += unit.deltaY
end

-- Whether a unit has the short update (src/view/UnitSteps), or only moves, in this frame.
local function steps(unit: any, kind: any, due: boolean, waits: boolean?, sound: any, delta: number)
	local half = kind.half
	-- As EntityGroup.draw asks.
	local x, y = unit.x, unit.y
	local inView = x + half > view.x
		and x - half < view.x + view.width
		and y + half > view.y
		and y - half < view.y + view.height
	local owed = owes[unit]
	local indebted = owed ~= nil and owed.ticks > 0
	local one = false
	if inView then
		seeing += 1
		one = seen > FarUnits.MANY and not (unit.isShooting or kind.eager or kind.legs)
	end
	if one then
		due = (clock - delta + unit.id) // FarUnits.EVERY ~= (clock + unit.id) // FarUnits.EVERY
	end
	if if (inView and not one) or unit.isShooting then indebted or not waits or kind.eager else due then
		local dx, dy = unit.deltaX, unit.deltaY
		local walkX, walkY = dx, dy
		if owed ~= nil and indebted then
			Time.delta = delta + owed.ticks
			unit.deltaX, unit.deltaY = dx + owed.x, dy + owed.y
			walkX, walkY = dx + owed.walkX, dy + owed.walkY
			owed.ticks, owed.x, owed.y, owed.walkX, owed.walkY = 0, 0, 0, 0, 0
		end
		UnitSteps.step(unit, kind, walkX, walkY)
		Time.delta = delta
		-- Others go by its way in this frame.
		unit.deltaX, unit.deltaY = dx, dy
		return
	end
	owe(unit, delta)
	UnitSteps.glide(unit, kind)
	if one and kind.mech and not waits then
		local owing = owes[unit]
		UnitSteps.walk(unit, owing.walkX, owing.walkY)
		owing.walkX, owing.walkY = 0, 0
	end
	if inView and kind.legs then
		turnLegs(unit)
	end
	if sound ~= nil then
		if kind.loud then
			UnitSteps.loops(sound, unit)
		end
		if kind.loudWeapons then
			weaponLoops(sound, unit)
		end
		if kind.rolls ~= nil then
			rolls(sound, unit)
		end
	end
end

-- Logic.updateUnits: Groups.unit:update(), but for the far ones on a client. waits: whether those in view wait for the next
-- frame too. None does twice in a row.
function FarUnits.update(waits: boolean?)
	local units = Groups.unit
	if not Vars.net:client() then
		units:update()
		return
	end
	local SPAN, MARGIN = FarUnits.SPAN, FarUnits.MARGIN
	Core.camera:bounds(view)
	view:grow(MARGIN * 2)

	local delta = Time.delta
	local before = clock
	clock += delta
	seen, seeing = seeing, 0
	local sound = if Vars.control ~= nil then Vars.control.sound else nil
	UnitSteps.begin()
	units:update(function(unit: any): boolean
		-- No unit is half updated here.
		Threads.slice()
		Time.delta = delta
		-- Each at its own time, so that every frame has as many.
		local due = (before + unit.id) // SPAN ~= (clock + unit.id) // SPAN
		local kind = UnitSteps.of(unit)
		if kind ~= nil then
			steps(unit, kind, due, waits, sound, delta)
			return false
		end
		local owed = owes[unit]
		local indebted = owed ~= nil and owed.ticks > 0
		local inView = near(unit)
		if delta > LongFrames.PART and unit:isLocal() then
			LongFrames.own(unit, delta)
			return false
		end
		if busy(unit) or (if inView then indebted or not waits or eager(unit) else due) then
			if owed ~= nil and indebted then
				Time.delta = delta + owed.ticks
				unit.deltaX += owed.x
				unit.deltaY += owed.y
				owed.ticks, owed.x, owed.y, owed.walkX, owed.walkY = 0, 0, 0, 0, 0
			end
			return true
		end
		owe(unit, delta)
		unit:interpolate()
		if unit.legs ~= nil and inView then
			turnLegs(unit)
		end
		if sound ~= nil then
			UnitSteps.loops(sound, unit)
			weaponLoops(sound, unit)
		end
		return false
	end)
	Time.delta = delta
	UnitSteps.finish()
end

return FarUnits
