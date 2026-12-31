--!strict
-- Rodustry: original file (GPL-3.0).
-- A base that is lost at once (TeamData.destroyToDerelict, Tile.setTeams), of thousands of buildings: how much work each building is, counted in steps
-- (tests/steps) and not in seconds, and that it is no more in a larger base. And with Teams.FALLS, that a base falls over some updates.
local assert = require("../assert")
local steps = require("../steps")

local counted = steps.new()
local api = counted.require("src/api")
local Groups = counted.require("src/core/gen/Groups")
local Team = counted.require("src/core/game/Team")
local Teams = counted.require("src/core/game/Teams")
local Vars = counted.require("src/core/Vars")

local WIDTH = 100

-- So many buildings of crux: rows of belts that feed each other, with walls, routers and batteries between them.
local function base(count: number): any
	local blocks: { any } = { { block = "core-shard", x = 3, y = 3, team = "sharded" } }
	local height = count // WIDTH + 12
	for i = 0, count - 1 do
		local x, y = i % WIDTH, 10 + i // WIDTH
		local kind = if x % 25 == 24 then "router" elseif y % 6 == 5 then "copper-wall" else "conveyor"
		table.insert(blocks, { block = kind, x = x, y = y, rotation = if y % 2 == 0 then 0 else 1, team = "crux" })
	end
	local world =
		api.createWorld({ map = { width = WIDTH, height = height, floor = "sand-floor", blocks = blocks }, seed = 3 })
	world:step(5)
	return world
end

-- How many steps each building takes to be lost in one way.
local function each(count: number, lose: () -> ()): number
	local world = base(count)
	assert.equal(Team.crux:data().buildings.size, count)
	local began = counted.steps()
	lose()
	local all = counted.steps() - began
	assert.equal(Team.crux:data().buildings.size, 0)
	world:close()
	return all / count
end

local function fall()
	Team.crux:data():destroyToDerelict()
end

local function blast()
	-- Each by itself: an explosion's own search isn't what is counted.
	for _, build in table.clone(Team.crux:data().buildings.items) do
		build:kill()
	end
end

local function derelict(): number
	return Team.derelict:data().buildings.size
end

return {
	["a building of a large base takes no more to fall than one of a small base"] = function()
		local small, large = each(1000, fall), each(6695, fall)
		assert.truthy(large < small * 1.1, `{small} steps a building of 1,000, and {large} of 6,695`)
		assert.truthy(large < 400, `{large} steps a building`)
	end,

	["nor to be destroyed, however many are to be built again"] = function()
		local small, large = each(1000, blast), each(6695, blast)
		assert.truthy(large < small * 1.1, `{small} steps a building of 1,000, and {large} of 6,695`)
	end,

	["each belt of a base that fell is as if it had heard of each neighbor"] = function()
		local world = base(1000)
		local function looks(build: any): { any }
			return {
				build.blendbits,
				build.blendsclx,
				build.blendscly,
				build.blending,
				build.aligned,
				build.next ~= nil,
			}
		end
		local belts, blends = 0, 0
		local conveyor = Vars.content:block("conveyor")
		local buildBlending = conveyor.buildBlending
		conveyor.buildBlending = function(...): ...any
			blends += 1
			return buildBlending(...)
		end
		fall()
		conveyor.buildBlending = nil
		for _, build in table.clone(Groups.build.array.items) do
			if build.team == Team.derelict and build.blendbits ~= nil then
				belts += 1
				local before = looks(build)
				build:onProximityUpdate()
				assert.equal(before, looks(build))
			end
		end
		assert.truthy(belts > 500, `{belts} belts`)
		assert.equal(blends, belts, "how often one was worked out")
		world:close()
	end,

	["with FALLS a base falls over some updates, and is all derelict in a save meanwhile"] = function()
		local world = base(1000)
		local save: any, fallen = nil, 0
		Teams.FALLS = 100
		local ok, problem = pcall(function()
			fall()
			assert.equal(derelict(), 0)
			local destroyed = 0
			for update = 1, 10 do
				world:step()
				local left = Team.crux:data().buildings.size
				destroyed = 1000 - left - derelict()
				assert.equal(left, 1000 - update * 100, `update {update}`)
				if update == 4 then
					save, fallen = world:save(), derelict()
					assert.equal({ Team.crux:data().buildings.size, derelict() }, { left, fallen }, "after the save")
				end
			end
			assert.truthy(destroyed < 100, `{destroyed} destroyed`)
			assert.equal(next(Vars.state.teams.falling), nil)
			assert.equal(#Vars.state.teams.falls, 0)
			-- One in five or so is destroyed, as without it.
			world:step(400)
			assert.truthy(derelict() > 700 and derelict() < 880, `{derelict()} left`)
		end)
		Teams.FALLS = 0
		world:close()
		if not ok then
			error(problem, 0)
		end
		local loaded = api.loadWorld(save)
		assert.equal(Team.crux:data().buildings.size, 0)
		assert.equal(derelict(), fallen + 600)
		loaded:close()
	end,
}
