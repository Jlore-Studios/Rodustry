--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Which units needn't be written into a snapshot, since each client works out by itself where they are.
--
-- Upstream's server writes every unit five times a second, and with hundreds of them that is most of what it does only to be seen. But a crowd
-- walks. A unit that goes on as it went is where anyone would expect it, so here the server reckons what a client shows of it, and passes it over as
-- long as that is right to within a bound. Whatever else a client sees of a unit (whom it aims at, that it shoots, its health, its orders) has to be as it was
-- told, too, or the unit goes at once.
--
-- What a client shows: a snapshot has with each unit how fast it has really gone since the one before (in place of `vel`, which says how fast it
-- would go if nobody stood in its way). A client takes the time between two snapshots to get to where the unit was, as ever, and goes on from there at
-- that speed (EntityIO.interpolate). So at each snapshot it is told by, it is where the server's was one snapshot earlier, whether it heard
-- of it in between or not, and what the bound holds is by how much it would be elsewhere than if it had.
--
-- With few units everything is written, as upstream does (FROM). From there on the bound grows with their number, from nothing to MOST_AWAY at FULL, so no
-- step shows. A server has this off unless its host turns it on: Steady.FROM is infinite then.
--
-- Written in any case: what is new, twice, since a snapshot may be lost; one that a player controls; one with plans, a payload, a processor, segments or
-- any field that UnitSync doesn't know; and each at every EVERY-th snapshot, as EntityDeltas has it for those that are far away, so that a lost one is made
-- good. When a client comes, or its view jumps, all are (Steady.everyone).
--
-- Fires and puddles say nothing that a client doesn't work out as well, but for how large a puddle is. They go at every EVERY-th.
--
-- What is kept is by the id, numbers and content, and holds nothing of the world.
local EntityProcess: any = require("../core/entities/EntityProcess")
local UnitSync = require("../core/entities/UnitSync")

local Steady = {}
Steady.__index = Steady

-- From how many synced entities on any is passed over, and from how many the bounds are as wide as they get. A host sets both, while the game runs too.
Steady.FROM, Steady.FULL = math.huge, 300
-- The most that a unit is shown away from where it would be, in world units, of which a tile has 8. And how far it may be turned otherwise, its legs, and
-- how far off the point may be that it aims at: its bullets go there on a client too.
Steady.MOST_AWAY, Steady.MOST_TURN, Steady.MOST_LEGS, Steady.MOST_AIM = 1.5, 8, 16, 4
-- A unit whose health is this part of its most from what clients have goes.
Steady.HEALTH = 1 / 50
-- A crowd that walks over open ground turns to and fro all the time, by the tiles of its way. With as many as FULL a unit that turned by more than the bound, but
-- by no more than TURN_WAITS, or whose guns only look elsewhere, may wait for WAITS snapshots since it last went, and with half as many for half of them.
-- One that shoots never waits, and may be turned by half the bound: where its bullets go hangs on it.
Steady.WAITS, Steady.TURN_WAITS = 2, 60
-- With which of the snapshots each goes in any case: EntityDeltas.FAR, whose far units go with the same.
Steady.EVERY = 5

-- A speed in a snapshot has this many steps to a world unit a tick: over the four snapshots that a unit may be passed over, half a step is
-- a twentieth of a unit.
local STEPS = 512
-- The ticks for which a client has a status last by itself, until the unit goes again.
local LASTS = 90
local TICK = 1000 / 60

-- What kind an entity is, by its class: 0 is always written, 1 a unit, 2 a mech, 3 a fire, 4 a puddle.
local ALWAYS, UNIT, MECH, FIRE, PUDDLE = 0, 1, 2, 3, 4
local kinds: { [any]: number } = {}
-- A unit with a mind OTHER is always written.
local OTHER, AI, COMMAND = UnitSync.OTHER, UnitSync.AI, UnitSync.COMMAND

local function kindOf(entity: any): number
	local kind = ALWAYS
	if EntityProcess.is(entity, "FireComp") then
		kind = FIRE
	elseif EntityProcess.is(entity, "PuddleComp") then
		kind = PUDDLE
	elseif EntityProcess.is(entity, "UnitComp") and not EntityProcess.is(entity, "SegmentComp") then
		local form = entity.syncForm()
		kind = if form == "unit" then UNIT elseif form == "mech" then MECH else ALWAYS
	end
	return kind
end

-- What clients have of an entity. x and y are where it was when it was last written, atX and atY where it was at the last snapshot, written or not, and at when that was.
-- From 1 on, three numbers for each of its mounts: what it does, and where it aims.
type Had = { [any]: any }

export type Steady = typeof(setmetatable(
	{} :: {
		had: { [number]: Had },
		-- how many snapshots there were, and when this one, or this part of it, is written
		count: number,
		now: number,
		-- whether any may be passed over in this one, and the bounds
		on: boolean,
		away: number,
		turn: number,
		legs: number,
		aim: number,
		waits: number,
		-- up to which snapshot all are to be written
		all: number,
		-- the speed of the unit that is to be written, in world units a tick, or nil: as its vel has it
		speedX: number?,
		speedY: number,
		-- for whoever measures: how many were written and passed over
		written: number,
		passed: number,
	},
	Steady
))

