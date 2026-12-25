--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Buildings that do nothing but pass their liquid on: routers, containers, tanks, bridges and pumps. A large base has more than a thousand
-- that never come to rest, since something always flows, and an update of one costs far more than its flow: the building, its class, its block,
-- its consumers and the question whether it can rest are all over the memory. So to Idle such a building rests, with all that this brings: what
-- wakes one that rests wakes it, and who reads its fields settles it. Only its flow is done in its turn (`run`), from a list of whom it gives
-- to, by the sums of BuildingComp.dumpLiquid and moveLiquid.
--
-- The liquids themselves stay where they are, in the LiquidModules, so whoever reads or changes them needn't know. Fields of the building that
-- its updates change (a bridge's arrows, a pump's warmup) are in its Flow meanwhile, and are put back when it is settled (`back`).
--
-- What a Flow keeps of others holds until the building is woken: whom it gives to until its neighbors change, or the blocks (Idle.changed, wakeAll), who is
-- behind a junction until one of those is told of (Idle.follow), and what a bridge accepts until some bridge changes (ItemBridge.changes).
--
-- A Flow belongs to its building and to the pass over the group (Idle.Idle), so it goes when its world does.
local BuildingComp: any = require("../../../entities/comp/BuildingComp")
local ConsumePower: any = require("../../consumers/ConsumePower")
local Idle = require("../../../entities/Idle")
local ItemBridge: any = require("../distribution/ItemBridge")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local LiquidFlow = {}

-- One is a list, since a turn reads all of it, one after the other, and named fields would lie all over it. What is where:
export type Flow = { any }

-- Which of the steps below is its own, the liquid and its place in each `liquids`.
local STEP, LIQUID, SLOT = 1, 2, 3
-- The building's LiquidModule, the `liquids` in it and the block's liquidCapacity.
local MODULE, LIQUIDS, CAPACITY = 4, 5, 6
-- ItemBridge.changes when it was made, if anything here goes by the bridges' links, or false.
local LINKS = 7
-- By how much what it dumps is divided.
local SCALING = 8
-- The building, and at how many of its turns to be asked nothing flowed, in a row (Idle.calm).
local BUILD, CALM = 9, 10

-- A bridge's arrows: timerCheckMoved, moved, wasMoved, timeSpeed and time of ItemBridgeBuild.
local CAME, MOVED, WAS, SPEED, TIME = 11, 12, 13, 14, 15
-- If it leads to another one: that one's LiquidModule, the `liquids` in it, its capacity, how it accepts, and this one's liquidPressure.
local THERE, OVER, MOST, ACCEPTS, PRESSURE = 16, 17, 18, 19, 20

-- A pump's: the clock's time up to which its time scale lasts, that scale, the most power that it can have (0 to 1) and whether it is to have any.
local ENDS, SCALE, STATUS, SHOULD = 11, 12, 13, 14
-- Fields of the building: efficiency (which is up to date there too), warmupField, totalProgressField or pumpTime, and consTimer or lastPump.
local EFFICIENCY, WARMUP, TURNED, LAST = 15, 16, 17, 18
-- What it pumps in a tick, or for one on solid ground from so many tiles. Then the block's warmupSpeed and consumeTime, or its
-- updateEffectChance and pumpAmount.
local RATE, FIRST_OF_BLOCK, SECOND_OF_BLOCK = 19, 20, 21

-- From here on whom it gives to, in the order in which dumpLiquid asks them: DRAIN fields each.
local DRAINS = 22

-- Of each: its `liquids`, its capacity, how it accepts, the building and its LiquidModule.
local DRAIN = 5
-- How one accepts: always, if it has this liquid or next to none, or as its acceptLiquid says. The last is one that says by itself where the
-- liquid goes, and is asked for that each time.
local TAKES, SAME, ASKS, THROUGH = 1, 2, 3, 4

local LEAST, LITTLE = f32(0.0001), f32(0.2)

--#region steps

-- LiquidModule.add, to one that isn't the flow's own.
local function add(module: any, liquids: { number }, slot: number, liquid: any, amount: number)
	if module.currentField ~= liquid or module.flow ~= nil then
		module:add(liquid, amount)
		return
	end
	local held = liquids[slot]
	local new = f32(held + amount)
	if new ~= held then
		if module.watch then
			Idle.stir(module)
		end
		liquids[slot] = new
	end
end

