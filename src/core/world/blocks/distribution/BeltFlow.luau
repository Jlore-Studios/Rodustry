--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Conveyors that work, all in a few lists. A base has thousands of them, each a table of some hundred fields with five more under
-- it, all over the memory, and what an update of one costs is mostly to fetch and to call those. A conveyor that only carries has
-- its items here instead, each thing it holds in a list of its own at the place `slot`, and its updates are done on those (`step`), with
-- none of its tables touched. When an item goes on to another conveyor that is here too, neither is that one's. The sums are those of
-- ConveyorBuild.updateTile, in the same turns, and each float is rounded as there: its three places are a vector, whose sums are Java's of
-- floats.
--
-- Who is here has no items of its own meanwhile: the fields in HIDDEN are gone from the building, and its class is one that knows (`join`).
-- Whoever reads or writes one of them, or an item of its ItemModule, has the building `leave` first: it is an ordinary conveyor
-- again, as it would be upstream at that moment. So nobody else has to know. After a while it comes back (`enter`, asked after an update of its own).
-- What is asked all the time, whether it takes an item, what a save writes, and what a client draws and hears of it, is answered from here.
--
-- When a conveyor has its next step is what BeltRest.luau says, whose states these are, by the same rules: MOVING in the next tick, EMPTY,
-- FREE and STILL when their rest is over. `catch` is its catchUp. Those that wait for it are the slots of other conveyors here
-- (`tails`, `waits`), or in `followers` as for any building.
--
-- A flow belongs to a pass over the group (Idle.Idle), so it goes when its world does.
local Building: any = require("../../../entities/Building")
local ByteArrayOutputStream = require("../../../java/ByteArrayOutputStream")
local BuildingComp: any = require("../../../entities/comp/BuildingComp")
local BeltRest = require("./BeltRest")
local Idle = require("../../../entities/Idle")
local ItemModule = require("../../modules/ItemModule")
local Mathf: any = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

local roomIn = ByteArrayOutputStream.room

local BeltFlow = {}

-- What all of one block's speed and one time scale, `speed` in all, do in a tick of `delta`: how far they go, as a number and for each of the
-- three, and how far to the side.
type Pace = {
	base: number,
	scale: number,
	speed: number,
	delta: number,
	moved: number,
	by: vector,
	slide: number,
}

-- By slot, from 1, but for the last three.
export type Flow = {
	builds: { any },
	states: { number },
	-- Its place in the group, and the last pass that it had.
	places: { number },
	since: { number },
	-- How many items it has, and of the three how far they are along it, how far to the side, and what they are (by id, or -1 for
	-- a place that never had one).
	lens: { number },
	ys: { vector },
	xs: { vector },
	ids: { vector },
	-- minitem, mid and sleepTime of ConveyorBuild.
	mins: { number },
	mids: { number },
	slept: { number },
	-- clogHeat was `heats` after the pass `heated`, and has risen in each since. It is 0 if that is -1.
	heats: { number },
	heated: { number },
	-- What stays as it is while it is here: its pace, which way it goes, whose it is, whether the next one goes the same way, and from how near on
	-- its last item clogs it.
	paces: { Pace },
	turns: { number },
	teams: { any },
	aligned: { boolean },
	-- Of one with a boost, the clock's time up to which that lasts at least. Before then its timeScaleDuration needn't be looked at. Otherwise
	-- math.huge.
	ends: { number },
	clogs: { number },
	-- The next conveyor's slot, 0 if that has none so far, or -1 if there is none.
	nexts: { number },
	-- BeltRest's: whether the last item was held up, who relies on it, or 0, and the longest tick that it bears, or 0.
	held: { boolean },
	tails: { number },
	trusts: { number },
	-- Who waits for it to change: up to three slots, 0 for none, and whether others do.
	waits: { vector },
	followed: { boolean },
	-- Whether its last step was a plain one, after which it is MOVING: then `run` can be the next.
	plain: { boolean },
	-- Whether others wait until it has room again (`openers` of the building): 0, or from where they give, OPENS and what follows it.
	opens: { number },
	-- Whether its ItemModule goes on counting, since an unloader beside it goes by that.
	counted: { boolean },

	-- The slot of one that is in the middle of its step, whose heat isn't yet what this pass makes of it, or 0.
	busy: number,
	bySpeed: { [number]: { [number]: Pace } },
	-- The items by their ids, and the pass in which they were looked up.
	kinds: { any },
	kindsAt: number,
	-- Slots of those that are gone.
	spare: { number },
	idle: any,
}

-- Not here, or one of BeltRest's and 1.
local OUT, MOVING, EMPTY, FREE, STILL = 0, 1, 2, 3, 4

-- Who waits for room gives from behind, or from the side only, which needs more.
local OPENS, OPENS_WIDE = 1, 2

local CAPACITY = 3
local KEPT = Idle.KEPT
local FOREVER, SOON = 1e9, 1e-9
local ZERO = vector.zero

local function f32(x: number): number
	return vector.create(x, 0).x
end

local SPACE = f32(0.4)
local CLOG_SPEED = f32(1 / 60)
local CLOG_SPACE_TURN = f32(SPACE + f32(0.3))
local SIDE_SPACE = f32(0.7)
-- As in ConveyorBuild.updateTile.
local REACH = f32(1 - SPACE)
local ROUNDING, GAP = BeltRest.ROUNDING, BeltRest.GAP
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

local function measure(pace: Pace, delta: number)
	local moved = f32(pace.base * f32(delta * pace.scale))
	pace.delta, pace.moved, pace.by, pace.slide = delta, moved, vector.create(moved, moved, moved), f32(moved * 2)
end

local function paceOf(flow: Flow, base: number, scale: number): Pace
	local scales = flow.bySpeed[base]
	if scales == nil then
		scales = {}
		flow.bySpeed[base] = scales
	end
	local pace = scales[scale]
	if pace == nil then
		pace = { base = base, scale = scale, speed = base * scale, delta = -1, moved = 0, by = ZERO, slide = 0 }
		scales[scale] = pace
	end
	return pace
end

-- Counts what is left of its boost up to this pass, as BuildingComp.update does.
local function age(flow: Flow, slot: number, to: number)
	local build, idle, place = flow.builds[slot], flow.idle, flow.places[slot]
	if idle.live ~= nil and not idle.live[place] then
		idle.boosts[place] = to
		return
	end
	Idle.countBoost(idle, build, place, to)
	if build.timeScale ~= 1 and build.timeScaleDuration <= 0 then
		build.timeScale = 1
	end
