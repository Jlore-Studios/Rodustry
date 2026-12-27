--!strict
-- Rodustry: original file (GPL-3.0).
-- A power graph keeps what a consumer needs while it rests (Idle.luau). Its balance and every consumer's status are the same in
-- every tick as in a world where none rests.
local assert = require("../../../../assert")
local keep = require("../../../../keep")
local Api = require("../../../../../src/api")
local Groups: any = require("../../../../../src/core/gen/Groups")
local Idle: any = require("../../../../../src/core/entities/Idle")
local LAccess: any = require("../../../../../src/core/logic/LAccess")
local PowerGraph: any = require("../../../../../src/core/world/blocks/power/PowerGraph")
local Time = require("../../../../../src/core/arc/util/Time")
local Vars = require("../../../../../src/core/Vars")

-- A line for each tick, and in how many of them, times consumers, a graph used what it had kept.
local function play(resting: boolean): ({ string }, number)
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 30, y = 30, team = "sharded" } }
	local function place(block: string, x: number, y: number)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded" })
	end
	place("power-node", 10, 10)
	place("solar-panel", 9, 10)
	place("solar-panel-large", 8, 13)
	for i = 0, 3 do
		place("mender", 12 + i * 2, 8)
		place("mend-projector", 12 + i * 3, 12)
	end
	place("power-source", 22, 22)
	local world = Api.createWorld({
		map = { width = 40, height = 40, blocks = blocks } :: any,
		mode = "survival",
		seed = 5,
	})
	local lines, kept = {}, 0
	local ok, err = pcall(function()
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		local node = at(10, 10)
		node:configured(nil, at(9, 10):pos())
		node:configured(nil, at(8, 13):pos())
		for i = 0, 3 do
			node:configured(nil, at(12 + i * 2, 8):pos())
			node:configured(nil, at(12 + i * 3, 12):pos())
		end
		for tick = 1, 900 do
			if tick == 200 then
				at(12, 12):control(LAccess.enabled, 0, 0, 0, 0)
			elseif tick == 260 then
				at(12, 12):control(LAccess.enabled, 1, 0, 0, 0)
			elseif tick == 350 then
				at(15, 12):applyBoost(2, 90)
			elseif tick == 500 then
				-- the last consumer takes its place
				at(12, 8).tile:remove()
			elseif tick == 505 then
				-- and one that needs more comes after it, where it was
				Vars.world:tile(5, 16):setNet(Vars.content:block("overdrive-projector"), node.team, 0)
				node:configured(nil, at(5, 16):pos())
			elseif tick == 600 then
				at(18, 12).power:setStatus(0.75)
			elseif tick == 650 or tick == 750 then
				-- linked, and cut again
				node:configured(nil, at(22, 22):pos())
			elseif tick == 800 then
				Vars.state.rules.teams:get(node.team).cheat = true
			elseif tick == 830 then
				Vars.state.rules.teams:get(node.team).cheat = false
			end
			-- a slow server's updates are longer
			if tick > 420 and tick <= 450 then
				-- and as long as they come
				world:step(tick % 4 + 1, tick % 4 + 1)
			else
				world:step()
			end
			local graph = node.power.graph
			for i = 1, graph.consumers.size do
				if graph.needs[i] then
					kept += 1
				end
			end
			if resting and tick == 450 then
				assert.truthy(next(graph.asks) ~= nil, "what they ask for is kept while the updates differ")
			end
			local line = { `{graph.lastPowerNeeded} {graph.lastPowerProduced} {graph.powerBalance:rawMean()}` }
			for _, build in Groups.build do
				if build.power ~= nil then
					table.insert(
						line,
						`{build.block.name} {build.tile.x} {build.power.status} {build.shouldConsumePower}`
					)
				end
			end
			if tick % 50 == 0 then
				table.insert(line, world:hash())
			end
			lines[tick] = table.concat(line, "\n")
		end
	end)
	world:close()
	if not ok then
		error(err, 0)
	end
	return lines, kept
end