-- The flow's own holds another amount now. Who waits for that is told, but not the building itself.
local function hold(flow: Flow, new: number)
	local module = flow[MODULE]
	local watch = module.watch
	if watch and (watch[2] ~= nil or watch[1] ~= flow[BUILD]) then
		Idle.stirOthers(module, flow[BUILD])
	end
	flow[LIQUIDS][flow[SLOT]] = new
end

-- BuildingComp.dumpLiquid. Whether anybody got anything that shows here.
local function pour(flow: Flow): boolean
	local slot, capacity = flow[SLOT], flow[CAPACITY]
	local held = flow[LIQUIDS][slot]
	if held <= LEAST then
		return false
	end
	local before = held
	local fract = f32(held / capacity)
	for at = DRAINS, #flow, DRAIN do
		local liquids: { number }, most, kind = flow[at], flow[at + 1], flow[at + 2]
		if kind ~= THROUGH then
			local there = liquids[slot]
			local ofract = f32(there / most)
			if ofract < fract then
				local module, liquid = flow[at + 4], flow[LIQUID]
				if kind == SAME then
					local current = module.currentField
					if current ~= liquid and liquids[current.id + 1] >= LITTLE then
						continue
					end
				elseif kind == ASKS and not flow[at + 3]:acceptLiquid(flow[BUILD], liquid) then
					continue
				end
				local amount, room = f32(f32(f32(fract - ofract) * capacity) / flow[SCALING]), f32(most - there)
				if room < amount then
					amount = room
				end
				if kind == ASKS then
					flow[at + 3]:handleLiquid(flow[BUILD], liquid, amount)
				else
					add(module, liquids, slot, liquid, amount)
				end
				local new = if amount < held then f32(held - amount) else 0
				if new ~= held then
					hold(flow, new)
					held = new
				end
				fract = f32(held / capacity)
			end
			continue
		end
		-- as dumpLiquid has it, for the few of which nothing is known
		local build, liquid = flow[BUILD], flow[LIQUID]
		local other = flow[at + 3]:getLiquidDestination(build, liquid)
		local module = if other ~= nil then other.liquids else nil
		if module == nil or not other.block.hasLiquids then
			continue
		end
		local there = module.liquids[slot]
		local ofract = f32(there / other.block.liquidCapacity)
		if ofract < fract and build:canDumpLiquid(other, liquid) and other:acceptLiquid(build, liquid) then
			local amount = Num.min(
				f32(other.block.liquidCapacity - there),
				f32(f32(f32(fract - ofract) * capacity) / flow[SCALING])
			)
			other:handleLiquid(build, liquid, amount)
			local new = if amount < held then f32(held - amount) else 0
			if new ~= held then
				hold(flow, new)
				held = new
			end
			fract = f32(held / capacity)
		end
	end
	return held ~= before
end

-- Each step does what an update of the building would, in its turn (EntityGroup.update), and answers whether it did, or nothing at all is done
-- and it needs an update of its own. Second, whether nothing flowed, so that it may come to rest. What it gives may wake the building itself,
-- which settles it: so a step changes the Flow before it gives, and at most the liquids after that.

local function router(_idle: any, flow: Flow, _delta: number): (boolean, boolean)
	if flow[MODULE].currentField ~= flow[LIQUID] or (flow[LINKS] and flow[LINKS] ~= ItemBridge.changes) then
		return false, false
	end
	return true, not pour(flow)
end

-- The arrows of a bridge (ItemBridgeBuild.updateTile).
local function arrows(flow: Flow, delta: number)
	local now, came = Time.time, flow[CAME]
	if f32(now - came) >= 30 or now < came then
		flow[CAME], flow[WAS], flow[MOVED] = now, flow[MOVED], false
	end
	local speed, faster = flow[SPEED], if flow[WAS] then 1 else 0
	if speed ~= faster then
		speed = Mathf.approachDelta(speed, faster, f32(1 / 60))
		flow[SPEED] = speed
	end
	if speed ~= 0 then
		flow[TIME] = f32(flow[TIME] + f32(speed * delta))
	end
end

-- A bridge at the end of its line.
local function dumps(_idle: any, flow: Flow, delta: number): (boolean, boolean)
	if flow[MODULE].currentField ~= flow[LIQUID] or flow[LINKS] ~= ItemBridge.changes then
		return false, false
	end
	arrows(flow, delta)
	return true, not pour(flow)
end

