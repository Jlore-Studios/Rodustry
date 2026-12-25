--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Unloaders whose updates are done from a list, as LiquidFlow.luau does them for those that pass a liquid on: most of a large base's move
-- something in each update, for ever, or were just woken and look once more. An update of one asks each neighbor several times for the same
-- item: who has it, who takes it, how full it is, and all of that again as it is moved. Here one pass over the neighbors answers it all, and
-- to Idle such an unloader rests meanwhile.
--
-- What a neighbor can ever give and take holds until the neighbors change, which wakes the unloader, and is kept in its ContainerStat (`note`).
-- How much it holds is read each time. So items that come and go wake nobody: one that rested since it found none goes on with the list it had
-- (Idle's `resumes`). Only a storage that joins a core or leaves it does, and who is behind a gate.
--
-- The steps are UnloaderBuild's, in its order: isPossibleItem for each item, the stats, the comparator, unloadAccumulate.
local BuildingComp: any = require("../../../entities/comp/BuildingComp")
local Idle = require("../../../entities/Idle")
local Integer = require("../../../java/Integer")
local Vars = require("../../../Vars")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local MAX = Integer.MAX_VALUE

local UnloadFlow = {}

-- A list, as LiquidFlow's. BUILD and STILL are where Idle looks for them. What is where:
local STEP, SPEED, TIMER, ENDS, SCALE = 1, 2, 3, 4, 5
-- The ContainerStats of its neighbors in the order of the last move, and how many there are.
local SIDES, SIZE = 6, 7
local BUILD, STILL = 9, 10
-- The slots of the items to look for, in order, and where among them the next search begins. sortItem's alone, if there is one.
local SLOTS, AT, SORT = 11, 12, 13
-- Fields of the building: rotations, foundNone, dumpingFrom and dumpingTo.
local ROTATIONS, NONE, FROM, TO = 14, 15, 16, 17
local ITEMS = 18
-- From here on what each neighbor holds that can give: its ItemModule's `items`. Four, and nothing in place of those that there aren't.
local GIVERS = 19
local MANY = 4

-- How a neighbor takes an item: never, up to `most` of each, up to what getMaximumAccepted says, or as acceptItem says.
local NEVER, ROOM, MOST, ASKS = 0, 1, 2, 3

-- Has the stats of an unloader's neighbors say what holds until those change. `filter` and `most` are BuildingComp.itemsWanted's.
function UnloadFlow.note(stat: any, gives: boolean, asks: boolean, filter: any, most: any)
	local other = stat.building
	stat.items = other.items or false
	stat.gives, stat.asks = gives and stat.items ~= false, asks
	stat.filter, stat.most = filter or false, most
	stat.takes = if not stat.notStorage or filter == nil
		then NEVER
		elseif not most then ASKS
		elseif most == true then MOST
		else ROOM
	-- for its load factor
	stat.room = if other.getMaximumAccepted == BuildingComp.getMaximumAccepted
		then f32(other.block.itemCapacity)
		else false
	stat.simply = other.handleItem == BuildingComp.handleItem
	stat.plainly = other.removeStack == BuildingComp.removeStack
end

-- Whether it takes one more of the item. A stat's `takes` isn't NEVER.
local function accepts(build: any, side: any, item: any, slot: number): boolean
	local filter, takes = side.filter, side.takes
	if filter and not filter[slot] then
		return false
	elseif takes == ROOM then
		return side.held[slot] < side.most
	elseif takes == MOST then
		return side.held[slot] < side.building:getMaximumAccepted(item)
	end
	return side.building:acceptItem(build, item)
end

local function loadFactor(side: any, item: any, slot: number): number
	local held = side.held
	if not held then
		return 0
	end
	local room = side.room or f32(side.building:getMaximumAccepted(item))
	return if room == 0 then 0 else f32(held[slot] / room)
end

-- One more or one less of an item, whose module nobody waits for, or only for a kind that it still has. Otherwise false.
local function count(module: any, held: { number }, slot: number, amount: number): boolean
	if module.watch or module.flow ~= nil then
		return false
	end
	local before = held[slot]
	local after = before + amount
	if module.watchKinds and (before == 0 or after == 0) then
		return false
	end
	held[slot] = after
	module.totalField += amount
	return true
end

-- An update of the building in its turn (EntityGroup.update). Whether it was done, or nothing at all is and it needs one of its own. Second,
-- whether there was nothing to move.
local function unload(idle: any, flow: { any }, delta: number): (boolean, boolean)
	local build = flow[BUILD]
	if idle.clock >= flow[ENDS] then
		return false, false
	end
	local speed, timer = flow[SPEED], f32(flow[TIMER] + f32(delta * flow[SCALE]))
	flow[NONE] = false
	if timer < speed then
		flow[TIMER] = timer
		return true, false
	end

	local sides: { any }, size, slots: { number } = flow[SIDES], flow[SIZE], flow[SLOTS]
	-- none, if all that is beside it is a gate that leads nowhere
	local at, last = flow[AT], #slots
	local items: { any } = flow[ITEMS]
	local item: any, slot = nil, 0
	-- the first that takes it, by its place, and the only one that has it, if that isn't asked
	local taker, sole = 0, false
	local a: { number }, b: { number }, c: { number }, d: { number } =
		flow[GIVERS], flow[GIVERS + 1], flow[GIVERS + 2], flow[GIVERS + 3]
	for _ = 1, last do
		slot = slots[at]
		at = if at == last then 1 else at + 1
		local first, second = a[slot] > 0, b[slot] > 0
		local third, fourth = c[slot] > 0, d[slot] > 0
		if not (first or second or third or fourth) then
			continue
		end
		local one = if first
			then not (second or third or fourth)
			elseif second then not (third or fourth)
			else not (third and fourth)
		local what = items[slot]
		for i = 1, size do
			local side = sides[i]
			if side.takes ~= NEVER then
				if one and side.gives and side.held[slot] > 0 then
					sole = true
				elseif accepts(build, side, what, slot) then
					item, taker = what, i
					break
				end
			end
		end
		if item ~= nil then
			break
		end
		sole = false
	end

	if item == nil then
		-- what upstream's last question leaves
		local sort = flow[SORT]
		slot = if sort then sort.id + 1 else flow[ROTATIONS] % #items + 1
		for i = 1, size do
			local side = sides[i]
			side.canUnload = side.gives and side.held[slot] > 0
			side.canLoad = side.takes ~= NEVER and accepts(build, side, items[slot], slot)
		end
		flow[TIMER], flow[NONE] = speed, true
		return true, true
	end
	flow[ROTATIONS] = slot - 1
	if not flow[SORT] then
		flow[AT] = at
	end

	-- the stats, each put in its place among those before it (comparator)
	for i = 1, size do
		local side = sides[i]
		local gives = side.gives and side.held[slot] > 0
		-- those before the taker have refused
		local takes = i == taker
			or (side.takes ~= NEVER and (i > taker or (sole and gives)) and accepts(build, side, item, slot))
		side.canUnload, side.canLoad = gives, takes
		-- upstream's order: storages last, then who only gives, then who gives or doesn't take
		local rank = if side.notStorage then 0 else 3
		if gives then
			rank += if takes then 1 else 2
		elseif not takes then
			rank += 1
		end
		local room, held, load = side.room, side.held, 0
		if room and held then
			load = if room == 0 then 0 else f32(held[slot] / room)
		elseif held then
			load = loadFactor(side, item, slot)
		end
		local used = (side.lastUsed + 1) % MAX
		side.rank, side.loadFactor, side.lastUsed = rank, load, used
		local to = i
		while to > 1 do
			local other = sides[to - 1]
			local above = other.rank
			if above == rank then
				local full = other.loadFactor
				if full < load or (full == load and other.lastUsed >= used) then
					break
				end
			elseif above < rank then
				break
			end
			sides[to] = other
			to -= 1
		end
		if to ~= i then
			sides[to] = side
		end
	end

	-- unloadAccumulate
	local moved = false
	repeat
		local to: any, from: any = nil, nil
		for i = 1, size do
			local side = sides[i]
			if side.canLoad and (not moved or accepts(build, side, item, slot)) then
				to = side
				break
			end
		end
		for i = size, 1, -1 do
			local side = sides[i]
			if side.canUnload and (not moved or side.held[slot] > 0) then
				from = side
				break
			end
		end
		flow[FROM], flow[TO] = from or false, to or false
		if from == nil or to == nil then
			break
		end
		if moved then
			from.loadFactor, to.loadFactor = loadFactor(from, item, slot), loadFactor(to, item, slot)
		end
		if from.loadFactor == to.loadFactor and from.canLoad then
			break
		end
		-- first, since what it moves may wake this one, which settles it
		timer = f32(timer - speed)
		flow[TIMER] = timer
		from.lastUsed, to.lastUsed, moved = 0, 0, true
		if not (to.simply and count(to.items, to.held, slot, 1)) then
			to.building:handleItem(build, item)
		end
		local giver = from.building
		if not from.plainly or giver.sleepTime ~= 0 or giver.sleeping or not count(from.items, from.held, slot, -1) then
			giver:removeStack(item, 1)
		end
	until timer < speed or build.pours ~= flow

	if not moved then
		flow[TIMER] = speed
	elseif timer >= speed and build.pours ~= flow then
		-- it was woken on the way, and goes on as itself
		build:unloadAccumulate(item, true)
	end
	return true, false
end

-- Those of the slots that anybody can ever take, where a gate stands beside it: that one takes what those behind it do, for as long as nobody
-- tells who follows it.
local function through(build: any, slots: { number }): { number }
	local stats, gates, gate = build.possibleBlocks, 0, nil :: any
	for i = 1, stats.size do
		local side = stats.items[i]
		if side.takes == ASKS and side.building.passes ~= nil then
			gates += 1
			gate = side.building
			Idle.follow(gate, build)
			side.filter = gate:passes(build)
		end
	end
	if gates == 0 then
		return slots
	end
	local near = build.near
	local known = near.through
	if known ~= nil and gates == 1 and known[1] == gate.near then
		return known[2]
	end
	local open: { number } = {}
	for _, slot in slots do
		for i = 1, stats.size do
			local side = stats.items[i]
			if side.takes ~= NEVER and (not side.filter or side.filter[slot]) then
				table.insert(open, slot)
				break
			end
		end
	end
	near.through = { gate.near, open }
	return open
end

-- What nobody holds.
local none: { number } = {}

-- The Flow of one after an update of its own, or nil if it needs an update of its own: `slots` are the items that anybody can ever take.
function UnloadFlow.of(build: any, slots: { number }, items: { any }): { any }?
	local plan = build.block.consumePlan
	local stats = build.possibleBlocks
	if
		not Vars.headless
		or Vars.net:client()
		or stats.size < 2
		or not build.enabled
		or not plan
		or not plan[2]
		or build.efficiency ~= 1
		or build.optionalEfficiency ~= 1
		or build.potentialEfficiency ~= 1
		or not build.shouldConsumePower
	then
		return nil
	end
	local flow: { any } = table.create(ITEMS, false)
	local sort, rotations = build.sortItem, build.rotations
	flow[STEP], flow[SPEED], flow[TIMER], flow[ENDS] = unload, build.block.speed, build.unloadTimer, math.huge
	flow[SCALE], flow[SIDES], flow[SIZE] = build.timeScale, stats.items, stats.size
	flow[BUILD], flow[STILL], flow[ROTATIONS], flow[NONE] = build, 0, rotations, build.foundNone
	flow[FROM], flow[TO], flow[ITEMS] = build.dumpingFrom or false, build.dumpingTo or false, items
	flow[SLOTS], flow[AT], flow[SORT] = through(build, slots), 1, sort or false
	if sort ~= nil then
		flow[SLOTS] = { sort.id + 1 }
	else
		-- from the item after the last one on, all the way round
		local from = (rotations + 1) % #items + 1
		for at, slot in flow[SLOTS] :: { number } do
			if slot >= from then
				flow[AT] = at
				break
			end
		end
	end
	local givers = 0
	for i = 1, stats.size do
		local side = stats.items[i]
		if side.asks then
			-- a storage's answer goes by its core, and so do its items, and a core's by a rule, whose change wakes all
			Idle.follow(side.building, build)
			side.items = side.building.items or false
			side.gives = side.items ~= false and side.building:canUnload()
		end
		-- a belt beside an unloader keeps its items there, too (BeltFlow.luau)
		side.held = side.items ~= false and side.items.items
		if side.gives then
			givers += 1
			flow[GIVERS - 1 + givers] = side.held
		end
	end
	if givers > MANY then
		return nil
	end
	for i = givers, MANY - 1 do
		if #none < #items then
			none = table.create(#items, 0)
		end
		flow[GIVERS + i] = none
	end
	return flow
end

local function back(flow: { any })
	local build = flow[BUILD]
	build.unloadTimer, build.rotations, build.foundNone = flow[TIMER], flow[ROTATIONS], flow[NONE]
	build.dumpingFrom, build.dumpingTo = flow[FROM] or nil, flow[TO] or nil
end

local function scaled(flow: { any }, scale: number, ends: number)
	flow[SCALE], flow[ENDS] = scale, ends
end

Idle.pouring({ unload }, { back = back, scaled = scaled, calm = 1, resumes = true, ends = ENDS })

return UnloadFlow