function Steady.new(): Steady
	return setmetatable({
		had = {},
		count = 0,
		now = 0,
		on = false,
		away = 0,
		turn = 0,
		legs = 0,
		aim = 0,
		waits = 0,
		all = 0,
		speedX = 0,
		speedY = 0,
		written = 0,
		passed = 0,
	}, Steady) :: any
end

-- A snapshot of so many entities begins, the count-th, at `now` in milliseconds, or another part of it (Connections.PARTS). may: whether every client who gets it can go on by itself.
function Steady.begin(self: Steady, count: number, now: number, entities: number, may: boolean)
	local on = may and entities >= Steady.FROM
	if not on then
		if self.on then
			self.on = false
			table.clear(self.had)
		end
		return
	end
	local first = count ~= self.count
	self.on, self.count, self.now = true, count, now
	local share = math.clamp((entities - Steady.FROM) / math.max(Steady.FULL - Steady.FROM, 1), 0, 1)
	-- A sixteenth of a unit is what a place is rounded to in any case.
	self.away = 1 / 16 + share * (Steady.MOST_AWAY - 1 / 16)
	self.turn, self.legs, self.aim = share * Steady.MOST_TURN, share * Steady.MOST_LEGS, share * Steady.MOST_AIM
	self.waits = math.floor(share * Steady.WAITS)
	if first and count % 32 == 0 then
		for id, one in self.had do
			if count - one.seen > 1 then
				self.had[id] = nil
			end
		end
	end
end

-- Another world: nothing that was known counts.
function Steady.clear(self: Steady)
	table.clear(self.had)
	self.on, self.all = false, 0
end

-- The snapshots up to the one of this number have everybody, for a client that has just come or looks elsewhere.
function Steady.everyone(self: Steady, last: number)
	self.all = math.max(self.all, last)
end

local function apart(a: number, b: number): number
	local by = math.abs(a - b) % 360
	return if by > 180 then 360 - by else by
end

-- Whom a CommandAI attacks, as a number, or nil.
local function victim(control: any): number?
	local target = control.attackTarget
	if target == nil then
		return nil
	end
	return if EntityProcess.is(target, "UnitComp") then target.id else -1 - target:pos()
end

-- Whether a CommandAI has the orders that clients know of, which show of the units that a player chose.
local function sameOrders(control: any, had: Had): boolean
	local at, stances = control.targetPos, control.stances.bits
	return (at ~= nil) == had.sent
		and (at == nil or (at.x == had.toX and at.y == had.toY))
		and control.commandField == had.command
		and control.commandQueueField.size == had.queue
		and stances[1] == had.stances
		and stances[2] == had.more
		and victim(control) == had.victim
end

local function keepOrders(control: any, had: Had)
	local at, stances = control.targetPos, control.stances.bits
	had.sent = at ~= nil
	if at ~= nil then
		had.toX, had.toY = at.x, at.y
	end
	had.command, had.queue, had.victim = control.commandField, control.commandQueueField.size, victim(control)
	had.stances, had.more = stances[1], stances[2]
end

-- Whether an ability has a number that changes, as a ShieldArcAbility's strength does.
local function hasData(unit: any): boolean
	for _, ability in unit.abilities do
		if ability.data ~= 0 then
			return true
		end
	end
	return false
end

-- Whether what clients have of a unit's looks is still so, but for where it is and how it is turned.
-- waits: whether what only looks different in it can wait.
local function same(self: Steady, unit: any, had: Had, waits: boolean): boolean
	local shooting = unit.isShooting
	if shooting ~= had.shooting or unit.elevation ~= had.elevation or unit.updateBuilding ~= had.building then
		return false
	end
	local aim = self.aim
	if shooting and (math.abs(unit.aimX - had.aimX) > aim or math.abs(unit.aimY - had.aimY) > aim) then
		return false
	end
	local slack = unit.maxHealth * Steady.HEALTH
	if math.abs(unit.health - had.health) > slack or math.abs(unit.shield - had.shield) > slack then
		return false
	elseif (unit.shield > 0) ~= (had.shield > 0) then
		return false
	end
	local statuses = unit.statuses
	if statuses.size ~= had.statuses then
		return false
	elseif statuses.size > 0 then
		local first = statuses:get(0)
		if statuses.size > 1 or first.effect ~= had.effect then
			return false
		end
		-- What a client has of it by now.
		local left = had.lasts - (self.now - had.time) / TICK
		if left < LASTS and first.time > left + 1 then
			return false
		end
	end
	local stack = unit.stack
	if stack.amount ~= had.amount or (stack.amount > 0 and stack.item ~= had.item) then
		return false
	elseif unit.team ~= had.team or unit.flag ~= had.flag or unit.mineTile ~= nil or unit.plans.size > 0 then
		return false
	end
	if unit.spawnedByCore ~= had.byCore or hasData(unit) then
		return false
	end
	for i, mount in unit.mounts do
		local does = (if mount.shoot then 1 else 0) + (if mount.rotate then 2 else 0)
		if does ~= had[i * 3 - 2] then
			return false
		elseif
			does ~= 0
			and (does ~= 2 or not waits)
			and (math.abs(mount.aimX - had[i * 3 - 1]) > aim or math.abs(mount.aimY - had[i * 3]) > aim)
		then
			return false
		end
	end
	return true
