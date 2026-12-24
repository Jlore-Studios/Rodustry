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
-- is seen.
--
-- Always updated: what shoots, builds, mines or falls, a player's own unit, a tank (its tracks sound), all units of a server
-- or of a world of one's own, and in view also what draws a trail or holds a beam, which would lag behind it.
local Angles = require("../core/arc/math/Angles")
local Core = require("../core/arc/Core") :: any
local Groups = require("../core/gen/Groups") :: any
local Mathf = require("../core/arc/math/Mathf")
local Rect = require("../core/arc/math/geom/Rect") :: any
local Sounds = require("../core/gen/Sounds") :: any
local Threads = require("../core/arc/util/Threads") :: any
local Time = require("../core/arc/util/Time") :: any
local Vars = require("../core/Vars") :: any

local FarUnits = {}

-- How long, in ticks, a far unit goes without. With 15 frames a second it is updated in every sixth.
FarUnits.SPAN = 24
-- How far outside the view a unit is still near, in world units. A unit on foot takes a second for it.
FarUnits.MARGIN = 32

type Owed = { ticks: number, x: number, y: number }

-- What the far units haven't had yet, and the tables of those that have.
local owes: { [any]: Owed } = setmetatable({}, { __mode = "k" }) :: any
local view = Rect.new()
local clock = 0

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

-- The loops that a unit's update plays, UnitComp's first. SoundControl fades one that isn't asked for in each frame.
local function loops(sound: any, unit: any)
	local kind = unit.type
	if kind.loopSound ~= Sounds.none then
		sound:loop(kind.loopSound, unit, kind.loopSoundVolume)
	end
	if kind.moveSound ~= Sounds.none then
		local progress = Mathf.clamp(unit.vel:len() / kind.speed)
		local pitch = Mathf.lerp(kind.moveSoundPitchMin, kind.moveSoundPitchMax, progress)
		sound:loop(kind.moveSound, unit, kind.moveSoundVolume * progress, pitch)
	end
	-- And Weapon.update: a beam that mends.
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
	local sound = if Vars.control ~= nil then Vars.control.sound else nil
	units:update(function(unit: any): boolean
		-- No unit is half updated here.
		Threads.slice()
		local owed = owes[unit]
		-- Each at its own time, so that every frame has as many.
		local due = (before + unit.id) // SPAN ~= (clock + unit.id) // SPAN
		local indebted = owed ~= nil and owed.ticks > 0
		local inView = near(unit)
		if busy(unit) or (if inView then indebted or not waits or eager(unit) else due) then
			if owed ~= nil and indebted then
				Time.delta = delta + owed.ticks
				unit.deltaX += owed.x
				unit.deltaY += owed.y
				owed.ticks, owed.x, owed.y = 0, 0, 0
			else
				Time.delta = delta
			end
			return true
		end
		if owed == nil then
			owed = { ticks = 0, x = 0, y = 0 }
			owes[unit] = owed
		end
		local owing = owed :: Owed
		owing.ticks += delta
		owing.x += unit.deltaX
		owing.y += unit.deltaY
		unit:interpolate()
		if unit.legs ~= nil and Mathf.dst(unit.deltaX, unit.deltaY) > 0.001 and inView then
			-- LegsComp turns them by so much an update, however long that is.
			unit.baseRotation =
				Angles.moveToward(unit.baseRotation, Mathf.angle(unit.deltaX, unit.deltaY), unit.type.rotateSpeed)
		end
		if sound ~= nil then
			loops(sound, unit)
		end
		return false
	end)
	Time.delta = delta
end

return FarUnits
