--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Drills, crafters and generators whose updates are done from a list, as LiquidFlow.luau does them for those that pass a liquid on: the ones that take
-- or make a liquid, which they do in each update, and drills that make an item every few ticks. All others rest between two items.
--
-- Such a one is in full work: it has all the power, the liquids and the items that it needs. Each turn first asks whether that is so still, from the
-- few numbers that it goes by, and then does what the update would: the liquids go, and the warmup, the progress and what it makes come. Whatever is
-- not as usual (it lacks something, it is full, an item is done) has an update of its own, which the step leaves everything as it was for.
--
-- What it goes by is read in each turn, so nobody has to wake it for that. What a Flow keeps holds until the building is woken.
local BuildingComp: any = require("../../../entities/comp/BuildingComp")
local ConsumePower: any = require("../../consumers/ConsumePower")
local Idle = require("../../../entities/Idle")
local LiquidFlow: any = require("../liquid/LiquidFlow")
local Mathf = require("../../../arc/math/Mathf")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local WorkFlow = {}

-- A drill that has nothing to do for so many ticks but to drill the next item rests until then.
WorkFlow.RESTS = 16

-- A list, as LiquidFlow's. BUILD and STILL are where Idle looks for them. What is where, first for all:
local STEP, ENDS, SCALE = 1, 2, 3
-- Its PowerModule, or false if it takes none. Its LiquidModule and the `liquids` in it, its ItemModule and the `items` in it, or false.
local POWER, MODULE, LIQUIDS, ITEMS, HELD = 4, 5, 6, 7, 8
local BUILD, STILL = 9, 10
-- The items that it needs, by slot and amount in turn, or false. The times of its timers.
local NEEDS, TIMES = 11, 12
-- Fields of the building: progressField or generateTime, warmupField, and totalProgressField, totalTime or timeDrilled.
local PROGRESS, WARMUP, TOTAL = 13, 14, 15

-- A crafter's: 1 / craftTime, for each liquid that it makes a LiquidFlow and the amount, in turn, and for each item that one and the amount.
local WHOLE, MAKES, PUTS = 16, 17, 18
-- A generator's: itemDuration with its multiplier, and whether it burns items.
local LASTS, ITEMED = 16, 17
-- A drill's: its item, how much ore is under it, the ticks that an item takes, the speed at which it works, whether it did in its last turn,
-- lastDrillSpeed, the slot of what would speed it up and isn't there, or false, and whether nobody took anything the last time. Even without
-- it, an update has that liquid be the current one.
local ITEM, ORES, DELAY, SPEED, RUNS, SHOWN, DRY, VAIN = 16, 17, 18, 19, 20, 21, 22, 23

-- A landing pad's: 0 or 1, by whether there is the water for a landing, and then the slot and the amount of that. How long it cools down.
local WET, WATER, ENOUGH, COOLS = 16, 17, 18, 19

-- From here on the liquids that it takes: slot, amount for each tick and the liquid, in turn.
local TAKES = 24
local TAKE = 3

local ALMOST = f32(0.001)

--#region steps

-- Whether it has its power, its items and what `scaled` ticks take of each liquid, which it then takes: the first half of an update
-- (BuildingComp.updateConsumption). Nothing is changed if not.
local function gets(flow: { any }, scaled: number): boolean
	local power, needs = flow[POWER], flow[NEEDS]
	if power and power.status ~= 1 then
		return false
	end
	if needs then
		local held: { number } = flow[HELD]
		for i = 1, #needs, 2 do
			if held[needs[i]] < needs[i + 1] then
				return false
			end
		end
	end
	local liquids: { number }, last = flow[LIQUIDS], #flow
	for at = TAKES, last, TAKE do
		if not (f32(liquids[flow[at]] / f32(flow[at + 1] * scaled)) >= 1) then
			return false
		end
	end
	for at = TAKES, last, TAKE do
		-- LiquidModule.remove
		local module, slot, liquid = flow[MODULE], flow[at], flow[at + 2]
		local held = liquids[slot]
		local new = f32(held - f32(flow[at + 1] * scaled))
		if new ~= held or module.currentField ~= liquid then
			if module.watch then
				Idle.stirOthers(module, flow[BUILD])
			end
			liquids[slot], module.currentField = new, liquid
		end
	end
	return true
