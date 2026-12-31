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
-- Where the world is drawn less often than in every other frame (roblox/client/Slow, Behind), a unit in view that does nothing but go
-- has the rest once for each picture, in the last frame before it: nobody sees the others. One that anything else happens to has it as ever: it
-- shoots, was hit, healed or shielded, has a status, or its repair field is due (UnitSteps.calm, stirred). So has one that the player points at
-- or has selected, one with an insect's legs, and any weapon that doesn't rest.
--
-- Where every other frame draws the world, a calm unit strolls: in the frame that draws, it goes and walks, for both frames. In the one between
-- it is only carried on as fast as it went, since what is on the screen glides on in that too (src/view/Glides). Where it is only goes by the
-- clock, so it is where it always was in each picture. It has the rest of its update every CALM ticks, or as soon as something happens to it. So has
-- one that is far, every SPAN ticks. Two have it catch up before: a snapshot, from whose place on it glides (catch, NetClient.hears), and a
-- picture that nobody expected, as after a press (settle, Stage).
--
-- With many in view all of this is rougher (src/view/CrowdUnits), however often the world is drawn.
--
-- One that shoots may wait for one frame, as a turret does (src/view/Turrets), but is never far: its shot comes in the next, and
-- it shoots as often. Always updated: what builds, mines or falls, a player's own unit, all units of a server or of a world of
-- one's own, and in view also what draws a trail, holds a beam, or reloads so fast that a long frame would swallow shots. The player's own
-- unit has a long frame in parts (src/view/LongFrames).
local Angles = require("../core/arc/math/Angles")
local Core = require("../core/arc/Core") :: any
local CrowdUnits = require("./CrowdUnits")
local Groups = require("../core/gen/Groups") :: any
local LateTree = require("../core/entities/LateTree") :: any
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

-- Whether calm units wait for the picture, and all repair fields of a frame ask only once who is hurt. It can change while the game runs.
FarUnits.ONCE = true
-- For how many ticks a unit in view that strolls goes without the rest of its update. Less than one on foot needs for a tile, so that it is on
-- each that it crosses. 0: none strolls, to compare. It can change while the game runs.
FarUnits.CALM = 12
-- How far from what the player points at a unit still counts, as PlacementFragment.hovered has it.
local POINTED = 5

-- far: whether it was out of view when it last went without. calm: UnitSteps.calm, after its last step. off: whether that was in a frame in
-- which those that aren't calm had none, of one that can have its time counted anew (UnitSteps.wake). strolls: what is known of its type if it does since then. late: whether it is due.
-- walked: how far it has gone.
type Owed = {
	ticks: number,
	x: number,
	y: number,
	far: boolean,
	calm: boolean,
	off: boolean,
	strolls: any,
	late: boolean,
	walked: number,
	passes: number,
	-- How far it goes in a tick, and was carried in the frame that passed over it.
	vx: number,
	vy: number,
	-- Until when it goes like that.
	till: number,
	carriedX: number,
	carriedY: number,
}

-- What the far units haven't had yet, and the tables of those that have.
local owes: { [any]: Owed } = setmetatable({}, { __mode = "k" }) :: any
local view = Rect.new()
-- Its edges.
local left, bottom, right, top = 0, 0, 0, 0
local clock = 0
-- Where the player points at in this frame, and whom they have selected, or nil.
local pointX, pointY = 0, 0
local attended = false
local selected: { [any]: boolean }? = nil
-- Whether a unit in view that isn't calm has its update in this frame, and how long ago it had its last: as those in view have them without ONCE.
local turn, turnTicks = true, 0
-- For how long they have waited after this frame.
local lagging = 0
-- Whether units stroll in this frame. Which update this is: a unit's `passes` is the one in which it was found that nothing has to be done with it in the next.
local strolling, serial = false, 0
-- Whether this update and the one before passed over those, and for how long that was.
local passing, passTicks = false, 0
local passed, passedTicks = false, 0
-- How many units were in view when that was last counted, when it was, and whether they are a crowd in this frame.
local inSight, counted, crowded = 0, -math.huge, false
-- How often they are counted, in ticks.
local COUNTED = 20
-- One in so many of a crowd's units is heard in a frame, by turns, and for all of these: the loops' volumes are smoothed over the frames.
local HEARD = 4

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
	return x + half > left and x - half < right and y + half > bottom and y - half < top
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

