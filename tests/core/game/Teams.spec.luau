--!strict
-- Rodustry: original file (GPL-3.0).
-- Teams (src/core/game/Teams.luau) against Teams.java: the registry, the active-set maintenance, the team data
-- that needs no Building or unit internals, and BlockPlan. Fake cores stand in for CoreBuilds; the entity, group,
-- sector and net paths error, naming their cause.

local assert = require("../../assert")
local Team = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local Vars = require("../../../src/core/Vars")

local function setup()
	Vars.init()
end

local function fakeCore(team: any): any
	return { team = team }
end

return {
	["new registers the crux data, and get hands out one TeamData per team"] = function()
		setup()
		local teams = Teams.new()
		local crux = teams:get(Team.crux)
		assert.equal(teams:getOrNull(Team.crux), crux)
		assert.equal(teams:getOrNull(Team.sharded), nil)
		assert.equal(teams:get(Team.crux), crux)
		assert.truthy(teams:get(Team.sharded) ~= crux)
		assert.equal(teams.active.size, 1)
		assert.equal(teams.present.size, 0)
		assert.equal(teams.bosses.size, 0)
	end,

	["canInteract allows a team with itself and with derelict"] = function()
		setup()
		local teams = Teams.new()
		assert.equal(teams:canInteract(Team.sharded, Team.sharded), true)
		assert.equal(teams:canInteract(Team.sharded, Team.derelict), true)
		assert.equal(teams:canInteract(Team.sharded, Team.crux), false)
	end,

	["cores and playerCores start empty, and nothing is active"] = function()
		setup()
		local teams = Teams.new()
		assert.equal(teams:cores(Team.sharded).size, 0)
		assert.equal(teams:playerCores().size, 0)
		assert.equal(teams:isActive(Team.sharded), false)
		assert.equal(teams:isActive(Team.crux), false)
		-- The constructor lists crux, but nothing is active until a core registers.
		assert.equal(teams:getActive().size, 0)
		assert.equal(teams.active.size, 0)
	end,

	["registerCore adds once, unregisterCore prunes the active list"] = function()
		setup()
		local teams = Teams.new()
		local core = fakeCore(Team.sharded)
		teams:registerCore(core)
		teams:registerCore(core)
		assert.equal(teams:cores(Team.sharded).size, 1)
		assert.equal(teams:cores(Team.sharded):get(0), core)
		assert.equal(teams:isActive(Team.sharded), true)
		-- The constructor's crux entry is still listed.
		assert.equal(teams.active.size, 2)
		teams:unregisterCore(core)
		assert.equal(teams:cores(Team.sharded).size, 0)
		assert.equal(teams:isActive(Team.sharded), false)
		assert.equal(teams.active.size, 1)
		assert.equal(teams.active:get(0), teams:get(Team.crux))
	end,

	["updateActive re-registers an active team, and updateEnemies lists enemies"] = function()
		setup()
		local teams = Teams.new()
		local core = fakeCore(Team.sharded)
		teams:registerCore(core)
		-- Crux is pruned by getActive, sharded stays with its core.
		assert.equal(teams:getActive().size, 1)
		assert.equal(teams:getActive():get(0), teams:get(Team.sharded))
		local sharded, crux = teams:get(Team.sharded), teams:get(Team.crux)
		assert.equal(crux.coreEnemies, { Team.sharded })
		assert.equal(sharded.coreEnemies, { Team.crux })
		-- A second core on crux makes the two teams mutual enemies.
		teams:registerCore(fakeCore(Team.crux))
		assert.equal(teams:get(Team.sharded).coreEnemies, { Team.crux })
		assert.equal(teams:get(Team.crux).coreEnemies, { Team.sharded })
		-- Waves add the wave team to the active list.
		Vars.state.rules.waves = true
		teams:unregisterCore(core)
		teams:updateActive(Team.crux)
		assert.truthy(teams.active:contains(teams:get(Team.crux)))
		assert.truthy(teams.active:contains(teams:get(Vars.state.rules.waveTeam)))
	end,

	["playerCores reads the default team's cores"] = function()
		setup()
		local teams = Teams.new()
		local core = fakeCore(Team.sharded)
		teams:registerCore(core)
		assert.equal(teams:playerCores():get(0), core)
	end,

	["closestCore finds the nearest registered core"] = function()
		setup()
		local teams = Teams.new()
		assert.equal(teams:closestCore(0, 0, Team.sharded), nil)
		local near = fakeCore(Team.sharded)
		function near.dst2(_self: any, _x: number, _y: number): number
			return 1
		end
		local far = fakeCore(Team.sharded)
		function far.dst2(_self: any, _x: number, _y: number): number
			return 9
		end
		teams:registerCore(far)
		teams:registerCore(near)
		assert.equal(teams:closestCore(0, 0, Team.sharded), near)
	end,

	["eachEnemyCore visits every other active team's cores"] = function()
		setup()
		local teams = Teams.new()
		local shardCore, cruxCore = fakeCore(Team.sharded), fakeCore(Team.crux)
		teams:registerCore(shardCore)
		teams:registerCore(cruxCore)
		local seen = {}
		teams:eachEnemyCore(Team.sharded, function(core: any)
			table.insert(seen, core)
		end)
		assert.equal(seen, { cruxCore })
	end,

	["TeamData reads its fields: cores, counts, units and plans"] = function()
		setup()
		local teams = Teams.new()
		local data = teams:get(Team.sharded)
		assert.equal(data.team, Team.sharded)
		assert.equal(data:hasCore(), false)
		assert.equal(data:isAlive(), false)
		assert.equal(data:noCores(), true)
		assert.equal(data:core(), nil)
		assert.equal(data:getCount({}), 0)
		assert.equal(data:countType({ id = 0 }), 0)
		assert.equal(data:unitCache({ id = 0 }), nil)
		assert.equal(data:getUnits({ id = 0 }), nil)
		assert.equal(data.plans.size, 0)
		assert.equal(data.unitCount, 0)
		assert.equal(data.unitCap, 0)
		assert.equal(data.buildAi, nil)
		assert.equal(tostring(data), "TeamData{cores=[], team=sharded}")
		local core = fakeCore(Team.sharded)
		teams:registerCore(core)
		assert.equal(data:hasCore(), true)
		assert.equal(data:isAlive(), true)
		assert.equal(data:noCores(), false)
		assert.equal(data:core(), core)
	end,

	["getBuildings keeps one Seq per block, and counts it"] = function()
		setup()
		local teams = Teams.new()
		local data = teams:get(Team.sharded)
		local block = { name = "copper-wall" }
		local seq = data:getBuildings(block)
		assert.equal(data:getBuildings(block), seq)
		assert.equal(data:getCount(block), 0)
		seq:add(fakeCore(Team.sharded))
		assert.equal(data:getCount(block), 1)
		assert.equal(data:getCount({}), 0)
	end,

	["unitCache and countType index by type id"] = function()
		setup()
		local teams = Teams.new()
		local data = teams:get(Team.sharded)
		data.unitsByType = { "dagger-units" }
		assert.equal(data:unitCache({ id = 0 }), "dagger-units")
		assert.equal(data:getUnits({ id = 0 }), "dagger-units")
		assert.equal(data:unitCache({ id = 1 }), nil)
		data.typeCounts = { 3 }
		assert.equal(data:countType({ id = 0 }), 3)
		assert.equal(data:countType({ id = 1 }), 0)
	end,

	["BlockPlan keeps its shorts and prints Java's line"] = function()
		local block = setmetatable({ name = "copper-wall" }, {
			__tostring = function(self: any): string
				return self.name
			end,
		})
		local plan = Teams.BlockPlan.new(300, -5, 1, block, 5)
		assert.equal({ plan.x, plan.y, plan.rotation }, { 300, -5, 1 })
		assert.equal(plan.config, 5)
		assert.equal(plan.removed, false)
		assert.equal(tostring(plan), "BlockPlan{x=300, y=-5, rotation=1, block=copper-wall, config=5}")
	end,

	["TeamData.hasAI reaches the team rules, which wait for Rules.teams"] = function()
		setup()
		local teams = Teams.new()
		assert.errors(function()
			teams:get(Team.sharded):hasAI()
		end, "Team: not yet ported (Rules.teams)")
	end,

	["the entity, group, world and net paths error, naming their cause"] = function()
		setup()
		local teams = Teams.new()
		local data = teams:get(Team.sharded)
		assert.errors(function()
			teams:closestEnemyCore(0, 0, Team.sharded)
		end, "Teams: not yet ported (Building)")
		assert.errors(function()
			teams:anyEnemyCoresWithinBuildRadius(Team.sharded, 0, 0)
		end, "Teams: not yet ported (Building)")
		assert.errors(function()
			teams:anyEnemyCoresWithin(Team.sharded, 0, 0, 1)
		end, "Teams: not yet ported (Building)")
		assert.errors(function()
			teams:updateTeamStats()
		end, "Teams: not yet ported (Groups)")
		assert.errors(function()
			data:getClustered(0, 0)
		end, "Teams: not yet ported (Unit)")
		assert.errors(function()
			data:tree()
		end, "Teams: not yet ported (Vars.world)")
		assert.errors(function()
			data:updateCount({ id = 0 }, 1)
		end, "Teams: not yet ported (UnitType)")
		assert.errors(function()
			data:destroyToDerelict()
		end, "Teams: not yet ported (Building)")
		assert.errors(function()
			data:timeDestroy(0, 0, 1)
		end, "Teams: not yet ported (Building)")
		assert.errors(function()
			Teams.destroyPayload({})
		end, "Teams: not yet ported (Building)")
	end,
}