-- One that leads to another (BuildingComp.moveLiquid).
local function leads(_idle: any, flow: Flow, delta: number): (boolean, boolean)
	local there, liquid = flow[THERE], flow[LIQUID]
	local current = there.currentField
	if
		flow[MODULE].currentField ~= liquid
		or flow[LINKS] ~= ItemBridge.changes
		or (current ~= liquid and flow[OVER][current.id + 1] > 0)
	then
		-- two liquids may react
		return false, false
	end
	arrows(flow, delta)
	local slot, capacity = flow[SLOT], flow[CAPACITY]
	local held, over = flow[LIQUIDS][slot], flow[OVER][slot]
	if held <= 0 then
		return true, true
	end
	local ofract = f32(over / flow[MOST])
	local fract = f32(f32(held / capacity) * flow[PRESSURE])
	local more = f32(fract - ofract)
	local amount = f32((if more > 1 then 1 else more) * capacity)
	amount = math.min(amount, held, f32(flow[MOST] - over))
	if not (amount > 0) or not flow[ACCEPTS] then
		return true, true
	end
	if amount > f32(0.05) then
		-- first, since what it gives may wake this one too, which settles it
		flow[MOVED] = true
	end
	add(there, flow[OVER], slot, liquid, amount)
	local new = f32(held - amount)
	if new ~= held then
		hold(flow, new)
	end
	return true, false
end

-- Whoever asks for a building's efficiency reads the field, and settles nobody for it.
local function works(flow: Flow, efficiency: number)
	local build = flow[BUILD]
	flow[EFFICIENCY], build.efficiency, build.optionalEfficiency = efficiency, efficiency, efficiency
end

-- What a pump's updateConsumption finds, by how much it holds: whether it is to have power. Its graph is told when that is another.
local function wants(idle: any, flow: Flow, held: number)
	local should = held < f32(flow[CAPACITY] - f32(0.01))
	if should ~= flow[SHOULD] then
		flow[SHOULD] = should
		local place = flow[BUILD].index__build + 1
		if idle.pours[place] == flow then
			Idle.forget(idle, place)
		end
	end
end

-- PumpBuild.updateTile.
local function pump(idle: any, flow: Flow, delta: number): (boolean, boolean)
	local scaled = f32(delta * flow[SCALE])
	local slot, efficiency = flow[SLOT], if flow[SHOULD] then flow[STATUS] else 0
	if
		idle.clock >= flow[ENDS]
		or (flow[LINKS] and flow[LINKS] ~= ItemBridge.changes)
		-- it uses its items then
		or (efficiency > 0 and f32(flow[LAST] + scaled) >= flow[SECOND_OF_BLOCK])
	then
		return false, false
	end
	local warmup, target = flow[WARMUP], 0
	if efficiency > 0 then
		local held = flow[LIQUIDS][slot]
		local most = math.min(f32(flow[CAPACITY] - held), f32(flow[RATE] * f32(efficiency * scaled)))
		local new = f32(held + most)
		if new ~= held then
			hold(flow, new)
		end
		flow[LAST] = f32(flow[LAST] + scaled)
		target = if most > f32(0.001) then 1 else 0
	end
	if warmup ~= target then
		warmup = Mathf.approachDelta(warmup, target, flow[FIRST_OF_BLOCK])
		flow[WARMUP] = warmup
	end
	if efficiency ~= flow[EFFICIENCY] then
		works(flow, efficiency)
	end
	flow[TURNED] = f32(flow[TURNED] + f32(warmup * delta))
	local flows = pour(flow)
	wants(idle, flow, flow[LIQUIDS][slot])
	return true, not flows and warmup == 0
end