end

-- Interval.get.
local function due(times: { number }, id: number, ticks: number): boolean
	local now, last = Time.time, times[id + 1]
	if f32(now - last) >= ticks or now < last then
		times[id + 1] = now
		return true
	end
	return false
end

-- GenericCrafterBuild.updateTile, between two crafts.
local function crafts(idle: any, flow: { any }, delta: number): (boolean, boolean)
	local build, scale = flow[BUILD], flow[SCALE]
	local scaled = f32(delta * scale)
	local makes: { any }, puts: { any } = flow[MAKES], flow[PUTS]
	if idle.clock >= flow[ENDS] or build.wasVisible then
		return false, false
	end
	local share = 1
	for at = 1, #makes, 2 do
		local held, capacity = LiquidFlow.holds(makes[at])
		if not held or held >= f32(capacity - ALMOST) then
			-- it is full
			return false, false
		end
		share = math.min(share, f32(f32(capacity - held) / f32(makes[at + 1] * scaled)))
	end
	local block = build.block
	for at = 1, #puts, 2 do
		if f32(flow[HELD][puts[at].id + 1] + puts[at + 1]) > block.itemCapacity then
			return false, false
		end
	end
	local progress = f32(flow[PROGRESS] + f32(f32(flow[WHOLE] * scaled) * share))
	if progress >= 1 or not gets(flow, scaled) then
		return false, false
	end
	flow[PROGRESS] = progress
	local warmup = flow[WARMUP]
	if warmup ~= 1 then
		warmup = Mathf.approachDelta(warmup, 1, block.warmupSpeed)
		flow[WARMUP] = warmup
	end
	flow[TOTAL] = f32(flow[TOTAL] + f32(warmup * delta))
	local made = f32(scaled * share)
	for at = 1, #makes, 2 do
		LiquidFlow.fill(makes[at], f32(makes[at + 1] * made))
	end
	-- dumpOutputs
	if #puts > 0 and due(flow[TIMES], block.timerDump, f32(block.dumpTime / scale)) then
		for at = 1, #puts, 2 do
			local item = puts[at]
			if flow[HELD][item.id + 1] > 0 then
				for _ = 1, math.max(1, Mathf.round(puts[at + 1])) do
					if not build:dump(item) then
						break
					end
				end
			end
		end
	end
	for at = 1, #makes, 2 do
		LiquidFlow.give(makes[at])
	end
	return true, false
end

-- ConsumeGeneratorBuild.updateTile, until its item is burnt.
local function burns(idle: any, flow: { any }, delta: number): (boolean, boolean)
	local build, scaled, left = flow[BUILD], f32(delta * flow[SCALE]), flow[PROGRESS]
	if idle.clock >= flow[ENDS] or (flow[ITEMED] and left <= 0) or not gets(flow, scaled) then
		return false, false
	end
	local block, warmup = build.block, flow[WARMUP]
	if warmup ~= 1 then
		warmup = Mathf.lerpDelta(warmup, 1, block.warmupSpeed)
		flow[WARMUP] = warmup
	end
	flow[TOTAL] = f32(flow[TOTAL] + f32(warmup * delta))
	flow[PROGRESS] = f32(left - f32(scaled / flow[LASTS]))
	if Mathf.chanceDelta(block.effectChance) then
		local range = block.generateEffectRange
		local ex = f32(build.x + Mathf.range(range))
		block.generateEffect:at(ex, f32(build.y + Mathf.range(range)))
	end
	return true, false
end

local back: (flow: { any }) -> ()