end

-- After that, in its turn: goes by what is left.
local function scale(flow: Flow, slot: number)
	local build = flow.builds[slot]
	flow.paces[slot] = paceOf(flow, build.block.speed, build.timeScale)
	-- half a tick before is early enough for any rounding
	flow.ends[slot] = if build.timeScale == 1 then math.huge else flow.idle.clock + build.timeScaleDuration - 0.5
end

-- An item's way to the middle in one tick.
local function slid(x: number, slide: number): number
	return if x > slide then f32(x - slide) elseif x < -slide then f32(x + slide) else 0
end

-- Whether the last item clogs it after the pass `last`, and did since the one after `from`.
local function clog(flow: Flow, slot: number, minitem: number, from: number)
	if minitem >= flow.clogs[slot] then
		flow.heated[slot] = -1
	elseif flow.heated[slot] < 0 then
		flow.heats[slot], flow.heated[slot] = 0, from
	end
end

-- A pass over `len` items of which none reaches the end, as updateTile has it: none comes nearer to the one before it than SPACE, nor
-- beyond nextMax.
local function advance(ys: vector, len: number, moved: number, nextMax: number): vector
	local y1, y2, y3 = ys.x, ys.y, ys.z
	local ahead = 0
	if len == 3 then
		y3 = f32(y3 + moved)
		if y3 > nextMax then
			y3 = nextMax
		end
		ahead = y3
	end
	if len > 1 then
		local most = if len == 2 then moved else f32(f32(ahead - SPACE) - y2)
		if most > 0 then
			y2 = f32(y2 + (if most < moved then most else moved))
		end
		if y2 > nextMax then
			y2 = nextMax
		end
		ahead = y2
	end
	local most = if len == 1 then moved else f32(f32(ahead - SPACE) - y1)
	if most > 0 then
		y1 = f32(y1 + (if most < moved then most else moved))
	end
	return vector.create(if y1 > nextMax then nextMax else y1, y2, y3)
end

-- Its clogHeat after this pass, up to which it is kept from now on.
local function heatTo(flow: Flow, slot: number, to: number): number
	local from = flow.heated[slot]
	if from < 0 then
		return 0
	end
	local deltas, heat = flow.idle.deltas, flow.heats[slot]
	for pass = from + 1, to do
		if heat == 1 then
			break
		end
		local step, left = f32(deltas[pass % KEPT + 1] * CLOG_SPEED), f32(1 - heat)
		heat = f32(heat + (if left > step then step elseif left < -step then -step else left))
	end
	flow.heats[slot], flow.heated[slot] = heat, math.max(from, to)
	return heat
end

-- What the updates of the passes up to this one do to one that rests (BeltRest.catchUp).
local function catch(flow: Flow, slot: number, to: number)
	local from = flow.since[slot]
	if from >= to then
		return
	end
	flow.since[slot] = to
	local live = flow.idle.live
	if live ~= nil and not live[flow.places[slot]] then
		-- its time stands still, as in Idle's settle
		if flow.heated[slot] >= 0 then
			heatTo(flow, slot, from)
			flow.heated[slot] = to
		end
		return
	end
	local state = flow.states[slot]
	if state == FREE then
		local pace, deltas = flow.paces[slot], flow.idle.deltas
		local ys, xs = flow.ys[slot], flow.xs[slot]
		for pass = from + 1, to do
			local delta = deltas[pass % KEPT + 1]
			if pace.delta ~= delta then
				measure(pace, delta)
			end
			ys += pace.by
			if xs ~= ZERO then
				local slide = pace.slide
				xs = vector.create(slid(xs.x, slide), slid(xs.y, slide), slid(xs.z, slide))
			end
		end
		-- what is behind the last of them stays as it was, for whoever reads it
		local len = flow.lens[slot]
		if len == 1 then
			local was, beside = flow.ys[slot], flow.xs[slot]
			ys, xs = vector.create(ys.x, was.y, was.z), vector.create(xs.x, beside.y, beside.z)
		elseif len == 2 then
			ys, xs = vector.create(ys.x, ys.y, flow.ys[slot].z), vector.create(xs.x, xs.y, flow.xs[slot].z)
		end
		flow.ys[slot], flow.xs[slot] = ys, xs
		local minitem = ys.x
		flow.mins[slot] = minitem
		flow.mids[slot] = if len > 1 and ys.y > 0.5 then 0 elseif len > 2 and ys.z > 0.5 then 1 else 0
		clog(flow, slot, minitem, from)
	elseif state == EMPTY then
		local slept, deltas = flow.slept[slot], flow.idle.deltas
		for pass = from + 1, to do
			slept = f32(slept + deltas[pass % KEPT + 1])
		end
		flow.slept[slot] = slept
	end
end

-- Has one take its next step in its next turn. One that left may rest on, as an ordinary conveyor.
local function rouse(flow: Flow, slot: number)
	local state = flow.states[slot]
	if state == OUT then
		local build = flow.builds[slot]
		if build then
			Idle.wake(build)
		end
	elseif state > MOVING then
		local idle, place = flow.idle, flow.places[slot]
		catch(flow, slot, upTo(idle, place))
		flow.states[slot] = MOVING
		idle.untils[place] = SOON
	end
end

local function rouseTail(flow: Flow, slot: number)
	local tail = flow.tails[slot]
	if tail > 0 then
		flow.tails[slot] = 0
		rouse(flow, tail)
	end
end

-- Those that wait for it to change.
local function rouseWaiting(flow: Flow, slot: number)
	local waits = flow.waits[slot]
	if waits ~= ZERO then
		flow.waits[slot] = ZERO
		for _, who in { waits.x, waits.y, waits.z } do
			if who > 0 then
				rouse(flow, who)
			end
		end
	end
	if flow.followed[slot] then
		flow.followed[slot] = false
		local build = flow.builds[slot]
		local list = rawget(build, "followers")
		-- so that whoever comes to wait has to say so
		rawset(build, "followers", nil)
		if list then
			Idle.wakeList(list)
		end
	end
end

-- For how many ticks at least it takes nothing from those that wait for room.
local function opensIn(flow: Flow, slot: number, minitem: number): number
	local most = if flow.opens[slot] == OPENS then SPACE else SIDE_SPACE
	return (most - ROUNDING - minitem) / flow.paces[slot].speed
end

