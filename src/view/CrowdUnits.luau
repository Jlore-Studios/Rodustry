--!strict
-- Rodustry: original file (GPL-3.0).
-- The units of a crowd on a client in a server's game, roughly: with many in view nobody looks at one, and to go through each of them costs most
-- of a frame. src/view/FarUnits has the exact way, asks how many are in view, and hands over those that can go this way.
--
-- Between two snapshots a unit goes straight, at one speed, and turns at one rate (SyncComp.interpolate). So look() works these out once for each
-- snapshot, and from then on each frame only adds them up: a unit is where upstream has it, but for what rounding leaves. In a frame that draws the world it
-- also turns, its legs walk, and its flash fades. All else, its weapons, abilities, statuses, dust, footfalls and what it stands on, comes in a
-- step now and then (UnitSteps.step), with the time of all the frames since the last: the more units there are the later, up to MOST ticks, and
-- at the most SHOOTS ticks late for one that shoots, or whose weapons haven't come to rest. A unit that begins to shoot, or stops, has a step at once.
-- The larger the crowd is, the longer one that shoots waits too, up to GAP ticks between two steps, in each of which a weapon has one shot at most: so
-- one that would shoot more often doesn't. Not one that is aimed at by the player's unit, which shoots as ever, and one that aims
-- at that unit has at least AIMS ticks between two, in which hardly a shot is lost.
--
-- What a player can notice: a weapon that turns in steps, a shot some ticks late, up to a third of the shots not at all and half of the quickest weapons', less dust, fewer
-- steps heard, and a mine that a crowd crosses without a spark. Whom a shot hurts is the server's to say, so none of that is less. Health, team, place and who is there are a snapshot's, and never late.
--
-- Not this way: a player's unit, one that builds, mines, falls or carries, tanks, ships, crawlers, whatever draws a trail, holds a beam, has a weapon
-- that is heard by itself, or reloads so fast that shots would be swallowed, one with a shield, or an ability other than to repair or to be plated, and an insect whose own legs are drawn.
local Angles = require("../core/arc/math/Angles")
local EntityIO = require("../core/entities/EntityIO") :: any
local ArmorPlateAbility = require("../core/entities/abilities/ArmorPlateAbility") :: any
local RepairFieldAbility = require("../core/entities/abilities/RepairFieldAbility") :: any
local Time = require("../core/arc/util/Time") :: any
local UnitSteps = require("./UnitSteps")

local CrowdUnits = {}

-- With so many units in view it begins, or nil: never, a host's to say. It can change while the game runs.
CrowdUnits.FROM = nil :: number?
-- For how many ticks a unit goes without a step with FROM of them in view, and at most, with as many times more.
CrowdUnits.LEAST, CrowdUnits.MOST = 12, 48
CrowdUnits.SHOOTS = 8
-- How many ticks lie at least between two steps of one that shoots in the largest crowd, or 0: never more than its weapons ask for, as in a crowd of
-- FROM. A host's to say. And how far from the player's unit somebody may aim, or be from where that aims, and is still as with FROM, in world units.
CrowdUnits.GAP, CrowdUnits.CLOSE = 0, 24
-- And how many ticks at least between those of one that aims at the player's unit.
CrowdUnits.AIMS = 3

-- A snapshot that is late has a unit go on for this long after it, and then stand (SyncComp.interpolate): twice its spacing. One that a server may pass over
-- (goesOn) goes that way for one spacing only, and from then on at its own speed (EntityIO.beyond).
local TWICE = 2
-- What `till` is once a snapshot has come.
local HEARD = -math.huge
-- How fast one is that can't be off by a millisecond, in world units a tick: a flare.
local FAST = 1.7
-- HealthComp's hitDuration and what UnitComp takes for healing.
local HIT, HEAL = 9, 20

local rad, cos, sin, deg, atan2, sqrt = math.rad, math.cos, math.sin, math.deg, math.atan2, math.sqrt

export type Rough = {
	kind: UnitSteps.Kind,
	-- How far it goes and turns in a tick, and its legs.
	vx: number,
	vy: number,
	speed: number,
	turns: number,
	base: number,
	-- Until when that holds, when it was last turned and walked, and when it had its last step and has its next.
	till: number,
	turned: number,
	stepped: number,
	due: number,
	-- How far it walked since its last step, and whether it shot in that.
	walked: number,
	shoots: boolean,
}