-- The same for graphs that nothing feeds, which pass over their updates (PowerGraph.still), until something comes up. In how many they did.
local function alone(resting: boolean): ({ string }, number)
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 30, y = 30, team = "sharded" } }
	for i = 0, 3 do
		table.insert(blocks, { block = "mender", x = 6 + i * 4, y = 8, team = "sharded" })
	end
	table.insert(blocks, { block = "power-node", x = 8, y = 14, team = "sharded" })
	table.insert(blocks, { block = "solar-panel", x = 6, y = 16, team = "sharded" })
	table.insert(blocks, { block = "battery", x = 12, y = 16, team = "sharded" })
	local world = Api.createWorld({
		map = { width = 40, height = 40, blocks = blocks } :: any,
		mode = "survival",
		seed = 5,
	})
	local lines, passed = {}, 0
	local ok, err = pcall(function()
		local function at(x: number, y: number): any
			return Vars.world:build(x, y)
		end
		local node, first, second = at(8, 14), at(6, 8), at(10, 8)
		local function link(x: number, y: number)
			node:configured(nil, at(x, y):pos())
		end
		for tick = 1, 1150 do
			if tick == 100 then
				-- as a diode does
				first.power.graph:transferPower(5)
			elseif tick == 150 then
				first.power:setStatus(0.5)
			elseif tick == 200 then
				first:applyBoost(2, 40)
			elseif tick == 300 then
				link(6, 8)
			elseif tick == 330 then
				-- two of them, and nothing that feeds them
				link(10, 8)
			elseif tick == 400 or tick == 600 then
				-- linked, and cut again
				link(6, 16)
			elseif tick == 402 then
				-- a night, which ends
				Vars.state.rules.solarMultiplier = 0
			elseif tick == 560 then
				Vars.state.rules.solarMultiplier = 1
			elseif tick == 610 or tick == 800 then
				link(12, 16)
			elseif tick == 770 then
				at(12, 16).power:setStatus(0.01)
			elseif tick == 850 then
				Vars.state.rules.teams:get(node.team).cheat = true
			elseif tick == 870 then
				Vars.state.rules.teams:get(node.team).cheat = false
			elseif tick == 1020 then
				second:control(LAccess.enabled, 0, 0, 0, 0)
			elseif tick == 1060 then
				second:control(LAccess.enabled, 1, 0, 0, 0)
			elseif tick == 1100 then
				second.tile:remove()
			end
			if tick > 240 and tick <= 260 then
				world:step(tick % 3 + 1, tick % 3 + 1)
			else
				world:step()
			end
			local line = {}
			for _, updater in Groups.powerGraph do
				local graph = updater.graph
				passed += if graph.still then 1 else 0
				table.insert(
					line,
					`{graph.lastPowerNeeded} {graph.lastPowerProduced} {graph.lastPowerStored} {graph.lastCapacity} {graph.lastScaledPowerIn} {graph.lastScaledPowerOut} {graph.powerBalance:rawMean()} {graph.powerBalance.addedValues}`
				)
			end
			for _, build in Groups.build do
				if build.power ~= nil then
					table.insert(line, `{build.block.name} {build.tile.x} {build.power.status}`)
				end
			end
			if tick % 50 == 0 then
				table.insert(line, world:hash())
			end
			lines[tick] = table.concat(line, "\n")
		end
	end)
	world:close()
	if not ok then
		error(err, 0)
	end
	return lines, passed
end

-- What a factory that is to make nothing is told of its power: an estimate, by what it would need. It rests, and is overdriven for a while.
local function boosted(resting: boolean): { string }
	Idle.on = resting
	local blocks: { any } = {
		{ block = "core-shard", x = 30, y = 30, team = "sharded" },
		{ block = "solar-panel-large", x = 10, y = 10, team = "sharded" },
		{ block = "power-node", x = 13, y = 10, team = "sharded" },
		{ block = "ground-factory", x = 16, y = 10, team = "sharded" },
	}
	local world = Api.createWorld({
		map = { width = 40, height = 40, blocks = blocks } :: any,
		mode = "survival",
		seed = 5,
	})
	local lines = {}
	local ok, err = pcall(function()
		local factory, node = Vars.world:build(16, 10), Vars.world:build(13, 10)
		node:configured(nil, Vars.world:build(10, 10):pos())
		node:configured(nil, factory:pos())
		for tick = 1, 60 do
			if tick == 20 then
				assert.equal(Idle.rests(factory), resting, "it rests")
				factory:applyBoost(2, 20)
			end
			world:step()
			lines[tick] = tostring(factory.power.status)
		end
	end)
	world:close()
	if not ok then
		error(err, 0)
	end
	return lines
end

return keep({ Idle, Time, Vars }, {
	["a graph whose consumers rest is the same in every tick"] = function()
		local expected, none = play(false)
		local actual, kept = play(true)
		assert.equal(none, 0)
		-- seven or eight of them in most of 900 ticks
		assert.truthy(kept > 1500, `kept only {kept}`)
		for tick, line in expected do
			assert.equal(actual[tick], line, `tick {tick}`)
		end
	end,

	["a graph that nothing feeds is the same in every tick, whatever comes up"] = function()
		local want = alone(false)
		local got, passed = alone(true)
		for tick, line in want do
			assert.equal(got[tick], line, `tick {tick}`)
		end
		assert.truthy(passed > 1500, `it passed over {passed} updates only`)
	end,

	["a consumer at rest that needs nothing is told what it would get as fast as it is now"] = function()
		local want, got = boosted(false), boosted(true)
		assert.truthy(want[19] ~= want[25], "it would get less while it is faster")
		for tick, status in want do
			assert.equal(got[tick], status, `tick {tick}`)
		end
	end,

	["what is kept goes when the consumers' places change"] = function()
		local graph = PowerGraph.new(true)
		graph.needs[2], graph.given[2], graph.still = 3, 1, true
		graph:removeList({})
		assert.equal(graph.needs[2], nil)
		assert.equal(graph.given[2], nil)
		assert.equal(graph.still, false)
		graph.needs[2], graph.given[2], graph.still = 3, 1, true
		graph:clear()
		assert.equal(graph.still, false)
		assert.equal(graph.needs[2], nil)
		assert.equal(graph.given[2], nil)
	end,
})