local function owedOf(unit: any): Owed
	local owed = owes[unit]
	if owed == nil then
		owed = {
			ticks = 0,
			x = 0,
			y = 0,
			far = false,
			calm = false,
			off = false,
			strolls = nil,
			late = false,
			walked = 0,
			passes = -9,
			vx = 0,
			vy = 0,
			till = 0,
			carriedX = 0,
			carriedY = 0,
		} :: Owed
		owes[unit] = owed
	end
	return owed :: Owed
end

local function owe(unit: any, owing: Owed, delta: number, inView: boolean)
	owing.ticks += delta
	owing.x += unit.deltaX
	owing.y += unit.deltaY
	owing.far = not inView
end

-- Where the player points, and whom they have selected.
local function attend()
	attended = true
	local control = Vars.control
	local input = if control ~= nil then control.input else nil
	pointX, pointY = Core.input:mouseWorldX(), Core.input:mouseWorldY()
	if input ~= nil and input.selectedUnits ~= nil and input.selectedUnits.size > 0 then
		local those = {}
		for _, unit in input.selectedUnits do
			those[unit] = true
		end
		selected = those
	end
end

-- Whether a unit in view that was calm at its last step still is, and has the next with the picture.
local function idles(unit: any, ticks: number): boolean
	if ticks > FarUnits.SPAN or UnitSteps.stirred(unit, ticks) then
		return false
	end
	if not attended then
		attend()
	end
	local reach = unit.hitSize / 2 + POINTED
	return (math.abs(unit.x - pointX) > reach or math.abs(unit.y - pointY) > reach)
		and (selected == nil or not selected[unit])
end

-- How long this update's frame is, and the one before if that passed over a unit.
local function since(owed: Owed, delta: number): number
	return if passed and owed.passes == serial - 2 then delta + passedTicks else delta
end

-- Before the rest of the update of a unit that strolled, whose legs have walked: how far it is to the next dust.
local function dust(unit: any, kind: any, owed: Owed)
	if kind.stride ~= nil and unit.elevation < 0.001 then
		unit.splashTimer += owed.walked
	end
	owed.walked = 0
end

-- A unit that strolled has its updates as the others do from here on. The way that it has walked already isn't walked again.
local function stop(unit: any, owed: Owed, delta: number)
	owed.ticks += since(owed, delta) - delta
	dust(unit, owed.strolls, owed)
	owed.strolls, owed.late = nil, false
	if passed and owed.passes == serial - 2 then
		-- Where it was carried to it didn't walk.
		owed.x, owed.y = 0, 0
	else
		owed.x, owed.y = -unit.deltaX, -unit.deltaY
	end
end

-- Whether a unit strolls from here on: it does nothing, and isn't heard by itself, which it would have to say in each frame.
local function begin(unit: any, kind: any, owed: Owed, inView: boolean)
	owed.strolls = if not (kind.loud or kind.loudWeapons)
			and (if inView then owed.calm else not unit.isShooting)
		then kind
		else nil
	owed.late, owed.walked = false, 0
end

-- Has a unit that has just had its update go on roughly, if there is a crowd and it can.
local function roughly(unit: any, kind: any, unwalked: boolean): boolean
	local player = Vars.player
	return crowded and not (player ~= nil and player.unit == unit) and CrowdUnits.begin(unit, kind, clock, unwalked)
end

-- A unit whose way takes a turn before this frame ends isn't passed over in it.
local function bends(owed: Owed): boolean
	owed.passes = -9
	return false
end

