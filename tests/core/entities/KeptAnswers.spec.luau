--!strict
-- Rodustry: original file (GPL-3.0).
-- What bridges, liquid junctions, drills and power graphs keep of an answer is given up when that would be another: each case brings
-- about the one change that would leave it out of date.
local assert = require("../../assert")
local keep = require("../../keep")
local Api = require("../../../src/api")
local BuildingComp: any = require("../../../src/core/entities/comp/BuildingComp")
local ConsumeLiquid: any = require("../../../src/core/world/consumers/ConsumeLiquid")
local DataPatcher: any = require("../../../src/core/mod/DataPatcher")
local Fixture: any = require("../../upstream/mindustry/power/PowerTestFixture")
local Idle: any = require("../../../src/core/entities/Idle")
local PatchAsset: any = require("../../../src/core/mod/data/PatchAsset")
local PowerGraph: any = require("../../../src/core/world/blocks/power/PowerGraph")
local Rand: any = require("../../../src/core/arc/math/Rand")
local Seq: any = require("../../../src/core/arc/struct/Seq")
local Team: any = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")

local function patch(text: string): () -> ()
	local patcher, asset = DataPatcher.new(), PatchAsset.new(text)
	patcher:apply(Seq.with(asset), Seq.new(), false)
	assert.equal(asset.warnings.size, 0, asset.warnings:toString())
	return function()
		patcher:unapply(false)
	end
end

local function at(x: number, y: number): any
	local build = Vars.world:build(x, y)
	assert.truthy(build, `nothing stands at {x}, {y}`)
	return build
end

local function set(name: string, x: number, y: number, team: any?)
	Vars.world:tile(x, y):setNet(Vars.content:block(name), team or Team.sharded, 0)
end

-- Runs `body` in a world with these blocks, each a name, x and y.
local function within(places: { { any } }, body: (world: any) -> ()): () -> ()
	return function()
		local blocks: { any } = { { block = "core-shard", x = 40, y = 40, team = "sharded" } }
		for _, place in places do
			table.insert(blocks, { block = place[1], x = place[2], y = place[3], team = "sharded" })
		end
		local world = Api.createWorld({
			map = { width = 50, height = 50, floor = "sand-floor", blocks = blocks } :: any,
			mode = "sandbox",
			seed = 5,
		})
		local ok, err = pcall(body, world)
		world:close()
		assert.truthy(ok, err)
	end
end

