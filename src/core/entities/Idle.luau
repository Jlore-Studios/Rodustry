--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Buildings that rest. Most of a large base does nothing: another update of a bridge without items, or of a turret without
-- a target, would leave everything as it is. Upstream updates them all the same. Here Groups.build passes over a building
-- that rests, until something its update depends on changes. Every building is at every tick what it would be upstream.
--
-- A class whose buildings can rest has these methods:
--
--   idleFor(self, updated): (number, number?, boolean?)
--     Asked after an update. How many ticks may go by in which another update would change nothing but what catchUp
--     makes up for, as long as what the building watches stays the same, or 0. It calls watch for each module
--     of items, liquids and power that the update reads, its own (Idle.steady does) and its neighbors'. An update that
--     takes from the random source, or shows an effect, isn't one to pass over. Zones.luau says whether anybody is near, and
--     wakes the building when somebody comes.
--     But if all that an update takes from the random source is one Mathf.chanceDelta, which rarely comes up, that chance is
--     the second result. Then each pass asks just that, in the building's turn, and wakes it if it comes up.
--     `updated` says that it is asked right after its update, not before one.
--   catchUp(self, idle, from, to)
--     Does what the updates of the passes from + 1 to `to` would have done: timers and counters that go by themselves
--     (idle.deltas and idle.times have each pass's Time.delta and Time.time). Nothing outside of the building.
--   lapse(self): number, for one whose rests end by its own clock for a single update and begin again after it, as a mender's pulse does
--     Does what updateTile does, and says as idleFor how long it can rest from then on, or 0. It goes on resting meanwhile: whoever it watches
--     and its power graph hear nothing of it. All that updateConsumption works out has to stand as the last update left it, for as long as nothing
--     wakes the building. Not where buildings take turns (EntityGroup's filter).
--   wakeLinked(self), of which few have need
--     Only where other buildings' updates depend on this one itself, as a bridge's on the one it leads to: wakes them.
--
-- One rests once it was asked after two updates in a row with nothing to wake it in between. So the second had before it
-- what the first left behind, and what the one after it would have.
--
-- Whose idleFor goes only by what holds right after its update, and by nothing that the next one would work out anew first, as its
-- efficiency, says that with a third result, true: then once is enough.
--
-- What wakes a building: a change in a module it watches (ItemModule, LiquidModule and PowerModule say so before each),
-- wake(build), which every method of BuildingComp does that changes how a building is updated, and the end of the time it
-- asked for. Whoever writes to a field of a building that its update reads calls wake first (or changed, if its links may
-- depend on it), and whoever reads one that catchUp writes calls settled.
--
-- `Idle.check` is for the tests: with it, nothing is passed over. Each update that would have been is done, and check is
-- told what it was before and after, and what catchUp makes of it.
local Marks = require("./Marks")
local Mathf = require("../arc/math/Mathf")
local Time = require("../arc/util/Time")
local Zones = require("./Zones")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local Idle = {}

-- A building is asked whether it can rest once in so many ticks: asking costs, too.
local EVERY = 8
-- In the first passes over a new world, of which there are so many, once in so many: all of it is awake then, and each tick that it comes to rest
-- sooner spares thousands of updates. In the very first none is asked: that tick is the longest, with all that a building works out once, and
-- hardly any could rest after one update.
local NEW, NEWLY = 11, 4
-- What idleFor says for a building that only a wake can end the rest of.
local FOREVER = 1e9
-- Of so many passes the deltas and times are kept. One that rests is settled at least once in half as many (tidy).
local KEPT = 2048
-- After so many ticks at the latest one that rests is asked again, whatever it said (tidy).
local NET = 1200
-- A time that has come, and is none of the marks in `untils`.
local SOON = 1e-9
-- After so many passes without a longer tick, ticks are taken to be even (Idle.spare).
local EVEN = 600
-- Less isn't worth it.
local LEAST = 4
-- After how many more updates one whose rest ended by its own clock is asked again at once, if it can't rest yet (marks from -3 down).
-- Most have a tick to go, or have just taken an item. After that it says twice that it can, as one that was woken: its fields may be
-- from before what that update did.
local AGAIN = 4
-- What one that rested, and was sure of it, has in `untils` once it is woken: it is asked as soon. If it isn't sure then, it has to say it twice.
local WOKEN = -3

export type Idle = {
	-- By a building's place in the group, from 1: the clock's time until which it rests, 0 if it doesn't, or -1 if it could
	-- when it was last asked, or -2 or less if it is asked after its next update. And the last pass it had.
	untils: { number },
	since: { number },
	-- While it rests: the last pass that its timeScaleDuration has counted.
	boosts: { number },
	-- While it rests: what each update would ask Mathf.chanceDelta, or false if it takes nothing from the random source.
	draws: { number | false },
	-- While it rests: whether idleFor said FOREVER, which holds at any time scale. Then a boost is no reason to ask again.
	forever: { boolean },
	-- While it rests: whether idleFor was sure.
	sure: { boolean },
	-- While it rests: the clock's time until which what idleFor said holds, whatever a boost does meanwhile, and the time scale it was
	-- asked at. It holds at any smaller one too, which only does everything later.
	owns: { number },
	paces: { number },
	-- The clock's time until which one that is awake isn't asked for by a filter, or 0. A client's far buildings wait so.
	holds: { number },
	-- Of one that a filter has wait, the clock's time up to which it had its updates, or -1.
	froms: { number },
	-- On a client in a server's game (src/view/Horizon.luau): the places of those that are live, in order, and by place whether it is one. All
	-- others stand still: they have no update, aren't asked, and their time doesn't pass. Nil where all are live.
	only: { number }?,
	live: { [number]: boolean }?,
	-- Who came and who left since that was last looked at, whether anybody did, and what else Horizon knows of the world.
	news: { any },
	grown: boolean,
	known: any,
	-- The power graph that keeps what it needs while it rests or stands still, or false, and its place among the graph's consumers.
	graphs: { any },
	consumers: { number },
	-- By place: the slot of a conveyor whose items are in `flow` (BeltFlow.luau), or false.
	flows: { number | false },
	flow: any,
	-- By place: the Flow of one that only passes its liquid on (LiquidFlow.luau), or false. To all else it rests.
	pours: { any },
	-- By place, while one rests wholly that had a Flow before: that one, for when items that it waits for come or go. Or false.
	pauses: { any },
	-- BeltFlow.step, once there is one.
	step: (idle: any, slot: number) -> boolean,
	-- The units that turrets follow (Marks.luau).
	marked: { any },
	-- Passes over the group so far, and the sum of their deltas.
	pass: number,
	clock: number,
	-- Until when, by it, a client doesn't look for who is about.
	looks: number,
	-- Of the last KEPT passes, by pass % KEPT + 1.
	deltas: { number },
	times: { number },
	-- The sum of all whole deltas up to each pass, and the last pass whose delta wasn't whole.
	sums: { number },
	uneven: number,
	-- The last pass whose delta wasn't that of the one before: all since are alike.
	turned: number,
	-- While a pass runs, the place it is at. Nil between passes.
	at: number?,
	-- The longest tick that all bear which rely on even ones, and the last pass before which one was longer (lengthens).
	longest: number,
	lengthened: number,
	-- The place that tidy has come to.
	tidied: number,
	-- What a solar panel makes of the light (SolarGenerator.light), in the last pass and in the one before.
	light: number,
	lightBefore: number,
	-- The teams that cheat, as the last pass had them.
	cheats: string,
}

-- Turned off, every building is updated in every tick.
Idle.on = true
-- Whether there is a net under a wake that somebody forgot (tidy). Only tools/agree takes it away, to find such a wake, for KEPT passes at most.
Idle.net = true
-- Those that `changed`, `relinked` and `handed` were told of go in here while a save is written beside the game (MapBytes.ahead). Nil else.
Idle.heard = nil :: { [any]: boolean }?
Idle.check = nil :: ((build: any, idle: Idle) -> ())?

function Idle.new(): Idle
	return {
		untils = {},
		since = {},
		boosts = {},
		draws = {},
		forever = {},
		sure = {},
		owns = {},
		paces = {},
		holds = {},
		froms = {},
		only = nil,
		live = nil,
		news = {},
		grown = false,
		known = nil,
		graphs = {},
		consumers = {},
		flows = {},
		flow = nil,
		pours = {},
		pauses = {},
		step = nil :: any,
		marked = {},
		pass = 0,
		clock = 0,
		looks = 0,
		deltas = table.create(KEPT, 0),
		times = table.create(KEPT, 0),
		sums = table.create(KEPT, 0),
		uneven = 0,
		turned = 0,
		at = nil,
		longest = math.huge,
		lengthened = -EVEN,
		tidied = 0,
		light = 0,
		lightBefore = 0,
		cheats = "",
	}
end

-- These load EntityGroup, which loads this, so they are asked for when they are first needed.
local groups: any, consume: any, ofLiquid: any, ofExplosive: any = nil, nil, nil, nil
local function builds(): any
	if groups == nil then
		groups = (require :: any)("../gen/Groups")
	end
	return groups.build
end
-- Whether a consumer takes something in each update: most have a hook that does nothing.
local function takes(cons: any, build: any): boolean
	if consume == nil then
		ofLiquid = (require :: any)("../world/consumers/ConsumeLiquid").updateBuilding
		ofExplosive = (require :: any)("../world/consumers/ConsumeItemExplode").updateBuilding
		consume = {
			[(require :: any)("../world/consumers/Consume").updateBuilding] = true,
			[(require :: any)("../world/consumers/ConsumeItemFilter").updateBuilding] = true,
		}
	end
	local update = cons.updateBuilding
	if update == ofLiquid then
		-- One that isn't there, as the water that would speed up a drill. Its tank is watched. But what has efficiency by it has just
		-- used up the last, and that shows only in the next update.
		local liquids = build.liquids
		return liquids:get(cons.liquid) ~= 0
			or liquids.currentField ~= cons.liquid
			or ((not cons.optional or build.optionalEfficiency > 0) and not build:cheating())
	elseif update == ofExplosive then
		-- Nothing in it that could explode. Its items are watched.
		return cons:getConsumed(build) ~= nil
	end
	return not consume[update]
end
local comesToPour: (idle: Idle, build: any, place: number) -> boolean
local plain: any = nil
local function comp(): any
	if plain == nil then
		plain = (require :: any)("./comp/BuildingComp")
	end
	return plain
end

--#region waking

-- BuildingComp.update counts this down whatever it is.
local function countBoost(idle: Idle, build: any, place: number, to: number)
	local left, deltas = build.timeScaleDuration, idle.deltas
	local from = idle.boosts[place]
	idle.boosts[place] = to
	if from >= idle.uneven and left % 1 == 0 and math.abs(left) < 8388608 then
		-- whole numbers, which a float holds as they are
		build.timeScaleDuration = left - (idle.sums[to % KEPT + 1] - idle.sums[from % KEPT + 1])
		return
	end
	for pass = from + 1, to do
		left = f32(left - deltas[pass % KEPT + 1])
	end
	build.timeScaleDuration = left
end

Idle.countBoost = countBoost

-- Conveyors whose items are elsewhere (BeltFlow.luau, which requires this). To Idle they rest, and those that settle one have it
-- leave there. It rests on if it did.
local beltFlow: any = nil
function Idle.flowing(module: any)
	beltFlow = module
end

-- Those that rest but for what a Flow does in their turn (LiquidFlow.luau and its like, which require this), by its step, the first in it: what
-- puts the fields of one back, and what tells it of a boost.
type Pouring = {
	back: (flow: any) -> (),
	scaled: (flow: any, scale: number, ends: number) -> (),
	-- At how many of its turns to be asked nothing flowed, in a row, until it rests wholly.
	calm: number,
	-- Whether its step finds out by itself what items came or went, so that one that rested because of them goes on with the Flow it had.
	-- Then its class's idleFor is asked as right after an update, too: its step was one.
	resumes: boolean?,
	-- Where in the Flow the clock's time is at which its boost may be over, if its step goes by that.
	ends: number?,
	-- Whether one that ends has to have two updates before it rests, as one that never had a Flow: its class's idleFor goes by an efficiency that is of
	-- before the update, and what that used up or gave away shows in the next.
	twice: boolean?,
}
local pouring: { [any]: Pouring } = {}
function Idle.pouring(steps: { any }, does: Pouring)
	for _, step in steps do
		pouring[step] = does
	end
end
-- Where in a Flow the building is, and how often it was still when it was asked.
local BUILD, STILL = 9, 10

-- Those that have rested since a read of what a server sent changed nothing in them (IdleSync.luau).
local untouched: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
Idle.untouched = untouched

local solar: any = nil
local function lightNow(): number
	if solar == nil then
		solar = (require :: any)("../world/blocks/power/SolarGenerator")
	end
	return solar.light()
end

-- Of a building that rests: does what it owes up to this pass.
local function settle(idle: Idle, build: any, place: number)
	if idle.flows[place] then
		beltFlow.leave(build)
		return
	end
	-- One whose turn is still to come in this pass owes no more than the pass before.
	local at = idle.at
	local to = if at ~= nil and place > at then idle.pass - 1 else idle.pass
	local from = idle.since[place]
	local pours = idle.pours[place]
	if pours then
		-- all but its boost is done in its turns
		pouring[pours[1]].back(pours)
		if to > from then
			idle.since[place] = to
		end
		if to > idle.boosts[place] then
			countBoost(idle, build, place, to)
		end
		return
	elseif to <= from then
		return
	end
	idle.since[place] = to
	local live = idle.live
	if live ~= nil and not live[place] then
		-- its time stands still
		idle.boosts[place] = to
		return
	end
	local catchUp = build.catchUp
	if build.timeScale ~= 1 then
		-- Its boost may have ended on the way. The pass in which it did has the plain scale already (BuildingComp.update).
		local left, deltas, counted = build.timeScaleDuration, idle.deltas, idle.boosts[place]
		if counted >= idle.uneven and left > 0 and left % 1 == 0 and left < 8388608 and to > counted then
			-- Whole numbers, as in countBoost: the passes before its last one are passed over, and all of them if it is still on.
			if left > idle.sums[to % KEPT + 1] - idle.sums[counted % KEPT + 1] then
				counted = to
			elseif counted + 1 >= idle.turned then
				counted, left = counted + math.ceil(left / deltas[to % KEPT + 1]) - 1, 0
			end
		end
		for pass = counted + 1, to do
			left = f32(left - deltas[pass % KEPT + 1])
			if left <= 0 then
				if catchUp ~= nil and pass - 1 > from then
					catchUp(build, idle, from, pass - 1)
				end
				from = pass - 1
				build.timeScale = 1
				untouched[build] = nil
				break
			end
		end
	end
	countBoost(idle, build, place, to)
	if catchUp ~= nil then
		catchUp(build, idle, from, to)
	end
end

-- While Idle.quiet runs.
local hushed = false

-- A power graph keeps what one of its own needs or gives at the scale it has.
local function forget(idle: Idle, place: number)
	local graph = idle.graphs[place]
	if graph then
		idle.graphs[place] = false
		graph:forget(idle.consumers[place])
	end
end

Idle.forget = forget

-- It rests on at another time scale.
local function rescale(idle: Idle, place: number, scale: number)
	local graph = idle.graphs[place]
	if graph then
		graph:rescale(idle.consumers[place], scale)
	end
end

-- It doesn't rest any more, and its power graph asks it again.
local function stand(idle: Idle, place: number, soon: boolean?)
	local pours = idle.pours[place]
	if pours then
		idle.pours[place], pours[BUILD].pours = false, false
		soon = soon and not pouring[pours[1]].twice
	end
	idle.pauses[place] = false
	idle.untils[place] = if soon then -2 elseif idle.untils[place] > 0 and idle.sure[place] then WOKEN else 0
	if next(untouched) ~= nil then
		local build = builds().array.items[place]
		if build ~= nil then
			untouched[build] = nil
		end
	end
	forget(idle, place)
end
Idle.stand = stand

-- Has it updated again from its next turn on, which is in this pass if that hasn't come to it yet.
function Idle.wake(build: any)
	if hushed then
		return
	end
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	if idle == nil then
		return
	end
	local place = (build.index__build or -1) + 1
	if place <= 0 then
		-- Not one that is updated.
		return
	end
	local untils = idle.untils
	local till = untils[place]
	if till == 0 and group.array.items[place] == build then
		-- a graph keeps what one needs that stands still, too
		if idle.graphs[place] then
			forget(idle, place)
		end
		return
	elseif group.array.items[place] ~= build then
		-- As EntityGroup.removeIndex has it, an index is wrong now and then.
		place = table.find(group.array.items, build) or 0
		till = untils[place]
	end
	if till ~= nil then
		if till > 0 then
			settle(idle, build, place)
		end
		stand(idle, place)
	end
end

local wake = Idle.wake
Zones.wake, Marks.wake = wake, wake

-- Lists that nobody uses now.
local spare: { { any } } = {}

-- The clock after the last pass that its timeScaleDuration has counted, which is this one or the one before.
local function countedTo(idle: Idle, place: number): number
	return if idle.boosts[place] < idle.pass then idle.clock - idle.deltas[idle.pass % KEPT + 1] else idle.clock
end

-- Has one that rests go on with the Flow it had before, if it isn't at it. False if it had none.
local function resume(build: any): boolean
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	local place = (build.index__build or -1) + 1
	local flow = if idle ~= nil then idle.pauses[place] else false
	if not flow then
		local pours = build.pours
		return pours and pouring[pours[1]].resumes
	elseif flow[BUILD] ~= build then
		return false
	end
	settle(idle, build, place)
	idle.pauses[place], idle.pours[place], build.pours = false, flow, flow
	idle.untils[place], idle.forever[place], idle.owns[place] = SOON, true, 0
	flow[STILL] = 0
	pouring[flow[1]].scaled(
		flow,
		build.timeScale,
		if build.timeScale ~= 1 then countedTo(idle, place) + build.timeScaleDuration - 0.5 else math.huge
	)
	return true
end

-- Something changed that these wait for, and only what items there are if they may `resume`.
local function wakeList(list: { any }, items: boolean?)
	for _, build in list do
		if build.flow and beltFlow.within(build) then
			beltFlow.rouse(build)
		elseif not items or not resume(build) then
			wake(build)
		end
	end
	table.clear(list)
	table.insert(spare, list)
end
Idle.wakeList = wakeList

-- Adds one to a list of those that wait. A list grows until what they wait for comes, which may be never: each time it has
-- grown by eight, those that were removed leave it.
local function join(list: { any }, who: any)
	local count = #list
	if count >= 8 and count % 8 == 0 then
		for i = count, 1, -1 do
			if list[i].added == false then
				list[i] = list[#list]
				list[#list] = nil
			end
		end
	end
	table.insert(list, who)
end

-- Those that follow a building are a field of it, `followers`. A table by building, even with weak keys, would hold every one
-- for ever: what is in its list leads back to it.

-- Has `who` woken when `build` is changed, or has room again: for what its modules don't show.
function Idle.follow(build: any, who: any)
	local list: any = rawget(build, "followers")
	if not list then
		list = table.remove(spare) or {}
		build.followers = list
	elseif table.find(list, who) ~= nil then
		return
	end
	join(list, who)
end

-- Something about it is about to change that its items don't show, and that those that follow it go by.
function Idle.tell(build: any)
	if hushed then
		return
	end
	local list: any = rawget(build, "followers")
	if list then
		build.followers = false
		wakeList(list)
	end
end

-- While a world is made (World.endMapLoad). None of its buildings had an update yet, so none rests, and nobody follows or watches one: there
-- is nobody to wake, and each building is told of dozens of times.
local making = false

function Idle.making(is: boolean)
	making = is
end

function Idle.isMaking(): boolean
	return making
end

-- The building itself is about to change, not just what it holds: its team, its place, its config, whether it is enabled. Wakes it,
-- and all whose updates may depend on it.
function Idle.changed(build: any)
	-- While it is hushed nobody would hear, and those that are forgotten once they are told (wakeLinked) not later either (Idle.rouse).
	if making or hushed then
		return
	end
	local heard = Idle.heard
	if heard ~= nil then
		heard[build] = true
	end
	wake(build)
	if build.wakeLinked ~= nil then
		build:wakeLinked()
	end
	local items = build.items
	if items ~= nil then
		if items.watch then
			Idle.stir(items)
		end
		if items.watchKinds then
			Idle.stirKinds(items)
		end
	end
	Idle.tell(build)
end

-- A power link of it came or went, which is at both its ends. Its graph wakes whom that concerns: only a save that is being written has to know.
function Idle.relinked(build: any)
	local heard = Idle.heard
	if heard ~= nil then
		heard[build] = true
	end
end

-- A unit took something out of it or brought it something. What the unit carries is saved as it is in the end, and would be lost or there twice if
-- what the building holds were older. Only a save that is being written has to know.
function Idle.handed(build: any)
	local heard = Idle.heard
	if heard ~= nil then
		heard[build] = true
	end
end

-- Has one that rests hold what it would if it didn't, for whoever reads that. It rests on.
function Idle.settled(build: any)
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	if idle == nil then
		return
	end
	local place = (build.index__build or -1) + 1
	if place <= 0 then
		return
	elseif group.array.items[place] ~= build then
		wake(build)
	elseif idle.flows[place] then
		-- all that isn't here is settled by whoever asks for it
		beltFlow.settled(build)
	elseif idle.untils[place] > 0 then
		settle(idle, build, place)
	end
end

-- The one in this place of the group, before it goes elsewhere.
function Idle.wakeAt(idle: Idle, build: any, place: number)
	local till = idle.untils[place]
	if till ~= nil then
		if till > 0 then
			settle(idle, build, place)
		end
		stand(idle, place)
	end
end

-- A building is about to have a greater time scale (BuildingComp.applyBoost). One that rests, rests on, but what it does by itself goes
-- faster: at its next turn it is asked again how long that lasts.
function Idle.faster(build: any, scale: number)
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	local place = (build.index__build or -1) + 1
	if idle == nil or place <= 0 then
		return
	elseif group.array.items[place] ~= build then
		wake(build)
		return
	end
	local till = idle.untils[place]
	if idle.flows[place] then
		beltFlow.faster(build, scale)
	elseif till > 0 then
		settle(idle, build, place)
		if idle.pours[place] then
			-- how long it lasts comes next (Idle.lasts)
			pouring[idle.pours[place][1]].scaled(idle.pours[place], scale, 0)
		elseif not idle.forever[place] and scale > idle.paces[place] then
			idle.owns[place], idle.untils[place] = 0, SOON
		end
		untouched[build] = nil
		rescale(idle, place, scale)
	elseif till == -1 then
		idle.untils[place] = -2
	else
		-- it may stand still
		rescale(idle, place, scale)
	end
end

-- When one that rests has to have its boost end in time, if it has to at all. Its timeScaleDuration is what it was when the clock
-- was at `now`. A power graph goes by its scale, and one that is slowed down does all sooner than it said. All others may
-- notice it later.
local function ends(build: any, now: number): number
	if build.timeScale == 1 or Idle.check ~= nil or (build.timeScale > 1 and build.power == nil) then
		return math.huge
	end
	-- Half a tick before is early enough for any rounding.
	return now + math.max(build.timeScaleDuration - 0.5, 0.001)
end

-- It has got that boost, or the one that it has lasts longer. A rest that this one's end would have ended goes on until then.
function Idle.lasts(build: any)
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	local place = (build.index__build or -1) + 1
	if idle ~= nil and place > 0 and idle.pours[place] and group.array.items[place] == build then
		if build.timeScale ~= 1 then
			-- half a tick before is early enough for any rounding
			local over = countedTo(idle, place) + build.timeScaleDuration - 0.5
			pouring[idle.pours[place][1]].scaled(idle.pours[place], build.timeScale, over)
		end
	elseif
		idle ~= nil
		and place > 0
		and build.power ~= nil
		and idle.untils[place] > SOON
		and group.array.items[place] == build
	then
		idle.untils[place] = math.min(idle.owns[place], ends(build, countedTo(idle, place)))
	end
end

-- Whether a building rests, or never has an update.
function Idle.rests(build: any): boolean
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	local place = (build.index__build or -1) + 1
	return place <= 0 or (idle ~= nil and group.array.items[place] == build and idle.untils[place] > 0)
end

-- Runs what wakes nobody, for IdleSync.
function Idle.quiet(run: () -> ())
	hushed = true
	local ok, err = (pcall :: any)(run)
	hushed = false
	if not ok then
		error(err, 0)
	end
end

-- Within that: what is no part of a read, but an update that comes with it (Conveyor.read). Whoever goes by how it moves has to hear of it.
function Idle.aloud(run: (any) -> (), build: any)
	local before = hushed
	hushed = false
	local ok, err = (pcall :: any)(run, build)
	hushed = before
	if not ok then
		error(err, 0)
	end
end

-- What run would have done: wakes a building, and all that wait for something of it.
function Idle.rouse(build: any)
	Idle.changed(build)
	for _, module in { build.liquids or false, build.power or false } :: { any } do
		if module and module.watch then
			Idle.stir(module)
		end
	end
end

-- Has the next filter be asked for all that are awake.
function Idle.release()
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	if idle == nil then
		return
	end
	local only = idle.only
	if only ~= nil then
		for _, place in only do
			idle.holds[place] = 0
		end
		return
	end
	for place = 1, #idle.holds do
		idle.holds[place] = 0
	end
end

-- Whether it stands still, on a client that has only some live.
function Idle.stands(build: any): boolean
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	local live = if idle ~= nil then idle.live else nil
	local place = (build.index__build or -1) + 1
	return live ~= nil and place > 0 and not live[place]
end

-- Has only those be live that are raised from now on, or with false all again.
function Idle.limit(idle: Idle, some: boolean)
	local live = idle.live
	if some == (live ~= nil) then
		return
	end
	local items = builds().array.items
	if live == nil then
		for place = 1, #idle.untils do
			if idle.untils[place] > 0 then
				settle(idle, items[place], place)
			end
		end
		idle.only, idle.live = {}, {}
		return
	end
	for place = 1, #idle.untils do
		if not live[place] then
			Idle.wakeAt(idle, items[place], place)
			idle.holds[place], idle.froms[place] = 0, -1
		end
	end
	idle.only, idle.live = nil, nil
end

-- Where a place is among those that are live, or would be.
local function among(only: { number }, place: number): number
	local low, high = 1, #only + 1
	while low < high do
		local middle = (low + high) // 2
		if only[middle] < place then
			low = middle + 1
		else
			high = middle
		end
	end
	return low
end

-- Has one be live. It is awake, and is owed nothing.
function Idle.raise(idle: Idle, build: any)
	local only, live = idle.only, idle.live
	local place = (build.index__build or -1) + 1
	if only == nil or live == nil or place <= 0 or live[place] or builds().array.items[place] ~= build then
		return
	end
	-- before it is live, so that no time is made up for
	Idle.wakeAt(idle, build, place)
	idle.holds[place], idle.froms[place] = 0, -1
	live[place] = true
	table.insert(only, among(only, place), place)
end

-- Has one stand still, as its last update left it. What it owes since then is forgotten (settle): twenty seconds at most of what goes by
-- itself, of one that nobody sees. To make it up for all that a camera leaves behind at once took longer than a frame has.
function Idle.lower(idle: Idle, build: any)
	local only, live = idle.only, idle.live
	local place = (build.index__build or -1) + 1
	if only == nil or live == nil or not live[place] or builds().array.items[place] ~= build then
		return
	end
	live[place] = nil :: any
	table.remove(only, among(only, place))
end

-- One has come, in the last place. It is live until somebody says otherwise.
function Idle.came(idle: Idle, build: any, place: number)
	idle.flows[place], idle.pours[place], idle.pauses[place] = false, false, false
	local only, live = idle.only, idle.live
	if only ~= nil and live ~= nil then
		live[place] = true
		table.insert(only, place)
		table.insert(idle.news, build)
	end
end

-- The one in this place is about to leave, and the last one to take it.
function Idle.gone(idle: Idle, build: any, place: number, last: number)
	idle.grown = true
	idle.flows[last], idle.pours[last], idle.pauses[last] = nil :: any, nil :: any, nil :: any
	if build.flow then
		beltFlow.gone(build)
	end
	local only, live = idle.only, idle.live
	if only == nil or live == nil then
		return
	end
	table.insert(idle.news, build)
	local had, has = live[place], live[last]
	live[place], live[last] = has, nil
	if has then
		-- it is the greatest place there is
		only[#only] = nil
	end
	if place == last then
		return
	elseif had and not has then
		table.remove(only, among(only, place))
	elseif has and not had then
		table.insert(only, among(only, place), place)
	end
end

-- All of them: something changed that any may depend on.
function Idle.wakeAll()
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	if idle ~= nil then
		local items = group.array.items
		for place = 1, group.array.size do
			Idle.wakeAt(idle, items[place], place)
		end
	end
end

-- A rule that the light goes by was just changed. Between two passes nobody minds. Within one, the panels whose turn is over have had the old
-- light, and those to come have the new one: so none rests on.
function Idle.relight()
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	if idle == nil or idle.at == nil then
		return
	end
	local light = lightNow()
	if light == idle.light then
		return
	end
	local items, untils = group.array.items, idle.untils
	for place = 1, group.array.size do
		if untils[place] > 0 and items[place].followsLight then
			Idle.wakeAt(idle, items[place], place)
		end
	end
	idle.light = light
end

-- Has a change of a module (its `watch` field, false for nobody) wake a building.
function Idle.watch(module: any, build: any)
	local list = module.watch
	if not list then
		list = table.remove(spare) or {}
		module.watch = list
	elseif table.find(list, build) ~= nil then
		return
	end
	join(list, build)
end

-- It waits for that no more. Whether anyone else does.
function Idle.unwatch(module: any, build: any): boolean
	local list = module.watch
	if not list then
		return false
	end
	local at = table.find(list, build)
	if at ~= nil then
		list[at] = list[#list]
		list[#list] = nil
	end
	if #list == 0 then
		module.watch = false
		table.insert(spare, list)
	end
	return #list > 0
end

-- The same for a module of items when it is about to hold a kind that it didn't, or no longer: what most of a storage's
-- changes aren't.
function Idle.watchKinds(items: any, build: any)
	local list = items.watchKinds
	if not list then
		list = table.remove(spare) or {}
		items.watchKinds = list
	elseif table.find(list, build) ~= nil then
		return
	end
	join(list, build)
end

function Idle.stirKinds(items: any)
	if hushed then
		return
	end
	local list = items.watchKinds
	items.watchKinds = false
	wakeList(list, true)
end

-- The same for a module of liquids when there may be less of one: for a building that has enough and goes by nothing else of them. One that
-- hands a liquid on (LiquidFlow.luau) or uses it up has no such watch on its own.
function Idle.watchLess(liquids: any, build: any)
	local list = liquids.watchLess
	if not list then
		list = table.remove(spare) or {}
		liquids.watchLess = list
	elseif table.find(list, build) ~= nil then
		return
	end
	join(list, build)
end

function Idle.stirLess(liquids: any)
	if hushed then
		return
	end
	local list = liquids.watchLess
	liquids.watchLess = false
	wakeList(list)
end

-- One is about to change in any way.
function Idle.stirLiquids(liquids: any)
	if liquids.watch then
		Idle.stir(liquids)
	end
	if liquids.watchLess then
		Idle.stirLess(liquids)
	end
end

function Idle.stirAll(items: any)
	if items.watch then
		Idle.stir(items)
	end
	if items.watchKinds then
		Idle.stirKinds(items)
	end
end

-- A module that somebody watches is about to change. `items` says that it is one of items, and that nothing else of its building changes.
function Idle.stir(module: any, items: boolean?)
	if hushed then
		return
	end
	local list = module.watch
	module.watch = false
	wakeList(list, items)
end

-- The same for a change that a building of its own makes, which goes on waiting if it did.
function Idle.stirOthers(module: any, build: any)
	local list = module.watch
	local at = table.find(list, build)
	if at ~= nil then
		list[at] = list[#list]
		list[#list] = nil
	end
	Idle.stir(module)
	if at ~= nil and not hushed then
		Idle.watch(module, build)
	end
end

--#endregion
--#region for idleFor and catchUp

-- By the plan that a block's consumers make (BuildingComp.updateConsumption), which is another when they change: whether they go
-- only by which kinds of items there are, since they take one of each. Unloaders pass phase fabric around among projectors all the time.
local single: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function ones(block: any): boolean
	local plan = block.consumePlan
	if plan == nil then
		return false
	end
	local known = single[plan]
	if known ~= nil then
		return known
	end
	local all = true
	local Consume = (require :: any)("../world/consumers/Consume")
	local OfItems = (require :: any)("../world/consumers/ConsumeItems")
	local Filter = (require :: any)("../world/consumers/ConsumeItemFilter")
	local others = {
		(require :: any)("../world/consumers/ConsumePower").efficiency,
		(require :: any)("../world/consumers/ConsumeItemExplode").efficiency,
		(require :: any)("../world/consumers/ConsumeLiquid").efficiency,
		(require :: any)("../world/consumers/ConsumeLiquids").efficiency,
		(require :: any)("../world/consumers/ConsumeLiquidFilter").efficiency,
	}
	for _, cons in block.consumers do
		if cons.efficiency == OfItems.efficiency and cons.multiplier == Consume.one then
			for _, stack in cons.items do
				all = all and stack.amount <= 1
			end
		elseif cons.efficiency == Filter.efficiency then
			all = all and cons.getConsumed == Filter.getConsumed
		else
			all = all and table.find(others, cons.efficiency) ~= nil
		end
	end
	single[plan] = all
	return all
end

-- What idleFor begins with: watches the building's own modules. How long the rest of it holds if they don't change, or 0 if its consumers take
-- something in each update. The class vouches for shouldConsume, productionValid and the rest of its own, and with `dry` for its
-- liquids: that no update goes by them. With `kinds` it vouches that an update goes by its items only through its consumers.
function Idle.steady(build: any, dry: boolean?, kinds: boolean?): number
	if build.efficiency > 0 then
		for _, cons in build.block.updateConsumers do
			if takes(cons, build) then
				return 0
			end
		end
	end
	if build.timeScale ~= 1 and build.timeScaleDuration <= 0 then
		return 0
	end
	if build.items ~= nil then
		if kinds and ones(build.block) then
			Idle.watchKinds(build.items, build)
		else
			Idle.watch(build.items, build)
		end
	end
	if build.liquids ~= nil and not dry then
		Idle.watch(build.liquids, build)
	end
	if build.power ~= nil then
		Idle.watch(build.power, build)
	end
	return FOREVER
end

-- What each class that has an acceptItem of its own has to say of it (accepting).
local acceptors: { [any]: (build: any, source: any, who: any, depth: number) -> boolean } = {}
-- By class: the one of those that speaks for it, or false.
local speakers: { [any]: any } = {}

-- `watch` has `who` woken before class's acceptItem may take from `source` what it has refused, as watchAccept has, whose
-- arguments it takes. It holds for the classes under this one that change neither acceptItem nor getMaximumAccepted.
function Idle.accepting(class: any, watch: (build: any, source: any, who: any, depth: number) -> boolean)
	acceptors[class] = watch
end

local function speaker(class: any): any
	local above = class
	while above ~= nil do
		local watch = acceptors[above]
		if watch ~= nil then
			return above.acceptItem == class.acceptItem
				and above.getMaximumAccepted == class.getMaximumAccepted
				and watch
		end
		above = getmetatable(above)
	end
	return false
end

-- Has `who` woken before `build` may take an item from `source` that it has refused. False if nobody can say when.
function Idle.watchAccept(build: any, source: any, who: any, depth: number?): boolean
	local class = getmetatable(build)
	local watch = speakers[class]
	if watch == nil then
		watch = speaker(class)
		speakers[class] = watch
	end
	return watch ~= false and watch(build, source, who, depth or 0)
end

-- One whose items are all that acceptItem goes by, and what the building is.
function Idle.byItems(build: any, _source: any, who: any, _depth: number): boolean
	if build.items ~= nil then
		Idle.watch(build.items, who)
	end
	Idle.follow(build, who)
	return true
end

-- One that takes no item, whatever happens.
function Idle.never(): boolean
	return true
end

-- By acceptLiquid: whether what it answers a building goes by the liquids it holds, and what `changed` tells of.
local drinkers: { [any]: (build: any, who: any) -> boolean } = {}

-- `says` is asked for the building, and may say that it doesn't, or have `who` wait for something else as well.
function Idle.acceptingLiquid(acceptLiquid: any, says: ((build: any, who: any) -> boolean)?)
	drinkers[acceptLiquid] = says or function(): boolean
		return true
	end
end

-- Whether `other` takes nothing of a liquid that `build` would give it, and won't until what now wakes `build` changes.
local function refuses(build: any, other: any, liquid: any): boolean
	local says = drinkers[other.acceptLiquid]
	if says == nil or not says(other, build) or other:acceptLiquid(build, liquid) then
		return false
	end
	Idle.watch(other.liquids, build)
	Idle.follow(other, build)
	return true
end

-- Where a liquid ends up that `source` gives a liquid junction: what its getLiquidDestination answers, and has `who` woken before that
-- changes. Nil if nobody can say when.
local function through(who: any, source: any, junction: any, liquid: any): any
	Idle.follow(junction, who)
	if not junction.enabled then
		return junction
	end
	local next = junction:nearby((source:relativeTo(junction.tile.x, junction.tile.y) + 4) % 4)
	if next == nil then
		return junction
	elseif next.getLiquidDestination ~= comp().getLiquidDestination then
		return through(who, junction, next, liquid)
	end
	local says = drinkers[next.acceptLiquid]
	if says == nil or not says(next, who) then
		return nil
	end
	if next.liquids ~= nil then
		Idle.watch(next.liquids, who)
	end
	Idle.follow(next, who)
	return if next:acceptLiquid(junction, liquid) then next else junction
end

-- Whether so little would flow that neither side would show it.
local function nothing(build: any, other: any, liquid: any, flow: number): boolean
	local held, there = build.liquids:get(liquid), other.liquids:get(liquid)
	return other.liquids:current() == liquid
		and other.handleLiquid == comp().handleLiquid
		and f32(there + flow) == there
		and f32(held + math.max(-flow, -held)) == held
end

-- Whether dumpLiquid(liquid, scaling) gives nobody anything, and won't until something changes that it now watches.
function Idle.still(build: any, liquid: any, scaling: number): boolean
	local slot = liquid.id + 1
	local held = build.liquids.liquids[slot]
	if held <= f32(0.0001) then
		return true
	end
	local Comp = comp()
	local near = build.near
	-- those that can ever take it, as dumpLiquid has them
	local drains: { any } = near and near[slot] or Comp.drainsOf(build, liquid)
	local canDump = build.canDumpLiquid
	local asks = canDump ~= Comp.canDumpLiquid
	local capacity = build.block.liquidCapacity
	local fract = f32(held / capacity)
	for at = 2, #drains, Comp.DRAIN do
		local other, module, most = drains[at + 1], drains[at + 2], drains[at + 3]
		local leads = not module
		if leads then
			other = through(build, build, other, liquid)
			if other == nil then
				return false
			end
			module = other.liquids
			if module == nil or not other.block.hasLiquids then
				continue
			end
			most = other.block.liquidCapacity
		end
		if asks and (leads or not build.keepsDump) and not canDump(build, other, liquid) then
			continue
		end
		local there = module.liquids[slot]
		local ofract = f32(there / most)
		if
			ofract >= fract
			or nothing(
				build,
				other,
				liquid,
				math.min(f32(most - there), f32(f32(f32(fract - ofract) * capacity) / scaling))
			)
		then
			Idle.watch(module, build)
		elseif not refuses(build, other, liquid) then
			return false
		end
	end
	return true
end

-- The same for moveLiquid(next, liquid).
function Idle.stays(build: any, next: any, liquid: any): boolean
	if next.getLiquidDestination ~= comp().getLiquidDestination then
		next = through(build, build, next, liquid)
		if next == nil then
			return false
		end
	end
	local held, there = build.liquids:get(liquid), next.liquids
	if next.team ~= build.team or there == nil or held <= 0 then
		return true
	elseif there:current() ~= liquid and there:currentAmount() > 0 then
		-- They may react.
		return false
	end
	local ofract = f32(there:get(liquid) / next.block.liquidCapacity)
	local fract = f32(f32(held / build.block.liquidCapacity) * build.block.liquidPressure)
	if ofract >= fract or there:get(liquid) >= next.block.liquidCapacity then
		Idle.watch(there, build)
		return true
	end
	return refuses(build, next, liquid)
end

-- What Mathf.lerpDelta(from, to, alpha) makes of `from` in those passes, one after another.
function Idle.lerps(idle: Idle, from: number, to: number, alpha: number, first: number, last: number): number
	local deltas = idle.deltas
	if first + 1 >= idle.turned then
		-- the same in each pass: Mathf.lerp by Mathf.clamp of this. It ends a rounding away from `to`.
		local by = math.min(f32(alpha * deltas[last % KEPT + 1]), 1)
		for _ = first + 1, last do
			local new = f32(from + f32(f32(to - from) * by))
			if new == from then
				break
			end
			from = new
		end
		return from
	end
	-- the longest delta that doesn't move it any more
	local still = 0
	for pass = first + 1, last do
		if from == to then
			break
		end
		local delta = deltas[pass % KEPT + 1]
		if delta > still then
			local new = Mathf.lerp(from, to, Mathf.clamp(f32(alpha * delta)))
			if new == from then
				still = delta
			end
			from = new
		end
	end
	return from
end

-- What `held` is after so many times `held = f32(held + step)`, neither less than 0. Between two powers of two a float has steps of
-- one size, so each addition adds as much there as the one before, and is done with them at once.
local function added(held: number, step: number, count: number): number
	while count > 0 do
		local new = f32(held + step)
		local more = new - held
		if more == 0 then
			break
		end
		held = new
		count -= 1
		if count > 1 then
			local _, power = math.frexp(held)
			local top = 2 ^ power
			-- One that falls between two floats goes to the even one, now up and now down.
			if step * 2 ^ (25 - power) % 2 ~= 1 then
				local again = f32(held + step) - held
				if again > 0 then
					local times = math.min(count, (top - held) // again - 1)
					if times > 0 then
						held += times * again
						count -= times
					end
				end
			end
		end
	end
	return held
end
Idle.added = added

-- What a projector's heat and its charge are after those passes: the heat goes on to `to` as in lerps, and each then adds
-- heat * (delta * scale) to the charge.
function Idle.charge(
	idle: Idle,
	heat: number,
	to: number,
	alpha: number,
	charge: number,
	scale: number,
	first: number,
	last: number
): (number, number)
	local deltas, still, alike = idle.deltas, 0, first + 1 >= idle.turned
	for pass = first + 1, last do
		local delta = deltas[pass % KEPT + 1]
		if heat ~= to and delta > still then
			-- Mathf.lerp and Mathf.clamp
			local by = f32(alpha * delta)
			local new = f32(heat + f32(f32(to - heat) * (if by > 1 then 1 else by)))
			if new == heat then
				still = delta
			end
			heat = new
		end
		local step = f32(heat * f32(delta * scale))
		if alike and (heat == to or still > 0) then
			-- the same for all that are left
			return heat, added(charge, step, last - pass + 1)
		end
		charge = f32(charge + step)
	end
	return heat, charge
end

-- What a counter holds after those passes that each adds its delta to, at this scale and efficiency, and takes `whole`
-- from while it has that much, and how many times it does. (BuildingComp.dumpAccumulate's, for one.)
function Idle.counter(
	idle: Idle,
	count: number,
	whole: number,
	scale: number,
	efficiency: number,
	first: number,
	last: number
): (number, number)
	local times = 0
	if efficiency ~= 0 then
		local deltas = idle.deltas
		for pass = first + 1, last do
			count = f32(count + f32(efficiency * f32(deltas[pass % KEPT + 1] * scale)))
			while count >= whole do
				count = f32(count - whole)
				times += 1
			end
		end
	end
	return count, times
end

-- What a timer that is asked in every update holds after those passes: when it last came round, or nil if it hasn't.
function Idle.timer(idle: Idle, build: any, id: number, ticks: number, first: number, last: number)
	local held = build.timerField.times
	local times = idle.times
	local came = held[id + 1]
	local start, delta = times[(first + 1) % KEPT + 1], idle.deltas[(first + 1) % KEPT + 1]
	if
		first + 1 >= idle.turned
		and last > first
		and start >= came
		and start < 8388608
		and start % 1 == 0
		and came % 1 == 0
		and delta % 1 == 0
		and delta > 0
		and times[last % KEPT + 1] == start + (last - first - 1) * delta
	then
		-- Whole numbers, and the clock went on by the same in each pass: it comes round in the first in which it can, and then every so many.
		local round = math.max(math.ceil((ticks - (start - came)) / delta), 0)
		local left = last - first - 1 - round
		if left >= 0 then
			held[id + 1] = start + (round + left - left % math.max(math.ceil(ticks / delta), 1)) * delta
		end
		return
	end
	for pass = first + 1, last do
		local now = times[pass % KEPT + 1]
		if f32(now - came) >= ticks or now < came then
			came = now
		end
	end
	held[id + 1] = came
end

-- How many ticks go by before a timer that is asked in every update comes round. The clock is the sum of the ticks, rounded to a 32-bit float:
-- each of the two times may be off by a part in 2^24.
function Idle.left(build: any, id: number, ticks: number): number
	local now, last = Time.time, build.timerField.times[id + 1]
	if now < last then
		return 0
	end
	return ticks - (now - last) - (0.01 + now * 2 ^ -22)
end

--#endregion
--#region EntityGroup's part

-- One that rests on is boosted (BuildingComp.applyBoost): has its timeScaleDuration be what it would be, and its timeScale.
function Idle.boosted(build: any)
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	local place = (build.index__build or -1) + 1
	if idle == nil or place <= 0 then
		return
	elseif group.array.items[place] ~= build then
		wake(build)
	elseif idle.flows[place] then
		beltFlow.settled(build)
	elseif idle.untils[place] > 0 then
		local at = idle.at
		local to = if at ~= nil and place > at then idle.pass - 1 else idle.pass
		if idle.live ~= nil and not idle.live[place] then
			idle.boosts[place] = to
		elseif to > idle.boosts[place] then
			local before, left = idle.boosts[place], build.timeScaleDuration
			countBoost(idle, build, place, to)
			if build.timeScale ~= 1 and build.timeScaleDuration <= 0 then
				-- It is over, and what it does by itself has gone slower since.
				idle.boosts[place], build.timeScaleDuration = before, left
				settle(idle, build, place)
			end
		end
	end
end

-- One that rests may go by what another does in the same tick, whose turn comes after its own: it sees that one a tick behind. That
-- comes to the same if the ticks are as long as each other. Such a building has the longest tick it can bear in the field
-- `trusts`, and is woken before a longer one.
local function lengthens(idle: Idle)
	local delta, longest = Time.delta, if idle.flow ~= nil then beltFlow.lengthens(idle) else math.huge
	local array, untils, only = builds().array, idle.untils, idle.only
	for i = 1, if only ~= nil then #only else array.size do
		local place = if only ~= nil then only[i] else i
		if untils[place] > 0 then
			local build = array.items[place]
			local trusts = build.trusts
			if trusts then
				if trusts < delta then
					Idle.wakeAt(idle, build, place)
				else
					longest = math.min(longest, trusts)
				end
			end
		end
	end
	idle.longest, idle.lengthened = longest, idle.pass
end

-- How much longer than this tick one has to bear to rely on it. Where ticks differ, as a client's do, those that bear next to
-- nothing would only be woken again.
function Idle.spare(): number
	local idle = builds().idle
	return if idle.pass - idle.lengthened < EVEN then 0.1 else 0.001
end

-- Whether this is the building whose turn it is, in a pass that passes over those that rest. Then it can say at the end of its update that
-- it rests from now on (Idle.rest). For one that knows it by itself, and need not be asked (idleFor).
function Idle.turn(build: any): boolean
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	if idle == nil then
		return false
	end
	local at = idle.at
	-- not if one before it left in its update: then it has another turn (EntityGroup.update)
	return at ~= nil and group.indexField == at - 1 and group.array.items[at] == build
end

-- The group's own, for the one whose turn it is.
function Idle.current(): Idle
	return builds().idle
end

-- Has the one whose turn it is rest for so many ticks, or with math.huge until something wakes it, at whatever time scale. It has a
-- catchUp, and has checked that it can.
function Idle.rest(build: any, ticks: number)
	local idle = builds().idle
	local place = idle.at
	idle.untils[place] = idle.clock + math.min(ticks, FOREVER)
	-- it isn't asked, so a boost has it say that again
	idle.owns[place], idle.paces[place] = idle.untils[place], 0
	idle.since[place], idle.boosts[place] = idle.pass, idle.pass
	idle.draws[place], idle.forever[place], idle.sure[place] = false, ticks >= FOREVER, false
	if build.trusts then
		idle.longest = math.min(idle.longest, build.trusts)
	end
end

-- Settles a few of those that rest, by turns, so that nobody owes a pass whose delta isn't kept any more.
-- And has them asked again. This is the net under a wake that somebody forgot: who writes to what a building goes by, and tells
-- nobody, would have it stand still for ever. So it does for NET ticks at most. A right rest is as long as it was, since each
-- says the same again. Not with a check, which is to find such a wake.
local function tidy(idle: Idle)
	local items = builds().array.items
	local untils = idle.untils
	local only = idle.only
	local size = if only ~= nil then #only else #untils
	local at = idle.tidied
	for _ = 1, math.min(size, math.ceil(size * math.max(2 / KEPT, Time.delta / NET))) do
		at = at % size + 1
		local place = if only ~= nil then only[at] else at
		if (untils[place] or 0) > 0 then
			if idle.flows[place] then
				beltFlow.tidy(items[place])
				continue
			end
			settle(idle, items[place], place)
			if idle.pours[place] then
				-- whether it may still be there is asked after an update
				stand(idle, place, true)
			elseif Idle.check == nil then
				-- its rest is over by the time of its turn in this pass, where Idle.more asks it
				idle.forever[place], idle.owns[place], untils[place] = false, 0, SOON
			end
		end
	end
	idle.tidied = at
end

-- Before a pass over the group: what holds for all in it.
function Idle.begin(idle: Idle)
	idle.at = nil
	builds()
	-- Whoever this wakes owes nothing of the pass to come. On a client that has only some live, a turret may see who comes some ticks later.
	if idle.only == nil or idle.clock >= idle.looks or Zones.wantsBullets() then
		idle.looks = idle.clock + Idle.LOOK
		Zones.look(groups)
	end
	if Time.delta > idle.longest then
		lengthens(idle)
	end
	Marks.look(idle.marked, Time.delta)
	if Idle.net then
		tidy(idle)
	end
	idle.pass += 1
	Marks.note(idle.marked, idle.pass, Time.delta)
	idle.clock += Time.delta
	idle.lightBefore, idle.light = idle.light, lightNow()
	local slot = idle.pass % KEPT + 1
	if idle.deltas[(idle.pass - 1) % KEPT + 1] ~= Time.delta then
		idle.turned = idle.pass
	end
	idle.deltas[slot], idle.times[slot] = Time.delta, Time.time
	local whole = Time.delta % 1 == 0
	idle.sums[slot] = idle.sums[(idle.pass - 1) % KEPT + 1] + (if whole then Time.delta else 0)
	if not whole then
		idle.uneven = idle.pass
	end
end

-- Before the update of one that rested, whose time is up or whose rest is only checked.
function Idle.settle(idle: Idle, build: any, place: number)
	settle(idle, build, place)
end

-- Takes from the random source what the update of one that rests would, Mathf.chanceDelta(chance). True if that comes up: then
-- the number is back, and the update has to be done.
function Idle.drawn(chance: number): boolean
	local rand = Mathf.rand
	local hi0, lo0, hi1, lo1 = rand.seed0hi, rand.seed0lo, rand.seed1hi, rand.seed1lo
	if not Mathf.chanceDelta(chance) then
		return false
	end
	rand.seed0hi, rand.seed0lo, rand.seed1hi, rand.seed1lo = hi0, lo0, hi1, lo1
	return true
end

-- Has the graph keep what a consumer needs for as long as it rests or stands still, or what a producer makes, whose place is below 0. False if
-- it does neither.
function Idle.keep(build: any, graph: any, consumer: number): boolean
	local group = builds()
	local idle = if group ~= nil and Idle.on then group.idle else nil
	local place = (build.index__build or -1) + 1
	if idle == nil or place <= 0 or group.array.items[place] ~= build then
		return false
	elseif idle.untils[place] <= 0 and (idle.live == nil or idle.live[place]) then
		return false
	end
	idle.graphs[place], idle.consumers[place] = graph, consumer
	return true
end

-- How long the boost of one that may rest still lasts, as its server has it (IdleSync.luau). It rests no longer than that.
function Idle.boostLeft(build: any, left: number)
	Idle.boosted(build)
	build.timeScaleDuration = left
	local group = builds()
	local idle = if group ~= nil then group.idle else nil
	local place = (build.index__build or -1) + 1
	if idle ~= nil and place > 0 and idle.untils[place] > 0 then
		-- in no pass, as snapshots come between them
		idle.untils[place] = math.min(idle.untils[place], ends(build, idle.clock))
	end
end

-- The one update of a building whose own time is up, in its turn, if it has a lapse. It is settled up to the last pass. False if it has to have an
-- update as any other: its boost may be over in this pass, or it is asked again whatever it said (SOON).
function Idle.lapse(idle: Idle, build: any, place: number): boolean
	local lapse, untils, clock = build.lapse, idle.untils, idle.clock
	if
		not lapse
		or untils[place] == SOON
		or idle.owns[place] > clock
		or (build.timeScale ~= 1 and build.timeScaleDuration - Time.delta <= 0.5)
	then
		return false
	end
	-- What it does may wake it, and then it owes nothing of this pass.
	idle.at, idle.since[place] = place, idle.pass
	countBoost(idle, build, place, idle.pass)
	local ticks = lapse(build)
	if builds().array.items[place] ~= build then
		return true
	elseif untils[place] <= 0 then
		-- it is asked right after its next update, as one whose rest ended by its clock
		untils[place] = -2
	elseif ticks <= 0 then
		stand(idle, place, true)
	else
		idle.owns[place], idle.paces[place] = clock + ticks, build.timeScale
		untils[place] = math.min(idle.owns[place], ends(build, clock))
	end
	return true
end

-- Whether one whose time is up can rest on. It is settled up to the last pass, so this one's delta is to come.
function Idle.more(idle: Idle, build: any, place: number): boolean
	if build.timeScale < 1 and build.timeScaleDuration - Time.delta <= 0.5 then
		-- What slowed it down ends in this pass, or nearly. It says how long it can rest by how slow it still is, and would
		-- be done sooner.
		return false
	end
	local ticks, draw = FOREVER, idle.draws[place] or nil
	if not idle.forever[place] and idle.owns[place] - idle.clock >= LEAST then
		-- only its boost was over
		ticks = idle.owns[place] - idle.clock
	elseif not idle.forever[place] then
		if build.idleFor == nil then
			-- it says by itself when it rests again (Idle.rest)
			return false
		end
		ticks, draw = build:idleFor()
		idle.forever[place] = ticks >= FOREVER
		ticks -= Time.delta
		if ticks < LEAST then
			return false
		end
		idle.owns[place], idle.paces[place] = idle.clock + ticks, build.timeScale
	end
	if draw ~= nil and Idle.drawn(draw) then
		return false
	end
	idle.draws[place] = draw or false
	idle.untils[place] = idle.clock + ticks
	if build.timeScale ~= 1 then
		local now = idle.clock - Time.delta
		if build.timeScaleDuration - Time.delta <= 0.5 then
			-- It ends in this pass, or nearly.
			idle.at = place
			settle(idle, build, place)
			rescale(idle, place, build.timeScale)
			now = idle.clock
		end
		idle.untils[place] = math.min(idle.untils[place], ends(build, now))
	end
	return true
end

-- After an update: whether all that the next ones do is pass liquid on. That is asked before whether it can rest, so that one whose neighbors'
-- liquids move now and then isn't woken each time: a turn of a Flow costs less than that.
function comesToPour(idle: Idle, build: any, place: number): boolean
	local flowFor = build.flowFor
	if flowFor == nil or Idle.check ~= nil then
		return false
	end
	local flow = flowFor(build)
	if flow == nil then
		return false
	end
	idle.pours[place], build.pours, idle.pauses[place] = flow, flow, false
	idle.untils[place], idle.since[place], idle.boosts[place] = SOON, idle.pass, idle.pass
	idle.draws[place], idle.forever[place], idle.sure[place] = false, true, false
	idle.owns[place], idle.paces[place] = 0, 0
	if build.timeScale ~= 1 then
		-- half a tick before is early enough for any rounding
		pouring[flow[1]].scaled(flow, build.timeScale, idle.clock + build.timeScaleDuration - 0.5)
	end
	return true
end

-- After an update: has the building rest if it can, and could after the last one.
function Idle.ask(idle: Idle, build: any, place: number)
	local idleFor = build.idleFor
	if idleFor == nil then
		return
	end
	if comesToPour(idle, build, place) then
		return
	end
	local ticks, draw, sure = idleFor(build, true)
	local untils = idle.untils
	if ticks < LEAST then
		local mark = untils[place]
		untils[place] = if mark <= -2 and mark > -2 - AGAIN then mark - 1 else 0
	elseif untils[place] == -1 or untils[place] == -2 or sure then
		idle.owns[place], idle.paces[place] = idle.clock + ticks, build.timeScale
		untils[place] = math.min(idle.owns[place], ends(build, idle.clock))
		idle.since[place], idle.boosts[place] = idle.pass, idle.pass
		idle.draws[place], idle.forever[place], idle.sure[place] = draw or false, ticks >= FOREVER, sure or false
	else
		untils[place] = -1
	end
end

-- In its turn, of one whose Flow didn't do it: if that was only since its boost may be over, it does now. An overdrive dome boosts all around it
-- again just as the last time is over, or a tick later. Returns what the step does.
function Idle.boostEnds(idle: Idle, build: any, place: number, delta: number): (boolean, boolean)
	local flow = idle.pours[place]
	local step = flow[1]
	local at = pouring[step].ends
	if not at or idle.clock < flow[at] then
		return false, false
	end
	if idle.boosts[place] < idle.pass - 1 then
		countBoost(idle, build, place, idle.pass - 1)
	end
	-- as BuildingComp.update begins
	local before, scale = build.timeScaleDuration, build.timeScale
	local left = f32(before - Time.delta)
	build.timeScaleDuration, idle.boosts[place] = left, idle.pass
	if left > 0 then
		flow[at] = idle.clock + math.max(left - 0.5, 0.001)
	else
		build.timeScale = 1
		pouring[step].scaled(flow, 1, math.huge)
	end
	local done, still = step(idle, flow, delta)
	if not done then
		-- it has an update of its own after all, which counts that itself
		build.timeScaleDuration, build.timeScale, idle.boosts[place] = before, scale, idle.pass - 1
	elseif left <= 0 and build.timeScale == 1 then
		untouched[build] = nil
		rescale(idle, place, 1)
	end
	return done, still
end

-- It is the turn to be asked of one that rests but for its liquid, and nothing flowed if it is `still`: whether it can rest wholly. One yes is
-- enough, as nothing that it goes by has changed since the turn before.
function Idle.calm(idle: Idle, build: any, place: number, still: boolean)
	local flow = idle.pours[place]
	flow[STILL] = if still then flow[STILL] + 1 else 0
	local does = pouring[flow[1]]
	if flow[STILL] < does.calm then
		return
	end
	flow[STILL] = 0
	settle(idle, build, place)
	local ticks = build:idleFor(does.resumes)
	if ticks >= LEAST and idle.pours[place] then
		idle.pours[place], build.pours = false, false
		idle.pauses[place] = does.resumes and flow
		idle.owns[place], idle.paces[place] = idle.clock + ticks, build.timeScale
		idle.untils[place] = math.min(idle.owns[place], ends(build, idle.clock))
		idle.forever[place] = ticks >= FOREVER
	end
end

-- Whether any team began to cheat, or stopped, since it was last asked: then consumers go by other rules. So do turrets by
-- the world's rules for fog and for the cores that are nobody's, unloaders by whether they may empty a core, and factories
-- by the units that are banned.
function Idle.cheating(idle: Idle, active: any, rules: any): boolean
	local cheats = if rules.fog then "fog " else ""
	if rules.coreCapture then
		cheats ..= "capture "
	end
	if rules.allowCoreUnloaders then
		cheats ..= "unload "
	end
	if rules.bannedUnits.size > 0 or rules.unitWhitelist then
		cheats ..= if rules.unitWhitelist then "only " else "no "
		for _, unit in rules.bannedUnits do
			cheats ..= `{unit.id} `
		end
	end
	for _, data in active do
		local own = data.team:rules()
		if own.cheat then
			cheats ..= `{data.team.id} `
		end
		-- what units cost, by which factories take items
		local cost = rules.unitCostMultiplier * own.unitCostMultiplier
		if cost ~= 1 then
			cheats ..= `{data.team.id}: {cost} `
		end
		-- when factories begin
		local begins = rules.unitFactoryActivationDelay + own.unitFactoryActivationDelay
		if begins ~= 0 then
			cheats ..= `{data.team.id}: from {begins} `
		end
	end
	local changed = cheats ~= idle.cheats
	idle.cheats = cheats
	return changed
end

Idle.EVERY = EVERY
Idle.NEW, Idle.NEWLY = NEW, NEWLY
-- How often a client looks for units that a turret may wait for, in ticks. It can change while the game runs.
Idle.LOOK = 4
Idle.KEPT, Idle.NET = KEPT, NET

--#endregion

return Idle
