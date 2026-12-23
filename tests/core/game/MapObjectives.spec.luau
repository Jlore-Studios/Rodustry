--!strict
-- Rodustry: original file (GPL-3.0).
-- MapObjectives and its objectives (src/core/game/MapObjectives.luau) against Java
-- (data/upstream/vectors/game-objectives.json, by tools/extract/VectorsGame.java): every constructor, text and update,
-- and trees of objectives run to their end. The markers are in Markers.spec.
local assert = require("../../assert")
local calls = require("../../calls")
local gameobjects = require("../../gameobjects")
local Core = require("../../../src/core/arc/Core")
local Items = require("../../../src/core/content/Items")
local MapObjectives = require("../../../src/core/game/MapObjectives") :: any
local Point2 = require("../../../src/core/arc/math/geom/Point2")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars") :: any

local vectors = gameobjects.load("objectives")
local null = gameobjects.null

-- Runs fn in a game with the content made and VectorsGame's bundle, then puts everything back.
local function withGame(fn: () -> ())
	local state, content, world, bundle, delta = Vars.state, Vars.content, Vars.world, Core.bundle, Time.delta
	local headless = Vars.headless
	Vars.init()
	Vars.content:createBaseContent()
	Vars.headless = true
	Core.bundle = gameobjects.bundle()
	-- A map with no locales of its own.
	Vars.state.mapLocales = {
		containsProperty = function(): boolean
			return false
		end,
	}
	local ok, err = pcall(fn)
	Vars.state, Vars.content, Vars.world, Core.bundle, Time.delta = state, content, world, bundle, delta
	Vars.headless = headless
	if not ok then
		error(err, 0)
	end
end

-- The buildings VectorsGame places.
local function placeBuildings()
	local blocks = Vars.content
	local placed: { [string]: any } = {
		["1,1"] = { block = blocks:block("router"), team = Team.crux },
		["2,1"] = { block = blocks:block("router"), team = Team.sharded },
		["3,1"] = { block = blocks:block("conveyor"), team = Team.crux },
		["4,1"] = { block = blocks:block("router"), team = Team.crux },
	}
	Vars.world = {
		build = function(_self: any, x: number, y: number): any
			return placed[`{x},{y}`]
		end,
	}
end

local function text(value: any): any
	return if value == null then nil else value
end