local roughs: { [any]: Rough } = setmetatable({}, { __mode = "k" }) :: any
CrowdUnits.roughs = roughs

-- For how many ticks one that rests goes without a step now, or nil if there is no crowd.
local period: number? = nil

-- How large the crowd is, from 0 to 1, or nil if there is none.
local much: number? = nil

function CrowdUnits.much(): number?
	return much
end

-- Where the player's unit is and where it aims, or nowhere, and the edges of what is seen, with a margin.
local ownX, ownY, aimX, aimY = math.huge, math.huge, math.huge, math.huge
local west, south, east, north = -math.huge, -math.huge, math.huge, math.huge

function CrowdUnits.watch(own: any, left: number, bottom: number, right: number, top: number)
	west, south, east, north = left, bottom, right, top
	if own ~= nil then
		ownX, ownY, aimX, aimY = own.x, own.y, own.aimX, own.aimY
	else
		ownX, ownY, aimX, aimY = math.huge, math.huge, math.huge, math.huge
	end
end

local function close(x: number, y: number, x2: number, y2: number): boolean
	local far = CrowdUnits.CLOSE
	return math.abs(x - x2) < far and math.abs(y - y2) < far
end

-- How near a way comes to the player's unit: from a place, so far in a direction.
function CrowdUnits.passes(x: number, y: number, ux: number, uy: number, far: number): boolean
	local dx, dy = ownX - x, ownY - y
	local along = math.clamp(dx * ux + dy * uy, 0, far)
	return close(ux * along, uy * along, dx, dy)
end

-- For how long one that shoots, or cools down, goes without a step at least, and at most.
local function gaps(unit: any): (number, number)
	local short, long = math.min(CrowdUnits.SHOOTS, period :: number), period :: number
	local x, y = unit.x, unit.y
	if CrowdUnits.GAP <= 0 or close(x, y, aimX, aimY) then
		return 0, short
	elseif close(unit.aimX, unit.aimY, ownX, ownY) then
		return math.min(CrowdUnits.GAP * (much :: number), CrowdUnits.AIMS), short
	elseif x < west or x > east or y < south or y > north then
		return long, long
	end
	return CrowdUnits.GAP * (much :: number), short + (long - short) * (much :: number)
end

-- Before a frame's units: how many are in view. Whether there is a crowd.
function CrowdUnits.many(seen: number): boolean
	local from = CrowdUnits.FROM
	if from == nil or seen < from then
		period, much = nil, nil
		return false
	end
	much = math.min((seen / math.max(from, 1) - 1) / (CrowdUnits.MOST / CrowdUnits.LEAST - 1), 1)
	period = math.min(CrowdUnits.LEAST * seen / math.max(from, 1), CrowdUnits.MOST)
	return true
end