end

-- Remembers a unit as it is written now.
local function keep(self: Steady, unit: any, had: Had, mech: boolean, mind: number)
	had.wrote, had.time, had.x, had.y, had.speedX, had.speedY =
		self.count, self.now, unit.x, unit.y, self.speedX, self.speedY
	had.rotation, had.legs = unit.rotation, if mech then unit.baseRotation else 0
	had.shooting, had.elevation, had.building = unit.isShooting, unit.elevation, unit.updateBuilding
	had.aimX, had.aimY, had.health, had.shield = unit.aimX, unit.aimY, unit.health, unit.shield
	local statuses = unit.statuses
	had.statuses = statuses.size
	if statuses.size > 0 then
		local first = statuses:get(0)
		had.effect, had.lasts = first.effect, first.time
	end
	local stack = unit.stack
	had.amount, had.item, had.team, had.flag = stack.amount, stack.item, unit.team, unit.flag
	had.mind, had.byCore = mind, unit.spawnedByCore
	if mind == COMMAND then
		keepOrders(unit.controller, had)
	end
	for i, mount in unit.mounts do
		had[i * 3 - 2] = (if mount.shoot then 1 else 0) + (if mount.rotate then 2 else 0)
		had[i * 3 - 1], had[i * 3] = mount.aimX, mount.aimY
	end
end

-- A unit that isn't written into this snapshot since nobody sees it. What clients have of it stays as it is, and how fast it goes is known at the next.
function Steady.skips(self: Steady, entity: any)
	local had = self.had[entity.id]
	if had ~= nil and had.at ~= nil then
		had.seen, had.at, had.atX, had.atY = self.count, self.now, entity.x, entity.y
	end
end

-- Whether a client may go without this entity in the snapshot that is being written. If not, what it is told of it is remembered, and
-- speedX and speedY are how fast it goes (EntityIO.speedX), or speedX is nil.
function Steady.passes(self: Steady, entity: any): boolean
	local class = getmetatable(entity)
	local kind = kinds[class]
	if kind == nil then
		kind = kindOf(entity)
		kinds[class] = kind
	end
	if kind == ALWAYS then
		self.speedX = nil
		return false
	end
	local id, count = entity.id, self.count
	local had = self.had[id]
	local due = (id + count) % Steady.EVERY == 0 or count <= self.all
	if kind >= FIRE then
		self.speedX = nil
		if had == nil then
			had = { seen = count, times = 0, amount = 0 }
			self.had[id] = had
		end
		had.seen = count
		if not due and had.times >= 2 then
			if kind == FIRE or math.abs(entity.amount - had.amount) <= had.amount / 4 then
				self.passed += 1
				return true
			end
		end
		had.times += 1
		had.amount = entity.amount
		self.written += 1
		return false
	end

	local x, y = entity.x, entity.y
	local now = self.now
	local controller = entity.controller
	local mind = UnitSync.mind(controller)
	local again = had ~= nil and had.seen == count - 1 and now > had.at
	if again and not due and had.times >= 2 and mind ~= OTHER and mind == had.mind then
		local since = (now - had.time) / TICK
		local away, turn, legs = self.away, self.turn, self.legs
		local waits = false
		if entity.isShooting then
			turn /= 2
		elseif count - had.wrote <= self.waits then
			waits, turn, legs = true, Steady.TURN_WAITS, 180
		end
		if
			math.abs(had.x + had.speedX * since - x) <= away
			and math.abs(had.y + had.speedY * since - y) <= away
			and apart(entity.rotation, had.rotation) <= turn
			and (kind == UNIT or apart(entity.baseRotation, had.legs) <= legs)
			and same(self, entity, had, waits)
			and (mind == AI or sameOrders(controller, had))
		then
			had.seen, had.at, had.atX, had.atY = count, now, x, y
			self.passed += 1
			return true
		end
	end

	-- How fast it went from the last snapshot to this one, or if nobody looked then, how fast it means to go.
	local speedX, speedY = entity.vel.x, entity.vel.y
	if again then
		local ticks = (now - had.at) / TICK
		speedX, speedY = (x - had.atX) / ticks, (y - had.atY) / ticks
	end
	self.speedX, self.speedY = math.round(speedX * STEPS) / STEPS + 0, math.round(speedY * STEPS) / STEPS + 0
	if had == nil then
		had = { times = 0 }
		self.had[id] = had
	end
	had.times += 1
	had.seen, had.at, had.atX, had.atY = count, now, x, y
	keep(self, entity, had, kind == MECH, mind)
	self.written += 1
	return false
end

return Steady
