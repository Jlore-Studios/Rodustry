--!strict
-- Rodustry: original file (GPL-3.0).
-- The world that plays by itself (src/core/modes/Show): what stands in its scenes, who comes at them, and that it goes on.
local assert = require("../../assert")
local modegames = require("../../modegames")
local Groups = require("../../../src/core/gen/Groups") :: any
local ModeEvents = require("../../../src/core/modes/ModeEvents")
local Show = require("../../../src/core/modes/Show")
local ShowConfig = require("../../../src/core/modes/ShowConfig")
local ShowScenes = require("../../../src/core/modes/ShowScenes")
local Team = require("../../../src/core/game/Team") :: any
local Threads = require("../../../src/core/arc/util/Threads")
local Vars = require("../../../src/core/Vars") :: any

local heard = modegames.heard

-- A core that a duo with graphite guards, for a scene to be tried with.
local function guarded(changes: { [string]: any }?): ShowScenes.Scene
	local scene: any = {
		name = "guarded",
		view = { x = 1, y = 2, width = 40, height = 20 },
		floors = { "stone" },
		wall = "stone-wall",
		patches = { { kind = "wall", block = "stone-wall", x = 6, y = 0, radius = 1.5 } },
		path = nil,
		blocks = {
			{ block = "core-shard", x = 0, y = 0, rotation = 0, team = "sharded" },
			{ block = "duo", x = 6, y = 0, rotation = 0, loaded = "graphite", team = "sharded" },
			{ block = "unloader", x = 2, y = 0, rotation = 0, config = "item:lead", team = "sharded" },
		},
		crew = { { unit = "mono", team = "sharded", x = 0, y = 6 } },
		attacks = {
			{
				team = "crux",
				every = 60,
				first = 30,
				units = { { unit = "dagger", count = 2 } },
				from = { { -16, 0 }, { 16, 0 } },
				most = 3,
			},
		},
	}
	for field, value in changes or {} :: { [string]: any } do
		scene[field] = value
	end
	return scene
end

local function started(logic: any, scenes: { ShowScenes.Scene }, changes: { [string]: any }?): Show.Show
	local config: { [string]: any } = { apartX = 60, apartY = 50, reachX = 24, reachY = 18, boulders = 1000000 }
	for field, value in changes or {} :: { [string]: any } do
		config[field] = value
	end
	local show = Show.new(logic, ShowConfig.with(config), scenes)
	show:start(3)
	return show
end

local function frames(logic: any, count: number)
	for _ = 1, count do
		logic:update()
	end
end

local function living(team: any): { any }
	local out = {}
	for _, unit in Groups.unit do
		if unit.team == team and not unit.dead then
			table.insert(out, unit)
		end
	end
	return out
end