-- When a unit's next step is due: each at its own time, so that every frame has as many.
local function after(unit: any, clock: number, ticks: number): number
	return ((clock + unit.id) // ticks + 1) * ticks - unit.id
end

local function simple(unit: any, kind: UnitSteps.Kind): boolean
	if
		not kind.rough
		or unit.dead
		or unit.shieldAlpha ~= 0
		or (kind.legs and not unit.sheeted)
		or (kind.builds and (unit.plans.size > 0 or unit.lastActive ~= nil))
		or (kind.mines and unit.mineTile ~= nil)
		or not (unit.health > 0) -- as with NaN
	then
		return false
	end
	return true
end

-- Whether a unit's abilities may come late: a field that mends, and a plate that glows in while it shoots.
local function patient(unit: any): boolean
	for _, ability in unit.abilities do
		local class = getmetatable(ability)
		if class ~= RepairFieldAbility and class ~= ArmorPlateAbility then
			return false
		end
	end
	return true
end

-- Where a unit is, how it is turned, and how fast that changes until its next snapshot, as SyncComp.interpolate has it.
local function look(unit: any, rough: Rough, clock: number)
	local spacing = unit.updateSpacing
	local since = UnitSteps.now() - unit.lastUpdated
	local alpha = since / spacing
	local goesOn = unit.goesOn
	if goesOn and alpha >= 1 then
		local vx, vy, left = unit.goesX, unit.goesY, (spacing * EntityIO.GOES - since) * 60 / 1000
		if not (left > 0) then
			vx, vy, left = 0, 0, math.huge
		end
		unit.x, unit.y = EntityIO.beyond(unit, since)
		unit.rotation = unit.rotation_TARGET_
		rough.vx, rough.vy, rough.turns, rough.speed = vx, vy, 0, sqrt(vx * vx + vy * vy)
		if rough.kind.mech then
			unit.baseRotation = unit.baseRotation_TARGET_
			rough.base = 0
		elseif rough.kind.legs and rough.speed > 0 then
			rough.base = deg(atan2(vy, vx))
		end
		rough.till = if rough.speed > FAST then 0 else clock + left
		return
	end
	-- Snapshots count milliseconds.
	local rate = 1000 / 60 / spacing
	if not (alpha < TWICE) then
		alpha, rate = TWICE, 0
	end
	local fromX, fromY = unit.x_LAST_, unit.y_LAST_
	local wayX, wayY = unit.x_TARGET_ - fromX, unit.y_TARGET_ - fromY
	unit.x, unit.y = fromX + wayX * alpha, fromY + wayY * alpha
	local from = unit.rotation_LAST_
	local way = (unit.rotation_TARGET_ - from + 540) % 360 - 180
	unit.rotation = (from + way * alpha) % 360
	rough.vx, rough.vy, rough.turns = wayX * rate, wayY * rate, way * rate
	rough.speed = sqrt(wayX * wayX + wayY * wayY) * rate
	if rough.kind.mech then
		from = unit.baseRotation_LAST_
		way = (unit.baseRotation_TARGET_ - from + 540) % 360 - 180
		unit.baseRotation = (from + way * alpha) % 360
		rough.base = way * rate
	elseif rough.kind.legs and rough.speed > 0 then
		rough.base = deg(atan2(wayY, wayX))
	end
	rough.till = if rate <= 0
		then math.huge -- The clock has whole milliseconds. A fast one is looked at in each frame, or it would be off by what it flies in one of them.

		elseif rough.speed > FAST then 0
		else clock + ((if goesOn then 1 else TWICE) - alpha) / rate
end

-- A unit walks for so many ticks at its speed.
local function walk(unit: any, rough: Rough, ticks: number)
	local speed = rough.speed
	if speed <= 0 then
		return
	end
	local far = speed * ticks
	rough.walked += far
	if rough.kind.mech then
		unit.walkTime += far
	elseif rough.kind.legs then
		unit.totalLength += far
		unit.baseRotation = Angles.moveToward(unit.baseRotation, rough.base, unit.type.rotateSpeed * ticks)
	end
end

-- What flashes on it fades.
local function fade(unit: any, ticks: number)
	if unit.hitTime > 0 then
		unit.hitTime -= ticks / HIT
	end
	if unit.wasHealed then
		unit.wasHealed = false
		if unit.healTime <= -1 then
			unit.healTime = 1
		end
	end
	if unit.healTime > 0 then
		unit.healTime -= ticks / HEAL
	end
end

-- What a picture shows of a unit besides where it is, up to now.
function CrowdUnits.turn(unit: any, rough: Rough, clock: number)
	local ticks = clock - rough.turned
	if ticks <= 0 then
		return
	end
	rough.turned = clock
	if rough.turns ~= 0 then
		unit.rotation = (unit.rotation + rough.turns * ticks) % 360
	end
	if rough.base ~= 0 and rough.kind.mech then
		unit.baseRotation = (unit.baseRotation + rough.base * ticks) % 360
	end
	walk(unit, rough, ticks)
	fade(unit, ticks)
end
local turn = CrowdUnits.turn

-- The rest of a unit's update. It goes on roughly after it, or not: then it has had all until now.
local function step(unit: any, rough: Rough, clock: number, delta: number): boolean
	turn(unit, rough, clock)
	local kind, ticks, walked = rough.kind, clock - rough.stepped, rough.walked
	rough.stepped, rough.walked = clock, 0
	-- These faded already.
	if unit.hitTime > 0 then
		unit.hitTime += ticks / HIT
	end
	if unit.healTime > 0 then
		unit.healTime += ticks / HEAL
	end
	if kind.stride ~= nil and unit.elevation < 0.001 then
		unit.splashTimer += walked
	end
	local dx, dy = unit.deltaX, unit.deltaY
	unit.deltaX, unit.deltaY = 0, 0
	if kind.legs and walked > 0 then
		-- It counts them again, and has the feet come down.
		unit.totalLength -= walked
		local way = rad(rough.base)
		unit.deltaX, unit.deltaY = cos(way) * walked, sin(way) * walked
	end
	Time.delta = ticks
	local resting = UnitSteps.step(unit, kind, true, true)
	Time.delta = delta
	unit.deltaX, unit.deltaY = dx, dy
	if period == nil or UnitSteps.of(unit) ~= kind or not simple(unit, kind) then
		roughs[unit] = nil
		return false
	end
	local shoots = unit.isShooting
	rough.shoots = shoots
	local rests = not shoots and unit.statuses.size == 0 and unit.drownTime == 0 and (resting or UnitSteps.idle(unit))
	local due
	if rests then
		due = after(unit, clock, period)
	else
		local least, most = gaps(unit)
		due = after(unit, clock, most)
		if shoots then
			-- As soon as a weapon has reloaded, or half, when the other of its pair may take its turn.
			for _, mount in unit.mounts do
				local left = mount.reload
				if left > 0 then
					local half = left - mount.weapon.reload / 2
					due = math.min(due, clock + (if half > 0 then half else left))
				elseif mount.shoot then
					-- It is ready, and still turns or lets the other of its pair go first.
					due = math.min(due, clock + math.min(CrowdUnits.SHOOTS, most))
				end
			end
		end
		due = math.max(due, clock + least)
	end
	rough.due = due
	return true
end

-- A unit that has just had its update goes on roughly, if it can. unwalked: whether the way of this frame wasn't walked yet.
function CrowdUnits.begin(unit: any, kind: UnitSteps.Kind, clock: number, unwalked: boolean): boolean
	if
		not kind.rough
		or period == nil
		or not simple(unit, kind)
		or not patient(unit)
		or unit.lastUpdated == 0
		or unit.updateSpacing == 0
	then
		return false
	end
	local rough: Rough = {
		kind = kind,
		vx = 0,
		vy = 0,
		speed = 0,
		turns = 0,
		base = unit.baseRotation or 0,
		till = 0,
		turned = clock,
		stepped = clock,
		due = after(unit, clock, math.min(CrowdUnits.SHOOTS, period)),
		walked = 0,
		shoots = unit.isShooting,
	}
	roughs[unit] = rough
	look(unit, rough, clock)
	if unwalked then
		local dx, dy = unit.x - unit.lastX, unit.y - unit.lastY
		local far = sqrt(dx * dx + dy * dy)
		rough.walked = far
		if kind.mech then
			unit.walkTime += far
		elseif kind.legs then
			unit.totalLength += far
		end
	end
	return true
end

-- A unit's frame in which it isn't passed over (FarUnits.update does that by itself: it adds vx and vy). seen: whether it is in this frame's picture. steps:
-- whether a step that is due comes now. leaves: whether it has to be exact from here on. Without a crowd each is as of the step that is due next, so that
-- not all have one at once. Whether a step was made.
function CrowdUnits.go(
	unit: any,
	rough: Rough,
	clock: number,
	delta: number,
	seen: boolean,
	steps: boolean,
	leaves: boolean
): boolean
	if rough.till == HEARD then
		-- It went from where the snapshot found it, since then.
		fade(unit, clock - rough.turned)
		look(unit, rough, clock)
		walk(unit, rough, math.min((UnitSteps.now() - unit.lastUpdated) * 0.06, delta))
		rough.turned = clock
	elseif clock >= rough.till then
		turn(unit, rough, clock)
		look(unit, rough, clock)
	else
		unit.x += rough.vx * delta
		unit.y += rough.vy * delta
		if seen then
			turn(unit, rough, clock)
		end
	end
	if (steps and clock >= rough.due) or unit.isShooting ~= rough.shoots or leaves or not simple(unit, rough.kind) then
		step(unit, rough, clock, delta)
		if leaves then
			roughs[unit] = nil
		end
		return true
	end
	return false
end

-- Before a unit takes its place from a snapshot: it is turned as it was in the last frame, and the next looks anew how it goes.
function CrowdUnits.catch(unit: any, rough: Rough, clock: number)
	turn(unit, rough, clock)
	rough.till = HEARD
end

return CrowdUnits
