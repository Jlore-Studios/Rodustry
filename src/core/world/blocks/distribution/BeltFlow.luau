--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Conveyors that work, all in one buffer. A server's base has thousands of them, each a table of some hundred fields with five more under
-- it, all over the memory, and what an update of one costs is mostly to fetch and to call those. A conveyor that only carries has
-- its items here instead, in 96 bytes, and its updates are done on those (`step`), with none of its tables touched. When an item goes on to another
-- conveyor that is here too, neither is that one's. The sums are those of ConveyorBuild.updateTile, in the same turns, and each float is
-- rounded as there.
--
-- Who is here has no items of its own meanwhile: the fields in HIDDEN are gone from the building, and its class is one that knows (`classOf`).
-- Whoever reads or writes one of them, or an item of its ItemModule, has the building `leave` first: it is an ordinary conveyor
-- again, as it would be upstream at that moment. So nobody else has to know. After a while it comes back (`enter`, asked after an update of its own).
-- What is asked all the time, whether it takes an item, and what a save writes, is answered from here.
--
-- When a conveyor has its next step is what BeltRest.luau says, whose states these are, by the same rules: `MOVING` in the next tick, `EMPTY`,
-- `FREE` and `STILL` when their rest is over. `catch` is its catchUp. Those that wait for it are the places of other conveyors here
-- (TAIL, and WAITS three times), or in `followers` as for any building.
--
-- A flow belongs to a pass over the group (Idle.Idle), so it goes when its world does.
local Building: any = require("../../../entities/Building")
local BuildingComp: any = require("../../../entities/comp/BuildingComp")
local Conveyors = require("./BeltRest")
local Idle = require("../../../entities/Idle")
local ItemModule = require("../../modules/ItemModule")
local Num = require("../../../java/Num")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

local readu8, writeu8 = buffer.readu8, buffer.writeu8
local readu16, writeu16 = buffer.readu16, buffer.writeu16
local readi32, writei32 = buffer.readi32, buffer.writei32
local readf32, writef32 = buffer.readf32, buffer.writef32
local readf64, writef64 = buffer.readf64, buffer.writef64

local BeltFlow = {}

export type Flow = {
	data: buffer,
	-- By slot, from 1. The first of the buffer is for sums on their way.
	builds: { any },
	count: number,
	-- Slots of those that are gone.
	spare: { number },
	idle: any,
}

local STRIDE = 96
local STATE, LEN, HELD, ALIGNED, ROTATION, TURNS, FOLLOWED, MID = 0, 1, 2, 3, 4, 5, 6, 7
local NEXT, PLACE, SINCE, SPEED, MIN, HEAT, SLEPT = 8, 12, 16, 20, 24, 28, 32
local YS, XS, IDS = 36, 48, 60
local TAIL, TRUSTS = 68, 72
local WAITS = 80

-- STATE: not here, or one of BeltRest's and 1.
local OUT, MOVING, EMPTY, FREE, STILL = 0, 1, 2, 3, 4

local CAPACITY = 3
local KEPT = Idle.KEPT
local FOREVER, SOON = 1e9, 1e-9

local scratch = buffer.create(4)
local function f32(x: number): number
	writef32(scratch, 0, x)
	return readf32(scratch, 0)
end

local SPACE = f32(0.4)
local CLOG_SPEED = f32(1 / 60)
local CLOG_SPACE_TURN = f32(SPACE + f32(0.3))
local SIDE_SPACE = f32(0.7)
-- As in ConveyorBuild.updateTile.
local REACH = f32(1 - SPACE)
local ROUNDING, GAP = Conveyors.ROUNDING, Conveyors.GAP
local CLEAR = 1 - GAP
local LEAST = 2
local TIME_TO_SLEEP = BuildingComp.timeToSleep
-- So many ticks one stays away that somebody had leave.
local AWAY = 16

-- What isn't there meanwhile.
local HIDDEN = {
	belt = true,
	clogHeat = true,
	followers = true,
	held = true,
	ids = true,
	items = true,
	len = true,
	mid = true,
	minitem = true,
	sleepTime = true,
	tail = true,
	xs = true,
	ys = true,
}

--#region steps

-- Up to which pass one has had its turns, if it goes by this place.
local function upTo(idle: Idle.Idle, place: number): number
	local at = idle.at
	return if at ~= nil and place > at then idle.pass - 1 else idle.pass
end

