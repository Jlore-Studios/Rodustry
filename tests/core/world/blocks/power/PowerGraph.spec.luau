--!strict
-- Rodustry: original file (GPL-3.0).
-- PowerGraph (src/core/world/blocks/power/PowerGraph.luau) and the power consumers it reads
-- (src/core/world/consumers/), against upstream's PowerTests: the same scenario tables
-- (directConsumerSatisfactionIsAsExpected, batteryCapacityIsAsExpected, directConsumptionStopsWithNoPower) at the
-- fixture's fixed delta of 0.5, plus the merge, reflow and removal of graphs. Upstream's fixture stands its
-- buildings on fake tiles; here a building is the Building surface PowerGraph reads (block, power, enabled,
-- shouldConsumePower, getPowerProduction, delta, cheating, shouldConsume, getPowerConnections, pos), with real
-- PowerModules and real ConsumePowers. Statuses are held within Mathf.FLOAT_ROUNDING_ERROR, as upstream's are.

local assert = require("../../../../assert")
local Consume = require("../../../../../src/core/world/consumers/Consume")
local ConsumePower = require("../../../../../src/core/world/consumers/ConsumePower")
local ConsumePowerCondition = require("../../../../../src/core/world/consumers/ConsumePowerCondition")
local ConsumePowerDynamic = require("../../../../../src/core/world/consumers/ConsumePowerDynamic")
local Mathf = require("../../../../../src/core/arc/math/Mathf")
local PowerGraph = require("../../../../../src/core/world/blocks/power/PowerGraph")
local PowerModule = require("../../../../../src/core/world/modules/PowerModule")
local Time = require("../../../../../src/core/arc/util/Time")

local TOL = Mathf.FLOAT_ROUNDING_ERROR

-- Runs fn at the fixture's delta of 0.5, then puts the old delta back.
local function atDelta(fn: () -> ())
	local old = Time.delta
	Time.delta = 0.5
	local ok, err = pcall(fn)
	Time.delta = old
	if not ok then
		error(err, 0)
	end
end

local nextPos = 0

