--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Conveyors that are passed over. In a base that works, nearly every update of a conveyor moves each of its items by a whole
-- step and does nothing else, or, where a line has backed up, nothing at all. Groups.build passes over such a conveyor
-- (src/core/entities/Idle.luau), and catchUp makes up for it, with every item where upstream has it, to the bit.
--
-- What an update of a conveyor leaves behind is its field `belt`:
--
--   MOVING  It has another update in the next tick.
--   EMPTY   It holds nothing, and counts the ticks until it sleeps.
--   FREE    Each item goes a whole step in each tick: none is held by the one in front of it, and none reaches the end. That
--           lasts until the first does. It goes on when an item comes in behind the others.
--   STILL   The update moved nothing. Nothing will, until the building it leads to takes an item or, if that is a
--           conveyor in line with it, moves its last one. Only the heat of the clog rises. So are those that are turned off, as
--           ruins are: a round of Hex PvP has hundreds with items on them.
--
-- An item can't come nearer than itemSpace to the last one of the next conveyor. So one that is FREE relies on that one to go on: it is its
-- `tail`, and whatever keeps the last item from its whole step wakes the tail. That is seen in the next one's own
-- update (`held`), before the tail's update that would have shown it. In the tail's turn the next conveyor is a step behind
-- if it comes later in the group. That makes no difference as long as all ticks are as long as each other, and Idle wakes
-- those before a longer one that it would make a difference to (`trusts`).
--
-- One that is STILL follows the building it leads to (Idle.follow), and a conveyor tells its followers in each update that changes anything.
--
-- Whoever reads where a conveyor's items are calls Idle.settled first, unless its `belt` is MOVING.
local Building: any = require("../../../entities/Building")
local BuildingComp: any = require("../../../entities/comp/BuildingComp")
local Idle = require("../../../entities/Idle")
local Time = require("../../../arc/util/Time")

