--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/PowerGraph.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the two constructors are new(noEntity?); float steps round with Num.f32, what a consumer needs that rests or stands still is kept, a graph that nothing feeds passes over its updates, and a host may rest after a walk (Threads.rest).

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

function PowerGraph.getPowerProduced(self: PowerGraph): number
	local powerProduced = 0
	local items = self.producers.items
	for i = 1, self.producers.size do
		local producer = items[i]
		local production = producer:getPowerProduction()
		if production ~= 0 then
			powerProduced = f32(powerProduced + f32(production * producer:delta()))
		end
	end
	return powerProduced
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

-- The consumer in this place doesn't rest any more (Idle.luau).
function PowerGraph.forget(self: PowerGraph, consumer: number)
	self.still = false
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
	local ask = self.asks[consumer]
	if ask then
		self.still = false
		self.scales[consumer] = scale
		self.needs[consumer] = f32(ask * f32(self.needsDelta * scale))
	end
end

-- The consumers have other places now.
local function forgetAll(self: PowerGraph)
	self.needs, self.asks, self.scales, self.given, self.apart = {}, {}, {}, {}, {}
	self.places = 0
	self.still = false
end

-- The lists that go by place get those of the consumers that were added.
local function makePlaces(self: PowerGraph, size: number)
	for i = self.places + 1, size do
		self.needs[i], self.asks[i], self.scales[i], self.given[i], self.apart[i] = false, false, 1, false, false
	end
	self.places = size
	for i = #wants + 1, size do
		wants[i] = false
	end
end

function PowerGraph.getPowerNeeded(self: PowerGraph): number
	if self.places < self.consumers.size then
		makePlaces(self, self.consumers.size)
	end
	local powerNeeded = 0
	local items = self.consumers.items
	-- One that rests needs what it did when it was last asked.
	if self.needsDelta ~= Time.delta then
		local delta, asks, scales = Time.delta, self.asks, self.scales
		self.needsDelta = delta
		for i = 1, self.consumers.size do
			local ask = asks[i]
			if ask then
				-- as consumer:delta() rounds
				self.needs[i] = f32(ask * f32(delta * scales[i]))
			end
		end
	end
	local needs, plain = self.needs, plainRequest()
	-- By a building's place in Groups.build, above 0 for one that rests (Idle.luau). Most rests are short, so one is kept from its first tick.
	local idle = if Idle.on then groups().build.idle else nil
	local untils: { number } = if idle ~= nil then idle.untils else {}
	local live = if idle ~= nil then idle.live else nil
	for i = 1, self.consumers.size do
		local known = needs[i]
		if known then
			if known ~= 0 then
				powerNeeded = f32(powerNeeded + known)
			end
			continue
		end
		local consumer = items[i]
		local place = (consumer.index__build or -1) + 1
		if live ~= nil and place > 0 and not live[place] and not consumer.block.consPower.buffered then
			-- It has no update that would say whether it should have power, so it is asked here, and then not before something in it changes.
			consumer:updateConsumption()
			local ask = if consumer.shouldConsumePower then consumer.block.consPower:requestedPower(consumer) else 0
			if Idle.keep(consumer, self, i) then
				local need = f32(ask * consumer:delta())
				self.asks[i], self.scales[i], self.apart[i], needs[i] = ask, consumer.timeScale, true, need
				powerNeeded = f32(powerNeeded + need)
				continue
			end
		elseif (untils[place] or 0) > 0 then
			local ask = steadyAsk(consumer)
			if ask and Idle.keep(consumer, self, i) then
				self.asks[i], self.scales[i] = ask, consumer.timeScale
				needs[i] = f32(ask * consumer:delta())
			end
		end
		local consumePower = consumer.block.consPower
		if consumer.shouldConsumePower then
			local requested
			if consumePower.requestedPower == plain and not consumePower.buffered then
				requested = if consumer:shouldConsume() then consumePower.usage else 0
				wants[i] = true
			else
				requested = consumePower:requestedPower(consumer)
				wants[i] = not consumePower.buffered
			end
			if requested ~= 0 then
				powerNeeded = f32(powerNeeded + f32(requested * consumer:delta()))
			end
		else
			wants[i] = false
		end
	end
	return powerNeeded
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

function PowerGraph.useBatteries(self: PowerGraph, needed: number): number
	if self.batteries.size == 0 then
		return 0
	end
	needed = f32(needed)
	local stored = self:getBatteryStored()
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

function PowerGraph.chargeBatteries(self: PowerGraph, excess: number): number
	if self.batteries.size == 0 then
		return 0
	end
	excess = f32(excess)
	local capacity = self:getBatteryCapacity()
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
	self.coverage = coverage
	local items = self.consumers.items
	local given, needs, apart = self.given, self.needs, self.apart
	local fresh = wantsOf == self.graphID
	for i = 1, self.consumers.size do
		-- It rests, and has what it would get, or nobody sees what it has.
		if given[i] == coverage or apart[i] then
			continue
		end
		if fresh and not needs[i] and wants[i] then
			local power = items[i].power
			if power.status ~= coverage then
				given[i] = false
				power:setStatus(coverage)
			end
			continue
		end
		local consumer = items[i]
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
				given[i] = false
				power:setStatus(status)
			elseif consumer.shouldConsumePower and needs[i] then
				given[i] = status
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
	local needs = self.needs
	for i = 1, self.consumers.size do
		if not needs[i] then
			return false
		end
	end
	return true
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
	self.lastCapacity = self:getTotalBatteryCapacity()
	self.lastPowerStored = self:getBatteryStored()

	self.lastBalance = f32(f32(f32(powerProduced - powerNeeded) + energyDelta) / delta)
	self.powerBalance:add(self.lastBalance)
	self.energyDelta = 0

	if not (self.consumers.size == 0 and self.producers.size == 0 and self.batteries.size == 0) then
		local charged = false

		if not Mathf.equal(powerNeeded, powerProduced) then
			if powerNeeded > powerProduced then
				local powerBatteryUsed = self:useBatteries(f32(powerNeeded - powerProduced))
				powerProduced = f32(powerProduced + powerBatteryUsed)
				self.lastPowerProduced = f32(self.lastPowerProduced + powerBatteryUsed)
			elseif powerProduced > powerNeeded then
				charged = true
				powerProduced = f32(powerProduced - self:chargeBatteries(f32(powerProduced - powerNeeded)))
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