-- The frame of a unit that strolls, unless it is passed over.
local function stroll(unit: any, kind: any, owed: Owed, delta: number)
	local span = since(owed, delta)
	local ticks = owed.ticks + span
	local far, vx, vy, holds = UnitSteps.stroll(unit, kind, delta / span, owed.carriedX, owed.carriedY)
	owed.till = clock + holds
	owed.walked += far
	owed.vx, owed.vy, owed.carriedX, owed.carriedY = vx, vy, 0, 0
	local x, y, half = unit.x, unit.y, kind.half
	local inView = x + half > left and x - half < right and y + half > bottom and y - half < top
	local period = if inView then FarUnits.CALM else FarUnits.SPAN
	local late = owed.late or (clock - span + unit.id) // period ~= (clock + unit.id) // period
	local comes = inView and owed.far
	-- One that comes was calm for nobody (it strolled as one that is far, with any ability), and has its step whatever it does.
	local stirs = if comes then false elseif inView then not idles(unit, ticks) else unit.isShooting
	owed.far = not inView
	if not (comes or (turn and (late or stirs))) then
		owed.ticks, owed.late = ticks, late
		if not (turn or late or stirs) then
			owed.passes = serial
		end
		return
	end
	if stirs and inView and ticks ~= turnTicks then
		-- As in steps(). One that is far has all the time that went by, and may have any ability.
		UnitSteps.wake(unit, ticks - turnTicks)
		ticks = turnTicks
	end
	dust(unit, kind, owed)
	local dx, dy = unit.deltaX, unit.deltaY
	Time.delta, unit.deltaX, unit.deltaY = ticks, 0, 0
	local resting = UnitSteps.step(unit, kind, true)
	Time.delta, unit.deltaX, unit.deltaY = delta, dx, dy
	owed.ticks, owed.off, owed.calm = 0, false, inView and UnitSteps.calm(unit, kind, resting)
	if roughly(unit, kind, false) then
		owed.strolls, owed.calm, owed.x, owed.y = nil, false, 0, 0
		return
	end
	begin(unit, kind, owed, inView)
	if owed.strolls == nil then
		-- As in stop().
		owed.x, owed.y = -dx, -dy
	end
end

-- Before a unit takes its place from a snapshot, or is shown: if it was passed over in the last update, it is where it would have been without that.
function FarUnits.catch(unit: any)
	local rough = CrowdUnits.roughs[unit]
	if rough ~= nil then
		CrowdUnits.catch(unit, rough, clock)
		return
	end
	local owed = owes[unit]
	if owed == nil or owed.strolls == nil then
		return
	end
	-- It goes another way from here on, so the next frame doesn't carry it either.
	local passes = owed.passes
	owed.passes = -9
	if passing and passes == serial - 1 then
		owed.ticks += passTicks
		local far = UnitSteps.stroll(unit, owed.strolls, 1, owed.carriedX, owed.carriedY)
		owed.walked += far
		owed.carriedX, owed.carriedY = 0, 0
	end
end

-- The same for all, before a picture in a frame of which nobody knew that it would have one.
function FarUnits.settle()
	local roughs = CrowdUnits.roughs
	if passing or next(roughs) ~= nil then
		for _, unit in Groups.unit do
			local rough = roughs[unit]
			if rough ~= nil then
				CrowdUnits.turn(unit, rough, clock)
			else
				FarUnits.catch(unit)
			end
		end
	end
end