local scratch = buffer.create(4)
local function f32(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end

local BeltRest = {}

-- Conveyors that work are done elsewhere on a server (BeltFlow.luau, which requires this).
local flow: any = nil
function BeltRest.flowing(module: any)
	flow = module
end

local MOVING, EMPTY, FREE, STILL = 0, 1, 2, 3
BeltRest.MOVING, BeltRest.EMPTY, BeltRest.FREE, BeltRest.STILL = MOVING, EMPTY, FREE, STILL

-- Conveyor's itemSpace, and what updateTile adds to clogHeat a tick.
local SPACE = f32(0.4)
local CLOG_SPEED = f32(1 / 60)
local CLOG_SPACE_TURN = f32(SPACE + f32(0.3))
-- More than what rounding makes of a sum of steps.
local ROUNDING = 1e-4
BeltRest.ROUNDING = ROUNDING
-- So far apart, one item doesn't hold another.
local GAP = SPACE + ROUNDING
BeltRest.GAP = GAP
-- An item that is no further goes on whatever the next conveyor holds.
local CLEAR = 1 - GAP
-- Fewer ticks aren't worth it.
local LEAST = 2

-- How many ticks it is FREE for after its update.
local function free(self: any, len: number): number
	local ys = self.ys
	for i = 2, len do
		if ys[i] - ys[i - 1] < GAP then
			return 0
		end
	end
	local speed, first = self.block.speed * self.timeScale, ys[len]
	local ticks = (1 - ROUNDING - first) / speed
	if ticks < LEAST or not self.aligned then
		return ticks
	end

	local next = self.nextc
	if flow.within(next) then
		return (CLEAR - first) / speed
	end
	next.tail = self
	if next.len == 0 then
		return ticks
	elseif next.belt == FREE then
		Idle.settled(next)
	end
	local last = 1
	for i = 1, next.len do
		last = math.min(last, next.ys[i])
	end
	if last >= GAP then
		return ticks
	end
	local clear = (CLEAR - first) / speed
	if next.held or next.timeScale < 1 or next.efficiency ~= 1 or next.block.hasConsumers then
		return clear
	end
	local pace = next.block.speed
	local room = CLEAR + last - first
	local spare = if next.index__build > self.index__build then Idle.spare() else 0
	if room <= spare * pace then
		return clear
	end
	if spare > 0 then
		self.trusts = Time.delta + (if speed > pace then spare else room / pace)
		room -= spare * pace
	end
	if speed > pace and room / (speed - pace) < (GAP - last) / pace then
		ticks = math.min(ticks, math.max(clear, room / (speed - pace)))
	end
	return ticks
end

-- Whether the building it leads to refuses its first item, or holds it up, until something wakes it.
local function waits(self: any): boolean
	local next = self.nextField
	if next == nil then
		return true
	elseif next.flowSlot ~= nil then
		if flow.within(next) then
			if not flow.stands(next) then
				return false
			end
		elseif next.belt ~= STILL and (self.enabled or next.enabled or next.belt == FREE) then
			-- of two that are off, the next one changes only in an update that tells
			return false
		end
		Idle.follow(next, self)
		return true
	elseif next.team ~= self.team then
		Idle.follow(next, self)
		return true
	end
	return Idle.watchAccept(next, self, self)
end

-- Whether one that is off goes by nothing but its own items: the first is neither at its end nor as near to it as those of the next one
-- could hold it.
local function halts(self: any, len: number): boolean
	local first = self.ys[len]
	return first < 1 and (not self.aligned or first <= CLEAR)
end

-- After an update: has it passed over if it can be. `still` says that the update changed nothing but clogHeat.
function BeltRest.after(self: any, len: number, still: boolean)
	if not Idle.turn(self) then
		return
	end
	local belt, ticks = MOVING, 0
	self.trusts = false
	-- otherwise it is turned off, or a pack has it consume something
	local works = self.efficiency == 1 and not self.block.hasConsumers
	local off = not self.enabled and self.efficiency == 0
	if works and flow.enter(self, still) then
		return
	end
	if works and len == 0 then
		belt = EMPTY
		ticks = if self.timeScale == 1
			then BuildingComp.timeToSleep - self.sleepTime - ROUNDING
			else self.timeScaleDuration - 1
	elseif (works or off) and still then
		belt = STILL
		if self.timeScale >= 1 and ((off and halts(self, len)) or waits(self)) then
			ticks = math.huge
		end
	elseif works and self.timeScale >= 1 then
		ticks = free(self, len)
		if ticks >= LEAST then
			belt = FREE
		end
	end
	self.belt = belt
	if ticks >= LEAST then
		Idle.rest(self, ticks)
	end
end

-- An item came in at this place, from 1, and it was FREE. Whether it still is.
function BeltRest.fits(self: any, at: number): boolean
	local ys, len = self.ys, self.len
	return len > 1 and (at == 1 or ys[at] - ys[at - 1] >= GAP) and (at == len or ys[at + 1] - ys[at] >= GAP)
end

local KEPT = Idle.KEPT

-- What Mathf.approachDelta(heat, 1, CLOG_SPEED) makes of clogHeat in those passes.
local function heat(self: any, deltas: { number }, from: number, to: number)
	local held = self.clogHeat
	for pass = from + 1, to do
		if held == 1 then
			break
		end
		local step, left = f32(deltas[pass % KEPT + 1] * CLOG_SPEED), f32(1 - held)
		held = f32(held + (if left > step then step elseif left < -step then -step else left))
	end
	self.clogHeat = held
end

function BeltRest.catchUp(self: any, idle: Idle.Idle, from: number, to: number)
	local belt, deltas, len = self.belt, idle.deltas, self.len
	if belt == EMPTY then
		if self.timeScale == 1 then
			local slept = self.sleepTime
			for pass = from + 1, to do
				slept = f32(slept + deltas[pass % KEPT + 1])
			end
			self.sleepTime = slept
		end
		return
	end
	local space = if self.blendbits == 1 then CLOG_SPACE_TURN else SPACE
	if belt == STILL then
		if self.minitem < space then
			heat(self, deltas, from, to)
		end
		return
	end

	local xs, ys = self.xs, self.ys
	local speed, scale = self.block.speed, self.timeScale
	for pass = from + 1, to do
		local moved = f32(speed * f32(deltas[pass % KEPT + 1] * scale))
		for i = 1, len do
			ys[i] = f32(ys[i] + moved)
			local x = xs[i]
			if x ~= 0 then
				local slide = f32(moved * 2)
				xs[i] = if x > slide then f32(x - slide) elseif x < -slide then f32(x + slide) else 0
			end
		end
	end

	-- They are in order, as each is itemSpace from the next.
	local last = ys[1]
	self.minitem = last
	self.mid = if len > 1 and ys[2] > 0.5 then 0 elseif len > 2 and ys[3] > 0.5 then 1 else 0
	if last < space then
		heat(self, deltas, from, to)
	else
		self.clogHeat = 0
	end
end

-- Has it hold what it would if it had all its updates.
function BeltRest.settle(self: any)
	if self.belt ~= MOVING then
		Idle.settled(self)
	end
end

-- It is about to change: it has its next update.
function BeltRest.noSleep(self: any)
	if self.belt ~= MOVING then
		Idle.wake(self)
		self.belt = MOVING
	end
	Building.noSleep(self)
end

function BeltRest.wakeTail(self: any)
	local tail = self.tail
	if tail then
		self.tail = false
		if flow.within(tail) then
			flow.rouse(tail)
		else
			Idle.wake(tail)
		end
	end
end

return BeltRest