-- SolidPumpBuild.updateTile.
local function solid(idle: any, flow: Flow, delta: number): (boolean, boolean)
	if idle.clock >= flow[ENDS] or (flow[LINKS] and flow[LINKS] ~= ItemBridge.changes) then
		return false, false
	end
	local build = flow[BUILD]
	local block, scaled = build.block, f32(delta * flow[SCALE])
	local slot, capacity, warmup = flow[SLOT], flow[CAPACITY], flow[WARMUP]
	local held, efficiency = flow[LIQUIDS][slot], if flow[SHOULD] then flow[STATUS] else 0
	-- one that is to have power is less full than that
	if efficiency > 0 then
		local attribute = block.attribute
		local fraction = Num.max(f32(flow[RATE] + (if attribute == nil then 0 else attribute:env())), 0)
		local most =
			math.min(f32(capacity - held), f32(f32(f32(flow[SECOND_OF_BLOCK] * scaled) * fraction) * efficiency))
		local new = f32(held + most)
		if new ~= held then
			hold(flow, new)
		end
		flow[LAST] = f32(most / delta)
		if warmup ~= 1 then
			warmup = Mathf.lerpDelta(warmup, 1, f32(0.02))
		end
		if Mathf.chance(f32(scaled * flow[FIRST_OF_BLOCK])) then
			block.updateEffect:at(
				f32(build.x + Mathf.range(f32(block.size * 2))),
				f32(build.y + Mathf.range(f32(block.size * 2)))
			)
		end
	else
		if warmup ~= 0 then
			warmup = Mathf.lerpDelta(warmup, 0, f32(0.02))
		end
		flow[LAST] = 0
	end
	flow[WARMUP] = warmup
	if efficiency ~= flow[EFFICIENCY] then
		works(flow, efficiency)
	end
	flow[TURNED] = f32(flow[TURNED] + f32(warmup * f32(efficiency * scaled)))
	local flows = pour(flow)
	wants(idle, flow, flow[LIQUIDS][slot])
	return true, not flows and efficiency == 0
end

-- Has the fields of the building be what they are here.
local function back(flow: Flow)
	local build, step = flow[BUILD], flow[STEP]
	if step == router then
		return
	elseif step == dumps or step == leads then
		build.timerField.times[build.block.timerCheckMoved + 1] = flow[CAME]
		build.moved, build.wasMoved, build.timeSpeed, build.time = flow[MOVED], flow[WAS], flow[SPEED], flow[TIME]
		return
	end
	build.warmupField = flow[WARMUP]
	if step == pump then
		build.totalProgressField, build.consTimer = flow[TURNED], flow[LAST]
	else
		build.pumpTime, build.lastPump = flow[TURNED], flow[LAST]
	end
end

--#endregion
--#region coming

-- The classes whose acceptLiquid goes by the liquid that is there, and what else it asks of the source: true if nothing.
local alike: { [any]: ((other: any, source: any) -> boolean) | true } = {}

-- For an acceptLiquid that says yes to the liquid that is there, or to any if that is next to none. `asks` is what else it goes by. That answer
-- has to hold until some bridge changes.
function LiquidFlow.accepting(acceptLiquid: any, asks: ((other: any, source: any) -> boolean)?)
	alike[acceptLiquid] = asks or true
end

-- How `other` accepts the liquid from `source`, or nil if it never does. And whether that goes by the bridges.
local function acceptance(other: any, source: any, liquid: any): (number?, boolean)
	if other.acceptLiquid == BuildingComp.acceptLiquid then
		if not other:acceptLiquid(source, liquid) then
			return nil, false
		end
		return if other.handleLiquid == BuildingComp.handleLiquid then TAKES else ASKS, false
	end
	local asks = alike[other.acceptLiquid]
	if asks == nil or other.handleLiquid ~= BuildingComp.handleLiquid then
		return ASKS, false
	elseif asks == true then
		return SAME, false
	end
	return if (asks :: (any, any) -> boolean)(other, source) then SAME else nil, true
end

-- Who gets what is given to a junction, and the last junction before it. Nil if nobody would tell of a change.
local function behind(build: any, junction: any): (any, any)
	local source = build
	-- a few in a row at most
	for _ = 1, 8 do
		local next = junction.leadsTo ~= nil and junction:leadsTo(source)
		if not next then
			return nil, nil
		end
		Idle.follow(junction, build)
		if next.getLiquidDestination == BuildingComp.getLiquidDestination then
			Idle.follow(next, build)
			return next, junction
		end
		source, junction = junction, next
	end
	return nil, nil
end

-- Whom it gives to, in the order in which BuildingComp.dumpLiquid asks them, which begins at cdump. False if that isn't worked out yet.
local function drain(flow: Flow): boolean
	local build, liquid = flow[BUILD], flow[LIQUID]
	local each = BuildingComp.DRAIN
	local near = build.near
	local all: { any } = near and near[flow[SLOT]] or BuildingComp.drainsOf(build, liquid)
	local size, count, first = all[1], #all, build.cdump
	if size == 0 or count == 1 then
		return true
	elseif first >= size then
		return false
	end
	local at = 2
	while at <= count and all[at] < first do
		at += each
	end
	for _ = 2, count, each do
		if at > count then
			at = 2
		end
		local other, module = all[at + 1], all[at + 2]
		at += each
		local kind: number?, linked = THROUGH, false
		if module then
			kind, linked = acceptance(other, build, liquid)
		else
			local next, last = behind(build, other)
			-- one that refuses has the junction get it, which takes nothing itself
			if next ~= nil and acceptance(last, build, liquid) == nil then
				local byLast, byLinks = acceptance(next, last, liquid)
				kind, linked = acceptance(next, build, liquid)
				linked = linked or byLinks
				if next.liquids == nil or not next.block.hasLiquids or byLast == nil then
					kind = nil
				elseif byLast == ASKS or kind == ASKS then
					kind = THROUGH
				else
					module = next.liquids
					if kind ~= nil and build.canDumpLiquid ~= BuildingComp.canDumpLiquid then
						-- a bridge's, which goes by the links
						kind = if build:canDumpLiquid(next, liquid) then kind else nil
					end
					other = next
				end
			end
		end
		if linked then
			flow[LINKS] = ItemBridge.changes
		end
		if kind ~= nil then
			local to = #flow
			flow[to + 1], flow[to + 2] = if module then module.liquids else false, other.block.liquidCapacity
			flow[to + 3], flow[to + 4], flow[to + 5] = kind, other, module or false
		end
	end
	return true
end

-- What one flow of `liquid` begins with, or nil if this building can't have one now.
local function new(build: any, liquid: any, step: any, scaling: number): Flow?
	local module, rules = build.liquids, Vars.state.rules
	if
		not Vars.headless
		or Vars.net:client()
		or not build.enabled
		or module.currentField ~= liquid
		or module.flow ~= nil
		or (rules.sector ~= nil and not liquid.unlocked and build.team == rules.defaultTeam)
	then
		return nil
	end
	local flow: Flow = table.create(DRAINS + 4 * DRAIN - 1, false)
	flow[STEP], flow[LIQUID], flow[SLOT] = step, liquid, liquid.id + 1
	flow[MODULE], flow[LIQUIDS], flow[CAPACITY] = module, module.liquids, build.block.liquidCapacity
	flow[SCALING], flow[BUILD], flow[CALM] = scaling, build, 0
	for at = #flow, DRAINS, -1 do
		-- room for four, and nobody there yet
		flow[at] = nil
	end
	return flow
end

-- Whether all that it uses is power, or nothing, and how much of what it wants it has: 0 to 1. Nil if it isn't so, or if its last update had
-- another status.
local function powered(build: any): number?
	local block, class = build.block, getmetatable(build)
	local consumers = block.consumers
	local plan = block.consumePlan
	if
		plan == nil
		or plan[1]
		or #consumers > 1
		or class.productionValid ~= BuildingComp.productionValid
		or class.updateConsumption ~= BuildingComp.updateConsumption
		or not build.shouldConsumePower
	then
		return nil
	end
	local cons, status = consumers[1], 1
	if cons ~= nil and not build:cheating() then
		if cons ~= block.consPower or cons.efficiency ~= ConsumePower.efficiency or cons.buffered then
			return nil
		end
		status = f32(Num.min(1, build.power.status))
	end
	return if build.potentialEfficiency == status then status else nil
end

-- Each of these is asked after an update of the building (Idle.ask), and answers with its Flow, or nil if an update does more now.

function LiquidFlow.ofRouter(build: any): Flow?
	local plan = build.block.consumePlan
	if
		build.timeScale ~= 1
		or not plan
		or not plan[2]
		or build.efficiency ~= 1
		or build.optionalEfficiency ~= 1
		or build.potentialEfficiency ~= 1
		or not build.shouldConsumePower
	then
		return nil
	end
	local flow = new(build, build.liquids.currentField, router, 2)
	return if flow ~= nil and drain(flow) then flow else nil
end