-- What the updates of the passes up to this one do to one that rests (BeltRest.catchUp).
local function catch(data: buffer, at: number, deltas: { number }, to: number)
	local from = readi32(data, at + SINCE)
	if from >= to then
		return
	end
	writei32(data, at + SINCE, to)
	local state = readu8(data, at + STATE)
	if state == MOVING then
		return
	elseif state == EMPTY then
		local slept = readf32(data, at + SLEPT)
		for pass = from + 1, to do
			slept = f32(slept + deltas[pass % KEPT + 1])
		end
		writef32(data, at + SLEPT, slept)
		return
	end
	if state == FREE then
		local speed = readf32(data, at + SPEED)
		local len = readu8(data, at + LEN)
		local first, last = at + YS, at + YS + len * 4 - 4
		for pass = from + 1, to do
			local moved = f32(speed * f32(deltas[pass % KEPT + 1]))
			for y = first, last, 4 do
				writef32(data, y, readf32(data, y) + moved)
				local x = readf32(data, y + 12)
				if x ~= 0 then
					local slide = f32(moved * 2)
					writef32(data, y + 12, if x > slide then x - slide elseif x < -slide then x + slide else 0)
				end
			end
		end
		writef32(data, at + MIN, readf32(data, first))
		writeu8(
			data,
			at + MID,
			if len > 1 and readf32(data, first + 4) > 0.5
				then 0
				elseif len > 2 and readf32(data, first + 8) > 0.5 then 1
				else 0
		)
	end
	if readf32(data, at + MIN) < (if readu8(data, at + TURNS) == 1 then CLOG_SPACE_TURN else SPACE) then
		local heat = readf32(data, at + HEAT)
		for pass = from + 1, to do
			if heat == 1 then
				break
			end
			local step, left = f32(deltas[pass % KEPT + 1] * CLOG_SPEED), f32(1 - heat)
			heat = f32(heat + (if left > step then step elseif left < -step then -step else left))
		end
		writef32(data, at + HEAT, heat)
	else
		writef32(data, at + HEAT, 0)
	end
end

-- Has one take its next step in its next turn.
local function rouse(idle: Idle.Idle, data: buffer, at: number)
	local state = readu8(data, at + STATE)
	if state > MOVING then
		local place = readi32(data, at + PLACE)
		catch(data, at, idle.deltas, upTo(idle, place))
		writeu8(data, at + STATE, MOVING)
		idle.untils[place] = SOON
	end
end

local function rouseTail(idle: Idle.Idle, data: buffer, at: number)
	local tail = readi32(data, at + TAIL)
	if tail > 0 then
		writei32(data, at + TAIL, 0)
		rouse(idle, data, tail * STRIDE)
	end
end

