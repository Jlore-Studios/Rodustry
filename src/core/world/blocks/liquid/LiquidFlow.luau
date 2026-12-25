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
-- What a Flow keeps of others holds until the building is woken: whom it gives to until its neighbors change (proximityChanged), who is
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

export type Flow = {
	build: any,
	-- Which of the steps below is its own.
	step: (idle: any, flow: Flow, delta: number) -> (boolean, boolean),
	liquid: any,
	-- The liquid's place in each `liquids`.
	slot: number,
	module: any,
	liquids: { number },
	capacity: number,
	-- By how much what it dumps is divided.
	scaling: number,
	-- Whom it gives to, in the order in which dumpLiquid asks them: DRAIN fields each.
	drains: { any },
	-- ItemBridge.changes when it was made, if anything here goes by the bridges' links, or -1.
	links: number,

	-- A bridge's: the building it leads to, that one's LiquidModule and capacity, and how it accepts. Then what its arrows go by, which are
	-- timerCheckMoved, moved, wasMoved, timeSpeed and time of ItemBridgeBuild.
	other: any,
	there: any,
	most: number,
	accepts: number?,
	came: number,
	moved: boolean,
	was: boolean,
	speed: number,
	time: number,

	-- A pump's: the most power that it can have (0 to 1), its time scale, and the clock's time up to which that lasts. What it pumps in a tick,
	-- without its efficiency, or for one on solid ground over so many tiles. Whether it is to have power. Then fields of the building:
	-- efficiency, warmupField, totalProgressField or pumpTime, and consTimer or lastPump.
	status: number,
	scale: number,
	ends: number,
	rate: number,
	should: boolean,
	efficiency: number,
	warmup: number,
	turned: number,
	last: number,
}

-- In `drains`: the other's `liquids`, its capacity, how it accepts, the building and its LiquidModule.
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
	local module = flow.module
	local watch = module.watch
	if watch and (watch[2] ~= nil or watch[1] ~= flow.build) then
		Idle.stirOthers(module, flow.build)
	end
	flow.liquids[flow.slot] = new
end