return {
	["the objective types are Java's, in its order, under both names"] = function()
		local names, tags = {}, {}
		for _, class in MapObjectives.allObjectiveTypes do
			table.insert(names, class.simpleName)
			assert.truthy(MapObjectives[class.simpleName] == class, class.simpleName)
		end
		assert.equal(names, vectors.types)
		for _, tag in MapObjectives.classTags do
			tags[tag[1]] = tag[2]
		end
		assert.truthy(tags.buildCount == MapObjectives.BuildCountObjective)
		assert.truthy(tags.BuildCount == MapObjectives.BuildCountObjective)
		assert.truthy(tags.shapeText == MapObjectives.ShapeTextMarker)
		assert.truthy(tags.Minimap == MapObjectives.PointMarker)
		assert.truthy(tags.minimap == MapObjectives.PointMarker)
	end,

	["every objective is made, shown and updated as Java's is"] = function()
		withGame(function()
			placeBuildings()
			local state = Vars.state
			state.stats.placedBlockCount:put(Vars.content:block("router"), 7)
			state.stats.placedBlockCount:put(Vars.content:block("duo"), 30)
			state.stats.coreItemCount:put(Items.lead, 12)
			state.stats.coreItemCount:put(Items.copper, 2)
			state.stats.enemyUnitsDestroyed = 9
			state.teams:get(Team.sharded):updateCount(Vars.content:unit("flare"), 5)
			state.teams:get(Team.sharded):updateCount(Vars.content:unit("dagger"), 1)
			state.rules.objectiveTimerMultiplier = calls.float(1060320051)
			state.rules.objectiveFlags:add("set")

			local wrong = {}
			for i, case in vectors.made do
				local objective = gameobjects.make(MapObjectives[case.type], case.args)
				local at = `{i}, {case.type}`
				local function same(what: string, got: any, want: any)
					if got ~= want then
						table.insert(wrong, `{at}: {what}: got {got}, Java {want}`)
					end
				end
				for _, difference in gameobjects.differences(case.state, objective) do
					table.insert(wrong, `{at}: {difference}`)
				end
				assert.equal(gameobjects.extra(case.state, objective), {}, at)
				same("toString", objective:toString(), case.string)
				same("typeName", objective:typeName(), case.typeName)
				Time.delta = calls.float(case.delta)
				same("text", objective:getText(), text(case.text))
				if case.update ~= null then
					same("update", objective:update(), case.update)
				end
				same("the text after", objective:getText(), text(case.after))
				for _, difference in gameobjects.differences(case["end"], objective) do
					table.insert(wrong, `{at}, at the end: {difference}`)
				end
			end
			assert.none(wrong, "objectives")
			assert.truthy(#vectors.made > 100, "how many cases")
		end)
	end,

	["a block is destroyed unless its own team's building of it is there"] = function()
		withGame(function()
			placeBuildings()
			for _, case in vectors.destroyed do
				local block, team = Vars.content:block(case[2]), Team.get(case[3])
				local at = `{case[2]} of {team.name} at {case[1]}`
				local one = MapObjectives.DestroyBlockObjective.new(block, case[1], 1, team)
				assert.equal(one:update(), case[4], at)
				local places = { Point2.new(case[1], 1), Point2.new(4, 1) }
				local two = MapObjectives.DestroyBlocksObjective.new(block, team, places)
				assert.equal(two:progress(), case[5], at)
				assert.equal(two:update(), case[6], at)
			end
		end)
	end,

	["a timer shows its minutes and seconds left"] = function()
		withGame(function()
			Vars.state.rules.objectiveTimerMultiplier = calls.float(1060320051)
			for _, case in vectors.timers do
				local duration = calls.float(case[1])
				assert.equal(MapObjectives.TimerObjective.new("{0}", duration):getText(), case[2], tostring(duration))
			end
		end)
	end,

	["a timer's time is a float, as Java's parameter is"] = function()
		assert.equal(MapObjectives.TimerObjective.new(nil, 1 / 3).duration, calls.float(1051372203))
	end,

	["a timer is up once its count is its time, as a float"] = function()
		withGame(function()
			for i, case in vectors.timerEnds do
				Vars.state.rules.objectiveTimerMultiplier = calls.float(case[2])
				Time.delta = calls.float(case[3])
				local timer = MapObjectives.TimerObjective.new(nil, calls.float(case[1]))
				assert.equal(timer:update(), case[4], tostring(i))
			end
		end)
	end,

	["a timer counts in floats, and shows its last second as Java does"] = function()
		withGame(function()
			local timer = MapObjectives.TimerObjective.new(nil, 60)
			for i, case in vectors.timerCounts do
				Time.delta = calls.float(case[1])
				timer:update()
				assert.equal(timer.countup, calls.float(case[2]), tostring(i))
			end
			for i, case in vectors.timersBelow do
				Vars.state.rules.objectiveTimerMultiplier = calls.float(case[2])
				local shown = MapObjectives.TimerObjective.new("{0}", calls.float(case[1])):getText()
				assert.equal(shown, case[3], tostring(i))
			end
		end)
	end,

	["an objective whose parents were done stays free of them"] = function()
		local before = MapObjectives.FlagObjective.new("a", "a")
		local after = MapObjectives.FlagObjective.new("b", "b"):parent(before)
		for i, completed in { false, true, false } do
			before.completed = completed
			assert.equal(after:dependencyFinished(), vectors.parents[i], tostring(i))
		end
	end,

	["units destroyed count up to the objective's own number"] = function()
		withGame(function()
			Vars.state.stats.enemyUnitsDestroyed = 9
			for count, done in { [8] = true, [9] = true, [10] = false } do
				assert.equal(MapObjectives.DestroyUnitsObjective.new(count):update(), done, tostring(count))
			end
		end)
	end,

	["trees of objectives finish in Java's order"] = function()
		withGame(function()
			for number, run in vectors.runs do
				Vars.init()
				local rules = Vars.state.rules
				local all = rules.objectives
				rules.objectiveTimerMultiplier = calls.float(run.multiplier)
				local list: { any }, roots = {}, {}
				for i, case in run.objectives do
					local objective = if case.timer ~= null
						then MapObjectives.TimerObjective.new(nil, calls.float(case.timer))
						else MapObjectives.FlagObjective.new(case.flag, nil)
					assert.truthy(objective:setFlagsAdded(case.added):setFlagsRemoved(case.removed) == objective)
					list[i] = objective
					if case.parent ~= -1 then
						local parent = list[case.parent + 1]
						assert.truthy(parent:child(objective) == parent)
					else
						table.insert(roots, objective)
					end
					if case.second ~= -1 then
						assert.truthy(objective:parent(list[case.second + 1]) == objective)
					end
				end
				all:add(roots)
				local order = {}
				for _, objective in all do
					table.insert(order, (table.find(list, objective) :: number) - 1)
					assert.equal(objective.children.size, 0, "its children are flattened")
				end
				assert.equal(order, run.order, `run {number}: order`)

				for tick, step in run.steps do
					local at = `run {number}, step {tick}`
					Time.delta = calls.float(step.delta)
					if step.set ~= null then
						rules.objectiveFlags:add(step.set)
					end
					if step.reset then
						all:each(function(objective: any)
							objective:reset()
						end)
					end
					all:update()
					local done, running, timers, flags = {}, {}, {}, {}
					for i, objective in list do
						if objective:isCompleted() then
							table.insert(done, i - 1)
						end
					end
					all:eachRunning(function(objective: any)
						table.insert(running, (table.find(list, objective) :: number) - 1)
					end)
					all:eachRunning(function(objective: any): boolean
						return objective.simpleName == "TimerObjective"
					end, function(objective: any)
						table.insert(timers, (table.find(list, objective) :: number) - 1)
					end)
					for _, flag in { "a", "b", "c", "d" } do
						if rules.objectiveFlags:contains(flag) then
							table.insert(flags, flag)
						end
					end
					assert.equal(done, step.done, `{at}: done`)
					assert.equal(running, step.running, `{at}: running`)
					assert.equal(timers, step.timers, `{at}: running timers`)
					assert.equal(flags, step.flags, `{at}: flags`)
					assert.equal(all:any(), step.any, `{at}: any`)
				end
			end
		end)
	end,

	["get, clear, and a new one of the same objectives"] = function()
		local a, b = MapObjectives.DestroyCoreObjective.new(), MapObjectives.CommandModeObjective.new()
		local all = MapObjectives.new(Seq.with(a, b))
		assert.truthy(all:get(0) == a and all:get(1) == b)
		assert.equal(all:get(-1), nil)
		assert.equal(all:get(2), nil)
		assert.equal(all:any(), true)
		all:clear()
		assert.equal(all.all.size, 0)
		assert.equal(all:any(), false)
	end,

	["on a client, objectives update but don't complete"] = function()
		withGame(function()
			local net = Vars.net
			local objective = MapObjectives.TimerObjective.new(nil, 1)
			Vars.state.rules.objectives:add({ objective })
			Time.delta = 5
			Vars.net = {
				client = function(): boolean
					return true
				end,
			}
			local ok, err = pcall(function()
				Vars.state.rules.objectives:update()
			end)
			Vars.net = net
			assert.truthy(ok, tostring(err))
			assert.equal(objective.countup, 5)
			assert.equal(objective:isCompleted(), false)
			Vars.state.rules.objectives:update()
			assert.equal(objective:isCompleted(), true)
		end)
	end,

	["research and produce wait for the content, items and cores for the team's"] = function()
		withGame(function()
			local held = {
				isUnlocked = function(self: any): boolean
					return self.unlocked
				end,
				unlocked = false,
			}
			for _, name in { "ResearchObjective", "ProduceObjective" } do
				held.unlocked = false
				local objective = MapObjectives[name].new(held)
				assert.equal(objective:update(), false, name)
				held.unlocked = true
				assert.equal(objective:update(), true, name)
			end

			local core: any = { items = {} }
			function core.items:has(item: any, amount: number): boolean
				return item == Items.lead and amount <= 4
			end
			function core.items:get(_item: any): number
				return 4
			end
			local destroy = MapObjectives.DestroyCoreObjective.new()
			assert.equal(destroy:update(), true, "no cores")
			Vars.state.teams:get(Vars.state.rules.waveTeam).cores:add(core)
			assert.equal(destroy:update(), false, "a core")
			Vars.state.teams:get(Vars.state.rules.defaultTeam).cores:add(core)
			assert.equal(MapObjectives.ItemObjective.new(Items.lead, 4):update(), true)
			assert.equal(MapObjectives.ItemObjective.new(Items.lead, 5):update(), false)
			assert.equal(MapObjectives.ItemObjective.new(Items.lead, 5):getText(), "objective.item(4|5| |lead)")
		end)
	end,

	["validate puts the default back in place of a missing content"] = function()
		withGame(function()
			for name, want in
				{
					ResearchObjective = { "content", "copper" },
					ProduceObjective = { "content", "copper" },
					ItemObjective = { "item", "copper" },
					CoreItemObjective = { "item", "copper" },
					BuildCountObjective = { "block", "conveyor" },
					UnitCountObjective = { "unit", "dagger" },
					DestroyBlockObjective = { "block", "router" },
					DestroyBlocksObjective = { "block", "router" },
				}
			do
				local objective = MapObjectives[name].new()
				local field = want[1]
				objective[field] = Items.lead
				objective:validate()
				assert.truthy(objective[field] == Items.lead, name)
				objective[field] = nil
				objective:validate()
				assert.equal(objective[field].name, want[2], name)
			end
			MapObjectives.TimerObjective.new():validate()
		end)
	end,

	["details, markers and hidden are the objective's to set"] = function()
		local objective = MapObjectives.CommandModeObjective.new()
		local marker = MapObjectives.PointMarker.new()
		assert.equal(objective:getDetails(), nil)
		assert.truthy(objective:setDetails("more"):setMarkers({ marker }) == objective)
		assert.equal(objective:getDetails(), "more")
		assert.truthy(objective.markers[1] == marker)
	end,

	["a map's own text comes before the bundle's"] = function()
		withGame(function()
			local asked = {}
			Vars.state.mapLocales = {
				containsProperty = function(_self: any, key: string): boolean
					return key == "mine"
				end,
				getProperty = function(_self: any, key: string): string
					return "map's " .. key
				end,
				getFormatted = function(_self: any, key: string, args: { any }): string
					table.insert(asked, args)
					return "map's " .. key
				end,
			}
			local FlagObjective, TimerObjective = MapObjectives.FlagObjective, MapObjectives.TimerObjective
			assert.equal(FlagObjective.new("f", "@mine"):getText(), "map's mine")
			assert.equal(FlagObjective.new("f", "@other"):getText(), "???other???")
			assert.equal(FlagObjective.new("f", "words"):getText(), "words")
			assert.equal(TimerObjective.new("@mine", 600):getText(), "map's mine")
			assert.equal(asked, { { "10" } })
			assert.equal(TimerObjective.new("@other", 4000):getText(), "other(1:06)")
		end)
	end,

	["an objective's code runs once it is done"] = function()
		withGame(function()
			-- Java makes the logic's globals once the content is there.
			Vars.logicVars:init()
			local objective = MapObjectives.CommandModeObjective.new()
			objective.completionLogicCode = 'setflag "from code" true\nsetflag "gone" false\nend'
			objective.flagsAdded = { "gone", "stays" }
			objective:done()
			local flags = Vars.state.rules.objectiveFlags
			assert.truthy(objective.completed)
			assert.truthy(flags:contains("from code"))
			assert.truthy(flags:contains("stays"))
			assert.equal(flags:contains("gone"), false, "the code comes after the flags")
		end)
	end,

	["a client's command objective asks its selection (Calls.spec has Java's answers)"] = function()
		withGame(function()
			local objective = MapObjectives.CommandModeObjective.new()
			Vars.headless = false
			local control = Vars.control
			local ordered = false
			Vars.control = {
				input = {
					selectedUnits = {
						containsBoolf = function(_self: any, test: (any) -> boolean): boolean
							return test({
								isCommandable = function()
									return true
								end,
								command = function()
									return {
										hasCommand = function()
											return ordered
										end,
									}
								end,
							})
						end,
					},
				},
			}
			local ok, err = pcall(function()
				assert.equal(objective:update(), false)
				ordered = true
				assert.equal(objective:update(), true)
			end)
			Vars.control = control
			if not ok then
				error(err, 0)
			end
		end)
	end,
}
