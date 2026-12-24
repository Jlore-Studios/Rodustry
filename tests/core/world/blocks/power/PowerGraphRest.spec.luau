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

	["what is kept goes when the consumers' places change"] = function()
		local graph = PowerGraph.new(true)
		graph.needs[2], graph.given[2] = 3, 1
		graph:removeList({})
		assert.equal(graph.needs[2], nil)
		assert.equal(graph.given[2], nil)
		graph.needs[2], graph.given[2] = 3, 1
		graph:clear()
		assert.equal(graph.needs[2], nil)
		assert.equal(graph.given[2], nil)
	end,
})