return modegames.games({
	["every block of the scenes stands on ground of its own, and every drill has something to drill"] = function(logic)
		local rounds = heard(ModeEvents.RoundStartEvent)
		local show = Show.new(logic)
		show:start(5)
		assert.equal(#rounds, 1)
		local taken: { [any]: string } = {}
		for _, stage in show.stages do
			for _, kept in stage.kept do
				local what = `{kept.block.name} at {kept.x - stage.x}, {kept.y - stage.y} of {stage.scene.name}`
				kept.block:iterateTaken(kept.x, kept.y, function(x: number, y: number)
					local tile = Vars.world:tile(x, y)
					assert.equal(taken[tile], nil, what)
					taken[tile] = what
					assert.truthy(not tile:floor():isDeep(), what)
				end)
				local build = Vars.world:build(kept.x, kept.y)
				assert.truthy(build ~= nil and build.block == kept.block and build.team == kept.team, what)
				if build.dominantItems ~= nil then
					assert.truthy(build.dominantItems > 0, what)
				end
				if kept.loaded ~= nil then
					assert.truthy(build.totalAmmo > 0, what)
				end
			end
		end
		local width, height = show:size()
		assert.equal({ Vars.world:width(), Vars.world:height() }, { width, height })
		for i, view in show:views() do
			assert.equal(view.name, show.scenes[i].name)
			-- What is to be seen is in the map.
			assert.truthy(view.x - view.width / 2 > 0 and view.x + view.width / 2 < width, view.name)
			assert.truthy(view.y - view.height / 2 > 0 and view.y + view.height / 2 < height, view.name)
		end
		show:stop()
	end,

	["who comes is shot at, no more come than may live, and nothing ends"] = function(logic)
		local over = heard(ModeEvents.RoundStartEvent)
		local show = started(logic, { guarded() })
		assert.equal(show:views(), { { name = "guarded", x = 31, y = 27, width = 40, height = 20 } } :: any)
		assert.equal({ #living(Team.crux), #living(Team.sharded) }, { 0, 1 })
		frames(logic, 31)
		assert.equal(#living(Team.crux), 2)
		local most, hurt = 0, false
		for _ = 1, 600 do
			logic:update()
			local all = living(Team.crux)
			most = math.max(most, #all)
			for _, unit in all do
				hurt = hurt or unit.health < unit.maxHealth
			end
		end
		-- Two at a time, while fewer than three live.
		assert.equal({ most, hurt }, { 4, true } :: { any })
		assert.equal({ #over, show.running, Vars.state.gameOver }, { 1, true, false } :: { any })
		show:stop()
	end,

	["there is a place to rest before each of the blocks that a show puts there"] = function(logic)
		local rests = 0
		local show = Threads.restingBy(function()
			-- Not those of a world's other parts.
			if debug.info(3, "s") == debug.info(Show.furnish, "s") then
				rests += 1
			end
		end, function()
			return started(logic, { guarded() })
		end)
		-- One for each row of the ground, one for each block, and three between the parts of the start.
		assert.equal(#show.stages[1].kept, 3)
		assert.equal(rests, select(2, show:size()) + 3 + 3)
	end,

	["the cores never run out, and what is gone or damaged is there again"] = function(logic)
		local show = started(
			logic,
			{ guarded({ attacks = {} }) },
			{ keepTicks = 10, restoreTicks = 40, mends = 0.5, stock = { "lead" } }
		)
		local lead = Vars.content:item("lead")
		local core, duo = Vars.world:build(30, 25), Vars.world:build(36, 25)
		assert.equal(core.items:get(lead), core.storageCapacity)
		core.items:set(lead, 3)
		duo.health = duo.maxHealth * 0.2
		frames(logic, 11)
		assert.equal(core.items:get(lead), core.storageCapacity)
		assert.near(duo.health, duo.maxHealth * 0.7, 1)
		duo:kill()
		living(Team.sharded)[1]:kill()
		frames(logic, 20)
		assert.equal({ Vars.world:build(36, 25), #living(Team.sharded) } :: { any }, { nil :: any, 0 })
		frames(logic, 60)
		local again = Vars.world:build(36, 25)
		assert.equal({ again.block.name, again:hasAmmo(), #living(Team.sharded) }, { "duo", true, 1 } :: { any })
		show:stop()
	end,

	["with walks they keep to the path, and one who is stuck is gone in time"] = function(logic)
		local show = started(logic, {
			guarded({
				path = { { -18, 6 }, { 10, 6 }, { 10, -6 }, { -10, -6 } },
				blocks = { { block = "core-shard", x = -10, y = -6, rotation = 0, team = "sharded" } },
				attacks = {
					{
						team = "crux",
						every = 50,
						first = 1,
						units = { { unit = "dagger", count = 1 } },
						from = { { -18, 6 } },
						walks = true,
						most = 1,
					},
				},
			}),
		}, { life = 150 })
		frames(logic, 5)
		local first = living(Team.crux)[1]
		local path = show:worldPath(show.stages[1])
		local before = first.x
		for _ = 1, 100 do
			logic:update()
			assert.truthy(path:covers(first.x / 8, first.y / 8, 2), `{first.x}, {first.y}`)
		end
		assert.truthy(first.x > before + 40, `{before} to {first.x}`)
		frames(logic, 60)
		assert.truthy(first.dead)
		assert.equal(#living(Team.crux), 1)
		show:stop()
		-- Off the game, it does nothing more.
		local elapsed = show.elapsed
		frames(logic, 5)
		assert.equal(show.elapsed, elapsed)
	end,

	["a path has its floor in square corners, and a wall at each of its edges"] = function(logic)
		local show = Show.new(logic)
		show:start(5)
		local seen = 0
		for _, stage in show.stages do
			local path: { { number } } = stage.scene.path or {}
			for i, corner in path do
				if i == 1 or i == #path then
					continue
				end
				seen += 1
				local before, after = path[i - 1], path[i + 1]
				-- The way out of the bend: away from where it comes from, and from where it goes.
				local outX = math.sign(2 * corner[1] - before[1] - after[1])
				local outY = math.sign(2 * corner[2] - before[2] - after[2])
				local rows = {}
				for dy = 2, -2, -1 do
					local row = {}
					for dx = -2, 2 do
						local tile = Vars.world:tile(stage.x + corner[1] + dx * outX, stage.y + corner[2] + dy * outY)
						local isWall = tile:block().name == show.config.pathWall
						table.insert(
							row,
							if isWall then "|" elseif tile:floor().name == "metal-floor" then "=" else "."
						)
					end
					table.insert(rows, table.concat(row))
				end
				local what = `the bend at {corner[1]}, {corner[2]}`
				assert.equal(rows, { "|||||", "====|", "====|", "====|", "|===|" }, what)
			end
		end
		assert.truthy(seen >= 4, "no scene has a path with bends")
		show:stop()
	end,

	["of several battles only those go on that are looked at, once each has begun, and one goes on from where it stood"] = function(
		logic
	)
		local second = guarded({ name = "second" })
		local third = guarded({ name = "third" })
		local show = started(logic, { guarded(), second, third }, { ready = 100 })
		local views = show:views()
		local idle = Groups.build.idle
		-- How a scene stands: its units, bullets and buildings, and all that they change by themselves.
		local function of(i: number): string
			local stage = show.stages[i]
			local out = {}
			local function isHere(it: any): boolean
				return math.abs(it.x / 8 - stage.x) < 30 and math.abs(it.y / 8 - stage.y) < 25
			end
			local all = table.clone(stage.resting or {})
			for _, name in { "unit", "bullet" } do
				for _, it in Groups[name] do
					table.insert(all, it)
				end
			end
			for _, it in all do
				if isHere(it) then
					table.insert(out, `{it.id} {it.x} {it.y} {it.rotation} {it.health or it.time}`)
				end
			end
			for _, build in Groups.build do
				if isHere(build) then
					local items = if build.items ~= nil then build.items:total() else 0
					local reload = build.reloadCounter or build.unloadTimer
					table.insert(
						out,
						`{build.block.name} {items} {build.health} {build.rotation} {reload} {build.totalAmmo}`
					)
				end
			end
			table.sort(out)
			return table.concat(out, "\n")
		end
		local function resting(): { boolean }
			local out = {}
			for i, stage in show.stages do
				out[i] = stage.resting ~= nil
			end
			return out
		end
		-- Whoever is in the game is in each of its groups, and knows its place there.
		local function whole()
			for _, name in { "all", "unit", "sync", "draw", "bullet" } do
				for i, it in Groups[name] do
					assert.equal(it[`index__{name}`], i, name)
					assert.equal(it:isAdded(), true)
				end
			end
		end

		-- Until somebody says who looks where, all go on.
		frames(logic, 20)
		assert.equal(resting(), { false, false, false })
		show:look({ views[1] })
		-- One of the others at a time comes as far as that there is something to see.
		assert.equal(resting(), { false, false, true })
		frames(logic, 81)
		assert.equal(resting(), { false, true, false })
		frames(logic, 80)
		assert.equal(resting(), { false, true, true })
		assert.near(show.stages[2].elapsed, 100, 1)
		whole()
		assert.truthy(#show.stages[2].resting > 1, "nobody came at it")
		for _, unit in Groups.unit do
			assert.truthy(unit.x / 8 < 60 and unit.y / 8 < 50, "only those of the first have updates")
		end
		-- Of nine buildings and a core each, three are asked for in each update.
		assert.equal({ #idle.only, Groups.build:size() }, { 3, 9 })

		local still, goes = of(2), of(1)
		frames(logic, 90)
		assert.equal(of(2), still)
		assert.truthy(of(1) ~= goes)
		whole()

		-- Another is looked at: at once it goes on, as it was.
		show:look({ views[2] })
		assert.equal(resting(), { true, false, true })
		assert.equal(of(2), still)
		whole()
		local first = of(1)
		local x = {}
		for _, unit in living(Team.crux) do
			x[unit] = unit.x
		end
		assert.truthy(next(x) ~= nil)
		frames(logic, 60)
		assert.truthy(of(2) ~= still)
		assert.equal(of(1), first)
		local moved = false
		for unit, was in x do
			moved = moved or unit.x ~= was
		end
		assert.equal(moved, true)
		-- What moves is held apart from others again.
		for _, unit in living(Team.crux) do
			assert.equal(unit.hasPhysicsRef, true)
		end
		-- Attacks come there again, and none while it rested.
		local next_ = show.waves[2].next
		assert.truthy(next_ < 240)
		frames(logic, 120)
		assert.truthy(show.waves[2].next > next_)

		-- A place of its own that is on two of them, and nobody known who looks.
		show:look({ { x = 60, y = 25, width = 20, height = 10 } })
		assert.equal(resting(), { false, false, true })
		show:look(nil)
		assert.equal({ resting(), idle.only } :: { any }, { { false, false, false }, nil } :: { any })
		frames(logic, 60)
		whole()
		assert.near(show.stages[3].elapsed, 160, 2)
		show:stop()
	end,

	["power flows on in a battle that rested"] = function(logic)
		local function powered(): ShowScenes.Scene
			return guarded({
				attacks = {},
				crew = {},
				blocks = {
					{ block = "core-shard", x = 0, y = 0, rotation = 0, team = "sharded" },
					{ block = "solar-panel", x = 8, y = 0, rotation = 0, team = "sharded" },
					{ block = "battery", x = 9, y = 0, rotation = 0, team = "sharded" },
				},
			})
		end
		local show = started(logic, { powered(), powered() }, { ready = 1 })
		local battery = Vars.world:build(39, 25)
		Vars.world:build(38, 25):getPowerProduction()
		assert.equal(battery.power.graph, Vars.world:build(38, 25).power.graph)
		frames(logic, 30)
		local before = battery.power.status
		assert.truthy(before > 0)
		show:look({ show:views()[2] })
		frames(logic, 30)
		assert.equal(battery.power.status, before)
		assert.equal(battery.power.graph.entity:isAdded(), false)
		show:look({ show:views()[1] })
		frames(logic, 30)
		assert.near(battery.power.status, before * 2, before / 10)
		show:stop()
	end,

	["a field that the numbers haven't got is an error"] = function(_logic)
		assert.errors(function()
			ShowConfig.with({ live = 3 })
		end, `no field "live"`)
	end,
})