-- DrillBuild.updateTile.
local function drills(idle: any, flow: { any }, delta: number): (boolean, boolean)
	local build, scale, items, slot = flow[BUILD], flow[SCALE], flow[ITEMS], flow[ITEM].id + 1
	local scaled, block, dry = f32(delta * scale), build.block, flow[DRY]
	local capacity = block.itemCapacity
	local runs = items.totalField < capacity
	if
		idle.clock >= flow[ENDS]
		or build.wasVisible
		or (dry and (flow[LIQUIDS][dry] ~= 0 or flow[MODULE].currentField.id ~= dry - 1))
	then
		return false, false
	elseif runs then
		if
			flow[VAIN]
			and #flow < TAKES
			and flow[WARMUP] == flow[SPEED]
			and (flow[DELAY] - flow[PROGRESS]) / (scale * flow[ORES]) > WorkFlow.RESTS
		then
			-- it can rest until the next item, which is long
			return false, false
		elseif not gets(flow, scaled) then
			return false, false
		end
	elseif flow[POWER] and flow[POWER].status ~= 1 then
		return false, false
	end
	if runs ~= flow[RUNS] then
		flow[RUNS] = runs
		build.efficiency = if runs then 1 else 0
		build.optionalEfficiency = if runs and not dry then 1 else 0
	end
	if due(flow[TIMES], block.timerDump, f32(block.dumpTime / scale)) then
		flow[VAIN] = items.totalField == 0 or not build:dump(if flow[HELD][slot] > 0 then flow[ITEM] else nil)
	end
	local warmup, still = flow[WARMUP], flow[VAIN]
	flow[TOTAL] = f32(flow[TOTAL] + f32(warmup * scaled))
	if runs then
		local speed, ores, delayed = flow[SPEED], flow[ORES], flow[DELAY]
		flow[SHOWN] = f32(f32(f32(speed * ores) * warmup) / delayed)
		if warmup ~= speed then
			warmup = Mathf.approachDelta(warmup, speed, block.warmupSpeed)
			flow[WARMUP] = warmup
		end
		local progress = f32(flow[PROGRESS] + f32(f32(f32(scaled * ores) * speed) * warmup))
		if Mathf.chanceDelta(f32(block.updateEffectChance * warmup)) then
			local ex = f32(build.x + Mathf.range(f32(block.size * 2)))
			block.updateEffect:at(ex, f32(build.y + Mathf.range(f32(block.size * 2))))
		end
		if progress >= delayed then
			for _ = 1, math.floor(f32(progress / delayed)) do
				build:offload(flow[ITEM])
			end
			progress = math.fmod(progress, delayed)
		end
		flow[PROGRESS] = progress
		still = false
	else
		still = still and warmup == 0
		flow[SHOWN] = 0
		if warmup ~= 0 then
			flow[WARMUP] = Mathf.approachDelta(warmup, 0, block.warmupSpeed)
		end
	end
	if build.pours ~= flow then
		-- somebody who got an item woke it, which settled it for the first half of this turn
		back(flow)
	end
	return true, still
end

-- LandingPadBuild.updateTile, while it gives away what has landed (handleLanding wakes it). That what is left is more than goes in a turn has it wait for no landing.
local function lands(idle: any, flow: { any }, delta: number): (boolean, boolean)
	local build, scaled, items = flow[BUILD], f32(delta * flow[SCALE]), flow[ITEMS]
	local total = items.totalField
	if
		idle.clock >= flow[ENDS]
		or total <= build.dumpAccum + scaled
		or flow[WET] ~= (if flow[LIQUIDS][flow[WATER]] >= flow[ENOUGH] then 1 else 0)
	then
		return false, false
	end
	build:updateTimers()
	local config = build.configField
	local _, vain = build:dumpAccumulate(if config == nil or flow[HELD][config.id + 1] ~= total then nil else config)
	local cooldown = build.cooldown
	if cooldown > 0 then
		build.cooldown = math.max(f32(cooldown - f32(scaled / flow[COOLS])), 0)
	end
	return true, vain
