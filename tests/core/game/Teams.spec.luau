--!strict
-- Rodustry: original file (GPL-3.0).
-- Teams and TeamData (src/core/game/Teams.luau): teams, team data and the data-only queries, the enemy-core
-- queries over stub cores included. TeamWorlds.spec has what needs a world, held to Java's.

local assert = require("../../assert")
local keep = require("../../keep")
local Groups = require("../../../src/core/gen/Groups") :: any
local IntIntMap = require("../../../src/core/arc/struct/IntIntMap")
local Num = require("../../../src/core/java/Num")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Teams = require("../../../src/core/game/Teams")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local World = require("../../../src/core/core/World")

local TeamData = Teams.TeamData
local BlockPlan = Teams.BlockPlan

local ContentData = require("../../../src/core/content/ContentData")
local ContentType = require("../../../src/core/ctype/ContentType")

local function loadBase()
	Vars.init()
	-- Unit stand-ins, for the type counts' sizing (UnitType isn't ported yet).
	ContentData.load("unit")
end

-- A stub core: a team and a position.
local function core(team: any, x: number, y: number): any
	return {
		team = team,
		x = x,
		y = y,
		getX = function(self: any): number
			return self.x
		end,
		getY = function(self: any): number
			return self.y
		end,
		dst2 = function(self: any, px: number, py: number): number
			local dx = self.x - px
			local dy = self.y - py
			return dx * dx + dy * dy
		end,
		within = function(self: any, px: number, py: number, radius: number): boolean
			return self:dst2(px, py) < radius * radius
		end,
	}
end

-- A stub unit: a team and a flight flag.
local function unit(flying: boolean, x: number, y: number): any
	return {
		isFlying = function()
			return flying
		end,
		x = x,
		y = y,
	}
end

