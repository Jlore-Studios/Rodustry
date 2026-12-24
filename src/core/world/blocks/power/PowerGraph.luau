--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/PowerGraph.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the two constructors are new(noEntity?); float steps round with Num.f32, what a building needs or makes that rests or stands still is kept, and so are the sums, a graph that nothing feeds passes over its updates, and a host may rest after a walk (Threads.rest).

-- One connected power network: its producers, consumers and batteries, the per-tick balance, and the split and
-- merge of graphs as buildings come and go. A PowerGraphUpdater entity ticks each graph; new(true) makes one
-- without it, as upstream's PowerGraph(true) does.
--
-- The translation:
--   - Every float step rounds with Num.f32, as Java's float arithmetic does, and Math.min of floats is Num.min.
--     status writes land in each building's PowerModule, which holds them as floats already.
--   - The statics (queue, outArray1, outArray2, closedSet, lastGraphID) are module locals, shared by every graph
--     as Java's are. graphID counts up and wraps as a Java int does.
--   - A building is read through the Building surface upstream's reads: block (outputsPower, consumesPower,
--     consPower), power, enabled, shouldConsumePower, and the methods getPowerProduction(), delta(), cheating(),
--     getPowerConnections(out) and pos().
local Idle = require("../../../entities/Idle")
local IntSet = require("../../../arc/struct/IntSet")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Queue = require("../../../arc/struct/Queue")
local Seq = require("../../../arc/struct/Seq")
local Threads = require("../../../arc/util/Threads")
local Time = require("../../../arc/util/Time")
local WindowedMean = require("../../../arc/math/WindowedMean")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local PowerGraph = {}
PowerGraph.__index = PowerGraph

-- A sum of floats, one after the other as Java adds them up, so that each step's rounding is Java's. `values` are in their order, `marks` has what the sum was
-- before each BLOCK of them, and `from` is the first that is another since: what is before its block isn't added up again.
type Sum = { values: { number }, marks: { number }, from: number, sum: number }
local BLOCK = 64

local function Sum(): Sum
	return { values = {}, marks = { 0 }, from = 1, sum = 0 }
end

local function put(self: Sum, i: number, value: number)
	if self.values[i] ~= value then
		self.values[i] = value
		if i < self.from then
			self.from = i
		end
	end
end

local function add(self: Sum, size: number): number
	if self.from > size then
		return self.sum
	end
	local values, marks = self.values, self.marks
	local block = (self.from - 1) // BLOCK
	local sum: number = marks[block + 1]
	for first = block * BLOCK + 1, size, BLOCK do
		for i = first, math.min(first + BLOCK - 1, size) do
			sum = f32(sum + values[i])
		end
		block += 1
		marks[block + 1] = sum
	end
	self.from, self.sum = math.huge, sum
	return sum
end

-- Lists of places that know where each place is in them: `sign` is 1 for the first of two that share `where`, and -1 for the other.
local function join(list: { number }, where: { number }, place: number, sign: number)
	table.insert(list, place)
	where[place] = #list * sign
end

local function leave(list: { number }, where: { number }, place: number, sign: number)
	local at, count = where[place] * sign, #list
	local last = list[count]
	list[at], where[last] = last, at * sign
	list[count] = nil
	where[place] = 0
end

export type PowerGraph = any

local queue = Queue.new()
local outArray1 = Seq.new()
local outArray2 = Seq.new()
local closedSet = IntSet.new()
local lastGraphID = 0

local powerGraphUpdaterModule: any = nil

-- This reaches the blocks, which reach this.
local consumePowerModule: any = nil
local function plainRequest(): any
	if consumePowerModule == nil then
		consumePowerModule = (require :: any)("../../consumers/ConsumePower")
	end
	return consumePowerModule.requestedPower
end

-- So do the groups of entities.
local groupsModule: any = nil
local function groups(): any
	if groupsModule == nil then
		groupsModule = (require :: any)("../../../gen/Groups")
	end
	return groupsModule
end