-- After a step: tells those that wait for room if there is some.
local function open(flow: Flow, slot: number, len: number, minitem: number)
	local opens = flow.opens[slot]
	if len < CAPACITY and (if opens == OPENS then minitem >= SPACE else minitem > SIDE_SPACE) then
		flow.opens[slot] = 0
		local build = flow.builds[slot]
		local list = build.openers
		build.openers = false
		Idle.wakeList(list)
	end
end

-- A list of `len` with one more (addInt). `at` is `mid` at most, which is 0 or 1. What is behind the last stays there, as upstream.
local function put(at: number, into: vector, value: number, len: number): vector
	return if at == 1
		then vector.create(into.x, value, into.y)
		else vector.create(value, into.x, if len < 2 then into.z else into.y)
end

-- Whether it takes an item from the side whose x this is, or from behind with 0 (ConveyorBuild.acceptItem).
local function takes(flow: Flow, slot: number, side: number): boolean
	if flow.lens[slot] >= CAPACITY then
		return false
	elseif flow.states[slot] == FREE then
		catch(flow, slot, upTo(flow.idle, flow.places[slot]))
	end
	local minitem = flow.mins[slot]
	return minitem >= SPACE and (side == 0 or minitem > SIDE_SPACE)
end

-- ConveyorBuild.handleItem, from the conveyor here that has the slot `source`, or 0 for any other building.
local function take(flow: Flow, slot: number, side: number, item: number, source: number, x: number)
	local free = flow.states[slot] == FREE
	if free then
		catch(flow, slot, upTo(flow.idle, flow.places[slot]))
	else
		rouse(flow, slot)
		flow.slept[slot] = 0
	end
	if x ~= 0 then
		flow.plain[slot] = false
	end
	local at, y = 0, 0
	if side == 0 then
		if flow.tails[slot] ~= source then
			rouseTail(flow, slot)
		end
	else
		at, y = flow.mids[slot], 0.5
	end
	local len = flow.lens[slot]
	local ys = put(at, flow.ys[slot], y, len)
	flow.ys[slot], flow.xs[slot], flow.ids[slot] =
		ys, put(at, flow.xs[slot], x, len), put(at, flow.ids[slot], item, len)
	len += 1
	flow.lens[slot] = len
	if flow.counted[slot] then
		flow.builds[slot].items:addAt(item, 1)
	end
	-- Whether it has room, so that all of them go on.
	if free and (len == 1 or ys.y - ys.x < GAP or (len == 3 and ys.z - ys.y < GAP)) then
		rouse(flow, slot)
	end
end

-- The next conveyor's slot, if it is here too, or 0.
local function nextOf(flow: Flow, slot: number): number
	local next = flow.nexts[slot]
	if next > 0 then
		return if flow.states[next] ~= OUT then next else 0
	elseif next == 0 then
		-- a conveyor that never was here, as far as this one knows
		local build = flow.builds[slot].nextc
		if build.flow == flow then
			next = build.flowSlot
			flow.nexts[slot] = next
			return if flow.states[next] ~= OUT then next else 0
		end
	end
	return 0
end