-- BuildingComp.dumpLiquid. Whether anybody got anything that shows here.
local function pour(flow: Flow): boolean
	local slot, capacity, drains = flow.slot, flow.capacity, flow.drains
	local held = flow.liquids[slot]
	if held <= LEAST then
		return false
	end
	local before = held
	local fract = f32(held / capacity)
	for at = 1, #drains, DRAIN do
		local liquids: { number }, most, kind = drains[at], drains[at + 1], drains[at + 2]
		if kind ~= THROUGH then
			local there = liquids[slot]
			local ofract = f32(there / most)
			if ofract < fract then
				local module, liquid = drains[at + 4], flow.liquid
				if kind == SAME then
					local current = module.currentField
					if current ~= liquid and liquids[current.id + 1] >= LITTLE then
						continue
					end
				elseif kind == ASKS and not drains[at + 3]:acceptLiquid(flow.build, liquid) then
					continue
				end
				local amount, room = f32(f32(f32(fract - ofract) * capacity) / flow.scaling), f32(most - there)
				if room < amount then
					amount = room
				end
				if kind == ASKS then
					drains[at + 3]:handleLiquid(flow.build, liquid, amount)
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
		local build, liquid = flow.build, flow.liquid
		local other = drains[at + 3]:getLiquidDestination(build, liquid)
		local module = if other ~= nil then other.liquids else nil
		if module == nil or not other.block.hasLiquids then
			continue
		end
		local there = module.liquids[slot]
		local ofract = f32(there / other.block.liquidCapacity)
		if ofract < fract and build:canDumpLiquid(other, liquid) and other:acceptLiquid(build, liquid) then
			local amount = Num.min(
				f32(other.block.liquidCapacity - there),
				f32(f32(f32(fract - ofract) * capacity) / flow.scaling)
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

-- Each step does what an update of the building would, and answers whether it did, or nothing at all is done and it needs an update of its
-- own. Second, whether nothing flowed, so that it may come to rest.

local function router(_idle: any, flow: Flow, _delta: number): (boolean, boolean)
	if flow.module.currentField ~= flow.liquid or (flow.links >= 0 and flow.links ~= ItemBridge.changes) then
		return false, false
	end
	return true, not pour(flow)
end

-- The arrows of a bridge (ItemBridgeBuild.updateTile).
local function arrows(flow: Flow, delta: number)
	local now, came = Time.time, flow.came
	if f32(now - came) >= 30 or now < came then
		flow.came, flow.was, flow.moved = now, flow.moved, false
	end
	local speed, faster = flow.speed, if flow.was then 1 else 0
	if speed ~= faster then
		speed = Mathf.approachDelta(speed, faster, f32(1 / 60))
		flow.speed = speed
	end
	if speed ~= 0 then
		flow.time = f32(flow.time + f32(speed * delta))
	end
end

-- A bridge at the end of its line.
local function dumps(_idle: any, flow: Flow, delta: number): (boolean, boolean)
	if flow.module.currentField ~= flow.liquid or flow.links ~= ItemBridge.changes then
		return false, false
	end
	arrows(flow, delta)
	return true, not pour(flow)
end

-- One that leads to another (BuildingComp.moveLiquid).
local function leads(_idle: any, flow: Flow, delta: number): (boolean, boolean)
	local there, liquid = flow.there, flow.liquid
	local current = there.currentField
	if
		flow.module.currentField ~= liquid
		or flow.links ~= ItemBridge.changes
		or (current ~= liquid and there.liquids[current.id + 1] > 0)
	then
		-- two liquids may react
		return false, false
	end
	arrows(flow, delta)
	local slot, capacity = flow.slot, flow.capacity
	local held, over = flow.liquids[slot], there.liquids[slot]
	if held <= 0 then
		return true, true
	end
	local ofract = f32(over / flow.most)
	local fract = f32(f32(held / capacity) * flow.build.block.liquidPressure)
	local more = f32(fract - ofract)
	local amount = f32((if more > 1 then 1 else more) * capacity)
	amount = math.min(amount, held, f32(flow.most - over))
	if not (amount > 0) or not flow.accepts then
		return true, true
	end
	add(there, there.liquids, slot, liquid, amount)
	local new = f32(held - amount)
	if new ~= held then
		hold(flow, new)
	end
	if amount > f32(0.05) then
		flow.moved = true
	end
	return true, false
end

-- What a pump's updateConsumption finds, by how much it holds: whether it is to have power. Its graph is told when that is another.
local function wants(idle: any, flow: Flow, held: number)
	local should = held < f32(flow.capacity - f32(0.01))
	if should ~= flow.should then
		flow.should = should
		local place = flow.build.index__build + 1
		if idle.pours[place] == flow then
			Idle.forget(idle, place)
		end
	end
end

-- PumpBuild.updateTile.
local function pump(idle: any, flow: Flow, delta: number): (boolean, boolean)
	local block, liquid = flow.build.block, flow.liquid
	local scaled = f32(delta * flow.scale)
	local slot, efficiency = flow.slot, if flow.should then flow.status else 0
	if
		idle.clock >= flow.ends
		or flow.module.currentField ~= liquid
		or (flow.links >= 0 and flow.links ~= ItemBridge.changes)
		-- it uses its items then
		or (efficiency > 0 and f32(flow.last + scaled) >= block.consumeTime)
	then
		return false, false
	end
	local warmup, target = flow.warmup, 0
	if efficiency > 0 then
		local held = flow.liquids[slot]
		local most = math.min(f32(flow.capacity - held), f32(flow.rate * f32(efficiency * scaled)))
		local new = f32(held + most)
		if new ~= held then
			hold(flow, new)
		end
		flow.last = f32(flow.last + scaled)
		target = if most > f32(0.001) then 1 else 0
	end
	if warmup ~= target then
		warmup = Mathf.approachDelta(warmup, target, block.warmupSpeed)
		flow.warmup = warmup
	end
	flow.efficiency = efficiency
	flow.turned = f32(flow.turned + f32(warmup * delta))
	local flows = pour(flow)
	wants(idle, flow, flow.liquids[slot])
	return true, not flows and warmup == 0
end

-- SolidPumpBuild.updateTile.
local function solid(idle: any, flow: Flow, delta: number): (boolean, boolean)
	if
		idle.clock >= flow.ends
		or flow.module.currentField ~= flow.liquid
		or (flow.links >= 0 and flow.links ~= ItemBridge.changes)
	then
		return false, false
	end
	local build = flow.build
	local block, scaled = build.block, f32(delta * flow.scale)
	local slot, capacity, warmup = flow.slot, flow.capacity, flow.warmup
	local held, efficiency = flow.liquids[slot], if flow.should then flow.status else 0
	-- one that is to have power is less full than that
	if efficiency > 0 then
		local attribute = block.attribute
		local fraction = Num.max(f32(flow.rate + (if attribute == nil then 0 else attribute:env())), 0)
		local most = math.min(f32(capacity - held), f32(f32(f32(block.pumpAmount * scaled) * fraction) * efficiency))
		local new = f32(held + most)
		if new ~= held then
			hold(flow, new)
		end
		flow.last = f32(most / delta)
		if warmup ~= 1 then
			warmup = Mathf.lerpDelta(warmup, 1, f32(0.02))
		end
		if Mathf.chance(f32(scaled * block.updateEffectChance)) then
			block.updateEffect:at(
				f32(build.x + Mathf.range(f32(block.size * 2))),
				f32(build.y + Mathf.range(f32(block.size * 2)))
			)
		end
	else
		if warmup ~= 0 then
			warmup = Mathf.lerpDelta(warmup, 0, f32(0.02))
		end
		flow.last = 0
	end
	flow.warmup, flow.efficiency = warmup, efficiency
	flow.turned = f32(flow.turned + f32(warmup * f32(efficiency * scaled)))
	local flows = pour(flow)
	wants(idle, flow, flow.liquids[slot])
	return true, not flows and efficiency == 0
end

-- Has the fields of the building be what they are here.
local function back(flow: Flow)
	local build, step = flow.build, flow.step
	if step == router then
		return
	elseif step == dumps or step == leads then
		build.timerField.times[build.block.timerCheckMoved + 1] = flow.came
		build.moved, build.wasMoved, build.timeSpeed, build.time = flow.moved, flow.was, flow.speed, flow.time
		return
	end
	build.efficiency, build.optionalEfficiency, build.warmupField = flow.efficiency, flow.efficiency, flow.warmup
	if step == pump then
		build.totalProgressField, build.consTimer = flow.turned, flow.last
	else
		build.pumpTime, build.lastPump = flow.turned, flow.last
	end
end

-- An update of one, in its turn. False if it needs one of its own.
local function run(idle: any, flow: Flow, place: number): (boolean, boolean)
	local done, still = flow.step(idle, flow, Time.delta)
	if done and idle.pours[place] ~= flow then
		-- Something woke it on the way. It had this turn, and goes on with what that left.
		back(flow)
		return true, false
	end
	return done, still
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
	local build, liquid = flow.build, flow.liquid
	local STEP = BuildingComp.DRAIN
	local near = build.near
	local all: { any } = near and near[flow.slot] or BuildingComp.drainsOf(build, liquid)
	local size, count, first = all[1], #all, build.cdump
	if size == 0 or count == 1 then
		return true
	elseif first >= size then
		return false
	end
	local at = 2
	while at <= count and all[at] < first do
		at += STEP
	end
	for _ = 2, count, STEP do
		if at > count then
			at = 2
		end
		local other, module = all[at + 1], all[at + 2]
		at += STEP
		local kind: number?, linked = THROUGH, false
		if module then
			kind, linked = acceptance(other, build, liquid)
		else
			local next, last = behind(build, other)
			-- one that refuses has the junction get it, which takes nothing itself
			if next ~= nil and acceptance(last, build, liquid) == nil then
				local byLast, first_ = acceptance(next, last, liquid)
				kind, linked = acceptance(next, build, liquid)
				linked = linked or first_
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
			flow.links = ItemBridge.changes
		end
		if kind ~= nil then
			local drains = flow.drains
			local to = #drains
			drains[to + 1], drains[to + 2] = if module then module.liquids else false, other.block.liquidCapacity
			drains[to + 3], drains[to + 4], drains[to + 5] = kind, other, module or false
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
	return {
		build = build,
		step = step,
		liquid = liquid,
		slot = liquid.id + 1,
		module = module,
		liquids = module.liquids,
		capacity = build.block.liquidCapacity,
		scaling = scaling,
		drains = {},
		links = -1,
		other = false,
		there = false,
		most = 0,
		accepts = nil,
		came = 0,
		moved = false,
		was = false,
		speed = 0,
		time = 0,
		status = 1,
		scale = 1,
		ends = math.huge,
		rate = 0,
		should = true,
		efficiency = 0,
		warmup = 0,
		turned = 0,
		last = 0,
	}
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
	local liquid = build.liquids.currentField
	local flow = new(build, liquid, if other then leads else dumps, 1)
	if flow == nil then
		return nil
	end
	if other then
		if
			build.efficiency ~= status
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
		flow.other, flow.there, flow.most, flow.accepts = other, other.liquids, other.block.liquidCapacity, kind
	elseif build.warmupField ~= 0 or not drain(flow) then
		return nil
	end
	-- with its power, its status holds
	if Idle.steady(build, true) == 0 then
		return nil
	end
	flow.links = ItemBridge.changes
	flow.came = build.timerField.times[build.block.timerCheckMoved + 1]
	flow.moved, flow.was, flow.speed, flow.time = build.moved, build.wasMoved, build.timeSpeed, build.time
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
	flow.status, flow.scale, flow.should = status, build.timeScale, build:shouldConsume()
	flow.efficiency, flow.warmup = build.efficiency, build.warmupField
	return flow
end

function LiquidFlow.ofPump(build: any): Flow?
	local flow = if build.liquidDrop == nil then nil else ofPump(build, build.liquidDrop, pump)
	if flow ~= nil then
		flow.rate = f32(build.amount * build.block.pumpAmount)
		flow.turned, flow.last = build.totalProgressField, build.consTimer
	end
	return flow
end

function LiquidFlow.ofSolidPump(build: any): Flow?
	local flow = ofPump(build, build.block.result, solid)
	if flow ~= nil then
		flow.rate = f32(build.validTiles + build.boost)
		flow.turned, flow.last = build.pumpTime, build.lastPump
	end
	return flow
end

--#endregion

Idle.pouring(run, back)

return LiquidFlow