-- new() is PowerGraph(), new(either) is PowerGraph(boolean noEntity), which never reads it: a graph that
-- PayloadComp makes with false has no entity either.
function PowerGraph.new(noEntity: boolean?): PowerGraph
	local self = setmetatable({}, PowerGraph)
	--do not modify any of these unless you know what you're doing!
	self.producers = Seq.new(false, 16)
	self.consumers = Seq.new(false, 16)
	-- By a consumer's place, from 1, while it rests (Idle.luau): what it needs in a tick of this delta, or false, and the
	-- status it has.
	self.needs = {}
	self.needsDelta = 0
	-- What makes that up, whatever the delta: what the consumer asks for, or false, and its time scale.
	self.asks = {}
	self.scales = {}
	self.given = {}
	-- Whether it stands still, on a client that has only some live (Idle.limit). Then it keeps the status it has until it doesn't (forget).
	self.apart = {}
	-- How much of what it needs each consumer was last given.
	self.coverage = 0
	-- How many places those lists have: from the first on, so that they are arrays.
	self.places = 0
	-- The places of the consumers that are asked in each update, as they don't rest, and of those that rest and may get another status than
	-- they have. Where a place is in the first, or below 0 in the second, or 0 if it is in neither.
	self.open, self.loose, self.where = {}, {}, {}
	-- What an update reads of each consumer, so that it needn't go through the tables of thousands: its power module, and its class's
	-- shouldConsume.
	self.modules, self.should = {}, {}
	-- What `loose` was last given its status by, or NaN if anybody has joined it since. While that stays the same, so does all that they have.
	self.gaveNeeded, self.gaveProduced, self.gaveDelta = 0 / 0, 0 / 0, 0 / 0
	-- What each needed in the last update, and the sum of it (Sum).
	self.needed = Sum()
	-- The same for the producers. Of one that rests: what it makes in a tick of delta 1, or for one that goes by the light what that is
	-- multiplied with, and its time scale. They hold for this delta and this light.
	self.makes, self.makesScales, self.sunny = {}, {}, {}
	self.makers, self.makersOpen, self.makersWhere = 0, {}, {}
	self.makesDelta, self.makesLight = 0, 0
	self.produced = Sum()
	-- Whether nothing makes or holds power here, every consumer rests, and has none (settles). Then an update gives what the last one
	-- did, until a consumer stops resting (forget), has another time scale (rescale), has another place (forgetAll) or somebody joins (add).
	self.still = false
	self.batteries = Seq.new(false, 16)
	self.all = Seq.new(false, 16)
	self.powerBalance = WindowedMean.new(60)
	self.lastPowerProduced = 0
	self.lastPowerNeeded = 0
	self.lastPowerStored = 0
	self.lastScaledPowerIn = 0
	self.lastScaledPowerOut = 0
	self.lastCapacity = 0
	self.lastBalance = 0
	--diodes workaround for correct energy production info
	self.energyDelta = 0
	local entity: any = nil
	if noEntity == nil then
		-- PowerGraphUpdater, on first use: its update ticks this graph (a lazy require, as Vec2's Angles is).
		if powerGraphUpdaterModule == nil then
			powerGraphUpdaterModule = (require :: any)("../../../entities/PowerGraphUpdater")
		end
		local PowerGraphUpdater = powerGraphUpdaterModule
		entity = PowerGraphUpdater.create()
		entity.graph = self
	end
	self.entity = entity
	self.graphID = lastGraphID
	lastGraphID = Num.int32(lastGraphID + 1)
	return self
end

function PowerGraph.getID(self: PowerGraph): number
	return self.graphID
end

function PowerGraph.getLastScaledPowerIn(self: PowerGraph): number
	return self.lastScaledPowerIn
end

function PowerGraph.getLastScaledPowerOut(self: PowerGraph): number
	return self.lastScaledPowerOut
end

function PowerGraph.getLastCapacity(self: PowerGraph): number
	return self.lastCapacity
end

function PowerGraph.getPowerBalance(self: PowerGraph): number
	return self.powerBalance:rawMean()
end

function PowerGraph.hasPowerBalanceSamples(self: PowerGraph): boolean
	return self.powerBalance:hasEnoughData()
end

function PowerGraph.getLastPowerNeeded(self: PowerGraph): number
	return self.lastPowerNeeded
end

function PowerGraph.getLastPowerProduced(self: PowerGraph): number
	return self.lastPowerProduced
end

function PowerGraph.getLastPowerStored(self: PowerGraph): number
	return self.lastPowerStored
end

function PowerGraph.transferPower(self: PowerGraph, amount: number)
	amount = f32(amount)
	if amount > 0 then
		self:chargeBatteries(amount)
	else
		self:useBatteries(f32(-amount))
	end
	self.energyDelta = f32(self.energyDelta + amount)
end

function PowerGraph.getSatisfaction(self: PowerGraph): number
	if Mathf.zero(self.lastPowerProduced) then
		return 0
	elseif Mathf.zero(self.lastPowerNeeded) then
		return 1
	end
	return Mathf.clamp(f32(self.lastPowerProduced / self.lastPowerNeeded))
end

-- What the producers make in this tick. One that rests makes what it did when it was last asked.
function PowerGraph.getPowerProduced(self: PowerGraph): number
	local items, size = self.producers.items, self.producers.size
	local open, where, makes = self.makersOpen, self.makersWhere, self.makes
	for i = self.makers + 1, size do
		makes[i], self.makesScales[i], self.sunny[i], self.produced.values[i] = false, 1, false, 0
		join(open, where, i, 1)
	end
	if self.makers < size then
		self.produced.from = math.min(self.produced.from, self.makers + 1)
		self.makers = size
	end
	local produced, delta = self.produced, Time.delta
	local idle = if Idle.on then groups().build.idle else nil
	-- In the midst of the buildings' updates some have had this tick's light, and some haven't.
	local light = if idle == nil then 0 elseif idle.at == nil then idle.light else 0 / 0
	if self.makesDelta ~= delta or self.makesLight ~= light then
		local other = self.makesDelta ~= delta
		self.makesDelta, self.makesLight = delta, light
		local scales, sunny = self.makesScales, self.sunny
		for i = 1, size do
			local made = makes[i]
			if made and sunny[i] then
				if light == light then
					put(produced, i, f32(f32(made * light) * f32(delta * scales[i])))
				else
					put(produced, i, f32(items[i]:getPowerProduction() * items[i]:delta()))
				end
			elseif made and other then
				put(produced, i, f32(made * f32(delta * scales[i])))
			end
		end
	end
	for k = #open, 1, -1 do
		local i = open[k]
		local producer = items[i]
		local production = producer:getPowerProduction()
		put(produced, i, if production ~= 0 then f32(production * producer:delta()) else 0)
		if
			idle ~= nil
			and producer.steadyPower == producer.getPowerProduction
			-- its place is kept as one that needs power
			and not producer.block.consumesPower
			and Idle.keep(producer, self, -i)
		then
			local place = producer.index__build + 1
			-- one that stands still doesn't follow the light
			local follows = producer.followsLight and producer.enabled and idle.untils[place] > 0
			makes[i] = if follows then producer.block.powerProduction else production
			self.makesScales[i], self.sunny[i] = producer.timeScale, follows
			leave(open, where, i, 1)
		end
	end
	return add(produced, size)
end

-- The producer in this place doesn't rest any more.
local function forgetMaker(self: PowerGraph, i: number)
	if self.makes[i] then
		self.makes[i] = false
		join(self.makersOpen, self.makersWhere, i, 1)
	end
end

local function forgetMakers(self: PowerGraph)
	self.makes, self.makesScales, self.sunny = {}, {}, {}
	self.makers, self.makersOpen, self.makersWhere = 0, {}, {}
	self.produced = Sum()
end

-- What a consumer asks for in each tick, or false if that may change without a change of the consumer.
local function steadyAsk(consumer: any): number | false
	local consumePower = consumer.block.consPower
	-- without a watch on its power, nobody would say that its status was written
	if not consumer.power.watch or consumePower.buffered or consumePower.requestedPower ~= plainRequest() then
		return false
	end
	return if consumer.shouldConsumePower then consumePower:requestedPower(consumer) else 0
end

-- By a consumer's place, for those that don't rest: whether getPowerNeeded just found it to be one without a buffer that should
-- have power. distributePower goes by it in the same update, and so needs to look at few of them again. wantsOf is the graph's ID, as the
-- graph itself would keep its world here.
local wants: { boolean } = {}
local wantsOf: number? = nil

-- The consumer in this place doesn't rest any more (Idle.luau). A place below 0 is a producer's.
function PowerGraph.forget(self: PowerGraph, consumer: number)
	if consumer < 0 then
		forgetMaker(self, -consumer)
		return
	end
	self.still = false
	if self.needs[consumer] then
		if self.where[consumer] < 0 then
			leave(self.loose, self.where, consumer, -1)
		end
		join(self.open, self.where, consumer, 1)
	end
	self.needs[consumer], self.asks[consumer], self.given[consumer] = false, false, false
	-- it may be between the two
	wants[consumer] = false
	if self.apart[consumer] then
		self.apart[consumer] = false
		local build = self.consumers.items[consumer]
		-- not if it has another graph by now
		if build ~= nil and build.power.graph == self then
			build.power:setStatus(self.coverage)
		end
	end
end

-- One that rests on has another time scale now, by which it needs more or less. What it asks for and what it was given stay.
function PowerGraph.rescale(self: PowerGraph, consumer: number, scale: number)
	if consumer < 0 then
		forgetMaker(self, -consumer)
		return
	end
	local ask = self.asks[consumer]
	if ask then
		self.still = false
		self.scales[consumer] = scale
		local need = f32(ask * f32(self.needsDelta * scale))
		self.needs[consumer] = need
		put(self.needed, consumer, need)
	end
end

-- The consumers have other places now.
local function forgetAll(self: PowerGraph)
	self.needs, self.asks, self.scales, self.given, self.apart = {}, {}, {}, {}, {}
	self.places = 0
	self.open, self.loose, self.where = {}, {}, {}
	self.modules, self.should = {}, {}
	self.needed = Sum()
	self.still = false
end

-- The lists that go by place get those of the consumers that were added.
local function makePlaces(self: PowerGraph, size: number)
	for i = self.places + 1, size do
		self.needs[i], self.asks[i], self.scales[i], self.given[i], self.apart[i] = false, false, 1, false, false
		self.needed.values[i] = 0
		local consumer = self.consumers.items[i]
		self.modules[i], self.should[i] = consumer.power, consumer.shouldConsume
		join(self.open, self.where, i, 1)
	end
	self.needed.from = math.min(self.needed.from, self.places + 1)
	self.places = size
	for i = #wants + 1, size do
		wants[i] = false
	end
end

function PowerGraph.getPowerNeeded(self: PowerGraph): number
	local size, delta = self.consumers.size, Time.delta
	if self.places < size then
		makePlaces(self, size)
	end
	local items, needed = self.consumers.items, self.needed
	local needs, plain = self.needs, plainRequest()
	-- One that rests needs what it did when it was last asked.
	if self.needsDelta ~= delta then
		local asks, scales = self.asks, self.scales
		self.needsDelta = delta
		for i = 1, size do
			local ask = asks[i]
			if ask then
				-- as consumer:delta() rounds
				local need = f32(ask * f32(delta * scales[i]))
				needs[i] = need
				put(needed, i, need)
			end
		end
	end
	-- By a building's place in Groups.build, above 0 for one that rests (Idle.luau). Most rests are short, so one is kept from its first tick.
	local idle = if Idle.on then groups().build.idle else nil
	local untils: { number } = if idle ~= nil then idle.untils else {}
	local live = if idle ~= nil then idle.live else nil
	local open, loose, where, should = self.open, self.loose, self.where, self.should
	-- backwards, since one that rests now leaves the list, and the last takes its place
	for k = #open, 1, -1 do
		local i = open[k]
		local consumer = items[i]
		local place = (consumer.index__build or -1) + 1
		local kept = false
		if live ~= nil and place > 0 and not live[place] and not consumer.block.consPower.buffered then
			-- It has no update that would say whether it should have power, so it is asked here, and then not before something in it changes.
			consumer:updateConsumption()
			local ask = if consumer.shouldConsumePower then consumer.block.consPower:requestedPower(consumer) else 0
			if Idle.keep(consumer, self, i) then
				local need = f32(ask * consumer:delta())
				self.asks[i], self.scales[i], self.apart[i], needs[i] = ask, consumer.timeScale, true, need
				put(needed, i, need)
				leave(open, where, i, 1)
				continue
			end
		elseif (untils[place] or 0) > 0 then
			local ask = steadyAsk(consumer)
			if ask and Idle.keep(consumer, self, i) then
				self.asks[i], self.scales[i] = ask, consumer.timeScale
				needs[i] = f32(ask * consumer:delta())
				kept = true
			end
		end
		local consumePower = consumer.block.consPower
		local need: number = 0
		if consumer.shouldConsumePower then
			local requested
			if consumePower.requestedPower == plain and not consumePower.buffered then
				requested = if should[i](consumer) then consumePower.usage else 0
				wants[i] = true
			else
				requested = consumePower:requestedPower(consumer)
				wants[i] = not consumePower.buffered
			end
			if requested ~= 0 then
				-- consumer:delta()
				need = f32(requested * f32(delta * consumer.timeScale))
			end
		else
			wants[i] = false
		end
		put(needed, i, need)
		if kept then
			leave(open, where, i, 1)
			join(loose, where, i, -1)
			self.gaveDelta = 0 / 0
		end
	end
	return add(needed, size)
end

function PowerGraph.getBatteryStored(self: PowerGraph): number
	local totalAccumulator = 0
	local items = self.batteries.items
	for i = 1, self.batteries.size do
		local battery = items[i]
		if battery.enabled then
			totalAccumulator = f32(totalAccumulator + f32(battery.power.status * battery.block.consPower.capacity))
		end
	end
	return totalAccumulator
end

function PowerGraph.getBatteryCapacity(self: PowerGraph): number
	local totalCapacity = 0
	local items = self.batteries.items
	for i = 1, self.batteries.size do
		local battery = items[i]
		if battery.enabled then
			totalCapacity = f32(totalCapacity + f32(f32(1 - battery.power.status) * battery.block.consPower.capacity))
		end
	end
	return totalCapacity
end

function PowerGraph.getTotalBatteryCapacity(self: PowerGraph): number
	local totalCapacity = 0
	local items = self.batteries.items
	for i = 1, self.batteries.size do
		local battery = items[i]
		if battery.enabled then
			totalCapacity = f32(totalCapacity + battery.block.consPower.capacity)
		end
	end
	return totalCapacity
end

-- What getTotalBatteryCapacity, getBatteryStored and getBatteryCapacity say, in one pass over the batteries.
local function survey(self: PowerGraph): (number, number, number)
	local total, stored, missing = 0, 0, 0
	local items = self.batteries.items
	for i = 1, self.batteries.size do
		local battery = items[i]
		if battery.enabled then
			local status, capacity = battery.power.status, battery.block.consPower.capacity
			total = f32(total + capacity)
			stored = f32(stored + f32(status * capacity))
			missing = f32(missing + f32(f32(1 - status) * capacity))
		end
	end
	return total, stored, missing
end

-- `known` is what is stored, if that is known, and in chargeBatteries what still goes in.
function PowerGraph.useBatteries(self: PowerGraph, needed: number, known: number?): number
	if self.batteries.size == 0 then
		return 0
	end
	needed = f32(needed)
	local stored = known or self:getBatteryStored()
	if Mathf.equal(stored, 0) then
		return 0
	end

	local used = Num.min(stored, needed)
	local consumedPowerPercentage = Num.min(1, f32(needed / stored))
	local items = self.batteries.items
	for i = 1, self.batteries.size do
		local battery = items[i]
		if battery.enabled then
			battery.power:setStatus(f32(battery.power.status * f32(1 - consumedPowerPercentage)))
		end
	end
	return used
end

function PowerGraph.chargeBatteries(self: PowerGraph, excess: number, known: number?): number
	if self.batteries.size == 0 then
		return 0
	end
	excess = f32(excess)
	local capacity = known or self:getBatteryCapacity()
	--how much of the missing in each battery % is charged
	local chargedPercent = Num.min(f32(excess / capacity), 1)
	if Mathf.equal(capacity, 0) then
		return 0
	end

	local items = self.batteries.items
	for i = 1, self.batteries.size do
		local battery = items[i]
		--TODO why would it be 0
		if battery.enabled and battery.block.consPower.capacity > 0 then
			battery.power:setStatus(f32(battery.power.status + f32(f32(1 - battery.power.status) * chargedPercent)))
		end
	end
	return Num.min(excess, capacity)
end

-- What distributePower does for one consumer.
local function give(self: PowerGraph, i: number, needed: number, produced: number, coverage: number)
	local consumer = self.consumers.items[i]
	--TODO how would it even be null
	local cons = consumer.block.consPower
	if cons.buffered then
		if not Mathf.zero(cons.capacity) then
			-- Add an equal percentage of power to all buffers, based on the global power coverage in this graph
			local maximumRate = f32(f32(cons:requestedPower(consumer) * coverage) * consumer:delta())
			consumer.power:setStatus(Mathf.clamp(f32(consumer.power.status + f32(maximumRate / cons.capacity))))
		end
	else
		--valid consumers get power as usual, invalid consumers get an estimate, if they were to activate
		local status = coverage
		if not consumer.shouldConsumePower then
			status = Num.min(1, f32(produced / f32(needed + f32(cons.usage * consumer:delta()))))
			--just in case
			if status ~= status then
				status = 0
			end
		end
		local power = consumer.power
		if power.status ~= status then
			self.given[i] = false
			power:setStatus(status)
		elseif consumer.shouldConsumePower and self.needs[i] then
			self.given[i] = status
		end
	end
end

function PowerGraph.distributePower(self: PowerGraph, needed: number, produced: number, charged: boolean)
	needed = f32(needed)
	produced = f32(produced)
	--distribute even if not needed. this is because some might be requiring power but not using it; it updates consumers
	local coverage = if Mathf.zero(needed)
			and Mathf.zero(produced)
			and not charged
			and Mathf.zero(self.lastPowerStored)
		then 0
		elseif Mathf.zero(needed) then 1
		else Num.min(1, f32(produced / needed))
	local modules = self.modules
	local given, apart = self.given, self.apart
	local open, loose, where = self.open, self.loose, self.where
	if self.places < self.consumers.size then
		-- nobody asked what they need
		makePlaces(self, self.consumers.size)
	end
	if self.coverage ~= coverage then
		-- Those that rest get another status, too. Else each has what it would get, but for those in `loose`.
		self.coverage, self.gaveDelta = coverage, 0 / 0
		for i = 1, self.places do
			-- of one that stands still nobody sees what it has
			if where[i] == 0 and not apart[i] then
				join(loose, where, i, -1)
			end
		end
	end
	-- One that is given another status may wake, and join the first list, or leave the second.
	local fresh = wantsOf == self.graphID
	for k = 1, #open do
		local i = open[k]
		if fresh and wants[i] then
			local power = modules[i]
			if power.status ~= coverage then
				power:setStatus(coverage)
			end
		else
			give(self, i, needed, produced, coverage)
		end
	end
	if self.gaveDelta == Time.delta and self.gaveNeeded == needed and self.gaveProduced == produced then
		return
	end
	self.gaveNeeded, self.gaveProduced, self.gaveDelta = needed, produced, Time.delta
	for k = #loose, 1, -1 do
		local i = loose[k]
		if i ~= nil then
			if given[i] ~= coverage then
				give(self, i, needed, produced, coverage)
			end
			if given[i] == coverage and where[i] < 0 then
				leave(loose, where, i, -1)
			end
		end
	end
end

-- Whether an update that found all this would only find it again: see still. None of its consumers has power then, and to give one some ends its
-- rest.
local function settles(self: PowerGraph): boolean
	if self.producers.size > 0 or self.batteries.size > 0 then
		return false
	end
	return #self.open == 0
end

function PowerGraph.update(self: PowerGraph)
	if self.consumers.size > 0 and self.consumers.items[1]:cheating() then
		if next(self.given) ~= nil then
			forgetAll(self)
		end
		--when cheating, just set status to 1
		for _, tile in self.consumers do
			tile.power:setStatus(1)
		end

		self.lastPowerNeeded = 1
		self.lastPowerProduced = 1
		return
	end

	if self.still and self.needsDelta == Time.delta and self.energyDelta == 0 then
		self.powerBalance:add(self.lastBalance)
		return
	end

	local powerNeeded = self:getPowerNeeded()
	wantsOf = self.graphID
	local powerProduced = self:getPowerProduced()

	self.lastPowerNeeded = powerNeeded
	self.lastPowerProduced = powerProduced

	local delta, energyDelta = Time.delta, self.energyDelta
	self.lastScaledPowerIn = f32(f32(powerProduced + energyDelta) / delta)
	self.lastScaledPowerOut = f32(powerNeeded / delta)
	local capacity, stored, missing = survey(self)
	self.lastCapacity = capacity
	self.lastPowerStored = stored

	self.lastBalance = f32(f32(f32(powerProduced - powerNeeded) + energyDelta) / delta)
	self.powerBalance:add(self.lastBalance)
	self.energyDelta = 0

	if not (self.consumers.size == 0 and self.producers.size == 0 and self.batteries.size == 0) then
		local charged = false

		if not Mathf.equal(powerNeeded, powerProduced) then
			if powerNeeded > powerProduced then
				local powerBatteryUsed = self:useBatteries(f32(powerNeeded - powerProduced), stored)
				powerProduced = f32(powerProduced + powerBatteryUsed)
				self.lastPowerProduced = f32(self.lastPowerProduced + powerBatteryUsed)
			elseif powerProduced > powerNeeded then
				charged = true
				powerProduced = f32(powerProduced - self:chargeBatteries(f32(powerProduced - powerNeeded), missing))
			end
		end

		self:distributePower(powerNeeded, powerProduced, charged)
	end
	wantsOf = nil
	self.still = energyDelta == 0 and settles(self)
end

function PowerGraph.addGraph(self: PowerGraph, graph: PowerGraph)
	if graph == self then
		return
	end

	--merge into other graph instead.
	if graph.all.size > self.all.size then
		graph:addGraph(self)
		return
	end

	--other entity should be removed as the graph was merged
	if graph.entity ~= nil then
		graph.entity:remove()
	end

	for _, tile in graph.all do
		self:add(tile)
	end
	self:checkAdd()
end

function PowerGraph.add(self: PowerGraph, build: any)
	if build == nil or build.power == nil then
		return
	end

	if build.power.graph ~= self or not build.power.init then
		--any old graph that is added here MUST be invalid, remove it
		if build.power.graph ~= nil and build.power.graph ~= self then
			if build.power.graph.entity ~= nil then
				build.power.graph.entity:remove()
			end
		end

		self.still = false
		build.power.graph = self
		build.power.init = true
		self.all:add(build)

		if build.block.outputsPower and build.block.consumesPower and not build.block.consPower.buffered then
			self.producers:add(build)
			self.consumers:add(build)
		elseif build.block.outputsPower and build.block.consumesPower then
			self.batteries:add(build)
		elseif build.block.outputsPower then
			self.producers:add(build)
		elseif build.block.consumesPower and build.block.consPower ~= nil then
			self.consumers:add(build)
		end
	end
end

function PowerGraph.checkAdd(self: PowerGraph)
	if self.entity ~= nil then
		self.entity:add()
	end
end

function PowerGraph.clear(self: PowerGraph)
	self.all:clear()
	self.producers:clear()
	self.consumers:clear()
	forgetAll(self)
	forgetMakers(self)
	self.batteries:clear()
	--nothing left
	if self.entity ~= nil then
		self.entity:remove()
	end
end

function PowerGraph.reflow(self: PowerGraph, tile: any)
	queue:clear()
	queue:addLast(tile)
	closedSet:clear()
	while queue.size > 0 do
		local child = queue:removeFirst()
		self:add(child)
		self:checkAdd()
		for _, next in child:getPowerConnections(outArray2) do
			if closedSet:add(next:pos()) then
				queue:addLast(next)
			end
		end
	end
end

-- Used for unit tests only.
function PowerGraph.removeList(self: PowerGraph, build: any)
	self.all:remove(build)
	self.producers:remove(build)
	self.consumers:remove(build)
	forgetAll(self)
	forgetMakers(self)
	self.batteries:remove(build)
end

-- Note that this does not actually remove the building from the graph;
-- it creates *new* graphs that contain the correct buildings. Doing this invalidates the graph.
function PowerGraph.remove(self: PowerGraph, tile: any)
	--go through all the connections of this tile
	for _, other in tile:getPowerConnections(outArray1) do
		--a graph has already been assigned to this tile from a previous call, skip it
		if other.power.graph == self then
			--create graph for this branch
			local graph = PowerGraph.new()
			graph:checkAdd()
			graph:add(other)
			-- Upstream's queue for the BFS has what the graph has, in the same order, so the graph's own list is it here.
			local all, i = graph.all, 1
			while i <= all.size do
				local child = all.items[i]
				i += 1
				--go through connections
				local connections = child:getPowerConnections(outArray2, graph)
				for k = 1, connections.size do
					local next = connections.items[k]
					--make sure it hasn't looped back, and that the new graph being assigned hasn't already been assigned
					--also skip closed tiles
					if next ~= tile and next.power.graph ~= graph then
						graph:add(next)
					end
				end
			end
			--update the graph once so direct consumers without any connected producer lose their power
			graph:update()
			-- One explosion can take hundreds out of a graph of thousands, each with a walk like this.
			Threads.rest()
		end
	end

	--implied empty graph here
	if self.entity ~= nil then
		self.entity:remove()
	end
end

function PowerGraph.toString(self: PowerGraph): string
	return "PowerGraph{"
		.. "producers="
		.. tostring(self.producers)
		.. ", consumers="
		.. tostring(self.consumers)
		.. ", batteries="
		.. tostring(self.batteries)
		.. ", all="
		.. tostring(self.all)
		.. ", graphID="
		.. self.graphID
		.. "}"
end

function PowerGraph.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerGraph then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerGraph
