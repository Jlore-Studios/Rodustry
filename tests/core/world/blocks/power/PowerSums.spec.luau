--!strict
-- Rodustry: original file (GPL-3.0).
-- A power graph keeps the sums of what is made and needed, a solar panel rests whatever the light does, and a generator until what it
-- burns is burnt. Whatever is kept is as if it had been worked out anew: each building's power and each graph's balance are the same in every tick
-- as in a world where none rests and nothing is kept.
local assert = require("../../../../assert")
local keep = require("../../../../keep")
local Api = require("../../../../../src/api")
local Attribute: any = require("../../../../../src/core/world/meta/Attribute")
local Groups: any = require("../../../../../src/core/gen/Groups")
local Idle: any = require("../../../../../src/core/entities/Idle")
local LAccess: any = require("../../../../../src/core/logic/LAccess")
local Time: any = require("../../../../../src/core/arc/util/Time")
local Vars: any = require("../../../../../src/core/Vars")

local TICKS = 700

-- A line for each tick, and what the graph did with it: in how many ticks a panel rested, and how many producers and consumers were asked.
local function play(resting: boolean): ({ string }, { rested: number, asked: number, most: number })
	Idle.on = resting
	local blocks: { any } = { { block = "core-shard", x = 60, y = 60, team = "sharded" } }
	local function place(block: string, x: number, y: number)
		table.insert(blocks, { block = block, x = x, y = y, team = "sharded" })
	end
	-- More of each kind than one block of a sum has.
	for x = 4, 43 do
		place("solar-panel", x, 5)
		place("solar-panel", x, 7)
		place("mender", x, 9)
		place("mender", x, 11)
	end
	for i = 0, 5 do
		place("solar-panel-large", 5 + i * 4, 15)
		place("combustion-generator", 5 + i * 4, 20)
		place("battery", 7 + i * 4, 20)
	end
	-- Its turn comes in the midst of the panels'.
	place("world-processor", 50, 5)
	for x = 4, 23 do
		place("solar-panel", x, 25)
	end
	place("steam-generator", 30, 25)
	place("power-source", 50, 20)
	-- Another graph, which makes a little more than it needs: so all have what they need, while the factory without a plan would get less, and it hangs
	-- on how much is made and needed.
	place("solar-panel-large", 5, 40)
	for i = 0, 3 do
		place("mender", 8 + i * 2, 40)
	end
	place("ground-factory", 18, 41)
	local world = Api.createWorld({
		map = { width = 70, height = 70, blocks = blocks } :: any,
		mode = "survival",
		seed = 9,
	})
	local lines, did = {}, { rested = 0, asked = 0, most = 0 }
	local ok, err = pcall(function()
		local content, state = Vars.content, Vars.state
		local function at(x: number, y: number): any
			local build = Vars.world:build(x, y)
			assert.truthy(build, `nothing stands at {x}, {y}`)
			return build
		end
		-- One graph of all of them, whatever a laser would reach.
		local first, second = at(4, 5), at(5, 40)
		local function link(build: any)
			local to = if build.tile.y < 40 then first else second
			to.power.links:addUnique(build:pos())
			build.power.links:addUnique(to:pos())
			to.power.graph:addGraph(build.power.graph)
		end
		for _, build in Groups.build do
			if build.power ~= nil and build ~= first and build ~= second and build.block.name ~= "power-source" then
				link(build)
			end
		end
		-- no battery has an update
		for i = 0, 5 do
			link(at(7 + i * 4, 20))
		end
		local processor = at(50, 5)
		local function burn(x: number, amount: number)
			at(x, 20).items:add(content:item("coal"), amount)
		end
		-- In the processor's turn, once.
		local function within(act: () -> ())
			local update = processor.updateTile
			processor.updateTile = function(self: any)
				processor.updateTile = update
				act()
				update(self)
			end
		end
		local rules = state.rules
		for tick = 1, TICKS do
			if tick == 20 or tick == 180 then
				for i = 0, 5 do
					burn(5 + i * 4, i + 1)
				end
			elseif tick == 40 then
				rules.lighting = true
				rules.ambientLight.a = 0.4
			elseif tick == 60 then
				-- the light changes in the midst of a tick, and in each
				processor:updateCode("op add n n 0.01\nsetrule solarMultiplier n\n")
			elseif tick == 100 then
				processor:updateCode("setrule solarMultiplier 1.3\nsetrule lighting 0\nstop\n")
			elseif tick == 130 then
				processor:updateCode("setrule lighting 1\nstop\n")
			elseif tick == 150 then
				at(10, 5):control(LAccess.enabled, 0, 0, 0, 0)
				at(14, 9):control(LAccess.enabled, 0, 0, 0, 0)
			elseif tick == 190 then
				at(10, 5):control(LAccess.enabled, 1, 0, 0, 0)
				at(14, 9):control(LAccess.enabled, 1, 0, 0, 0)
			elseif tick == 200 then
				at(20, 7):applyBoost(2, 40)
				at(21, 9):applyBoost(3, 50)
				at(5, 20):applyBoost(1.5, 70)
			elseif tick == 210 then
				at(22, 7):applySlowdown(0.5, 30)
			elseif tick == 220 then
				rules.solarMultiplier = 1.31
			elseif tick == 240 then
				at(8, 40):applyBoost(1.02, 40)
			elseif tick == 260 then
				-- the last takes its place in the lists
				at(8, 5).tile:remove()
				at(9, 9).tile:remove()
			elseif tick == 280 then
				Vars.world:tile(8, 5):setNet(content:block("solar-panel"), first.team, 0)
				link(at(8, 5))
				Vars.world:tile(9, 9):setNet(content:block("mender"), first.team, 0)
				link(at(9, 9))
			elseif tick == 300 then
				at(10, 40).power:setStatus(0.5)
			elseif tick == 310 then
				at(18, 41).power:setStatus(0.1)
			elseif tick == 320 then
				-- One that rests on may have had another status since its graph last gave it any.
				local graph, factory = second.power.graph, at(18, 41)
				if resting then
					assert.truthy(Idle.rests(factory), "a factory without a plan rests")
					graph:forget(graph.consumers:indexOf(factory) + 1)
				end
				factory.power.status = 0.25
			elseif tick == 330 then
				rules.attributes:set(Attribute.light, -0.3)
			elseif tick == 360 then
				first.power.graph:transferPower(-300)
			elseif tick == 402 then
				first.power.graph:transferPower(3000)
			elseif tick == 403 then
				rules.solarMultiplier = 0.2
				-- In the midst of a tick, in which some panels have the new light and some don't yet, the graph is made anew without this one.
				within(function()
					at(29, 11).tile:remove()
				end)
			elseif tick == 430 then
				rules.solarMultiplier = 2
			elseif tick == 440 then
				for i = 0, 5 do
					burn(5 + i * 4, 3)
				end
			elseif tick == 500 then
				rules.solarMultiplier = 1.3
				-- off for good
				at(30, 7).enabled = false
				Idle.changed(at(30, 7))
			elseif tick == 515 then
				rules.solarMultiplier = 1.4
			elseif tick == 520 then
				link(at(50, 20))
			end
			if tick > 460 and tick <= 490 then
				-- a slow server's updates are longer, and as long as they come
				world:step(tick % 3 + 1, tick % 3 + 1)
			else
				world:step()
			end
			local graph, other = first.power.graph, second.power.graph
			local line = {
				`{graph.lastPowerNeeded} {graph.lastPowerProduced} {graph.lastPowerStored} {graph.lastBalance}`,
				`{other.lastPowerNeeded} {other.lastPowerProduced} {at(10, 40).power.status} {at(18, 41).power.status}`,
			}
			local panel = at(12, 7)
			if Idle.rests(panel) then
				did.rested += 1
			end
			table.insert(line, `{panel:warmup()} {at(13, 7):ambientVolume()} {at(15, 7):getPowerProduction()}`)
			if tick % 7 == 0 then
				for _, build in Groups.build do
					if build.power ~= nil then
						Idle.settled(build)
						table.insert(
							line,
							`{build.block.name} {build.tile.x} {build.power.status} {build.productionEfficiency} {build.shouldConsumePower}`
						)
					end
				end
			end
			if tick % 50 == 0 then
				table.insert(line, world:hash())
			end
			if tick > 550 then
				did.asked += #graph.makersOpen
				did.most += graph.producers.size
			end
			lines[tick] = table.concat(line, "\n")
		end
	end)
	world:close()
	if not ok then
		error(err, 0)
	end
	return lines, did
end

-- The first line that two texts differ in.
local function differ(a: string, b: string): string?
	local ours, theirs = string.split(a, "\n"), string.split(b, "\n")
	for i = 1, math.max(#ours, #theirs) do
		if ours[i] ~= theirs[i] then
			return `{ours[i]}, not {theirs[i]}`
		end
	end
	return nil
end

return keep({ Idle, Time, Vars }, {
	["a graph that keeps its sums has the balance of one that adds up anew, tick by tick, whatever happens to those in it"] = function()
		local kept, did = play(true)
		local anew = play(false)
		for tick = 1, TICKS do
			local wrong = differ(kept[tick], anew[tick])
			assert.truthy(wrong == nil, `tick {tick}: {wrong}`)
		end
		assert.truthy(did.rested > TICKS * 0.8, `a panel rests: {did.rested} of {TICKS} ticks`)
		assert.truthy(did.asked < did.most * 0.1, `those that rest aren't asked: {did.asked} of {did.most}`)
	end,
})