-- Whether a unit has the short update (src/view/UnitSteps), or only moves, in this frame.
local function steps(unit: any, kind: any, due: boolean, waits: boolean?, rests: boolean?, sound: any, delta: number)
	local half = kind.half
	-- As EntityGroup.draw asks.
	local x, y = unit.x, unit.y
	local inView = x + half > left and x - half < right and y + half > bottom and y - half < top
	local owed = owes[unit]
	if owed ~= nil and owed.strolls ~= nil then
		stop(unit, owed, delta)
	end
	local indebted = owed ~= nil and owed.ticks > 0
	local ticks = if owed ~= nil then owed.ticks + delta else delta
	local now
	if inView and owed ~= nil and (owed.calm or owed.off) and not owed.far then
		if rests ~= nil and owed.calm and idles(unit, ticks) then
			now = not rests
		else
			-- From here on it is as if it had never waited: in the same frames as the others, and with as much time as they have. So a flash, a
			-- shield or a status that has just begun ends as ever, and a weapon is as far. Only a repair field counts all the time that went by.
			now = turn
			if now and ticks ~= turnTicks then
				UnitSteps.wake(unit, ticks - turnTicks)
				ticks = turnTicks
			end
		end
	elseif inView or unit.isShooting then
		now = indebted or not waits or kind.eager
	else
		now = due
	end
	if now then
		local dx, dy = unit.deltaX, unit.deltaY
		Time.delta = ticks
		if owed ~= nil then
			unit.deltaX, unit.deltaY = dx + owed.x, dy + owed.y
			owed.ticks, owed.x, owed.y = 0, 0, 0
		end
		local resting = UnitSteps.step(unit, kind)
		if roughly(unit, kind, true) then
			if owed ~= nil then
				owed.calm, owed.off = false, false
			end
		elseif rests ~= nil and kind.calm then
			local own = owed or owedOf(unit)
			own.calm, own.far, own.off =
				inView and UnitSteps.calm(unit, kind, resting), not inView, not turn and UnitSteps.mender(unit)
		elseif
			strolling
			and kind.calm
			and not unit.isShooting
			-- Asking costs as much as is saved for one that never is, as in a fight.
			and (clock - ticks + unit.id) // FarUnits.CALM ~= (clock + unit.id) // FarUnits.CALM
		then
			local own = owed or owedOf(unit)
			own.calm, own.far, own.off =
				inView and UnitSteps.calm(unit, kind, resting), not inView, not turn and UnitSteps.mender(unit)
			begin(unit, kind, own, inView)
			if own.strolls ~= nil then
				-- What it goes in this frame, which would be walked in the next.
				local went = Mathf.dst(unit.x - unit.lastX, unit.y - unit.lastY)
				own.walked = went
				if kind.mech then
					unit.walkTime += went
				end
			end
		elseif owed ~= nil then
			owed.calm, owed.off = false, false
		end
		Time.delta = delta
		-- Others go by its way in this frame.
		unit.deltaX, unit.deltaY = dx, dy
		return
	end
	owe(unit, owed or owedOf(unit), delta, inView)
	UnitSteps.glide(unit, kind)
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

-- The same for one that has upstream's update.
local function other(unit: any, due: boolean, waits: boolean?, sound: any, delta: number)
	local owed = owes[unit]
	if owed ~= nil and owed.strolls ~= nil then
		stop(unit, owed, delta)
	end
	local indebted = owed ~= nil and owed.ticks > 0
	local inView = near(unit)
	if delta > LongFrames.PART and unit:isLocal() then
		LongFrames.own(unit, delta)
		return
	end
	if busy(unit) or (if inView then indebted or not waits or eager(unit) else due) then
		if owed ~= nil then
			Time.delta = delta + owed.ticks
			unit.deltaX += owed.x
			unit.deltaY += owed.y
			owed.ticks, owed.x, owed.y = 0, 0, 0
		end
		unit:update()
		return
	end
	owe(unit, owed or owedOf(unit), delta, inView)
	unit:interpolate()
	if unit.legs ~= nil and inView then
		turnLegs(unit)
	end
	if sound ~= nil then
		UnitSteps.loops(sound, unit)
		weaponLoops(sound, unit)
	end
end