return keep({ Idle, Vars }, {
	["a power network that loses a building is what upstream's own search finds, in its order"] = within(
		{},
		function(world)
			local rand = Rand.new(7)
			local names =
				{ "battery", "battery", "combustion-generator", "power-node", "diode", "plastanium-wall", "mender" }
			local function change()
				local x, y = 5 + rand:randomInt(7), 5 + rand:randomInt(7)
				set(names[1 + rand:randomInt(#names - 1)], x, y, if rand:randomInt(9) == 0 then Team.crux else nil)
			end
			for _ = 1, 160 do
				change()
			end
			local seen, split = 0, 0
			for _ = 1, 400 do
				change()
				local tile = Vars.world:tile(5 + rand:randomInt(7), 5 + rand:randomInt(7))
				local build = tile.build
				if build == nil or build.power == nil then
					continue
				end
				-- PowerGraph.java's remove, by what each building says of its connections now.
				local old, found, of = build.power.graph, {}, {} :: { [any]: any }
				for _, other in build:getPowerConnections(Seq.new()):copy() do
					if other.power.graph ~= old or of[other] ~= nil then
						continue
					end
					local all = { other }
					of[other] = all
					local i = 1
					while all[i] ~= nil do
						for _, next in all[i]:getPowerConnections(Seq.new()) do
							if next ~= build and of[next] ~= all then
								of[next] = all
								table.insert(all, next)
							end
						end
						i += 1
					end
					table.insert(found, all)
				end
				if rand:randomInt(3) == 0 then
					-- one of another team in its place, or its neighbors' lasers
					build:changeTeam(if build.team == Team.sharded then Team.crux else Team.sharded)
					continue
				end
				old:remove(build)
				for _, all in found do
					local graph = all[1].power.graph
					assert.truthy(graph ~= old, "a network of its own")
					assert.equal(graph.all.size, #all)
					for k, one in all do
						assert.truthy(rawequal(graph.all.items[k], one), "the same order")
					end
					seen += #all
				end
				split += if #found > 1 then 1 else 0
				tile:remove()
			end
			assert.truthy(seen > 300 and split > 20, `{seen} buildings in networks, {split} fell apart`)
			world:step(2)
		end
	),

	["a bridge asks anew for a source that stands elsewhere"] = within(
		{ { "bridge-conveyor", 10, 10 }, { "bridge-conveyor", 13, 10 }, { "router", 9, 10 } },
		function(world)
			local bridge, router, copper = at(10, 10), at(9, 10), Vars.content:item("copper")
			bridge:configured(nil, at(13, 10):pos())
			world:step()
			assert.equal(bridge:acceptItem(router, copper), true)
			-- as one that was carried to the side that the bridge leads to
			local tile, x = router.tile, router.x
			router.tile, router.x = Vars.world:tile(11, 10), x + 16
			assert.equal(bridge:acceptItem(router, copper), false)
			router.tile, router.x = tile, x
			assert.equal(bridge:acceptItem(router, copper), true)
		end
	),

	["nobody waits for a bridge whose other end is gone since it looked"] = within(
		{ { "bridge-conveyor", 10, 10 }, { "bridge-conveyor", 13, 10 }, { "router", 9, 10 } },
		function(world)
			local bridge, router = at(10, 10), at(9, 10)
			bridge:configured(nil, at(13, 10):pos())
			world:step(3)
			assert.equal(Idle.watchAccept(bridge, router, router), true)
			at(13, 10).tile:remove()
			assert.equal(Idle.watchAccept(bridge, router, router), false)
			world:step(2)
			assert.equal(Idle.watchAccept(bridge, router, router), false, "nor once it has looked")
			set("bridge-conveyor", 13, 10)
			assert.equal(Idle.watchAccept(bridge, router, router), true)
		end
	),

	["who waits for a bridge follows its other end, whether the bridge has looked at it yet or not"] = within(
		{ { "bridge-conveyor", 10, 10 }, { "bridge-conveyor", 13, 10 }, { "router", 9, 10 } },
		function(world)
			local bridge, router = at(10, 10), at(9, 10)
			bridge:configured(nil, at(13, 10):pos())
			local function follows(): boolean
				local followers = rawget(at(13, 10), "followers")
				return followers and table.find(followers, router) ~= nil or false
			end
			assert.equal(Idle.watchAccept(bridge, router, router), true)
			assert.equal(follows(), true, "before the bridge's update")
			world:step(3)
			Idle.changed(at(13, 10))
			assert.equal(follows(), false, "it was told")
			world:step()
			assert.equal(Idle.watchAccept(bridge, router, router), true)
			assert.equal(follows(), true, "after it")
		end
	),

	["whether the dump of one item is refused goes by that item"] = within(
		{ { "mechanical-drill", 10, 10 }, { "container", 12, 10 } },
		function()
			local drill, container = at(10, 10), at(12, 10)
			local copper, lead = Vars.content:item("copper"), Vars.content:item("lead")
			container.items:add(copper, container:getMaximumAccepted(copper))
			drill.items:add(copper, 3)
			assert.equal(drill:dumpBlocked(lead), true, "it has none")
			drill.items:add(lead, 3)
			assert.equal(drill:dumpBlocked(copper), true, "no room")
			assert.equal(drill:dumpBlocked(lead), false, "room")
			assert.equal(drill:dumpBlocked(), false, "room for one of them")
			container.items:add(lead, container:getMaximumAccepted(lead))
			assert.equal(drill:dumpBlocked(lead), true, "no room for either")
		end
	),

	["a junction finds who stands behind it when that isn't of its team"] = within(
		{ { "liquid-router", 9, 10 }, { "liquid-junction", 10, 10 } },
		function()
			local router, junction, water = at(9, 10), at(10, 10), Vars.content:liquid("water")
			assert.equal(junction:getLiquidDestination(router, water) == junction, true)
			-- junctions lead on whosever they are
			set("liquid-junction", 11, 10, Team.crux)
			set("liquid-router", 12, 10, Team.crux)
			assert.equal(junction:getLiquidDestination(router, water) == at(12, 10), true)
			Vars.world:tile(11, 10):remove()
			assert.equal(junction:getLiquidDestination(router, water) == junction, true)
			set("liquid-router", 11, 10)
			assert.equal(junction:getLiquidDestination(router, water) == at(11, 10), true)
			set("liquid-tank", 12, 10)
			assert.equal(junction:getLiquidDestination(router, water) == at(12, 10), true)
			-- a source on another side
			set("liquid-router", 10, 11)
			set("liquid-container", 10, 8)
			assert.equal(junction:getLiquidDestination(at(10, 11), water) == at(10, 8), true)
		end
	),

	["a drill whose dump was refused rests only while it is"] = within(
		{ { "mechanical-drill", 10, 10 }, { "container", 12, 10 } },
		function()
			local drill, store = at(10, 10), at(12, 10)
			local item = drill.dominantItem
			assert.truthy(item, "it has something to drill")
			drill.items:add(item, drill.block.itemCapacity)
			store.items:add(item, store.block.itemCapacity)
			local ran = true
			drill.timer = function()
				return ran
			end
			drill:updateTile()
			assert.truthy(drill:idleFor(true) > 0, "it is full, and so is the container")
			-- its next update dumps nothing, and there is room now
			ran = false
			store.items:clear()
			drill:updateTile()
			assert.equal(drill:idleFor(true), 0)
		end
	),

	["what canDump forbids is waited for by nobody"] = within(
		{ { "disassembler", 10, 10 }, { "container", 12, 10 } },
		function()
			local separator = at(10, 10)
			separator.items:add(Vars.content:item("scrap"), 1)
			assert.equal(separator:dump(), false)
			assert.equal(separator:dumpBlocked(), true)
			separator.items:add(Vars.content:item("copper"), 1)
			assert.equal(separator:dumpBlocked(), false)
		end
	),

	["who waits for room is woken by a patch that makes some"] = within(
		{ { "bridge-conveyor", 10, 10 }, { "bridge-conveyor", 13, 10 }, { "container", 14, 10 } },
		function(world)
			local first, last, store = at(10, 10), at(13, 10), at(14, 10)
			local copper = Vars.content:item("copper")
			first:configured(nil, last:pos())
			store.items:add(copper, store.block.itemCapacity)
			last.items:add(copper, 5)
			world:step(40)
			assert.equal(Idle.rests(last), true)
			local back = patch([[{"block": {"container": {"itemCapacity": 1000}}}]])
			local ok, err = pcall(function()
				world:step(60)
				assert.equal(last.items:total(), 0)
			end)
			back()
			assert.truthy(ok, err)
		end
	),

	-- An update asks updateConsumption nothing for one without consumers that stands as the last one left it.
	["one without consumers is as updateConsumption would leave it"] = within(
		{ { "router", 10, 10 }, { "mechanical-pump", 14, 10 } },
		function()
			local router, pump = at(10, 10), at(14, 10)
			local fields = { "efficiency", "optionalEfficiency", "potentialEfficiency", "shouldConsumePower" }
			local function stands(build: any, efficiency: number, potential: number, why: string)
				build:update()
				local got = {}
				for i, field in fields do
					got[i] = build[field]
				end
				assert.equal(got, { efficiency, efficiency, potential, true } :: { any }, why)
			end
			stands(router, 1, 1, "at first")
			-- as one that a save or a snapshot left otherwise
			for _, field in fields do
				router[field] = if field == "shouldConsumePower" then false else 0.5
				stands(router, 1, 1, field)
			end
			router.enabled = false
			stands(router, 0, 0, "disabled")
			router.enabled = true
			stands(router, 1, 1, "enabled again")

			-- a class that says itself whether it runs
			stands(pump, 0, 1, "a pump on land")
			pump.liquidDrop = Vars.content:liquid("water")
			stands(pump, 1, 1, "an empty pump")
			pump.liquids:add(pump.liquidDrop, pump.block.liquidCapacity)
			stands(pump, 0, 1, "a full one")

			-- and one that scales
			local class, block = getmetatable(router) :: any, router.block
			local own = rawget(class, "efficiencyScale")
			local scale = 1
			class.efficiencyScale = function(): number
				return scale
			end
			block.consumePlan = nil
			local ok, err = pcall(function()
				stands(router, 1, 1, "whole")
				scale = 0.5
				stands(router, 0.5, 1, "half")
			end)
			class.efficiencyScale = own
			block.consumePlan = nil
			assert.truthy(ok, err)
		end
	),

	["who says what items it takes takes no other"] = within({
		{ "ground-factory", 10, 10 },
		{ "bridge-conveyor", 14, 10 },
		{ "bridge-conveyor", 14, 13 },
		{ "bridge-conduit", 16, 10 },
		{ "bridge-conduit", 16, 13 },
		{ "duo", 18, 10 },
		{ "router", 20, 10 },
	}, function()
		local source, factory = at(20, 10), at(10, 10)
		local function holds(build: any): number
			local filter, taken = BuildingComp.itemsWanted(build), 0
			for slot, item in Vars.content:items().items do
				if build:acceptItem(source, item) then
					taken += 1
					assert.truthy(filter == false or (filter and filter[slot]), `{build.block.name} takes {item.name}`)
				end
			end
			return taken
		end
		at(14, 10):configured(nil, at(14, 13):pos())
		at(16, 10):configured(nil, at(16, 13):pos())
		for plan = 0, factory.block.plans.size - 1 do
			factory.currentPlan = plan
			assert.truthy(holds(factory) > 0)
		end
		assert.truthy(holds(at(14, 10)) > 0)
		assert.equal(holds(at(16, 10)), 0)
		assert.equal(BuildingComp.itemsWanted(at(16, 10)), nil, "nothing is offered to it")
		assert.truthy(holds(at(18, 10)) > 0)
	end),

	["an unloader brings a factory what a patch has it ask for"] = within(
		{ { "ground-factory", 10, 10 }, { "unloader", 12, 10 }, { "container", 13, 10 } },
		function(world)
			local factory, container = at(10, 10), at(13, 10)
			local scrap = Vars.content:item("scrap")
			factory.currentPlan = 0
			container.items:add(scrap, 100)
			world:step(60)
			assert.equal(factory.items:get(scrap), 0)
			local back = patch("block.ground-factory.plans.+: {\n unit: nova\n requirements: [scrap/20]\n time: 600\n}")
			factory.currentPlan = factory.block.plans.size - 1
			world:step(60)
			local got = factory.items:get(scrap)
			back()
			assert.truthy(got > 0, "none came")
			factory.currentPlan = 0
			world:step(60)
			assert.truthy(factory.items:get(scrap) <= got, "it asks for none again")
		end
	),

	["a consumer that a patch changes in place takes what it says"] = within(
		{ { "cryofluid-mixer", 10, 10 }, { "power-source", 14, 10 } },
		function()
			local build = at(10, 10)
			at(14, 10):configured(nil, build:pos())
			local cons: any = nil
			for _, consumer in build.block.consumers do
				if ConsumeLiquid.instanceOf(consumer) then
					cons = consumer
				end
			end
			build.power.status = 1
			build.items:add(Vars.content:item("titanium"), 5)
			build.liquids:add(cons.liquid, cons.amount)
			build:updateConsumption()
			assert.equal(build.efficiency, 1)
			local amount = cons.amount
			cons.amount = amount * 4
			build.block:afterPatch()
			build.liquids:reset(cons.liquid, amount)
			build:updateConsumption()
			cons.amount = amount
			build.block:afterPatch()
			assert.near(build.efficiency, 0.25, 1e-6)
			build.liquids:reset(cons.liquid, amount)
			build:updateConsumption()
			assert.equal(build.efficiency, 1)
		end
	),

	["a consumer that wakes between a graph's two passes gets what it would"] = function()
		Fixture.atDelta(function()
			local function graphOf(shouldConsumePower: boolean): (any, any, any)
				local graph = PowerGraph.new(true)
				local producer = Fixture.fakeBuild(Fixture.createFakeProducerBlock(0), { production = 0.5 })
				local consumer = Fixture.fakeBuild(
					Fixture.createFakeDirectConsumer(1),
					{ shouldConsumePower = shouldConsumePower, status = 0.1 }
				)
				graph:add(producer)
				graph:add(consumer)
				return graph, producer, consumer
			end
			-- one that should have power leaves its answer in the first place
			graphOf(true):update()
			local plain, _, expected = graphOf(false)
			plain:update()
			graphOf(true):update()
			local graph, producer, consumer = graphOf(false)
			graph:getPowerNeeded()
			graphOf(true):getPowerNeeded()
			graph.needs[1] = 0
			local production = producer.getPowerProduction
			producer.getPowerProduction = function(self: any): number
				graph:forget(1)
				return production(self)
			end
			graph:update()
			assert.equal(consumer.power.status, expected.power.status)
			assert.truthy(expected.power.status < 1)
		end)
	end,

	["a graph gives power to who has the place now"] = function()
		Fixture.atDelta(function()
			local graph = PowerGraph.new(true)
			local block = Fixture.createFakeDirectConsumer(1)
			local first, second = Fixture.fakeBuild(block), Fixture.fakeBuild(block)
			graph:add(Fixture.fakeBuild(Fixture.createFakeProducerBlock(0), { production = 2 }))
			graph:add(first)
			graph:update()
			assert.equal(first.power.status, 1)
			graph:removeList(first)
			first.power.status = 0
			graph:add(second)
			graph:update()
			assert.equal(second.power.status, 1)
			assert.equal(first.power.status, 0)
		end)
	end,
})