-- How many ticks it is FREE for after its step (BeltRest's free).
local function free(flow: Flow, slot: number, len: number): number
	local ys = flow.ys[slot]
	local first = ys.x
	if len > 1 then
		if ys.y - first < GAP or (len > 2 and ys.z - ys.y < GAP) then
			return 0
		end
		first = if len > 2 then ys.z else ys.y
	end
	local speed = flow.paces[slot].speed
	local ticks = (1 - ROUNDING - first) / speed
	if ticks < LEAST or not flow.aligned[slot] then
		return ticks
	end
	local next = nextOf(flow, slot)
	local clear = (CLEAR - first) / speed
	if next == 0 then
		return clear
	end
	flow.tails[next] = slot
	local count = flow.lens[next]
	if count == 0 then
		return ticks
	end
	local idle, place = flow.idle, flow.places[next]
	if flow.states[next] == FREE then
		catch(flow, next, upTo(idle, place))
	end
	local there = flow.ys[next]
	local last = math.min(there.x, if count > 1 then there.y else 1, if count > 2 then there.z else 1)
	if last >= GAP then
		return ticks
	elseif flow.held[next] or (idle.live ~= nil and not idle.live[place]) then
		-- its last item doesn't go on
		return clear
	end
	-- a boost may end
	local pace = flow.paces[next].base
	local room = CLEAR + last - first
	local spare = if place > flow.places[slot] then Idle.spare() else 0
	if room <= spare * pace then
		return clear
	end
	if spare > 0 then
		local trusts = Time.delta + (if speed > pace then spare else room / pace)
		flow.trusts[slot] = trusts
		idle.longest = math.min(idle.longest, trusts)
		room -= spare * pace
	end
	if speed > pace and room / (speed - pace) < (GAP - last) / pace then
		ticks = math.min(ticks, math.max(clear, room / (speed - pace)))
	end
	return ticks
end

-- Whether what it leads to refuses its first item, or holds it up, until something rouses it (BeltRest's waits).
local function waitsFor(flow: Flow, slot: number): boolean
	local there = nextOf(flow, slot)
	if there > 0 then
		if flow.states[there] ~= STILL then
			return false
		end
		local waits = flow.waits[there]
		local x, y, z = waits.x, waits.y, waits.z
		if x == slot or y == slot or z == slot then
			return true
		elseif x == 0 then
			flow.waits[there] = vector.create(slot, y, z)
		elseif y == 0 then
			flow.waits[there] = vector.create(x, slot, z)
		elseif z == 0 then
			flow.waits[there] = vector.create(x, y, slot)
		else
			return false
		end
		return true
	end
	local build = flow.builds[slot]
	local next = build.nextField
	if next == nil then
		return true
	elseif next.flowSlot ~= nil then
		if next.belt ~= BeltRest.STILL then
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
local function settle(flow: Flow, slot: number, len: number, still: boolean)
	flow.plain[slot] = false
	local state, ticks = MOVING, 0
	flow.trusts[slot] = 0
	if len == 0 and flow.ends[slot] < math.huge then
		-- with a boost it doesn't fall asleep, as its next step has it
		ticks = 0
	elseif len == 0 then
		state, ticks = EMPTY, TIME_TO_SLEEP - flow.slept[slot] - ROUNDING
	elseif still then
		state, ticks = STILL, if waitsFor(flow, slot) then FOREVER else 0
	else
		ticks = free(flow, slot, len)
		if ticks >= LEAST and len < CAPACITY and flow.opens[slot] > 0 then
			ticks = math.min(ticks, opensIn(flow, slot, flow.mins[slot]))
		end
		ticks = math.min(ticks, flow.ends[slot] - flow.idle.clock)
		if ticks >= LEAST then
			state = FREE
		end
	end
	flow.states[slot] = state
	local idle = flow.idle
	idle.untils[flow.places[slot]] = if ticks >= LEAST then idle.clock + ticks else SOON
end

--#endregion
--#region coming and going

local classes: { [any]: any } = {}
local leave: (build: any) -> ()

-- An ItemModule whose conveyor is here. `owner` is that one.
local Hidden: any = setmetatable({}, ItemModule)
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

-- Adds to a module's counts for each item here. How many there are.
local function count(flow: Flow, slot: number, held: { number }, amount: number): number
	local len, ids = flow.lens[slot], flow.ids[slot]
	if len > 0 then
		held[ids.x + 1] += amount
	end
	if len > 1 then
		held[ids.y + 1] += amount
	end
	if len > 2 then
		held[ids.z + 1] += amount
	end
	return len
end

-- What the renderer asks of each building in sight, in every frame. Who is here has no fields under its class's name but asks a function, so on a
-- client it has these itself meanwhile.
local ASKED = { "draw", "inFogTo", "damaged", "visibleFlagsHi" }
local answersOf: { [any]: { [string]: any } } = {}

-- Has the building's fields be what they are here.
local function show(flow: Flow, slot: number, build: any)
	local ids, xs, ys = build.idsAway, build.xsAway, build.ysAway
	local answers = rawget(build, "flowAnswers")
	if answers then
		for key, answer in answers do
			if rawget(build, key) == answer then
				build[key] = nil
			end
		end
		build.flowAnswers = false
	end
	setmetatable(build, build.flowClass)
	if not flow.counted[slot] then
		local module = build.itemsAway
		setmetatable(module, ItemModule)
		module.items, module.owner = module.itemsAway, nil
		module.totalField = count(flow, slot, module.itemsAway, 1)
		build.items = module
	end
	local all = Vars.content:items().items
	local len, y, x, id = flow.lens[slot], flow.ys[slot], flow.xs[slot], flow.ids[slot]
	ys[1], ys[2], ys[3] = y.x, y.y, y.z
	xs[1], xs[2], xs[3] = x.x, x.y, x.z
	ids[1], ids[2], ids[3] = all[id.x + 1], all[id.y + 1], all[id.z + 1]
	local heat = heatTo(flow, slot, flow.since[slot] - (if flow.busy == slot then 1 else 0))
	build.ids, build.xs, build.ys, build.len = ids, xs, ys, len
	build.minitem, build.mid, build.clogHeat, build.sleepTime = flow.mins[slot], flow.mids[slot], heat, flow.slept[slot]
	build.belt, build.held, build.tail = BeltRest.MOVING, flow.held[slot], false
	if not rawget(build, "followers") then
		build.followers = false
	end
end

-- Has the fields of the building be here, and nowhere else.
local function hide(flow: Flow, slot: number, build: any)
	local ids, xs, ys, len = build.ids, build.xs, build.ys, build.len
	flow.lens[slot] = len
	flow.ys[slot], flow.xs[slot] = vector.create(ys[1], ys[2], ys[3]), vector.create(xs[1], xs[2], xs[3])
	flow.ids[slot] = vector.create(
		if ids[1] == nil then -1 else ids[1].id,
		if ids[2] == nil then -1 else ids[2].id,
		if ids[3] == nil then -1 else ids[3].id
	)
	flow.mins[slot], flow.mids[slot], flow.slept[slot] = build.minitem, build.mid, build.sleepTime
	flow.heats[slot] = build.clogHeat
	-- in the middle of its step minitem isn't worked out yet, and its heat is still that of the last one
	flow.heated[slot] = if build.clogHeat > 0 or build.minitem < flow.clogs[slot]
		then flow.since[slot] - (if flow.busy == slot then 1 else 0)
		else -1
	flow.held[slot], flow.followed[slot] = build.held, build.followers ~= false
	if not flow.counted[slot] then
		local module = build.items
		count(flow, slot, module.items, -1)
		module.itemsAway, module.items, module.totalField, module.owner = module.items, nil, nil, build
		setmetatable(module, Hidden)
		build.itemsAway, build.items = module, nil
	end
	build.idsAway, build.xsAway, build.ysAway = ids, xs, ys
	build.ids, build.xs, build.ys, build.len = nil, nil, nil, nil
	build.minitem, build.mid, build.clogHeat, build.sleepTime = nil, nil, nil, nil
	build.belt, build.held, build.tail = nil, nil, nil
	if not build.followers then
		build.followers = nil
	end
	local class = classes[build.flowClass]
	if not Vars.headless then
		local answers = answersOf[class]
		if answers == nil then
			answers = {}
			for _, key in ASKED do
				answers[key] = class.__index(build, key)
			end
			answersOf[class] = answers
		end
		for key, answer in answers do
			if rawget(build, key) == nil then
				build[key] = answer
			end
		end
		build.flowAnswers = answers
	end
	setmetatable(build, class)
end

-- Whether it is here.
function BeltFlow.within(build: any): boolean
	local flow = build.flow
	return flow and flow.states[build.flowSlot] ~= OUT
end

-- Has it be an ordinary conveyor again, as it is after the last turn it had. If it rests, it rests on, and whoever waits for it does.
leave = function(build: any)
	local flow: Flow, slot = build.flow, build.flowSlot
	local idle, place = flow.idle, flow.places[slot]
	catch(flow, slot, upTo(idle, place))
	local to, state = flow.since[slot], flow.states[slot]
	flow.states[slot] = OUT
	show(flow, slot, build)
	age(flow, slot, to)
	idle.since[place], idle.flows[place] = to, false
	build.flowAway = idle.pass + AWAY
	if state == MOVING then
		idle.untils[place] = 0
	else
		-- as Idle.rest has it
		idle.owns[place], idle.paces[place], idle.sure[place] = idle.untils[place], 0, false
		build.belt = state - EMPTY + BeltRest.EMPTY
		build.trusts = flow.trusts[slot] > 0 and flow.trusts[slot]
		idle.forever[place] = idle.untils[place] > idle.clock + FOREVER / 2
	end

	-- they go by its fields from now on
	local tail, waits = flow.tails[slot], flow.waits[slot]
	flow.tails[slot], flow.waits[slot], flow.followed[slot] = 0, ZERO, false
	if tail > 0 then
		build.tail = flow.builds[tail]
	end
	if waits ~= ZERO then
		for _, who in { waits.x, waits.y, waits.z } do
			if who > 0 and flow.builds[who] then
				Idle.follow(build, flow.builds[who])
			end
		end
	end
	if flow.opens[slot] > 0 then
		local list = build.openers
		flow.opens[slot], build.openers = 0, false
		if state == STILL then
			for _, who in list do
				Idle.follow(build, who)
			end
		else
			Idle.wakeList(list)
		end
	end
end
BeltFlow.leave = leave

-- The side of a conveyor on which another that leads to it gives, as the x of the item there: 0 from behind, nil for one that it faces.
local function sideFrom(from: number, to: number): number?
	local turn = (from - to) % 4
	return if turn == 0 then 0 elseif turn == 3 then 1 elseif turn == 1 then -1 else nil
end

-- Its item `at`, from 0, to a building that isn't here. False if it isn't taken, and nil if this one left the group by that.
local function hand(flow: Flow, slot: number, at: number, id: number, x: number): boolean?
	local build = flow.builds[slot]
	local next, item = build.nextField, Vars.content:items().items[id + 1]
	local taken = false
	flow.busy = slot
	if next ~= nil and next.team == build.team and next:acceptItem(build, item) then
		next:handleItem(build, item)
		if flow.aligned[slot] then
			next.xs[next.lastInserted + 1] = x
		end
		taken = true
	end
	if flow.states[slot] == OUT then
		-- Somebody asked it what it holds. It goes on with what it was left.
		local place = flow.places[slot]
		if build.index__build ~= place - 1 or not build.added then
			flow.busy = 0
			if taken then
				build.items:remove(item, build.len - at)
				build.len = math.min(at, build.len)
			end
			return nil
		end
		Idle.stirAll(build.items)
		hide(flow, slot, build)
		flow.states[slot] = MOVING
		flow.idle.flows[place] = slot
	end
	flow.busy = 0
	return taken
end

-- Has one leave at the beginning of its turn, so that it has an update of its own in that.
local function quit(flow: Flow, slot: number)
	local build = flow.builds[slot]
	flow.idle.at = flow.places[slot] - 1
	leave(build)
	if build.len == 0 then
		-- if it falls asleep it stays that
		build.belt = BeltRest.EMPTY
	end
end

-- A step of one whose items follow each other so closely that it can't rest, and of which none reaches the end now: most steps are such. False
-- if it is another, and nothing is done.
local function run(flow: Flow, slot: number, pass: number, delta: number): boolean
	local pace, ys, len = flow.paces[slot], flow.ys[slot], flow.lens[slot]
	if pace.delta ~= delta then
		measure(pace, delta)
	end
	local moved = pace.moved
	local reached, nextMax = f32((if len == 1 then ys.x elseif len == 2 then ys.y else ys.z) + moved), 1
	if reached > REACH and flow.aligned[slot] then
		local next = flow.nexts[slot]
		if next <= 0 then
			return false
		end
		local state = flow.states[next]
		if state == OUT then
			return false
		elseif state == FREE then
			catch(flow, next, upTo(flow.idle, flow.places[next]))
		end
		local least = flow.mins[next]
		if least < SPACE then
			nextMax = f32(1 - f32(SPACE - least))
		end
	end
	if reached >= 1 and nextMax == 1 then
		return false
	end
	local after = advance(ys, len, moved, nextMax)
	if after == ys then
		return false
	end
	local minitem = after.x
	flow.since[slot] = pass
	flow.ys[slot], flow.mins[slot] = after, minitem
	flow.mids[slot] = if len > 1 and after.y > 0.5 then 0 elseif len > 2 and after.z > 0.5 then 1 else 0
	clog(flow, slot, minitem, pass - 1)
	local held = minitem < GAP and minitem < ys.x + pace.base * delta - ROUNDING
	flow.held[slot] = held
	if held and flow.tails[slot] > 0 then
		rouseTail(flow, slot)
	end
	return true
end

-- An update of the one in this place, in its turn. False if it needs one of its own, as an ordinary conveyor.
function BeltFlow.step(idle: Idle.Idle, slot: number): boolean
	local flow: Flow = idle.flow
	local pass, delta = idle.pass, Time.delta
	if flow.plain[slot] and run(flow, slot, pass, delta) then
		return true
	end
	catch(flow, slot, pass - 1)
	flow.states[slot] = MOVING
	local len = flow.lens[slot]
	-- a boost ends an empty one's rest, and each is an ordinary conveyor while they are checked
	if if len == 0 then flow.ends[slot] < math.huge else Idle.check ~= nil then
		quit(flow, slot)
		return false
	elseif len == 0 then
		local slept = f32(flow.slept[slot] + delta)
		if slept >= TIME_TO_SLEEP or Idle.check ~= nil then
			quit(flow, slot)
			return false
		end
		flow.since[slot] = pass
		flow.mins[slot], flow.mids[slot], flow.slept[slot] = 1, 0, slept
		flow.heated[slot], flow.held[slot] = -1, false
		rouseWaiting(flow, slot)
		if flow.opens[slot] > 0 then
			open(flow, slot, 0, 1)
		end
		settle(flow, slot, 0, false)
		return true
	end
	flow.since[slot] = pass
	if flow.ends[slot] <= idle.clock then
		age(flow, slot, pass)
		scale(flow, slot)
	end

	local pace, aligned = flow.paces[slot], flow.aligned[slot]
	if pace.delta ~= delta then
		measure(pace, delta)
	end
	-- others of this speed may be made up for meanwhile, in ticks of another length
	local moved, slide = pace.moved, pace.slide
	local ys, xs = flow.ys[slot], flow.xs[slot]
	local first = if len == 1 then ys.x elseif len == 2 then ys.y else ys.z
	local nextMax, next = 1, -1
	if aligned and f32(first + moved) > REACH then
		local least
		next = nextOf(flow, slot)
		if next > 0 then
			if flow.states[next] == FREE then
				catch(flow, next, upTo(idle, flow.places[next]))
			end
			least = flow.mins[next]
		else
			local nextc = flow.builds[slot].nextc
			if nextc.belt == BeltRest.FREE then
				Idle.settled(nextc)
			end
			least = nextc.minitem
		end
		if least < SPACE then
			nextMax = f32(1 - f32(SPACE - least))
		end
	end

	local minitem, mid = 1, 0
	local last = ys.x
	local still = moved > 0
	local minBefore, midBefore = flow.mins[slot], flow.mids[slot]
	local slides = xs ~= ZERO
	local ahead = 100
	for i = len, 1, -1 do
		local before = if i == 1 then ys.x elseif i == 2 then ys.y else ys.z
		local y = before
		if ahead == 100 then
			y = f32(y + moved)
		else
			local maxmove = f32(f32(ahead - SPACE) - y)
			if maxmove > 0 then
				y = f32(y + (if maxmove < moved then maxmove else moved))
			end
		end
		if y > nextMax then
			y = nextMax
		end
		if y ~= before then
			ys = if i == 1
				then vector.create(y, ys.y, ys.z)
				elseif i == 2 then vector.create(ys.x, y, ys.z)
				else vector.create(ys.x, ys.y, y)
			still = false
		end
		ahead = y
		if y > 0.5 and i > 1 then
			mid = i - 2
		end

		local x = 0
		if slides then
			x = if i == 1 then xs.x elseif i == 2 then xs.y else xs.z
			if x ~= 0 then
				x = slid(x, slide)
				xs = if i == 1
					then vector.create(x, xs.y, xs.z)
					elseif i == 2 then vector.create(xs.x, x, xs.z)
					else vector.create(xs.x, xs.y, x)
				still = false
			end
		end

		if y >= 1 then
			local ids = flow.ids[slot]
			local item = if i == 1 then ids.x elseif i == 2 then ids.y else ids.z
			if next < 0 then
				next = nextOf(flow, slot)
			end
			local taken: boolean? = false
			if next > 0 then
				local side = sideFrom(flow.turns[slot], flow.turns[next])
				if side ~= nil and flow.teams[next] == flow.teams[slot] and takes(flow, next, side) then
					take(flow, next, side, item, slot, if aligned then x else side)
					taken = true
				end
			else
				-- whoever asks sees it as it is now
				flow.ys[slot], flow.xs[slot], flow.mins[slot], flow.mids[slot] = ys, xs, minitem, mid
				taken = hand(flow, slot, i - 1, item, x)
				if taken == nil then
					return true
				end
				ys, xs = flow.ys[slot], flow.xs[slot]
				slides = xs ~= ZERO
			end
			if taken then
				if flow.counted[slot] then
					flow.builds[slot].items:remove(Vars.content:items().items[item + 1], flow.lens[slot] - i + 1)
				end
				len = math.min(i - 1, flow.lens[slot])
				flow.lens[slot] = len
				-- the one behind it is the first now
				ahead = 100
				still = false
			end
		elseif y < minitem then
			minitem = y
		end
	end
	flow.ys[slot], flow.xs[slot], flow.mins[slot], flow.mids[slot] = ys, xs, minitem, mid
	if minitem ~= minBefore or mid ~= midBefore then
		still = false
	end
	clog(flow, slot, minitem, pass - 1)
	flow.slept[slot] = 0

	local held = minitem < GAP and ys.x < last + pace.base * delta - ROUNDING
	flow.held[slot] = held
	if held then
		rouseTail(flow, slot)
	end
	if not still then
		rouseWaiting(flow, slot)
	end
	if flow.opens[slot] > 0 then
		open(flow, slot, len, minitem)
	end
	settle(flow, slot, len, still)
	flow.plain[slot] = not still
		and flow.states[slot] == MOVING
		and len > 0
		and flow.opens[slot] == 0
		and flow.ends[slot] == math.huge
		and xs == ZERO
		-- one given from the side in the same tick as one from behind is before that in the list, and not on the way
		and minitem == ys.x
	return true
end

-- Before a tick that is longer than those before it: those that can't bear it have their step. The longest that the others do.
function BeltFlow.lengthens(idle: Idle.Idle): number
	local flow: Flow = idle.flow
	local longest = math.huge
	for slot, trusts in flow.trusts do
		if trusts > 0 and flow.states[slot] ~= OUT then
			if trusts < Time.delta then
				rouse(flow, slot)
			else
				longest = math.min(longest, trusts)
			end
		end
	end
	return longest
end

-- A conveyor stands still from now on (Idle.lower), here or not: whoever relies on it to go on has its next step.
function BeltFlow.stood(build: any)
	if BeltFlow.within(build) then
		rouseTail(build.flow, build.flowSlot)
	else
		BeltRest.wakeTail(build)
	end
end

-- Has one that is here take its next step, as something changed that it waits for.
function BeltFlow.rouse(build: any)
	rouse(build.flow, build.flowSlot)
end

-- The same as Idle.settled, but for what whoever reads it has made up for. It stays here.
function BeltFlow.settled(build: any)
	local flow: Flow, slot = build.flow, build.flowSlot
	age(flow, slot, upTo(flow.idle, flow.places[slot]))
end

-- For the net under a wake that somebody forgot (Idle's tidy): has one take its next step, or leave if it isn't what it was as it came.
function BeltFlow.tidy(build: any)
	local flow: Flow, slot = build.flow, build.flowSlot
	local pace, block, next = flow.paces[slot], build.block, build.nextc
	if
		build.enabled
		and build.efficiency == 1
		and block.speed == pace.base
		and not block.hasConsumers
		and build.team == flow.teams[slot]
		and build.rotation % 4 == flow.turns[slot]
		and build.aligned == flow.aligned[slot]
		and (if next == nil then flow.nexts[slot] == -1 else flow.nexts[slot] == 0 or next.flowSlot == flow.nexts[slot])
	then
		age(flow, slot, upTo(flow.idle, flow.places[slot]))
		rouse(flow, slot)
	else
		leave(build)
		build.flowAway = 0
	end
end

-- One is about to have a greater time scale, and is settled.
function BeltFlow.faster(build: any, faster: number)
	local flow: Flow, slot = build.flow, build.flowSlot
	if flow.states[slot] == EMPTY then
		-- it counts no ticks until it sleeps while it is faster, and begins again after that: its next update sees to it
		leave(build)
		Idle.wake(build)
		return
	end
	if flow.states[slot] == FREE then
		rouse(flow, slot)
	end
	-- how long it lasts is looked at in its next step
	flow.plain[slot] = false
	flow.paces[slot], flow.ends[slot] = paceOf(flow, build.block.speed, faster), 0
end

local function newFlow(idle: Idle.Idle): Flow
	return {
		builds = {},
		states = {},
		places = {},
		since = {},
		lens = {},
		ys = {},
		xs = {},
		ids = {},
		mins = {},
		mids = {},
		slept = {},
		heats = {},
		heated = {},
		paces = {},
		turns = {},
		teams = {},
		aligned = {},
		ends = {},
		clogs = {},
		nexts = {},
		held = {},
		tails = {},
		trusts = {},
		waits = {},
		followed = {},
		plain = {},
		opens = {},
		counted = {},
		busy = 0,
		bySpeed = {},
		kinds = {},
		kindsAt = -1,
		spare = {},
		idle = idle,
	}
end

local function slotOf(flow: Flow, build: any): number
	if build.flow == flow then
		return build.flowSlot
	end
	local slot: number = table.remove(flow.spare) or #flow.states + 1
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
	local slot = build.flowSlot
	-- not only its proximity: one that is derelict by now has nobody there, and is still the next one of who is behind it
	for side = 0, 3 do
		local other = build:nearby(side)
		if other ~= nil and other.flow == flow and flow.nexts[other.flowSlot] == slot then
			flow.nexts[other.flowSlot] = 0
		end
	end
	flow.builds[slot] = false
	table.insert(flow.spare, slot)
	build.flow, build.flowSlot = false, 0
end

-- Whether a conveyor is one that only carries, or does so beside an unloader. Kept until its neighbors change.
local NO, YES, COUNTED = 0, 1, 2
local function suits(build: any): number
	local block = build.block
	if
		block.size ~= 1
		or block.hasConsumers
		or f32(block.speed) ~= block.speed
		or classes[getmetatable(build)] == nil
		-- a method of this one alone, which is to be asked
		or rawget(build, "handleItem") ~= nil
		or rawget(build, "acceptItem") ~= nil
	then
		return NO
	end
	for _, other in build.proximity do
		if other.possibleBlocks ~= nil then
			-- an unloader looks at the items of all that are beside it
			return COUNTED
		end
	end
	return YES
end

-- After an update of its own, in its turn: whether it comes here. `still` says that the update changed nothing but clogHeat.
function BeltFlow.enter(build: any, still: boolean): boolean
	local idle = Idle.current()
	if
		build.timeScale < 1
		or build.len == 0
		or idle.pass < build.flowAway
		or Idle.check ~= nil
		or not build.enabled
	then
		return false
	end
	local carries = build.flowSuits
	if carries == nil then
		carries = suits(build)
		build.flowSuits = carries
	end
	if carries == NO or (carries == YES and (build.items.watch or build.items.watchKinds)) then
		return false
	end
	local flow: Flow = idle.flow
	if flow == nil then
		flow = newFlow(idle)
		idle.flow, idle.step = flow, BeltFlow.step
	end
	local tail = build.tail
	if tail and not (tail.flow == flow and BeltFlow.within(tail)) then
		BeltRest.wakeTail(build)
		tail = false
	end
	local slot, place = slotOf(flow, build), (idle.at or 0) :: number
	local next = build.nextc
	build.flowClass = getmetatable(build)
	flow.states[slot], flow.places[slot], flow.since[slot] = MOVING, place, idle.pass
	flow.turns[slot], flow.teams[slot], flow.aligned[slot] = build.rotation % 4, build.team, build.aligned
	scale(flow, slot)
	flow.clogs[slot] = if build.blendbits == 1 then CLOG_SPACE_TURN else SPACE
	flow.nexts[slot] = if next == nil then -1 elseif next.flow == flow then next.flowSlot else 0
	flow.tails[slot], flow.waits[slot], flow.opens[slot] = if tail then tail.flowSlot else 0, ZERO, 0
	flow.counted[slot] = carries == COUNTED
	hide(flow, slot, build)
	idle.since[place], idle.boosts[place], idle.flows[place] = idle.pass, idle.pass, slot
	idle.draws[place], idle.forever[place] = false, false
	settle(flow, slot, flow.lens[slot], still)
	return true
end

--#endregion
--#region what is asked of those that are here

-- How near to the beginning its last item is, for a conveyor behind it that isn't here.
function BeltFlow.last(build: any): number
	local flow: Flow, slot = build.flow, build.flowSlot
	catch(flow, slot, upTo(flow.idle, flow.places[slot]))
	return flow.mins[slot]
end

-- Such a conveyor has just given it an item, and says how far that is off the middle.
function BeltFlow.align(build: any, x: number)
	local flow: Flow, slot = build.flow, build.flowSlot
	local was = flow.xs[slot]
	flow.xs[slot] = vector.create(x, was.y, was.z)
	if x ~= 0 then
		flow.plain[slot] = false
	end
end

-- Whether it holds one up that waits for it to change.
function BeltFlow.stands(build: any): boolean
	return build.flow.states[build.flowSlot] == STILL
end

-- What ConveyorBuild's sideOf says.
local BEHIND, NEVER = 0, 2

local function acceptItem(self: any, source: any, sideOf: (any, any) -> number): boolean
	local flow: Flow, slot = self.flow, self.flowSlot
	if flow.lens[slot] >= CAPACITY then
		return false
	end
	if flow.states[slot] == FREE then
		catch(flow, slot, upTo(flow.idle, flow.places[slot]))
	end
	local minitem = flow.mins[slot]
	if minitem < SPACE then
		return false
	end
	local side = if self.giver == source then self.side else sideOf(self, source)
	return side == BEHIND or (side ~= NEVER and minitem > SIDE_SPACE)
end

local function handleItem(self: any, source: any, item: any)
	local flow: Flow, slot = self.flow, self.flowSlot
	if flow.lens[slot] >= CAPACITY then
		return
	end
	local side = if self.giver == source then self.side else NEVER
	if side == NEVER then
		leave(self)
		self:handleItem(source, item)
		return
	end
	-- no slot is less than 0, so whoever relies on its last item is told
	take(flow, slot, side, item.id, -1, side)
end

-- For whoever rests while it is refused: has it woken in the turn that leaves room for what it gives, or as this one leaves.
local function watched(build: any, source: any, who: any, sideOf: (any, any) -> number): boolean
	local flow: Flow, slot = build.flow, build.flowSlot
	local side = if build.giver == source then build.side else sideOf(build, source)
	local opens = if side == BEHIND then OPENS else OPENS_WIDE
	local was = flow.opens[slot]
	if was == 0 or opens < was then
		flow.opens[slot], flow.plain[slot] = opens, false
		if flow.states[slot] == FREE and flow.lens[slot] < CAPACITY then
			local idle, place = flow.idle, flow.places[slot]
			local to = upTo(idle, place)
			catch(flow, slot, to)
			-- the clock as it was in the last turn that it had
			local clock = if to == idle.pass then idle.clock else idle.clock - Time.delta
			idle.untils[place] =
				math.max(SOON, math.min(idle.untils[place], clock + opensIn(flow, slot, flow.mins[slot])))
		end
	end
	local list = build.openers
	if not list then
		build.openers = { who }
	elseif table.find(list, who) == nil then
		table.insert(list, who)
	end
	return true
end

-- What a save has of its items comes first, and then where they are.
local function writeBase(self: any, write: any)
	local flow: Flow, slot, module = self.flow, self.flowSlot, self.itemsAway
	if flow.counted[slot] then
		self.flowClass.writeBase(self, write)
		return
	end
	setmetatable(module, ItemModule)
	module.items, module.totalField = module.itemsAway, count(flow, slot, module.itemsAway, 1)
	rawset(self, "items", module)
	self.flowClass.writeBase(self, write)
	rawset(self, "items", nil)
	count(flow, slot, module.itemsAway, -1)
	module.items, module.totalField = nil, nil
	setmetatable(module, Hidden)
end

local function write(self: any, out: any)
	local flow: Flow, slot = self.flow, self.flowSlot
	catch(flow, slot, upTo(flow.idle, flow.places[slot]))
	Building.write(self, out)
	local len, ys, xs, ids = flow.lens[slot], flow.ys[slot], flow.xs[slot], flow.ids[slot]
	out:i(len)
	for i = 1, len do
		local id, x, y = ids.x, xs.x, ys.x
		if i == 2 then
			id, x, y = ids.y, xs.y, ys.y
		elseif i == 3 then
			id, x, y = ids.z, xs.z, ys.z
		end
		out:s(id)
		out:b(Num.int8(Num.toInt(f32(x * 127))))
		out:b(Num.int8(Num.toInt(f32(f32(y * 255) - 128))))
	end
end

-- The items by their ids, looked up once in a pass.
local function kindsOf(flow: Flow): { any }
	local pass = flow.idle.pass
	if flow.kindsAt ~= pass then
		flow.kinds, flow.kindsAt = Vars.content:items().items, pass
	end
	return flow.kinds
end

-- BuildingComp.writeAllTo of one that is here and has nothing but what most have: what writeBase and write above write, at once.
local function writeTo(self: any, out: any): boolean
	local flow: Flow, slot, module = self.flow, self.flowSlot, rawget(self, "itemsAway")
	if
		flow.counted[slot]
		or module == nil
		or self.timeScale ~= 1
		or rawget(self, "lastDisabler") ~= nil
		or rawget(self, "power") ~= nil
		or rawget(self, "liquids") ~= nil
		or self.efficiency ~= 1
		or self.flowClass.writeBase ~= BuildingComp.writeBase
	then
		return false
	end
	catch(flow, slot, upTo(flow.idle, flow.places[slot]))
	local at = roomIn(out, 10)
	local buf, health = out.buf, self.health
	buffer.writeu8(buf, at, self.flowClass.version(self))
	-- as writeFloat, which has one NaN
	buffer.writef32(buf, at + 1, health)
	buffer.writeu32(
		buf,
		at + 1,
		if health == health then bit32.byteswap(buffer.readu32(buf, at + 1)) else bit32.byteswap(0x7fc00000)
	)
	-- Its rotation with 0x80, its team, writeBase's version, and whether it is enabled. Then what modules it has: items.
	buffer.writeu32(
		buf,
		at + 5,
		self.rotation % 128 + 128 + self.team.id * 256 + (if self.enabled then 16973824 else 196608)
	)
	buffer.writeu8(buf, at + 9, 9)
	local away = module.itemsAway
	count(flow, slot, away, 1)
	ItemModule.writeItems(away, out)
	count(flow, slot, away, -1)
	local optional = self.optionalEfficiency
	local len, ys, xs, ids = flow.lens[slot], flow.ys[slot], flow.xs[slot], flow.ids[slot]
	at = roomIn(out, 6 + 4 * len)
	buf = out.buf
	buffer.writeu16(buf, at, 255 + Num.toInt(f32(Mathf.clamp(optional) * 255)) * 256)
	-- an int
	buffer.writeu32(buf, at + 2, len * 16777216)
	for i = 1, len do
		local id, x, y = ids.x, xs.x, ys.x
		if i == 2 then
			id, x, y = ids.y, xs.y, ys.y
		elseif i == 3 then
			id, x, y = ids.z, xs.z, ys.z
		end
		-- a short and two bytes
		buffer.writeu32(
			buf,
			at + 2 + 4 * i,
			id // 256
				+ id % 256 * 256
				+ Num.toInt(f32(x * 127)) % 256 * 65536
				+ Num.toInt(f32(f32(y * 255) - 128)) % 256 * 16777216
		)
	end
	return true
end

-- Has the conveyors of this class come here. What it writes must be ConveyorBuild's, and what it accepts too, or, with `only`, that
-- from what faces it and from conveyors. It is drawn by drawHeld.
function BeltFlow.join(class: any, sideOf: (any, any) -> number, only: ((source: any) -> boolean)?)
	local own: { [any]: any } = { handleItem = handleItem, write = write, writeBase = writeBase }
	own.acceptItem = function(self: any, source: any): boolean
		return acceptItem(self, source, sideOf) and (only == nil or self.side == BEHIND or only(source))
	end
	function own.draw(self: any)
		local flow: Flow, slot = self.flow, self.flowSlot
		local to = upTo(flow.idle, flow.places[slot])
		if flow.since[slot] < to then
			catch(flow, slot, to)
		end
		if self.timeScale ~= 1 then
			age(flow, slot, to)
		end
		local kinds, id = kindsOf(flow), flow.ids[slot]
		class.drawHeld(
			self,
			if flow.heated[slot] < 0 then 0 else heatTo(flow, slot, flow.since[slot]),
			flow.lens[slot],
			flow.xs[slot],
			flow.ys[slot],
			kinds[id.x + 1],
			kinds[id.y + 1],
			kinds[id.z + 1]
		)
	end
	function own.shouldAmbientSound(self: any): boolean
		local flow: Flow, slot = self.flow, self.flowSlot
		catch(flow, slot, upTo(flow.idle, flow.places[slot]))
		return heatTo(flow, slot, flow.since[slot]) <= 0.5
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
			self.flow.followed[self.flowSlot] = true
		elseif HIDDEN[key] and value ~= nil and key ~= "followers" then
			leave(self)
		end
		rawset(self, key, value)
	end
	classes[class] = setmetatable(here, class)
	BuildingComp.writers[here] = writeTo
	Idle.accepting(here, function(build: any, source: any, who: any): boolean
		return watched(build, source, who, sideOf)
	end)
end

--#endregion

Idle.flowing(BeltFlow)
BeltRest.flowing(BeltFlow)

return BeltFlow