function LiquidFlow.ofBridge(build: any): Flow?
	local status = powered(build)
	local other = build.linkBuild
	if
		status == nil
		or build.timeScale ~= 1
		or build.linksAt ~= ItemBridge.changes
		or build.hadValidLink ~= (other ~= false)
	then
		return nil
	end
	-- whether it is to have power goes by whether it had a link in the update before
	local efficiency = if build:shouldConsume() then status else 0
	if build.efficiency ~= efficiency or build.optionalEfficiency ~= efficiency then
		return nil
	end
	local liquid = build.liquids.currentField
	local flow = new(build, liquid, if other then leads else dumps, 1)
	if flow == nil then
		return nil
	end
	if other then
		if
			efficiency ~= status
			or build.warmupField ~= status
			or status < 0.25
			or other.getLiquidDestination ~= BuildingComp.getLiquidDestination
			or other.team ~= build.team
			or (liquid.blockReactive and liquid.flammability > f32(0.3) and liquid.temperature > f32(0.7))
		then
			return nil
		end
		local kind = acceptance(other, build, liquid)
		if kind ~= nil and kind ~= SAME then
			return nil
		end
		flow[THERE], flow[OVER], flow[MOST] = other.liquids, other.liquids.liquids, other.block.liquidCapacity
		flow[ACCEPTS], flow[PRESSURE] = kind ~= nil, build.block.liquidPressure
	elseif build.warmupField ~= 0 or not drain(flow) then
		return nil
	end
	-- with its power, its status holds
	if Idle.steady(build, true) == 0 then
		return nil
	end
	flow[LINKS] = ItemBridge.changes
	flow[CAME] = build.timerField.times[build.block.timerCheckMoved + 1]
	flow[MOVED], flow[WAS], flow[SPEED], flow[TIME] = build.moved, build.wasMoved, build.timeSpeed, build.time
	return flow
end

local function ofPump(build: any, liquid: any, step: any): Flow?
	local status = powered(build)
	if status == nil or build.timeScale < 1 then
		return nil
	end
	local flow = new(build, liquid, step, 2)
	-- its own liquids are watched too: somebody else may drain them, and it is to have power by them
	if flow == nil or not drain(flow) or Idle.steady(build) == 0 then
		return nil
	end
	flow[ENDS] = math.huge
	flow[STATUS], flow[SCALE], flow[SHOULD] = status, build.timeScale, build:shouldConsume()
	flow[EFFICIENCY], flow[WARMUP] = build.efficiency, build.warmupField
	return flow
end

function LiquidFlow.ofPump(build: any): Flow?
	local flow = if build.liquidDrop == nil then nil else ofPump(build, build.liquidDrop, pump)
	if flow ~= nil then
		flow[RATE] = f32(build.amount * build.block.pumpAmount)
		flow[FIRST_OF_BLOCK], flow[SECOND_OF_BLOCK] = build.block.warmupSpeed, build.block.consumeTime
		flow[TURNED], flow[LAST] = build.totalProgressField, build.consTimer
	end
	return flow
end

function LiquidFlow.ofSolidPump(build: any): Flow?
	local flow = ofPump(build, build.block.result, solid)
	if flow ~= nil then
		flow[RATE] = f32(build.validTiles + build.boost)
		flow[FIRST_OF_BLOCK], flow[SECOND_OF_BLOCK] = build.block.updateEffectChance, build.block.pumpAmount
		flow[TURNED], flow[LAST] = build.pumpTime, build.lastPump
	end
	return flow
end

-- For one that makes a liquid and does more besides (WorkFlow.luau): whom it gives that to. Nil if it can't have a Flow now.
function LiquidFlow.gives(build: any, liquid: any, scaling: number): Flow?
	local flow = new(build, liquid, router, scaling)
	return if flow ~= nil and drain(flow) then flow else nil
end

-- How much of its liquid it holds, or nil if whom it gives to has to be worked out again. And how much it can.
function LiquidFlow.holds(flow: Flow): (number?, number)
	return if flow[LINKS] and flow[LINKS] ~= ItemBridge.changes then nil else flow[LIQUIDS][flow[SLOT]], flow[CAPACITY]
end

-- It has made that much more, or as much as there is room for (GenericCrafterBuild.updateTile, LiquidModule.add).
function LiquidFlow.fill(flow: Flow, amount: number)
	local held = flow[LIQUIDS][flow[SLOT]]
	hold(flow, f32(held + math.min(amount, f32(flow[CAPACITY] - held))))
	flow[MODULE].currentField = flow[LIQUID]
end

LiquidFlow.give = pour

--#endregion

-- It has another time scale from now on, or keeps the one it has until the clock says `ends`.
local function scaled(flow: Flow, scale: number, ends: number)
	if flow[STEP] == pump or flow[STEP] == solid then
		flow[SCALE], flow[ENDS] = scale, ends
	end
end

Idle.pouring({ router, dumps, leads }, { back = back, scaled = scaled, calm = 8 })
Idle.pouring({ pump, solid }, { back = back, scaled = scaled, calm = 8, ends = ENDS })

return LiquidFlow