return keep({ Vars }, {
	["new starts with the wave team, and get makes data on demand"] = function()
		loadBase()
		local teams: any = Teams.new()
		assert.truthy(Teams.instanceOf(teams))
		assert.truthy(not Teams.instanceOf({}))
		local crux = teams:get(Team.crux)
		assert.truthy(teams:getOrNull(Team.crux) == crux)
		assert.truthy(teams.active:contains(crux))
		assert.equal(teams:getOrNull(Team.sharded), nil)
		local sharded = teams:get(Team.sharded)
		assert.truthy(sharded ~= crux)
		assert.truthy(sharded.team == Team.sharded)
		assert.truthy(teams:getOrNull(Team.sharded) == sharded)
		assert.truthy(TeamData ~= nil)
	end,

	["playerCores, cores, isActive and canInteract"] = function()
		loadBase()
		local teams: any = Teams.new()
		assert.equal(teams:playerCores().size, 0)
		assert.equal(teams:cores(Team.sharded).size, 0)
		assert.equal(teams:isActive(Team.sharded), false)
		assert.equal(teams:canInteract(Team.sharded, Team.sharded), true)
		assert.equal(teams:canInteract(Team.sharded, Team.derelict), true)
		assert.equal(teams:canInteract(Team.sharded, Team.crux), false)
	end,

	["registerCore and unregisterCore track cores and activity"] = function()
		loadBase()
		local teams: any = Teams.new()
		local c = core(Team.sharded, 0, 0)
		teams:registerCore(c)
		assert.truthy(teams:cores(Team.sharded):contains(c))
		assert.equal(teams:isActive(Team.sharded), true)
		assert.truthy(teams:get(Team.sharded):hasCore())
		assert.truthy(teams:get(Team.sharded):isAlive())
		assert.equal(teams:get(Team.sharded):noCores(), false)
		assert.truthy(teams:get(Team.sharded):core() == c)

		teams:registerCore(c)
		assert.equal(teams:cores(Team.sharded).size, 1)

		teams:unregisterCore(c)
		assert.equal(teams:cores(Team.sharded).size, 0)
		assert.equal(teams:isActive(Team.sharded), false)
		assert.equal(teams:get(Team.sharded):core(), nil)

		teams:updateActive(Team.sharded)
		assert.equal(teams.active:contains(teams:get(Team.sharded)), false)
		teams:registerCore(c)
		teams:updateActive(Team.sharded)
		assert.truthy(teams.active:contains(teams:get(Team.sharded)))
		-- getActive prunes the spent.
		teams:unregisterCore(c)
		teams:getActive()
		assert.equal(teams.active:contains(teams:get(Team.sharded)), false)
	end,

	["updateEnemies lists the other active teams"] = function()
		loadBase()
		local teams: any = Teams.new()
		teams:updateEnemies()
		assert.equal(teams:get(Team.crux).coreEnemies, {})
		teams:registerCore(core(Team.sharded, 0, 0))
		local foes = teams:get(Team.crux).coreEnemies
		assert.equal(#foes, 1)
		assert.truthy(foes[1] == Team.sharded)
	end,

	["closestCore finds the nearest core, and eachEnemyCore walks them"] = function()
		loadBase()
		local teams: any = Teams.new()
		assert.equal(teams:closestCore(0, 0, Team.sharded), nil)
		local near = core(Team.crux, 10, 0)
		local far = core(Team.crux, 100, 0)
		teams:registerCore(far)
		teams:registerCore(near)
		assert.truthy(teams:closestCore(0, 0, Team.crux) == near)

		local seen = {}
		teams:eachEnemyCore(Team.sharded, function(tile: any)
			table.insert(seen, tile)
		end)
		assert.equal(#seen, 2)
	end,

	["getBuildings caches by block, and counts are per type"] = function()
		loadBase()
		local teams: any = Teams.new()
		local data = teams:get(Team.sharded)
		assert.equal(data:getCount("wall"), 0)
		local seq = data:getBuildings("wall")
		assert.truthy(data:getBuildings("wall") == seq)
		seq:add("b1")
		seq:add("b2")
		assert.equal(data:getCount("wall"), 2)

		local dtype: any = Vars.content:getByID(ContentType.unit, 3)
		assert.equal(data:countType(dtype), 0)
		data:updateCount(dtype, 5)
		assert.equal(data:countType(dtype), 5)
		assert.equal(data.unitCount, 5)
		data:updateCount(dtype, -2)
		assert.equal(data:countType(dtype), 3)
		data:updateCount(nil, 10)
		assert.equal(data.unitCount, 3)

		data.unitsByType = { nil, nil, nil, { "u" } }
		assert.truthy(data:unitCache(dtype) == data.unitsByType[4])
		assert.truthy(data:getUnits(dtype) == data.unitsByType[4])
		assert.equal(data:unitCache({ id = 0 }), nil)

		local data2 = teams:get(Team.crux)
		assert.equal(data2.unitsByType, nil)
		assert.equal(data2:unitCache(dtype), nil)
		assert.equal(data2.typeCounts, nil)
		assert.equal(data2:countType(dtype), 0)
	end,

	["active, core and presence read the Seq"] = function()
		loadBase()
		local teams: any = Teams.new()
		local data = teams:get(Team.sharded)
		assert.equal(data:active(), false)
		data.buildings:add({})
		assert.equal(data:active(), true)
		assert.truthy(data.presentFlag == false)
	end,

	["getClustered counts the grounded units by cell"] = function()
		loadBase()
		local oldTime = Time.time
		Time.time = 0
		local ok, err = pcall(function()
			local teams: any = Teams.new()
			local data = teams:get(Team.sharded)
			data.units:add(unit(false, 10, 10))
			data.units:add(unit(false, 20, 20))
			data.units:add(unit(true, 10, 10))
			Time.time = 20
			assert.equal(data:getClustered(15, 15), 2)
			assert.equal(data:getClustered(500, 500), 0)
			-- Within the window, the counts hold.
			data.units:add(unit(false, 15, 15))
			assert.equal(data:getClustered(15, 15), 2)
			Time.time = 40
			assert.equal(data:getClustered(15, 15), 3)
		end)
		Time.time = oldTime
		if not ok then
			error(err, 0)
		end
	end,

	["toString names the team, and BlockPlan holds its fields"] = function()
		loadBase()
		local teams: any = Teams.new()
		local data = teams:get(Team.sharded)
		assert.truthy(string.find(data:toString(), "sharded", 1, true) ~= nil)

		local plan: any = BlockPlan.new(300, -5, 1, "wall", nil)
		assert.equal(plan.x, Num.int16(300))
		assert.equal(plan.y, -5)
		assert.equal(plan.rotation, 1)
		assert.equal(plan.block, "wall")
		assert.equal(plan.config, nil)
		assert.equal(plan.removed, false)
		assert.truthy(string.find(plan:toString(), "wall", 1, true) ~= nil)
	end,

	["the enemy-core queries read the active cores and their build radii"] = function()
		loadBase()
		local teams: any = Teams.new()
		-- Team.rules() and Team.data() read the game state's teams and rules.
		Vars.state.teams = teams
		local mine = core(Team.sharded, 0, 0)
		local near = core(Team.crux, 30, 40)
		local far = core(Team.malis, 900, 0)
		teams:registerCore(mine)
		teams:registerCore(near)
		teams:registerCore(far)
		teams:updateEnemies()

		assert.truthy(rawequal(teams:closestEnemyCore(0, 0, Team.sharded), near), "the nearer enemy core")
		assert.truthy(rawequal(teams:closestEnemyCore(880, 0, Team.sharded), far), "distance decides")
		assert.equal(teams:get(Team.sharded):hasAI(), false, "no AI rules by default")
		Vars.state.rules.teams:get(Team.sharded).buildAi = true
		assert.equal(teams:get(Team.sharded):hasAI(), true, "the team rule decides")

		-- The build radius is the rule's 400 plus the tile margin; the raw radius query is exact.
		assert.equal(teams:anyEnemyCoresWithinBuildRadius(Team.sharded, 30, 400), true, "inside crux's radius")
		assert.equal(
			teams:anyEnemyCoresWithinBuildRadius(Team.sharded, 30, 445),
			true,
			"405 from the core: past 400, inside it plus the tile margin"
		)
		assert.equal(teams:anyEnemyCoresWithinBuildRadius(Team.sharded, 30, 460), false, "past it")
		assert.equal(teams:anyEnemyCoresWithin(Team.sharded, 30, 49, 10), true, "within 10 of crux's core")
		assert.equal(teams:anyEnemyCoresWithin(Team.sharded, 30, 51, 10), false, "not within 10")
		assert.equal(teams:anyEnemyCoresWithin(Team.crux, 0, 5, 10), true, "sharded's core is crux's enemy")
		-- A team whose cores are unprotected imposes no radius.
		Vars.state.rules.teams:get(Team.crux).protectCores = false
		assert.equal(teams:anyEnemyCoresWithin(Team.sharded, 30, 49, 10), false, "unprotected cores don't count")
		assert.equal(teams:anyEnemyCoresWithinBuildRadius(Team.sharded, 30, 400), false, "nor in the build radius")
	end,

	["a team with nothing falls quietly, and stats of nothing are the teams with cores or waves"] = function()
		loadBase()
		Vars.world = World.new()
		local teams: any = Vars.state.teams
		local data = teams:get(Team.sharded)
		data.plans:add({} :: any)
		data:timeDestroy(0, 0, 10)
		assert.equal(data.plans.size, 1)
		data:destroyToDerelict()
		assert.equal(data.plans.size, 0)
		teams:updateTeamStats()
		assert.equal(teams.present.size, 0)
		Vars.state.rules.waves = true
		teams:updateTeamStats()
		assert.equal(teams.present.size, 1)
		assert.truthy(teams.present:first().team == Vars.state.rules.waveTeam)
	end,

	["a team's lists fill a gap with their last, as Java's unordered ones do"] = function()
		loadBase()
		local data = (Vars.state.teams :: any):get(Team.sharded)
		for _, list in { data.units, data.players, data.buildings, data:getBuildings({}) } :: { any } do
			list:add("a")
			list:add("b")
			list:add("c")
			list:remove("a")
			assert.equal({ list:get(0), list:get(1) }, { "c", "b" })
		end
	end,

	["updateEnemies brings in the wave team only with waves"] = function()
		loadBase()
		local teams: any = Vars.state.teams
		teams.active:clear()
		teams:updateEnemies()
		assert.equal(teams.active.size, 0)
		Vars.state.rules.waves = true
		teams:updateEnemies()
		assert.equal(teams.active.size, 1)
	end,

	["one building or one unit makes a team present, whatever the unit's type"] = function()
		loadBase()
		Vars.world = World.new()
		local group, players = Groups.unit, Groups.player
		local teams: any = Vars.state.teams
		local types = Vars.content:units()
		teams:get(Team.malis).buildings:add({} :: any)
		-- the last type first, so that the lists by type must hold it at once
		local made = {}
		for i, type_ in { types:peek(), types:first() } do
			made[i] = {
				type = type_,
				team = Team.blue,
				isBoss = function(): boolean
					return false
				end,
				hitbox = function(_self: any, rect: any)
					rect:set(1, 1, 1, 1)
				end,
			}
		end
		table.insert(made, { team = Team.green } :: any) -- of no type: passed over
		Groups.unit = Seq.with(table.unpack(made))
		local ok, err = pcall(function()
			teams:updateTeamStats()
			local present = {}
			for _, data in teams.present do
				table.insert(present, data.team.id)
			end
			assert.equal(present, { Team.malis.id, Team.blue.id })
			local data = teams:get(Team.blue)
			local lists = data.unitsByType
			assert.equal({ data:unitCache(types:peek()).size, data:unitCache(types:first()).size }, { 1, 1 })
			assert.equal(data.unitCount, 2)
			teams:updateTeamStats()
			assert.truthy(data.unitsByType == lists, "the same lists again")
			assert.equal(data.unitCount, 2)
			-- one left, then none; and a player who comes and goes
			local function left(): { number }
				return { data.units.size, data.unitCount, data:unitCache(types:first()).size, data.players.size }
			end
			local player: any = { team = Team.blue }
			Groups.unit, Groups.player = Seq.with(made[2]), Seq.with(player)
			teams:updateTeamStats()
			assert.equal(left(), { 1, 1, 1, 1 })
			Groups.unit, Groups.player = Seq.new(), Seq.new()
			teams:updateTeamStats()
			assert.equal(left(), { 0, 0, 0, 0 })
			assert.equal(teams.present:contains(data), false)
			-- neoplasm lives in its units
			local neoplastic = teams:get(Team.neoplastic)
			assert.equal(neoplastic:active(), false)
			neoplastic.units:add(made[1])
			data.units:add(made[1])
			assert.equal({ neoplastic:active(), data:active() }, { true, false })
		end)
		Groups.unit, Groups.player = group, players
		if not ok then
			error(err, 0)
		end
	end,

	["a building that turns derelict is planned again, whatever stood there before"] = function()
		loadBase()
		local called = {}
		local build: any = {
			pos = function(): number
				return 5
			end,
			getPayload = function(): any
				return nil
			end,
			addPlan = function(_self: any, checkPrevious: boolean, ignoreConditions: boolean)
				table.insert(called, { checkPrevious, ignoreConditions })
			end,
			kill = function() end,
		}
		Vars.world = {
			build = function(): any
				return nil
			end,
		} :: any
		local data = (Vars.state.teams :: any):get(Team.sharded)
		data:scheduleDerelict(build)
		data:finishScheduleDerelict()
		assert.equal(called, { { false, true } })
		Time.clear()
	end,

	["a team's units have a tree of the world's size, made on first use"] = function()
		loadBase()
		local world = Vars.world
		local sized = World.new()
		sized:resize(10, 20)
		Vars.world = sized
		local data: any = Teams.new():get(Team.sharded)
		local tree = data:tree()
		Vars.world = world
		assert.equal(tree, data:tree())
		assert.equal({ tree.bounds.x, tree.bounds.y, tree.bounds.width, tree.bounds.height }, { -250, -250, 580, 660 })
	end,

	["IntIntMap and ObjectMap back the counts"] = function()
		assert.truthy(IntIntMap ~= nil)
		assert.truthy(ObjectMap ~= nil)
	end,
})