-- Those that wait for it to change.
local function rouseWaiting(flow: Flow, data: buffer, at: number)
	for waits = at + WAITS, at + WAITS + 8, 4 do
		local who = readi32(data, waits)
		if who > 0 then
			writei32(data, waits, 0)
			rouse(flow.idle, data, who * STRIDE)
		end
	end
	if readu8(data, at + FOLLOWED) == 1 then
		writeu8(data, at + FOLLOWED, 0)
		local build = flow.builds[at // STRIDE]
		local list = rawget(build, "followers")
		-- so that whoever comes to wait has to say so
		rawset(build, "followers", nil)
		if list then
			Idle.wakeList(list)
		end
	end
end

-- Puts an item in, behind the first `index` ones. It has room.
local function insert(data: buffer, at: number, index: number, item: number, x: number, y: number)
	local len = readu8(data, at + LEN)
	for i = len, index + 1, -1 do
		local ys, ids = at + YS + i * 4, at + IDS + i * 2
		writef32(data, ys, readf32(data, ys - 4))
		writef32(data, ys + 12, readf32(data, ys + 8))
		writeu16(data, ids, readu16(data, ids - 2))
	end
	local ys = at + YS + index * 4
	writef32(data, ys, y)
	writef32(data, ys + 12, x)
	writeu16(data, at + IDS + index * 2, item)
	writeu8(data, at + LEN, len + 1)
end

-- Whether the item that was put in there has room, so that all of them go on.
local function fits(data: buffer, at: number, index: number): boolean
	local len, ys = readu8(data, at + LEN), at + YS + index * 4
	local y = readf32(data, ys)
	return len > 1
		and (index == 0 or y - readf32(data, ys - 4) >= GAP)
		and (index == len - 1 or readf32(data, ys + 4) - y >= GAP)
end

-- ConveyorBuild.acceptItem, from the side whose x this is (BEHIND is 0).
local function takes(idle: Idle.Idle, data: buffer, at: number, side: number): boolean
	if readu8(data, at + LEN) >= CAPACITY then
		return false
	elseif readu8(data, at + STATE) == FREE then
		catch(data, at, idle.deltas, upTo(idle, readi32(data, at + PLACE)))
	end
	local minitem = readf32(data, at + MIN)
	return minitem >= SPACE and (side == 0 or minitem > SIDE_SPACE)
end

-- ConveyorBuild.handleItem, from the conveyor here that has this slot, or 0 for any other building.
local function take(idle: Idle.Idle, data: buffer, at: number, side: number, item: number, source: number, x: number)
	local free = readu8(data, at + STATE) == FREE
	if free then
		catch(data, at, idle.deltas, upTo(idle, readi32(data, at + PLACE)))
	else
		rouse(idle, data, at)
		writef32(data, at + SLEPT, 0)
	end
	local index = 0
	if side == 0 then
		if source == 0 or readi32(data, at + TAIL) ~= source then
			rouseTail(idle, data, at)
		end
		insert(data, at, 0, item, x, 0)
	else
		index = readu8(data, at + MID)
		insert(data, at, index, item, x, 0.5)
	end
	if free and not fits(data, at, index) then
		rouse(idle, data, at)
	end
end

-- The next conveyor's slot, if it is here too, or 0.
local function nextOf(flow: Flow, data: buffer, at: number): number
	local next = readi32(data, at + NEXT)
	if next > 0 then
		if readu8(data, next * STRIDE + STATE) ~= OUT then
			return next
		end
	elseif next == 0 then
		-- a conveyor that never was here, as far as this one knows
		local build = flow.builds[at // STRIDE].nextc
		local slot = build.flowSlot
		if slot > 0 and build.flow == flow then
			writei32(data, at + NEXT, slot)
			return if readu8(data, slot * STRIDE + STATE) ~= OUT then slot else 0
		end
	end
	return 0
end

-- How many ticks it is FREE for after its step (BeltRest's free).
local function free(flow: Flow, data: buffer, at: number, len: number): number
	local ys = at + YS
	local first = readf32(data, ys)
	for i = 1, len - 1 do
		local y = readf32(data, ys + i * 4)
		if y - first < GAP then
			return 0
		end
		first = y
	end
	local speed = readf32(data, at + SPEED)
	local ticks = (1 - ROUNDING - first) / speed
	if ticks < LEAST or readu8(data, at + ALIGNED) == 0 then
		return ticks
	end
	local clear = (CLEAR - first) / speed
	local slot = nextOf(flow, data, at)
	if slot == 0 then
		return clear
	end
	local idle = flow.idle
	local next = slot * STRIDE
	writei32(data, next + TAIL, at // STRIDE)
	local count = readu8(data, next + LEN)
	if count == 0 then
		return ticks
	end
	local place = readi32(data, next + PLACE)
	if readu8(data, next + STATE) == FREE then
		catch(data, next, idle.deltas, upTo(idle, place))
	end
	local last = 1
	for i = 0, count - 1 do
		last = math.min(last, readf32(data, next + YS + i * 4))
	end
	if last >= GAP then
		return ticks
	elseif readu8(data, next + HELD) == 1 then
		return clear
	end
	local pace = readf32(data, next + SPEED)
	local room = CLEAR + last - first
	local spare = if place > readi32(data, at + PLACE) then Idle.spare() else 0
	if room <= spare * pace then
		return clear
	end
	if spare > 0 then
		local trusts = Time.delta + (if speed > pace then spare else room / pace)
		writef64(data, at + TRUSTS, trusts)
		idle.longest = math.min(idle.longest, trusts)
		room -= spare * pace
	end
	if speed > pace and room / (speed - pace) < (GAP - last) / pace then
		ticks = math.min(ticks, math.max(clear, room / (speed - pace)))
	end
	return ticks
end

-- Whether what it leads to refuses its first item, or holds it up, until something rouses it (BeltRest's waits).
local function waits(flow: Flow, data: buffer, at: number): boolean
	local slot = nextOf(flow, data, at)
	if slot > 0 then
		local next, own = slot * STRIDE, at // STRIDE
		if readu8(data, next + STATE) ~= STILL then
			return false
		end
		local spare = 0
		for place = next + WAITS, next + WAITS + 8, 4 do
			local who = readi32(data, place)
			if who == own then
				return true
			elseif who == 0 then
				spare = place
			end
		end
		if spare == 0 then
			return false
		end
		writei32(data, spare, own)
		return true
	end
	local build = flow.builds[at // STRIDE]
	local next = build.nextField
	if next == nil then
		return true
	elseif next.flowSlot ~= nil then
		if next.belt ~= Conveyors.STILL then
			return false
		end
		Idle.follow(next, build)
		return true
	elseif next.team ~= build.team then
		Idle.follow(next, build)
		return true
	end
	return Idle.watchAccept(next, build, build)
end

-- After a step, or as it comes in: when it has its next one (BeltRest.after).
local function settle(flow: Flow, data: buffer, at: number, len: number, still: boolean)
	local state, ticks = MOVING, 0
	writef64(data, at + TRUSTS, 0)
	if len == 0 then
		state, ticks = EMPTY, TIME_TO_SLEEP - readf32(data, at + SLEPT) - ROUNDING
	elseif still then
		state, ticks = STILL, if waits(flow, data, at) then FOREVER else 0
	else
		ticks = free(flow, data, at, len)
		if ticks >= LEAST then
			state = FREE
		end
	end
	writeu8(data, at + STATE, state)
	local idle = flow.idle
	idle.untils[readi32(data, at + PLACE)] = if ticks >= LEAST then idle.clock + ticks else SOON
end

--#endregion
--#region coming and going

local classes: { [any]: any } = {}
local leave: (build: any) -> ()

-- An ItemModule whose conveyor is here. `owner` is that one.
local Hidden: any = {}
Hidden.__index = function(module: any, key: any): any
	if key == "items" or key == "totalField" then
		leave(rawget(module, "owner"))
		return rawget(module, key)
	end
	return (ItemModule :: any)[key]
end
Hidden.__newindex = function(module: any, key: any, value: any)
	leave(rawget(module, "owner"))
	module[key] = value
end

-- A module's counts as the items here are.
local function count(data: buffer, at: number, held: { number }, amount: number): number
	local len = readu8(data, at + LEN)
	for ids = at + IDS, at + IDS + len * 2 - 2, 2 do
		local item = readu16(data, ids) + 1
		held[item] += amount
	end
	return len
end

-- Has the building's fields be what they are here.
local function show(build: any, data: buffer, at: number)
	local module, ids, xs, ys = build.itemsField, build.idsField, build.xsField, build.ysField
	setmetatable(build, build.flowClass)
	setmetatable(module, ItemModule)
	module.items, module.owner = module.itemsField, nil
	module.totalField = count(data, at, module.itemsField, 1)
	local all = Vars.content:items().items
	local len = readu8(data, at + LEN)
	for i = 1, CAPACITY do
		ys[i] = readf32(data, at + YS + i * 4 - 4)
		xs[i] = readf32(data, at + XS + i * 4 - 4)
		ids[i] = if i <= len then all[readu16(data, at + IDS + i * 2 - 2) + 1] else nil
	end
	build.items, build.ids, build.xs, build.ys, build.len = module, ids, xs, ys, len
	build.minitem, build.mid = readf32(data, at + MIN), readu8(data, at + MID)
	build.clogHeat, build.sleepTime = readf32(data, at + HEAT), readf32(data, at + SLEPT)
	build.belt, build.held, build.tail = Conveyors.MOVING, readu8(data, at + HELD) == 1, false
	if not rawget(build, "followers") then
		build.followers = false
	end
end

-- Has the fields of the building be here, and nowhere else.
local function hide(build: any, data: buffer, at: number)
	local module, ids, xs, ys, len = build.items, build.ids, build.xs, build.ys, build.len
	writeu8(data, at + LEN, len)
	for i = 1, CAPACITY do
		writef32(data, at + YS + i * 4 - 4, ys[i])
		writef32(data, at + XS + i * 4 - 4, xs[i])
		if i <= len then
			writeu16(data, at + IDS + i * 2 - 2, ids[i].id)
		end
	end
	writef32(data, at + MIN, build.minitem)
	writeu8(data, at + MID, build.mid)
	writef32(data, at + HEAT, build.clogHeat)
	writef32(data, at + SLEPT, build.sleepTime)
	writeu8(data, at + HELD, if build.held then 1 else 0)
	writeu8(data, at + FOLLOWED, if build.followers then 1 else 0)
	count(data, at, module.items, -1)
	module.itemsField, module.items, module.totalField, module.owner = module.items, nil, nil, build
	setmetatable(module, Hidden)
	build.itemsField, build.idsField, build.xsField, build.ysField = module, ids, xs, ys
	build.items, build.ids, build.xs, build.ys, build.len = nil, nil, nil, nil, nil
	build.minitem, build.mid, build.clogHeat, build.sleepTime = nil, nil, nil, nil
	build.belt, build.held, build.tail = nil, nil, nil
	if not build.followers then
		build.followers = nil
	end
	setmetatable(build, classes[build.flowClass])
end

-- Whether it is here.
function BeltFlow.within(build: any): boolean
	local flow = build.flow
	return flow and readu8(flow.data, build.flowSlot * STRIDE + STATE) ~= OUT
end

-- Has it be an ordinary conveyor again, as it is after the last turn it had, and awake.
leave = function(build: any)
	local flow: Flow = build.flow
	local data, at, idle = flow.data, build.flowSlot * STRIDE, flow.idle
	local place = readi32(data, at + PLACE)
	catch(data, at, idle.deltas, upTo(idle, place))
	local to = readi32(data, at + SINCE)
	writeu8(data, at + STATE, OUT)
	show(build, data, at)
	Idle.countBoost(idle, build, place, to)
	idle.since[place], idle.untils[place], idle.flows[place] = to, 0, false
	build.flowAway = idle.pass + AWAY
	-- they go by its fields from now on
	rouseTail(idle, data, at)
	for wait = at + WAITS, at + WAITS + 8, 4 do
		local who = readi32(data, wait)
		if who > 0 then
			writei32(data, wait, 0)
			rouse(idle, data, who * STRIDE)
		end
	end
end
BeltFlow.leave = leave

-- The side of a conveyor on which another that leads to it gives, as the x of the item there: 0 from behind, nil for one that it faces.
local function sideFrom(from: number, to: number): number?
	local turn = (from - to) % 4
	return if turn == 0 then 0 elseif turn == 3 then 1 elseif turn == 1 then -1 else nil
end

-- Its item `i`, from 0, to a building that isn't here. False if it isn't taken, and nil if this one left the group by that.
local function hand(flow: Flow, idle: Idle.Idle, at: number, i: number, x: number): boolean?
	local build = flow.builds[at // STRIDE]
	local next, item = build.nextField, Vars.content:items().items[readu16(flow.data, at + IDS + i * 2) + 1]
	local taken = false
	if next ~= nil and next.team == build.team and next:acceptItem(build, item) then
		next:handleItem(build, item)
		if readu8(flow.data, at + ALIGNED) == 1 then
			next.xs[next.lastInserted + 1] = x
		end
		taken = true
	end
	if readu8(flow.data, at + STATE) == OUT then
		-- Somebody asked it what it holds. It goes on with what it was left.
		local place = readi32(flow.data, at + PLACE)
		if build.index__build ~= place - 1 or not build.added then
			if taken then
				build.items:remove(item, build.len - i)
				build.len = math.min(i, build.len)
			end
			return nil
		end
		Idle.stirAll(build.items)
		hide(build, flow.data, at)
		writeu8(flow.data, at + STATE, MOVING)
		idle.flows[place] = at // STRIDE
	end
	return taken
end

-- An update of the one in this place, in its turn. False if it needs one of its own, as an ordinary conveyor.
function BeltFlow.step(idle: Idle.Idle, slot: number): boolean
	local flow: Flow = idle.flow
	local data, at = flow.data, slot * STRIDE
	local pass, delta = idle.pass, Time.delta
	catch(data, at, idle.deltas, pass - 1)
	local len = readu8(data, at + LEN)
	if len == 0 then
		local slept = f32(readf32(data, at + SLEPT) + delta)
		if slept >= TIME_TO_SLEEP or Idle.check ~= nil then
			leave(flow.builds[slot])
			return false
		end
		writei32(data, at + SINCE, pass)
		writef32(data, at + MIN, 1)
		writeu8(data, at + MID, 0)
		writef32(data, at + HEAT, 0)
		writeu8(data, at + HELD, 0)
		writef32(data, at + SLEPT, slept)
		rouseWaiting(flow, data, at)
		settle(flow, data, at, 0, false)
		return true
	elseif Idle.check ~= nil then
		leave(flow.builds[slot])
		return false
	end
	writei32(data, at + SINCE, pass)

	local speed = readf32(data, at + SPEED)
	local moved = f32(speed * f32(delta))
	local slide = f32(moved * 2)
	local aligned = readu8(data, at + ALIGNED) == 1
	local nextMax, next = 1, -1
	if aligned and f32(readf32(data, at + YS + len * 4 - 4) + moved) > REACH then
		local least
		next = nextOf(flow, data, at)
		if next > 0 then
			local there = next * STRIDE
			if readu8(data, there + STATE) == FREE then
				catch(data, there, idle.deltas, upTo(idle, readi32(data, there + PLACE)))
			end
			least = readf32(data, there + MIN)
		else
			local nextc = flow.builds[slot].nextc
			if nextc.belt == Conveyors.FREE then
				Idle.settled(nextc)
			end
			least = nextc.minitem
		end
		local over = f32(SPACE - least)
		if over > 0 then
			nextMax = f32(1 - over)
		end
	end

	local minitem, mid = 1, 0
	local still, last = moved > 0, readf32(data, at + YS)
	local minBefore, midBefore = readf32(data, at + MIN), readu8(data, at + MID)
	local ahead = 100
	for i = len - 1, 0, -1 do
		local ys = at + YS + i * 4
		local before = readf32(data, ys)
		local y = before
		local maxmove = f32(f32(ahead - SPACE) - y)
		if maxmove > 0 then
			y = f32(y + (if maxmove < moved then maxmove else moved))
		end
		if y > nextMax then
			y = nextMax
		end
		if y ~= before then
			writef32(data, ys, y)
			still = false
		end
		ahead = y
		if y > 0.5 and i > 0 then
			mid = i - 1
		end

		local x = readf32(data, ys + 12)
		if x ~= 0 then
			x = if x > slide then f32(x - slide) elseif x < -slide then f32(x + slide) else 0
			writef32(data, ys + 12, x)
			still = false
		end

		if y >= 1 then
			writef32(data, at + MIN, minitem)
			writeu8(data, at + MID, mid)
			local item = readu16(data, at + IDS + i * 2)
			if next < 0 then
				next = nextOf(flow, data, at)
			end
			local taken: boolean? = false
			if next > 0 then
				local there = next * STRIDE
				local side = sideFrom(readu8(data, at + ROTATION), readu8(data, there + ROTATION))
				if side ~= nil and takes(idle, data, there, side) then
					take(idle, data, there, side, item, slot, if aligned then x else side)
					taken = true
				end
			else
				taken = hand(flow, idle, at, i, x)
				if taken == nil then
					return true
				end
			end
			if taken then
				len = math.min(i, readu8(data, at + LEN))
				writeu8(data, at + LEN, len)
				-- the one behind it is the first now
				ahead = 100
				still = false
			end
		elseif y < minitem then
			minitem = y
		end
	end
	writef32(data, at + MIN, minitem)
	writeu8(data, at + MID, mid)
	if minitem ~= minBefore or mid ~= midBefore then
		still = false
	end

	if minitem < (if readu8(data, at + TURNS) == 1 then CLOG_SPACE_TURN else SPACE) then
		local heat = readf32(data, at + HEAT)
		if heat ~= 1 then
			local step, left = f32(delta * CLOG_SPEED), f32(1 - heat)
			writef32(data, at + HEAT, heat + (if left > step then step elseif left < -step then -step else left))
		end
	else
		writef32(data, at + HEAT, 0)
	end
	writef32(data, at + SLEPT, 0)

	local held = minitem < GAP and readf32(data, at + YS) < last + speed * delta - ROUNDING
	writeu8(data, at + HELD, if held then 1 else 0)
	if held then
		rouseTail(idle, data, at)
	end
	if not still then
		rouseWaiting(flow, data, at)
	end
	settle(flow, data, at, len, still)
	return true
end

-- Before a tick that is longer than those before it: those that can't bear it have their step. The longest that the others do.
function BeltFlow.lengthens(idle: Idle.Idle): number
	local flow: Flow = idle.flow
	local data, longest = flow.data, math.huge
	for at = STRIDE, flow.count * STRIDE, STRIDE do
		if readu8(data, at + STATE) ~= OUT then
			local trusts = readf64(data, at + TRUSTS)
			if trusts > 0 then
				if trusts < Time.delta then
					rouse(idle, data, at)
				else
					longest = math.min(longest, trusts)
				end
			end
		end
	end
	return longest
end

-- Has one that is here take its next step, as something changed that it waits for.
function BeltFlow.rouse(build: any)
	local flow: Flow = build.flow
	rouse(flow.idle, flow.data, build.flowSlot * STRIDE)
end

local function newFlow(idle: Idle.Idle): Flow
	return { data = buffer.create(STRIDE * 256), builds = {}, count = 0, spare = {}, idle = idle }
end

local function slotOf(flow: Flow, build: any): number
	if build.flow == flow then
		return build.flowSlot
	end
	local slot: number = table.remove(flow.spare) or 0
	if slot == 0 then
		slot = flow.count + 1
		flow.count = slot
		local size = buffer.len(flow.data)
		if (slot + 1) * STRIDE > size then
			local data = buffer.create(size * 2)
			buffer.copy(data, 0, flow.data)
			flow.data = data
		end
	end
	flow.builds[slot] = build
	build.flow, build.flowSlot = flow, slot
	return slot
end

-- One has left the group: its slot is another's from now on.
function BeltFlow.gone(build: any)
	local flow: Flow = build.flow
	if not flow then
		return
	end
	local data, slot = flow.data, build.flowSlot
	for _, other in build.proximity do
		if other.flow == flow then
			local next = other.flowSlot * STRIDE + NEXT
			if readi32(data, next) == slot then
				writei32(data, next, 0)
			end
		end
	end
	buffer.fill(data, slot * STRIDE, 0, STRIDE)
	flow.builds[slot] = nil :: any
	table.insert(flow.spare, slot)
	build.flow, build.flowSlot = false, 0
end

-- Whether a conveyor is one that only carries. Kept until its neighbors change.
local function suits(build: any): boolean
	local block = build.block
	if
		block.size ~= 1
		or block.hasConsumers
		or f32(block.speed) ~= block.speed
		or classes[getmetatable(build)] == nil
	then
		return false
	end
	for _, other in build.proximity do
		if other.possibleBlocks ~= nil then
			-- an unloader looks at the items of all that are beside it
			return false
		end
	end
	return true
end

-- After an update of its own, in its turn: whether it comes here. `still` says that the update changed nothing but clogHeat.
function BeltFlow.enter(build: any, still: boolean): boolean
	local idle = Idle.current()
	if
		build.timeScale ~= 1
		or build.len == 0
		or idle.pass < build.flowAway
		or not Vars.headless
		or Idle.check ~= nil
		or not build.enabled
		or build.items.watch
		or build.items.watchKinds
	then
		return false
	end
	local carries = build.flowSuits
	if carries == nil then
		carries = suits(build)
		build.flowSuits = carries
	end
	if not carries then
		return false
	end
	local flow: Flow = idle.flow
	if flow == nil then
		flow = newFlow(idle)
		idle.flow = flow
	end
	if build.tail then
		Conveyors.wakeTail(build)
	end
	local slot = slotOf(flow, build)
	local place = (idle.at or 0) :: number
	local data, at = flow.data, slot * STRIDE
	build.flowClass = getmetatable(build)
	hide(build, data, at)
	writeu8(data, at + STATE, MOVING)
	writeu8(data, at + ALIGNED, if build.aligned then 1 else 0)
	writeu8(data, at + ROTATION, build.rotation % 4)
	writeu8(data, at + TURNS, if build.blendbits == 1 then 1 else 0)
	writef32(data, at + SPEED, build.block.speed)
	writei32(data, at + PLACE, place)
	writei32(data, at + SINCE, idle.pass)
	writei32(data, at + TAIL, 0)
	local next = build.nextc
	writei32(data, at + NEXT, if next == nil then -1 elseif next.flow == flow then next.flowSlot else 0)
	idle.since[place], idle.boosts[place], idle.flows[place] = idle.pass, idle.pass, slot
	idle.draws[place], idle.forever[place] = false, false
	settle(flow, data, at, readu8(data, at + LEN), still)
	return true
end

--#endregion
--#region what is asked of those that are here

-- How near to the beginning its last item is, for a conveyor behind it that isn't here.
function BeltFlow.last(build: any): number
	local flow: Flow = build.flow
	local data, at = flow.data, build.flowSlot * STRIDE
	catch(data, at, flow.idle.deltas, upTo(flow.idle, readi32(data, at + PLACE)))
	return readf32(data, at + MIN)
end

-- Such a conveyor has just given it an item, and says how far that is off the middle.
function BeltFlow.align(build: any, x: number)
	writef32(build.flow.data, build.flowSlot * STRIDE + XS, x)
end

-- Whether it holds one up that waits for it to change.
function BeltFlow.stands(build: any): boolean
	return readu8(build.flow.data, build.flowSlot * STRIDE + STATE) == STILL
end

-- What ConveyorBuild's sideOf says.
local BEHIND, NEVER = 0, 2

local function acceptItem(self: any, source: any, sideOf: (any, any) -> number): boolean
	local flow: Flow = self.flow
	local data, at = flow.data, self.flowSlot * STRIDE
	if readu8(data, at + LEN) >= CAPACITY then
		return false
	end
	local idle = flow.idle
	if readu8(data, at + STATE) == FREE then
		catch(data, at, idle.deltas, upTo(idle, readi32(data, at + PLACE)))
	end
	local minitem = readf32(data, at + MIN)
	if minitem < SPACE then
		return false
	end
	local side = if self.giver == source then self.side else sideOf(self, source)
	return side == BEHIND or (side ~= NEVER and minitem > SIDE_SPACE)
end

local function handleItem(self: any, source: any, item: any)
	local flow: Flow = self.flow
	local data, at = flow.data, self.flowSlot * STRIDE
	if readu8(data, at + LEN) >= CAPACITY then
		return
	end
	local side = if self.giver == source then self.side else NEVER
	if side == NEVER then
		leave(self)
		self:handleItem(source, item)
		return
	end
	take(flow.idle, data, at, side, item.id, 0, side)
end

-- For whoever rests while it is refused (Conveyor.watched).
local function watched(build: any, _source: any, who: any): boolean
	local state = readu8(build.flow.data, build.flowSlot * STRIDE + STATE)
	if state == MOVING or state == FREE then
		return false
	end
	Idle.follow(build, who)
	return true
end

-- What a save has of its items comes first, and then where they are.
local function writeBase(self: any, write: any)
	local data, at = self.flow.data, self.flowSlot * STRIDE
	local module = self.itemsField
	setmetatable(module, ItemModule)
	module.items, module.totalField = module.itemsField, count(data, at, module.itemsField, 1)
	rawset(self, "items", module)
	self.flowClass.writeBase(self, write)
	rawset(self, "items", nil)
	count(data, at, module.itemsField, -1)
	module.items, module.totalField = nil, nil
	setmetatable(module, Hidden)
end

local function write(self: any, out: any)
	local flow: Flow = self.flow
	local data, at = flow.data, self.flowSlot * STRIDE
	catch(data, at, flow.idle.deltas, upTo(flow.idle, readi32(data, at + PLACE)))
	Building.write(self, out)
	local len = readu8(data, at + LEN)
	out:i(len)
	for i = 0, len - 1 do
		out:s(readu16(data, at + IDS + i * 2))
		out:b(Num.int8(Num.toInt(f32(readf32(data, at + XS + i * 4) * 127))))
		out:b(Num.int8(Num.toInt(f32(f32(readf32(data, at + YS + i * 4) * 255) - 128))))
	end
end

-- Has the conveyors of this class come here. What it writes must be ConveyorBuild's, and what it accepts too, or, with `only`, that
-- from what faces it and from conveyors.
function BeltFlow.join(class: any, sideOf: (any, any) -> number, only: ((source: any) -> boolean)?)
	local own: { [any]: any } = { handleItem = handleItem, write = write, writeBase = writeBase }
	own.acceptItem = function(self: any, source: any): boolean
		return acceptItem(self, source, sideOf) and (only == nil or self.side == BEHIND or only(source))
	end
	local here = {}
	-- those that look for a method by the class (Idle's speaker)
	here.acceptItem, here.getMaximumAccepted = own.acceptItem, class.getMaximumAccepted
	here.__index = function(self: any, key: any): any
		local method = own[key]
		if method ~= nil then
			return method
		elseif HIDDEN[key] then
			leave(self)
			return self[key]
		end
		return class[key]
	end
	here.__newindex = function(self: any, key: any, value: any)
		if key == "followers" and value then
			-- somebody waits for it, as Idle.follow has it
			writeu8(self.flow.data, self.flowSlot * STRIDE + FOLLOWED, 1)
		elseif HIDDEN[key] and value ~= nil and key ~= "followers" then
			leave(self)
		end
		rawset(self, key, value)
	end
	classes[class] = setmetatable(here, class)
	Idle.accepting(here, watched)
end

--#endregion

Idle.flowing(BeltFlow)
Conveyors.flowing(BeltFlow)

return BeltFlow