-- A fake building: the surface PowerGraph reads. opts: production (getPowerProduction), shouldConsumePower
-- (what upstream's updateConsumption leaves), shouldConsume, cheat, enabled, status.
local function fakeBuild(block: any, opts: { [string]: any }?): any
	local o: { [string]: any } = opts or {}
	nextPos += 1
	local build = {
		block = block,
		power = PowerModule.new(),
		enabled = if o.enabled == nil then true else o.enabled,
		shouldConsumePower = if o.shouldConsumePower == nil then true else o.shouldConsumePower,
		production = o.production or 0,
		consumeWanted = if o.shouldConsume == nil then true else o.shouldConsume,
		cheat = o.cheat or false,
		posValue = nextPos,
		connections = {} :: { any },
		getPowerProduction = function(self: any): number
			return self.production
		end,
		delta = function(_self: any): number
			return Time.delta
		end,
		cheating = function(self: any): boolean
			return self.cheat
		end,
		shouldConsume = function(self: any): boolean
			return self.consumeWanted
		end,
		pos = function(self: any): number
			return self.posValue
		end,
		getPowerConnections = function(self: any, out: any): any
			out:clear()
			for _, other in self.connections do
				out:add(other)
			end
			return out
		end,
	}
	if o.status ~= nil then
		build.power.status = o.status
	end
	return build
end

-- PowerTestFixture's blocks: a generator, a direct consumer and a battery.
local function producerBlock(): any
	return { outputsPower = true, consumesPower = false, consPower = nil }
end

local function consumerBlock(usage: number): any
	return { outputsPower = false, consumesPower = true, consPower = ConsumePower.new(usage, 0, false) }
end

local function batteryBlock(capacity: number): any
	return { outputsPower = true, consumesPower = true, consPower = ConsumePower.new(0, capacity, true) }
end

local function connect(a: any, b: any)
	table.insert(a.connections, b)
	table.insert(b.connections, a)
end

return {
	["new holds empty unordered lists and an updater; new(true) holds none"] = function()
		atDelta(function()
			local graph = PowerGraph.new()
			assert.equal(graph.all.size, 0)
			assert.equal(graph.producers.size, 0)
			assert.equal(graph.consumers.size, 0)
			assert.equal(graph.batteries.size, 0)
			assert.equal(graph.all.ordered, false)
			assert.truthy(graph.entity ~= nil)
			assert.truthy(graph.entity.graph == graph)
			assert.equal(graph:getLastPowerProduced(), 0)
			assert.equal(graph:getLastPowerNeeded(), 0)
			assert.equal(graph:getLastPowerStored(), 0)
			assert.equal(graph:getLastScaledPowerIn(), 0)
			assert.equal(graph:getLastScaledPowerOut(), 0)
			assert.equal(graph:getLastCapacity(), 0)
			assert.equal(graph:getPowerBalance(), 0)
			assert.equal(graph:hasPowerBalanceSamples(), false)
			assert.truthy(PowerGraph.instanceOf(graph))

			graph:checkAdd()
			assert.truthy(graph.entity.added, "checkAdd adds the updater")
			graph:clear()
			assert.truthy(not graph.entity.added, "clear removes it")

			local bare = PowerGraph.new(true)
			assert.equal(bare.entity, nil)
			assert.equal(bare:getID(), graph:getID() + 1, "graph ids count up")
			bare:checkAdd()
			bare:clear()
		end)
	end,

	["add sorts a building by what its block does with power"] = function()
		atDelta(function()
			local graph = PowerGraph.new(true)
			local producer = fakeBuild(producerBlock(), { production = 1 })
			local consumer = fakeBuild(consumerBlock(1))
			local battery = fakeBuild(batteryBlock(100))
			local both = fakeBuild({
				outputsPower = true,
				consumesPower = true,
				consPower = ConsumePower.new(1, 0, false),
			})
			local neither = fakeBuild({ outputsPower = false, consumesPower = false, consPower = nil })

			for _, build in { producer, consumer, battery, both, neither } do
				graph:add(build)
			end

			assert.equal(graph.all.size, 5)
			assert.equal(graph.producers.size, 2, "the producer and the unbuffered both")
			assert.equal(graph.consumers.size, 2, "the consumer and the unbuffered both")
			assert.equal(graph.batteries.size, 1, "the buffered both")
			for _, build in { producer, consumer, battery, both, neither } do
				assert.truthy(build.power.graph == graph)
				assert.truthy(build.power.init)
			end

			-- Adding again changes nothing: the graph is this one and init holds.
			graph:add(producer)
			assert.equal(graph.all.size, 5)
			assert.equal(graph.producers.size, 2)

			graph:add(nil)
			graph:add({ power = nil })
			assert.equal(graph.all.size, 5)

			-- A consumer whose block has no consPower is in all, and nowhere else.
			local bare = fakeBuild({ outputsPower = false, consumesPower = true, consPower = nil })
			graph:add(bare)
			assert.equal(graph.all.size, 6)
			assert.equal(graph.consumers.size, 2)
		end)
	end,

	["a building taken from another graph retires that graph's updater"] = function()
		atDelta(function()
			local build = fakeBuild(producerBlock(), { production = 1 })
			build.power.graph:checkAdd()
			local old = build.power.graph
			assert.truthy(old.entity.added)

			local graph = PowerGraph.new(true)
			graph:add(build)
			assert.truthy(build.power.graph == graph)
			assert.truthy(not old.entity.added, "the invalid graph's updater is removed")
		end)
	end,

	["directConsumerSatisfactionIsAsExpected: upstream's table"] = function()
		atDelta(function()
			local cases = {
				{ 0, 1, 0, "01: 0.0 produced, 1.0 consumed (no power available)" },
				{ 0, 0, 0, "02: 0.0 produced, 0.0 consumed (no power anywhere)" },
				{ 1, 0, 1, "03: 1.0 produced, 0.0 consumed (no power requested)" },
				{ 1, 1, 1, "04: 1.0 produced, 1.0 consumed (stable consumption)" },
				{ 0.5, 1, 0.5, "05: 0.5 produced, 1.0 consumed (power shortage)" },
				{ 1, 0.5, 1, "06: 1.0 produced, 0.5 consumed (power excess)" },
				{
					0.09,
					0.09 - Mathf.FLOAT_ROUNDING_ERROR / 10,
					1,
					"07: floating point inaccuracy (stable consumption)",
				},
			}
			for _, c in cases do
				local producedPower, requiredPower, expected = c[1], c[2], c[3]
				local graph = PowerGraph.new(true)
				graph:add(fakeBuild(producerBlock(), { production = producedPower }))
				local consumer = fakeBuild(consumerBlock(requiredPower))
				graph:add(consumer)

				assert.near(graph:getPowerProduced(), producedPower * Time.delta, TOL, c[4])
				assert.near(graph:getPowerNeeded(), requiredPower * Time.delta, TOL, c[4])

				graph:update()
				assert.near(
					consumer.power.status,
					expected,
					TOL,
					c[4] .. ": Satisfaction of direct consumer did not match"
				)
			end
		end)
	end,

	["batteryCapacityIsAsExpected: upstream's table"] = function()
		atDelta(function()
			local cases = {
				{ 10, 0, 0, 5, 0, "01: Empty battery, no consumer" },
				{ 10, 0, 94.999, 99.999, 0, "02: Battery almost full after update, no consumer" },
				{ 10, 0, 100, 100, 0, "03: Full battery, no consumer" },
				{ 0, 0, 0, 0, 0, "04: No producer, no consumer, empty battery" },
				{ 0, 0, 100, 100, 0, "05: No producer, no consumer, full battery" },
				{ 0, 10, 0, 0, 0, "06: No producer, empty battery" },
				{ 0, 10, 100, 95, 1, "07: No producer, full battery" },
				{ 0, 10, 2.5, 0, 0.5, "08: No producer, low battery" },
				{ 5, 10, 5, 2.5, 1, "09: Producer + Battery = Consumed" },
			}
			local maxCapacity = 100
			for _, c in cases do
				local producedPower, requestedPower, initial, expectedCapacity, expectedSatisfaction =
					c[1], c[2], c[3], c[4], c[5]
				local graph = PowerGraph.new(true)
				if producedPower > 0 then
					graph:add(fakeBuild(producerBlock(), { production = producedPower }))
				end
				local consumer = nil
				if requestedPower > 0 then
					consumer = fakeBuild(consumerBlock(requestedPower))
					graph:add(consumer)
				end
				local battery = fakeBuild(batteryBlock(maxCapacity), { status = initial / maxCapacity })
				graph:add(battery)

				graph:update()

				assert.near(
					battery.power.status,
					expectedCapacity / maxCapacity,
					TOL,
					c[6] .. ": Expected battery status did not match"
				)
				if consumer ~= nil then
					assert.near(
						consumer.power.status,
						expectedSatisfaction,
						TOL,
						c[6] .. ": Satisfaction of direct consumer did not match"
					)
				end
			end
		end)
	end,

	["directConsumptionStopsWithNoPower"] = function()
		atDelta(function()
			local producer = fakeBuild(producerBlock(), { production = 10 })
			local consumer = fakeBuild(consumerBlock(5))
			local graph = PowerGraph.new(true)
			graph:add(producer)
			graph:add(consumer)
			graph:update()
			assert.near(consumer.power.status, 1, TOL)

			graph:removeList(producer)
			graph:add(consumer)
			graph:update()
			assert.near(consumer.power.status, 0, TOL)
			assert.equal(consumer.block.consPower:efficiency(consumer), 0)
		end)
	end,

	["update's bookkeeping: last values, scaled rates, satisfaction and the balance"] = function()
		atDelta(function()
			local graph = PowerGraph.new(true)
			graph:add(fakeBuild(producerBlock(), { production = 0.5 }))
			graph:add(fakeBuild(consumerBlock(1)))
			graph:add(fakeBuild(batteryBlock(100), { status = 0.5 }))
			graph:update()

			-- Produced 0.25 of the 0.5 needed; the battery covers the rest, so production counts 0.5.
			assert.equal(graph:getLastPowerNeeded(), 0.5)
			assert.equal(graph:getLastPowerProduced(), 0.5)
			assert.equal(graph:getSatisfaction(), 1)
			assert.equal(graph:getLastScaledPowerIn(), 0.5, "0.25 a tick at delta 0.5, before batteries")
			assert.equal(graph:getLastScaledPowerOut(), 1)
			assert.equal(graph:getLastCapacity(), 100)
			assert.equal(graph:getLastPowerStored(), 50, "read before the battery is used")
			assert.equal(graph:getPowerBalance(), -0.5, "(0.25 - 0.5) / 0.5")
			assert.near(graph:getBatteryStored(), 49.75, TOL, "0.25 used of the 50 stored")
			assert.near(graph:getBatteryCapacity(), 50.25, TOL)
			assert.equal(graph:getTotalBatteryCapacity(), 100)

			-- A shortage with nothing stored satisfies half.
			local short = PowerGraph.new(true)
			short:add(fakeBuild(producerBlock(), { production = 0.5 }))
			short:add(fakeBuild(consumerBlock(1)))
			short:update()
			assert.equal(short:getSatisfaction(), 0.5)
			assert.equal(short:getLastPowerProduced(), 0.25)

			-- Nothing produced satisfies nothing; nothing needed satisfies everything.
			local idle = PowerGraph.new(true)
			assert.equal(idle:getSatisfaction(), 0)
			idle.lastPowerProduced = 1
			assert.equal(idle:getSatisfaction(), 1)
			idle.lastPowerNeeded = 4
			assert.equal(idle:getSatisfaction(), 0.25)
		end)
	end,

	["a disabled battery neither gives nor takes, and transferPower moves the rest"] = function()
		atDelta(function()
			local graph = PowerGraph.new(true)
			local live = fakeBuild(batteryBlock(100), { status = 0.5 })
			local dead = fakeBuild(batteryBlock(100), { status = 0.5, enabled = false })
			graph:add(live)
			graph:add(dead)

			assert.equal(graph:getBatteryStored(), 50, "only the live battery counts")
			graph:transferPower(-25)
			assert.equal(live.power.status, 0.25, "half of what it held")
			assert.equal(dead.power.status, 0.5)
			graph:transferPower(37.5)
			assert.equal(live.power.status, 0.625, "half of the 75 it lacked")
			assert.equal(dead.power.status, 0.5)
			assert.equal(graph:useBatteries(1000), 62.5, "only what is stored can be used")
			assert.equal(live.power.status, 0)
			assert.equal(graph:chargeBatteries(1000), 100, "only the missing capacity charges")
			assert.equal(live.power.status, 1)
			-- With no capacity left and no excess, the early return keeps the 0/0 percent off the status.
			assert.equal(graph:chargeBatteries(0), 0)
			assert.equal(live.power.status, 1, "a full battery is untouched, not NaN")

			-- An empty graph uses and charges nothing.
			local empty = PowerGraph.new(true)
			assert.equal(empty:useBatteries(5), 0)
			assert.equal(empty:chargeBatteries(5), 0)
		end)
	end,

	["transferPower's delta shows in the next update's scaled input"] = function()
		atDelta(function()
			local graph = PowerGraph.new(true)
			graph:add(fakeBuild(batteryBlock(100), { status = 0 }))
			graph:transferPower(5)
			graph:update()
			assert.equal(graph:getLastScaledPowerIn(), 10, "(0 produced + 5 transferred) / 0.5")
			assert.equal(graph:getPowerBalance(), 10)
			graph:update()
			assert.equal(graph:getLastScaledPowerIn(), 0, "the delta is spent after one update")
		end)
	end,

	["a buffered consumer fills by coverage; a zero capacity never moves"] = function()
		atDelta(function()
			local graph = PowerGraph.new(true)
			graph:add(fakeBuild(producerBlock(), { production = 10 }))
			local buffered = fakeBuild({
				outputsPower = false,
				consumesPower = true,
				consPower = ConsumePower.new(0, 10, true),
			})
			graph:add(buffered)
			graph:update()
			-- Requested (1 - 0) * 10 = 10, needed 5 = produced 5, coverage 1: it takes 5 of its 10.
			assert.equal(buffered.power.status, 0.5)
			graph:update()
			-- Requested 5, needed 2.5, still covered: it takes the 2.5 it can per tick.
			assert.equal(buffered.power.status, 0.75)

			local stuck = PowerGraph.new(true)
			stuck:add(fakeBuild(producerBlock(), { production = 10 }))
			local zero = fakeBuild({
				outputsPower = false,
				consumesPower = true,
				consPower = ConsumePower.new(0, 0, true),
			}, { status = 0.25 })
			stuck:add(zero)
			stuck:update()
			assert.equal(zero.power.status, 0.25, "Mathf.zero(capacity) skips the fill")
		end)
	end,

	["an idle consumer gets an estimate, and a NaN estimate becomes 0"] = function()
		atDelta(function()
			local graph = PowerGraph.new(true)
			graph:add(fakeBuild(producerBlock(), { production = 0.5 }))
			local idle = fakeBuild(consumerBlock(1), { shouldConsumePower = false, status = 1 })
			graph:add(idle)
			graph:update()
			-- Needed 0 (it is not consuming), produced 0.25: 0.25 / (0 + 1 * 0.5).
			assert.equal(idle.power.status, 0.5)
			assert.equal(graph:getPowerNeeded(), 0, "an idle consumer needs nothing")

			local dark = PowerGraph.new(true)
			local free = fakeBuild(consumerBlock(0), { shouldConsumePower = false, status = 1 })
			dark:add(free)
			dark:update()
			assert.equal(free.power.status, 0, "0 / (0 + 0 * delta) is NaN, and the guard zeroes it")
		end)
	end,

	["cheating powers every consumer and stops the bookkeeping"] = function()
		atDelta(function()
			local graph = PowerGraph.new(true)
			local greedy = fakeBuild(consumerBlock(100), { cheat = true, status = 0 })
			local other = fakeBuild(consumerBlock(100), { status = 0 })
			graph:add(greedy)
			graph:add(other)
			graph:update()
			assert.equal(greedy.power.status, 1)
			assert.equal(other.power.status, 1, "the first consumer's cheat powers them all")
			assert.equal(graph:getLastPowerNeeded(), 1)
			assert.equal(graph:getLastPowerProduced(), 1)
			assert.equal(graph:getPowerBalance(), 0, "no balance sample was taken")
		end)
	end,

	["addGraph merges into the larger graph and retires its updater"] = function()
		atDelta(function()
			local small = PowerGraph.new()
			local lone = fakeBuild(producerBlock(), { production = 1 })
			small:add(lone)
			small:checkAdd()
			assert.truthy(small.entity.added)

			local big = PowerGraph.new()
			local a = fakeBuild(producerBlock(), { production = 1 })
			local b = fakeBuild(consumerBlock(1))
			big:add(a)
			big:add(b)

			small:addGraph(big)
			assert.equal(big.all.size, 3, "the small graph merged into the big one")
			assert.truthy(lone.power.graph == big)
			assert.truthy(not small.entity.added, "its updater was removed")
			assert.truthy(big.entity.added, "the surviving updater was added")

			big:addGraph(big)
			assert.equal(big.all.size, 3, "merging with itself does nothing")
		end)
	end,

	["reflow walks the connections into one graph"] = function()
		atDelta(function()
			local a = fakeBuild(producerBlock(), { production = 1 })
			local b = fakeBuild({ outputsPower = false, consumesPower = false, consPower = nil })
			local c = fakeBuild(consumerBlock(1))
			connect(a, b)
			connect(b, c)

			local graph = PowerGraph.new(true)
			graph:reflow(a)
			assert.equal(graph.all.size, 3)
			assert.equal(graph.producers.size, 1)
			assert.equal(graph.consumers.size, 1)
			for _, build in { a, b, c } do
				assert.truthy(build.power.graph == graph)
			end
		end)
	end,

	["remove splits the graph at the building and darkens the cut-off side"] = function()
		atDelta(function()
			local producer = fakeBuild(producerBlock(), { production = 10 })
			local middle = fakeBuild({ outputsPower = false, consumesPower = false, consPower = nil })
			local consumer = fakeBuild(consumerBlock(5), { status = 1 })
			connect(producer, middle)
			connect(middle, consumer)

			local graph = PowerGraph.new()
			graph:reflow(producer)
			graph:update()
			assert.near(consumer.power.status, 1, TOL)

			graph:remove(middle)
			assert.truthy(not graph.entity.added, "the old graph's updater is removed")
			assert.truthy(producer.power.graph ~= graph, "the producer got a new graph")
			assert.truthy(consumer.power.graph ~= graph, "the consumer got a new graph")
			assert.truthy(producer.power.graph ~= consumer.power.graph, "the two sides are apart")
			assert.equal(producer.power.graph.all.size, 1)
			assert.equal(consumer.power.graph.all.size, 1)
			assert.equal(consumer.power.status, 0, "its new graph updated once, with no producer")
			assert.truthy(middle.power.graph == graph, "the removed building keeps the invalid graph")
		end)
	end,

	["the updater entity ticks its graph"] = function()
		atDelta(function()
			local graph = PowerGraph.new()
			graph:add(fakeBuild(producerBlock(), { production = 1 }))
			local consumer = fakeBuild(consumerBlock(1))
			graph:add(consumer)
			graph.entity:update()
			assert.near(consumer.power.status, 1, TOL)
			assert.truthy(
				string.find(graph:toString(), "PowerGraph{producers=", 1, true) == 1,
				"toString names the lists"
			)
			assert.truthy(string.find(graph:toString(), "graphID=" .. graph:getID() .. "}", 1, true) ~= nil)
		end)
	end,

	["Consume holds Java's defaults and builder renames"] = function()
		local cons = Consume.new()
		assert.equal(cons.optional, false)
		assert.equal(cons.booster, false)
		assert.equal(cons.update, true)
		assert.equal(cons.multiplier({}), 1)
		assert.equal(cons:ignore(), false)
		assert.equal(cons:efficiency({}), 1)
		assert.equal(cons:efficiencyMultiplier({}), 1)
		cons:apply({})
		cons:build({}, nil)
		cons:trigger({})
		cons:updateBuilding({})
		cons:display(nil)

		assert.truthy(cons:optionalBool(true, false) == cons)
		assert.equal(cons.optional, true)
		assert.equal(cons.booster, false)
		cons:boost()
		assert.equal(cons.optional, true)
		assert.equal(cons.booster, true)
		cons:updateBool(false)
		assert.equal(cons.update, false)
		assert.truthy(Consume.instanceOf(cons))
		assert.equal(Consume.instanceOf({}), false)
	end,

	["ConsumePower asks for usage or room, and reports the module's status"] = function()
		local direct = ConsumePower.new(2, 0, false)
		assert.equal(direct.usage, 2)
		assert.equal(direct:ignore(), false)
		local wanting = fakeBuild(nil, { shouldConsume = true, status = 0.25 })
		local idle = fakeBuild(nil, { shouldConsume = false, status = 0.25 })
		assert.equal(direct:requestedPower(wanting), 2)
		assert.equal(direct:requestedPower(idle), 0)
		assert.equal(direct:efficiency(wanting), 0.25)

		local buffered = ConsumePower.new(0, 100, true)
		assert.equal(buffered:ignore(), true)
		assert.equal(buffered:requestedPower(wanting), 75, "(1 - 0.25) * 100")
		assert.equal(buffered:requestedPower(idle), 75, "a buffer asks whether or not it consumes")

		-- Java's float steps: usage and capacity round on construction.
		assert.equal(ConsumePower.new(0.1, 0, false).usage, 0.10000000149011612)

		-- apply wires the block to this consumer.
		local block = { hasPower = false, consPower = nil }
		direct:apply(block)
		assert.equal(block.hasPower, true)
		assert.truthy(block.consPower == direct)

		assert.truthy(ConsumePower.instanceOf(direct))
		assert.truthy(Consume.instanceOf(direct), "a ConsumePower is a Consume")
		assert.errors(function()
			direct:display(nil)
		end, "not yet ported (Stats)")
	end,

	["the condition and dynamic consumers ask their functions"] = function()
		local build = fakeBuild(nil)
		local on = ConsumePowerCondition.new(3, function(_b: any)
			return true
		end)
		local off = ConsumePowerCondition.new(3, function(_b: any)
			return false
		end)
		assert.equal(on:requestedPower(build), 3)
		assert.equal(off:requestedPower(build), 0)
		assert.truthy(ConsumePower.instanceOf(on))
		assert.truthy(ConsumePowerCondition.instanceOf(on))
		assert.equal(ConsumePowerCondition.instanceOf(ConsumePower.new()), false)

		local dyn = ConsumePowerDynamic.new(function(_b: any)
			return 4.5
		end)
		assert.equal(dyn:requestedPower(build), 4.5)
		assert.equal(dyn.displayedPowerUsage, 0)
		local shown = ConsumePowerDynamic.new(2, function(_b: any)
			return 1
		end)
		assert.equal(shown.displayedPowerUsage, 2)
		assert.equal(shown:requestedPower(build), 1, "the function, not the displayed value")
		assert.truthy(ConsumePowerDynamic.instanceOf(dyn))
		assert.errors(function()
			dyn:display(nil)
		end, "not yet ported (Stats)")
	end,

	["a dynamic consumer drives a graph through its function"] = function()
		atDelta(function()
			local block = {
				outputsPower = false,
				consumesPower = true,
				consPower = ConsumePowerDynamic.new(function(b: any)
					return b.wanted
				end),
			}
			local consumer = fakeBuild(block)
			consumer.wanted = 2
			local graph = PowerGraph.new(true)
			graph:add(fakeBuild(producerBlock(), { production = 1 }))
			graph:add(consumer)
			graph:update()
			-- Needed 2 * 0.5 = 1, produced 0.5: half satisfied.
			assert.equal(consumer.power.status, 0.5)
		end)
	end,
}