-- Logic.updateUnits: Groups.unit:update(), but for the far ones on a client. waits: whether those in view wait for the next
-- frame too. None does twice in a row. rests: whether those of them that are calm go without in this frame, however long they have, or nil
-- if they are to be updated as the others are. draws: whether this frame draws the world, if that is another question than waits.
function FarUnits.update(waits: boolean?, rests: boolean?, draws: boolean?)
	local units = Groups.unit
	if not Vars.net:client() then
		LateTree.live = false
		units:update()
		return
	end
	local SPAN, MARGIN = FarUnits.SPAN, FarUnits.MARGIN
	Core.camera:bounds(view)
	view:grow(MARGIN * 2)
	left, bottom, right, top = view.x, view.y, view.x + view.width, view.y + view.height

	local delta = Time.delta
	local before = clock
	clock += delta
	local sound = if Vars.control ~= nil then Vars.control.sound else nil
	if not FarUnits.ONCE then
		rests = nil
	end
	turn, turnTicks = not waits or lagging > 0, lagging + delta
	lagging = if turn then 0 else turnTicks
	strolling = FarUnits.ONCE and FarUnits.CALM > 0 and rests == nil and waits ~= nil
	serial += 1
	passed, passedTicks = passing, passTicks
	passing, passTicks = strolling and turn, delta
	if CrowdUnits.FROM ~= nil and clock - counted >= COUNTED then
		counted, inSight = clock, 0
		for _, unit in units do
			if near(unit) then
				inSight += 1
			end
		end
	end
	crowded = CrowdUnits.many(inSight)
	LateTree.live = crowded
	-- One that isn't known to be undrawn may be drawn.
	local seen = if draws ~= nil then draws elseif rests ~= nil then true else waits ~= false
	local roughs, own = CrowdUnits.roughs, if Vars.player ~= nil then Vars.player.unit else nil
	CrowdUnits.watch(own, left, bottom, right, top)
	UnitSteps.begin(FarUnits.ONCE)
	-- EntityGroup.update: one that is removed meanwhile moves the group's index back.
	local array = units.array
	units.indexField = 0
	while units.indexField < array.size do
		local unit = array.items[units.indexField + 1]
		local rough = roughs[unit]
		if rough ~= nil then
			if rough.kind.loud and sound ~= nil and (serial + unit.id) % HEARD == 0 then
				UnitSteps.loops(sound, unit, HEARD)
			end
			if
				not seen
				and clock < rough.due
				and clock < rough.till
				and unit.isShooting == rough.shoots
				and unit ~= own
			then
				unit.x += rough.vx * delta
				unit.y += rough.vy * delta
			elseif CrowdUnits.go(unit, rough, clock, delta, seen, turn, unit == own) then
				if roughs[unit] == nil then
					-- The way of this frame, which the exact update walks in the next, is walked.
					local owed = owedOf(unit)
					owed.x, owed.y = unit.lastX - unit.x, unit.lastY - unit.y
				end
				Threads.slice()
			end
			units.indexField += 1
			continue
		end
		local owed = owes[unit]
		if
			passing
			and owed ~= nil
			and owed.passes == serial - 1
			-- Its first shot isn't a picture late, nor what a status does.
			and not unit.isShooting
			and unit.statuses.size == 0
			and (clock <= owed.till or bends(owed))
		then
			local wayX, wayY = owed.vx * delta, owed.vy * delta
			owed.carriedX, owed.carriedY = wayX, wayY
			unit.x += wayX
			unit.y += wayY
			units.indexField += 1
			continue
		end
		-- No unit is half updated here.
		Threads.slice()
		local kind = UnitSteps.of(unit)
		if strolling and kind ~= nil and owed ~= nil and owed.strolls == kind then
			stroll(unit, kind, owed, delta)
			units.indexField += 1
			continue
		end
		-- Each at its own time, so that every frame has as many.
		local due = (before + unit.id) // SPAN ~= (clock + unit.id) // SPAN
		if kind ~= nil then
			steps(unit, kind, due, waits, rests, sound, delta)
		else
			other(unit, due, waits, sound, delta)
			Time.delta = delta
		end
		units.indexField += 1
	end
	Time.delta = delta
	selected, attended = nil, false
	UnitSteps.finish()
end

return FarUnits