end

-- Has the fields of the building be what they are here.
function back(flow: { any })
	local build, step = flow[BUILD], flow[STEP]
	if step == lands then
		-- they are there
		return
	end
	build.warmupField = flow[WARMUP]
	if step == crafts then
		build.progressField, build.totalProgressField = flow[PROGRESS], flow[TOTAL]
	elseif step == burns then
		build.generateTime, build.totalTime = flow[PROGRESS], flow[TOTAL]
	else
		build.progressField, build.timeDrilled, build.lastDrillSpeed = flow[PROGRESS], flow[TOTAL], flow[SHOWN]
	end
end

--#endregion
--#region coming

-- By BuildingComp.consumePlan.
local POWERED, LIQUID, ITEMED_KIND, CONSUMER = 1, 2, 3, 4

-- What a Flow of this one begins with, or nil if it lacks something now, or its consumers are others than those that the steps know. `optional`
-- has some of the liquids be there or not, and `itself` says that the class knows how it has its items.
local function new(build: any, step: any, optional: boolean, itself: boolean): { any }?
	local block, class = build.block, getmetatable(build)
	local plan, module, items = block.consumePlan, build.liquids, build.items
	if
		not Vars.headless
		or Vars.net:client()
		or not plan
		or not build.enabled
		or build.wasVisible
		or class.productionValid ~= BuildingComp.productionValid
		or class.updateConsumption ~= BuildingComp.updateConsumption
		or (plan[1] and not itself)
		or (module and module.flow ~= nil)
		or build:cheating()
	then
		return nil
	end
	local flow: { any } = table.create(TAKES + 2 * TAKE - 1, false)
	for at = #flow, TAKES, -1 do
		-- room for two, and none yet
		flow[at] = nil
	end
	flow[STEP], flow[ENDS], flow[SCALE], flow[BUILD], flow[STILL] = step, math.huge, build.timeScale, build, 0
	flow[MODULE], flow[LIQUIDS] = module or false, if module then module.liquids else false
	flow[ITEMS], flow[HELD] = items or false, if items then items.items else false
	flow[TIMES] = build.timerField.times
	for at = 5, #plan, CONSUMER do
		local kind, cons = plan[at], plan[at + 1]
		if at >= plan[4] then
			if kind ~= LIQUID or not module then
				return nil
			end
			table.move({ plan[at + 2], plan[at + 3], cons.liquid }, 1, TAKE, #flow + 1, flow)
		elseif kind == POWERED then
			if cons ~= block.consPower or cons.efficiency ~= ConsumePower.efficiency or cons.buffered then
				return nil
			end
			flow[POWER] = build.power
			-- Whether it is to have power changes with what it holds, and so its graph has to ask in each update: it keeps only what one needs
			-- whose power is watched (PowerGraph's steadyAsk).
			if Idle.unwatch(build.power, build) then
				return nil
			end
		elseif kind == ITEMED_KIND then
			if flow[NEEDS] then
				return nil
			end
			flow[NEEDS] = plan[at + 2]
		elseif not (kind == LIQUID and (optional or at < plan[3])) and not itself then
			return nil
		end
	end
	return flow
end

-- Each of these is asked after an update of the building (Idle.ask), and answers with its Flow, or nil if it isn't in full work, or rests between two
-- items.

function WorkFlow.ofCrafter(build: any): { any }?
	local block = build.block
	local puts, makes = block.outputItems, block.outputLiquids
	if
		build.efficiency ~= 1
		or not build.shouldConsumePower
		or (makes ~= nil and (puts ~= nil or block.ignoreLiquidFullness or (block.dumpExtraLiquid and #makes > 1)))
		or (makes == nil and block.consumePlan and #block.consumePlan < block.consumePlan[4])
	then
		return nil
	end
	local flow = new(build, crafts, false, false)
	if flow == nil then
		return nil
	end
	flow[MAKES], flow[PUTS] = {}, {}
	for i, output in makes or {} do
		local pour = if (block.liquidOutputDirections[i] or -1) == -1
			then LiquidFlow.gives(build, output.liquid, 2)
			else nil
		if pour == nil then
			return nil
		end
		table.insert(flow[MAKES], pour)
		table.insert(flow[MAKES], output.amount)
	end
	for _, output in puts or {} do
		table.insert(flow[PUTS], output.item)
		table.insert(flow[PUTS], output.amount)
	end
	flow[WHOLE] = f32(1 / block.craftTime)
	flow[PROGRESS], flow[WARMUP], flow[TOTAL] = build.progressField, build.warmupField, build.totalProgressField
	return flow
end

function WorkFlow.ofGenerator(build: any): { any }?
	local block = build.block
	if
		build.efficiency ~= 1
		or not build.shouldConsumePower
		or block.outputLiquid ~= nil
		or block.filterItem ~= nil
		or block.filterLiquid ~= nil
		or build.productionEfficiency ~= build.efficiencyMultiplier
	then
		return nil
	end
	local flow = new(build, burns, false, true)
	if flow == nil or #flow < TAKES then
		return nil
	end
	flow[LASTS], flow[ITEMED] = f32(block.itemDuration * build.itemDurationMultiplier), block.hasItems
	flow[PROGRESS], flow[WARMUP], flow[TOTAL] = build.generateTime, build.warmupField, build.totalTime
	return flow
end

-- `delayed` is getDrillTime of its item.
function WorkFlow.ofDrill(build: any, delayed: number): { any }?
	local item, runs, optional = build.dominantItem, build.efficiency == 1, build.optionalEfficiency
	if
		item == nil
		or build.dominantItems <= 0
		or not (runs or build.efficiency == 0)
		or build.potentialEfficiency ~= 1
		or not build.shouldConsumePower
	then
		return nil
	end
	local flow = new(build, drills, true, false)
	if flow == nil then
		return nil
	end
	if #flow >= TAKES then
		local slot = flow[TAKES]
		if #flow >= TAKES + TAKE then
			return nil
		elseif flow[LIQUIDS][slot] == 0 and flow[MODULE].currentField == flow[TAKES + 2] and optional == 0 then
			flow[DRY] = slot
			for at = #flow, TAKES, -1 do
				flow[at] = nil
			end
		elseif runs and optional ~= 1 then
			return nil
		end
	end
	flow[ITEM], flow[ORES], flow[DELAY], flow[RUNS] = item, build.dominantItems, delayed, runs
	-- drillSpeed
	flow[SPEED] = if #flow >= TAKES then f32(Mathf.lerp(1, build.block.liquidBoostIntensity, 1)) else 1
	flow[PROGRESS], flow[WARMUP], flow[TOTAL] = build.progressField, build.warmupField, build.timeDrilled
	flow[SHOWN] = build.lastDrillSpeed
	return flow
end

function WorkFlow.ofPad(build: any): { any }?
	local block, efficiency = build.block, build.efficiency
	if
		build.arriving ~= nil
		or build.items.totalField == 0
		or not (efficiency == 0 or efficiency == 1)
		or build.potentialEfficiency ~= efficiency
	then
		return nil
	end
	local flow = new(build, lands, true, true)
	if flow == nil or #flow >= TAKES then
		return nil
	end
	flow[WET], flow[WATER], flow[ENOUGH] = efficiency, block.consumeLiquid.id + 1, block.consumeLiquidAmount
	flow[COOLS] = block.cooldownTime
	return flow
end

--#endregion

local function scaled(flow: { any }, scale: number, ends: number)
	flow[SCALE], flow[ENDS] = scale, ends
end

Idle.pouring({ crafts, burns, drills, lands }, { back = back, scaled = scaled, calm = 1, ends = ENDS, twice = true })

return WorkFlow
