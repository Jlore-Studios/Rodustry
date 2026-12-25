--!strict
-- Rodustry: original file (GPL-3.0).
-- Pathfinder (src/core/ai/Pathfinder.luau) and Astar against Java's. pathcosts.json has PathTile's packing and both
-- pathfinders' cost functions on random tiles; pathfinder.json has whole worlds: the packed tiles, each flow field's
-- targets and weights and where it sends a unit from every tile, as loaded and after each edit, and Astar's paths.

local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local pathworlds = require("../../pathworlds")
local Astar = require("../../../src/core/ai/Astar")
local BlockStatus: any = require("../../../src/core/world/meta/BlockStatus")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local GameState = require("../../../src/core/core/GameState")
local IntQueue = require("../../../src/core/arc/struct/IntQueue")
local Obj = require("../../../src/core/java/Obj")
local Num = require("../../../src/core/java/Num")
local PathClock = require("../../../src/core/ai/PathClock")
local Pathfinder = require("../../../src/core/ai/Pathfinder")
local Rand = require("../../../src/core/arc/math/Rand")
local Seq = require("../../../src/core/arc/struct/Seq")
local Team = require("../../../src/core/game/Team")
local Vars = require("../../../src/core/Vars")

local costs: any = json.decode(fs.readFile("data/upstream/vectors/pathcosts.json"))
local worlds: any = json.decode(fs.readFile("data/upstream/vectors/pathfinder.json"))

local afterGameUpdate = EventType.Trigger.afterGameUpdate

-- Loads w with a pathfinder that is playing.
local function load(w: any): any
	pathworlds.load(w)
	local pathfinder = Pathfinder.new()
	Vars.pathfinder = pathfinder
	pathworlds.loaded()
	Vars.state.state = GameState.State.playing
	return pathfinder
end

local function same(got: buffer, want: { number }, at: string)
	assert.equal(buffer.len(got), #want * 4, `{at}: length`)
	for i, value in want do
		local found = buffer.readi32(got, (i - 1) * 4)
		if found ~= value then
			error(`{at}: tile {i - 1} is {found}, not {value}`, 2)
		end
	end
end

local function checkField(pathfinder: any, want: any, at: string)
	local field = pathfinder:getField(Team.get(want.team), want.cost, Pathfinder.fieldCore)
	assert.equal(field.targets.size, #want.targets, `{at}: targets`)
	for i, target in want.targets do
		assert.equal(field.targets:get(i - 1), target, `{at}: target {i}`)
	end
	assert.equal(field.search, want.search, `{at}: search`)
	assert.truthy(field:hasCompleteWeights(), `{at}: complete`)
	same(field.completeWeights, want.weights, `{at}: weights`)
	for i = 0, #want.wide - 1 do
		local tile = Vars.world.tiles:geti(i)
		assert.equal(field:getNextTile(tile):array(), want.wide[i + 1], `{at}: from {i}`)
		assert.equal(field:getNextTile(tile, false):array(), want.narrow[i + 1], `{at}: from {i}, no diagonals`)
	end
end

local function checkSnapshot(pathfinder: any, want: any, at: string)
	same(pathfinder.tiles, want.tiles, `{at}: tiles`)
	for _, field in want.fields do
		pathfinder:getField(Team.get(field.team), field.cost, Pathfinder.fieldCore)
		pathfinder:run()
		checkField(pathfinder, field, `{at}, team {field.team}, cost {field.cost}`)
	end
end

-- Runs updates until no field has anything left to do. Returns how many.
local function settle(pathfinder: any): number
	local updates = 0
	repeat
		Events.fire(afterGameUpdate)
		updates += 1
		local busy = pathfinder.needsRefresh or #pathfinder.queue > 0
		for _, field in pathfinder.threadList do
			busy = busy or field.dirty or field.frontier.size > 0
		end
	until not busy
	return updates
end

local function withSteps(steps: number, f: () -> ())
	local before = PathClock.maxSteps
	PathClock.maxSteps = steps
	local ok, err = pcall(f)
	PathClock.maxSteps = before
	if not ok then
		error(err, 0)
	end
end

return pathworlds.tests({
	["PathTile packs a tile as upstream's generated class does"] = function()
		local PathTile = Pathfinder.PathTile
		for i, case in costs do
			local a = case.args
			local tile = (PathTile.get :: any)(table.unpack(a))
			assert.equal(tile, case.tile, `tile {i}`)
			local got = {
				PathTile.health(tile),
				PathTile.team(tile),
				PathTile.solid(tile),
				PathTile.liquid(tile),
				PathTile.legSolid(tile),
				PathTile.nearLiquid(tile),
				PathTile.nearGround(tile),
				PathTile.nearSolid(tile),
				PathTile.nearLegSolid(tile),
				PathTile.deep(tile),
				PathTile.damages(tile),
				PathTile.allDeep(tile),
				PathTile.nearDeep(tile),
				PathTile.teamPassable(tile),
			} :: { any }
			for j, value in got do
				assert.equal(value, a[j], `tile {i}, field {j}`)
			end
		end
	end,

	["every cost type costs what upstream's does"] = function()
		assert.equal(Pathfinder.costTypes.size, #costs[1].costs[1].flow)
		for i, case in costs do
			for _, want in case.costs do
				for j, cost in want.flow do
					local got = Pathfinder.costTypes:get(j - 1)(want.team, case.tile)
					assert.equal(got, cost, `tile {i}, team {want.team}, cost type {j - 1}`)
				end
			end
		end
	end,

	["flow fields match Java's as loaded and after every edit"] = function()
		withSteps(-1, function()
			for _, w in worlds do
				local pathfinder = load(w)
				local preloaded = 0
				for team, byCost in pathfinder.cache do
					for cost, byField in byCost do
						preloaded += 1
						local found = false
						for _, want in w.preloaded do
							if want[1] == team and want[2] == cost then
								found = true
								assert.equal(byField[0]:hasCompleteWeights(), want[3])
							end
						end
						assert.truthy(found, `{w.name}: preloaded {team}, {cost}`)
					end
				end
				assert.equal(preloaded, #w.preloaded, `{w.name}: preloaded`)

				checkSnapshot(pathfinder, w.snapshots[1], `{w.name}, loaded`)
				for i, edit in w.edits do
					pathworlds.put(edit)
					pathfinder.lastRefreshTime = -math.huge
					Events.fire(afterGameUpdate)
					checkSnapshot(pathfinder, w.snapshots[i + 1], `{w.name}, edit {i}`)
				end
			end
		end)
	end,

	["a preloaded flow field has the weights that searching in updates gives"] = function()
		withSteps(-1, function()
			local floors = { "stone", "stone", "sand-water", "deep-water", "slag", "space" }
			local walls = { "stone-wall", "copper-wall", "thorium-wall-large", "boulder", "door" }
			local compared, several = 0, 0
			-- A target beside another, as rules.randomWaveAI can make of a row of batteries.
			local EnemyCoreField = Pathfinder.EnemyCoreField :: any
			local getPositions = EnemyCoreField.getPositions
			local beside = false
			local function withBeside(field: any, out: any)
				getPositions(field, out)
				if beside then
					local first = out:get(0)
					out:add(first + 1)
					out:add(first + field.width)
					out:add(first + field.width + 1)
				end
			end
			local function search(seed: number)
				beside = false
				local pathfinder = load(worlds[1])
				beside = seed % 2 == 0
				local rand = Rand.new(seed)
				Vars.world:loadGenerator(40 + seed, 31, function(tiles: any)
					tiles:fill()
					for i = 0, tiles.width * tiles.height - 1 do
						local tile = tiles:geti(i)
						local patch = (tile.x // 6 + tile.y // 5 * 5 + seed) % #floors
						tile:setFloor(Vars.content:block(floors[patch + 1]))
					end
					for _ = 1, 160 do
						local tile = tiles:get(rand:randomInt(3, tiles.width - 4), rand:randomInt(3, tiles.height - 4))
						local block = Vars.content:block(walls[rand:randomInt(#walls - 1) + 1])
						tile:setBlock(block, Team.baseTeams[rand:randomInt(2) + 1], 0)
					end
					-- the naval field is only made ahead of time for a map with a spawn on water
					tiles:get(1, 1):setFloor(Vars.content:block("deep-water"))
					tiles:get(1, 1):setOverlay(Vars.content:block("spawn"))
					for i = 1, seed % 3 + 1 do
						local tile = tiles:get(rand:randomInt(3, tiles.width - 4), i * 9 - 4)
						tile:setBlock(Vars.content:block("core-shard"), Vars.state.rules.defaultTeam, 0)
					end
				end)
				local team = Vars.state.rules.waveTeam
				-- One that knows the same tiles, and has searched nothing yet.
				local other = Pathfinder.new()
				other.tiles, other.tileCount = pathfinder.tiles, pathfinder.tileCount
				for _, costType in { Pathfinder.costGround, Pathfinder.costNaval } do
					local label = `seed {seed}, cost type {costType}`
					local made = pathfinder.cache[team.id][costType][Pathfinder.fieldCore]
					local searched = other:getField(team, costType, Pathfinder.fieldCore)
					other:run()
					assert.truthy(made:hasCompleteWeights() and searched:hasCompleteWeights(), label)
					assert.truthy(made ~= searched and made.targets.size > 0, label)
					several += if made.targets.size > 1 then 1 else 0
					assert.equal(made.frontier.size, 0, label)
					for _, name in { "weights", "completeWeights" } do
						local want: { number } = {}
						for i = 0, pathfinder.tileCount - 1 do
							want[i + 1] = buffer.readi32((searched :: any)[name], i * 4)
						end
						same((made :: any)[name], want, `{label}, {name}`)
					end
					-- A target keeps 0 for a search until a neighbor reaches it, so these have to agree as well.
					for i = 0, pathfinder.tileCount - 1 do
						assert.equal(
							buffer.readf64(made.reached, i * 8),
							buffer.readf64(searched.reached, i * 8),
							`{label}: search {i}`
						)
					end
					compared += 1
				end
			end
			EnemyCoreField.getPositions = withBeside
			local ok, err = pcall(function()
				for seed = 1, 8 do
					search(seed)
				end
			end)
			EnemyCoreField.getPositions = getPositions
			if not ok then
				error(err, 0)
			end
			assert.equal(compared, 16)
			assert.truthy(several > 0, "some fields have several targets")
		end)
	end,

	["a map's tiles are packed together as each is packed by itself"] = function()
		local floors = { "stone", "deep-water", "deep-water", "deep-water", "shallow-water", "slag", "space", "empty" }
		local blocks =
			{ "stone-wall", "copper-wall", "door", "boulder", "shielded-wall", "core-shard", "thorium-wall-large" }
		local seen: { [number]: boolean } = {}
		local kinds = 0
		for seed = 1, 6 do
			local pathfinder = load(worlds[1])
			local world, rand = Vars.world, Rand.new(seed)
			Vars.state.rules.coreCapture = seed % 2 == 0
			world:loadGenerator(30 + seed, 24, function(tiles: any)
				tiles:fill()
				for i = 0, tiles.width * tiles.height - 1 do
					-- patches of one floor, so that some deep tiles have only deep ones around them
					local tile = tiles:geti(i)
					local patch = (tile.x // 5 + tile.y // 4 * 7 + seed) % #floors
					local name = if rand:chance(0.05)
						then floors[rand:randomInt(#floors - 1) + 1]
						else floors[patch + 1]
					tile:setFloor(Vars.content:block(name))
				end
				for _ = 1, 60 do
					local tile = tiles:get(rand:randomInt(3, tiles.width - 4), rand:randomInt(3, tiles.height - 4))
					local block = Vars.content:block(blocks[rand:randomInt(#blocks - 1) + 1])
					tile:setBlock(block, Team.baseTeams[rand:randomInt(2) + 1], 0)
				end
			end)
			assert.equal(pathfinder.tileCount, (30 + seed) * 24)
			for i = 0, pathfinder.tileCount - 1 do
				local got = buffer.readi32(pathfinder.tiles, i * 4)
				assert.equal(got, pathfinder:packTile(world.tiles:geti(i)), `seed {seed}, tile {i}`)
				if not seen[got] then
					seen[got] = true
					kinds += 1
				end
			end
		end
		assert.truthy(kinds > 100, `{kinds} different tiles`)
	end,

	["deep water with a rock here and there is packed as each tile is, to the map's edges"] = function()
		local rand = Rand.new(3)
		local size = 40
		local floor = table.create(size * size, 0)
		for i = 1, #floor do
			floor[i] = if rand:chance(0.06) then 1 else 0
		end
		local pathfinder = load({
			w = size,
			h = size,
			floors = { "deep-water", "stone" },
			floor = floor,
			wall = table.create(size * size, 0),
			wallBlock = "stone-wall",
			spawns = {},
			builds = {},
		})
		for i = 0, size * size - 1 do
			assert.equal(
				buffer.readi32(pathfinder.tiles, i * 4),
				pathfinder:packTile(Vars.world.tiles:geti(i)),
				`tile {i}`
			)
		end
		for _, at in { { 0, 0 }, { 39, 0 }, { 7, 31 } } do
			local tile = pathfinder:packTile(Vars.world:tile(at[1], at[2]))
			assert.equal(pathfinder:get(at[1], at[2]), tile)
		end
	end,

	["a client packs the tiles it is asked for, and each world anew"] = function()
		local rand = Rand.new(5)
		local client = Vars.net.client
		local pathfinder = load(worlds[1])
		local ok, err = pcall(function()
			for round = 1, 4 do
				-- The last is a host's again, which has them all at once.
				local isClient = round < 4
				Vars.net.client = function()
					return isClient
				end
				local size = 20 + round
				-- One pathfinder goes from world to world.
				Vars.world:loadGenerator(size, size, function(tiles: any)
					tiles:fill()
					for i = 0, size * size - 1 do
						local tile = tiles:geti(i)
						tile:setFloor(Vars.content:block(if rand:chance(0.2) then "stone" else "deep-water"))
						if rand:chance(0.2) then
							tile:setBlock(Vars.content:block("stone-wall"))
						end
					end
					tiles:get(6, 6):setBlock(Vars.content:block("copper-wall-large"), Team.sharded, 0)
					tiles:get(12, 12):setBlock(Vars.content:block("battery"), Team.crux, 0)
				end)
				local none = true
				for i = 0, size * size - 1 do
					none = none and buffer.readi32(pathfinder.tiles, i * 4) == 0
				end
				assert.equal(none, isClient, `round {round}: which are packed`)
				local got = {}
				for _ = 1, size * size * 4 do
					local x, y = rand:randomInt(size - 1), rand:randomInt(size - 1)
					local value = pathfinder:get(x, y)
					local before = got[x + y * size]
					assert.truthy(before == nil or before == value, `round {round}: {x}, {y} twice`)
					got[x + y * size] = value
				end
				-- What each is by itself, on a host, too.
				isClient = false
				for at, value in got do
					local tile = Vars.world.tiles:geti(at)
					assert.equal(value, pathfinder:packTile(tile), `round {round}: tile {at}`)
				end
			end
		end)
		Vars.net.client = client
		assert.equal(ok, true, tostring(err))
	end,

	["the wave team goes for one kind of building beside the cores, if the rules say so"] = function()
		local builds = {
			{ "core-shard", 4, 4, 1 },
			{ "container", 10, 4, 1 },
			{ "container", 14, 4, 1 },
			{ "battery", 10, 10, 1 },
			{ "battery", 14, 10, 1 },
			{ "mender", 10, 14, 1 },
			{ "combustion-generator", 18, 14, 1 },
			{ "mechanical-drill", 18, 18, 1 },
			{ "core-shard", 34, 34, 2 },
		}
		load({
			w = 40,
			h = 40,
			floors = { "stone" },
			floor = table.create(40 * 40, 0),
			wall = table.create(40 * 40, 0),
			wallBlock = "stone-wall",
			spawns = {},
			builds = builds,
		})
		local rules, state = Vars.state.rules, Vars.state
		local function status(i: number, value: any)
			local build = Vars.world:tile(builds[i][2], builds[i][3]).build
			build.status = function(): any
				return value
			end
		end
		-- One with items, whatever its status; one with neither; one that has no items at all, but works; one that doesn't.
		for i = 2, 8 do
			status(i, if i == 4 or i == 7 or i == 8 then BlockStatus.active else BlockStatus.noInput)
		end
		Vars.world:tile(10, 4).build.items:add(Vars.content:item("copper"), 5)
		assert.equal(Vars.world:tile(10, 10).build.items, nil)
		local function pos(i: number): number
			return Vars.world:tile(builds[i][2], builds[i][3]).build.tile:array()
		end
		-- A drill that works, but isn't to be targeted.
		local drill: any = Vars.content:block("mechanical-drill")
		local targetable = drill.targetable
		drill.targetable = false
		local ok, err = pcall(function()
			-- By upstream's order: storage, generator, launchPad, factory, repair, battery, reactor, drill.
			local wanted: { [number]: number } = { [0] = pos(2), [1] = pos(7), [5] = pos(4) }
			local team = Team.get(2)
			rules.waveTeam, rules.randomWaveAI, rules.waves = team, true, true
			local field = Pathfinder.EnemyCoreField.new()
			field.team = team
			local seen: { [number]: number } = {}
			local none = 0
			for wave = 1, 200 do
				state.wave = wave
				local rand = Rand.new()
				rand:setSeed(wave)
				local want = {}
				for _ = 1, 5 do
					local flag = rand:randomInt(7)
					if wanted[flag] ~= nil then
						table.insert(want, wanted[flag])
						seen[flag] = (seen[flag] or 0) + 1
						break
					end
				end
				none += if #want == 0 then 1 else 0
				table.insert(want, pos(1))
				field:updateTargetPositions()
				assert.equal(field.targets:toArray(), want, `wave {wave}`)
			end
			assert.truthy(seen[0] > 20 and seen[1] > 20 and seen[5] > 20 and none > 5, `{none} without one`)

			-- Without waves, another kind every 90 seconds.
			rules.waves = false
			local seeds = {}
			field.rand = {
				setSeed = function(_self: any, seed: number)
					table.insert(seeds, seed)
				end,
				randomInt = function(): number
					return 2
				end,
			}
			for _, tick in { 0, 5399, 5400, 540000 } do
				state.tick = tick
				field:updateTargetPositions()
				assert.equal(field.targets:toArray(), { pos(1) })
			end
			local hash = Obj.identityHashCode(field)
			assert.equal(seeds, { hash, hash, Num.int32(hash + 1), Num.int32(hash + 100) })

			-- Not another team, nor without the rule.
			field.team = Team.get(1)
			field:updateTargetPositions()
			assert.equal(field.targets:toArray(), { pos(9) })
			field.team = team
			rules.randomWaveAI = false
			field:updateTargetPositions()
			assert.equal(field.targets:toArray(), { pos(1) })
			assert.equal(#seeds, 4)
		end)
		drill.targetable = targetable
		if not ok then
			error(err, 0)
		end
	end,

	["a new world drops the fields of the last, and only a wave team that walks has one made for it"] = function()
		local pathfinder = load(worlds[1])
		pathfinder:getField(Team.get(1), Pathfinder.costGround, Pathfinder.fieldCore)
		pathfinder:run()
		assert.truthy(pathfinder.mainList.size > 0 and pathfinder.threadList.size > 0)
		local team = Vars.state.rules.waveTeam
		local rules = Vars.state.rules.teams:get(team)
		assert.equal(team:isAI(), true)
		for _, rts in { true, false } do
			rules.rtsAi = rts
			Events.fire(EventType.WorldLoadEvent.new())
			local count = if rts then 0 else 1
			assert.equal({ pathfinder.mainList.size, pathfinder.threadList.size }, { count, count }, `rts {rts}`)
		end
		rules.rtsAi = false
	end,

	["the fields' own answers"] = function()
		load(worlds[1])
		assert.equal({
			Pathfinder.costGround,
			Pathfinder.costLegs,
			Pathfinder.costNaval,
			Pathfinder.costNeoplasm,
			Pathfinder.costNone,
			Pathfinder.costHover,
		}, { 0, 1, 2, 3, 4, 5 })
		assert.equal({ Pathfinder.impassable, Pathfinder.fieldCore, Pathfinder.maxCosts }, { -1, 0, 8 })
		local position: any = Vars.world:tile(3, 4)
		local field = Pathfinder.PositionTarget.new(position)
		assert.equal({ field:hasTargets(), field:hasCompleteWeights() }, { false, false })
		field.targets:add(1)
		assert.equal(field:hasTargets(), true)
		field.team = Team.get(2)
		field.cost = function(team: number, tile: number): number
			return team * 1000 + tile
		end
		local tiles = buffer.create(16)
		buffer.writei32(tiles, 8, 7)
		assert.equal(field:getCost(tiles, 2), 2007)
		assert.equal(field:getCost(tiles, 3), 2000)
		assert.errors(function()
			Pathfinder.Flowfield.getPositions(field, field.targets)
		end)
	end,

	["a limit on the steps of a pass changes when a field is done, not what it is"] = function()
		for _, steps in { 1, 7, 200, 884 } do
			withSteps(steps, function()
				local w = worlds[1]
				local pathfinder = load(w)
				for _, want in w.snapshots[1].fields do
					pathfinder:getField(Team.get(want.team), want.cost, Pathfinder.fieldCore)
				end
				local updates = settle(pathfinder)
				assert.truthy(updates >= math.floor(884 / steps), `{steps} steps took {updates} updates`)
				for _, want in w.snapshots[1].fields do
					checkField(pathfinder, want, `{steps} steps, team {want.team}, cost {want.cost}`)
				end
			end)
		end
	end,

	["a pass takes upstream's own steps, over a large world that changes unseen"] = function()
		local size = 96
		local pathfinder = load({
			w = size,
			h = size,
			floors = { "stone" },
			floor = table.create(size * size, 0),
			wall = table.create(size * size, 0),
			wallBlock = "stone-wall",
			spawns = {},
			builds = {},
		})
		local function run()
			withSteps(700, function()
				pathfinder:run()
			end)
		end
		local tiles, rand = pathfinder.tiles, Rand.new(7)
		local impassable = -1
		local function scatter()
			for i = 0, size * size - 1 do
				buffer.writei32(tiles, i * 4, if rand:chance(0.8) then 1 else rand:randomInt(-1, 9))
			end
		end
		scatter()
		local field = pathfinder:getField(Team.get(1), Pathfinder.costGround, Pathfinder.fieldCore)
		-- What a tile holds is what it costs.
		field.cost = function(_team: number, tile: number): number
			return tile
		end
		run()
		assert.equal(field.hasComplete, false, "a field with no targets, and so no frontier, never completes")
		run()
		assert.equal(field.hasComplete, false)

		-- It has room for a quarter of the map from the start: with less, it must grow on the way.
		field.frontier = IntQueue.new()

		-- Upstream's loop, on Arc's queue.
		local weights, searches = {}, {}
		for i = 0, size * size - 1 do
			weights[i], searches[i] = impassable, 0
		end
		local frontier, search = IntQueue.new(), field.search
		local function pass()
			for _ = 1, 700 do
				if frontier.size == 0 then
					return
				end
				local tile = frontier:removeLast()
				if weights[tile] ~= impassable then
					local x, y = tile % size, tile // size
					for _, d in { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } } do
						local dx, dy = x + d[1], y + d[2]
						if dx < 0 or dy < 0 or dx >= size or dy >= size then
							continue
						end
						local pos = dx + dy * size
						local cost = buffer.readi32(tiles, pos * 4)
						if cost ~= impassable and (weights[pos] > weights[tile] + cost or searches[pos] < search) then
							frontier:addFirst(pos)
							weights[pos], searches[pos] = weights[tile] + cost, search
						end
					end
				end
			end
		end

		local passes, most = 0, 0
		for round = 1, 3 do
			scatter()
			field.targets:clear()
			search += 1
			-- One off the map is left out.
			field.targets:add(size * size)
			for _ = 1, 3 do
				local pos = rand:randomInt(0, size * size - 1)
				field.targets:add(pos)
				weights[pos], searches[pos] = 0, search
				frontier:addFirst(pos)
			end
			field.dirty = true
			repeat
				run()
				pass()
				passes += 1
				most = math.max(most, frontier.size)
				local at = `round {round}, pass {passes}`
				assert.equal(field.search, search, at)
				assert.equal(field.frontier:toString(), frontier:toString(), at)
				for i = 0, size * size - 1 do
					if buffer.readi32(field.weights, i * 4) ~= weights[i] then
						error(`{at}: tile {i}`)
					end
				end
			until frontier.size == 0
			assert.equal(field.hasComplete, true)
			assert.equal(buffer.tostring(field.completeWeights), buffer.tostring(field.weights))
		end
		assert.truthy(passes > 30 and most > 256, `{passes} passes, {most} in the frontier`)

		-- "pathfinding overflowed for some reason, time to bail": the frontier is dropped, and nothing is complete.
		field.hasComplete = false
		for _ = 0, size * size do
			field.frontier:addFirst(0)
		end
		run()
		assert.equal({ field.frontier.size, field.hasComplete } :: { any }, { 0, false } :: { any })
	end,

	-- As above, but with what tiles cost upstream: the loop passes over what those costs say it needn't look at.
	["with each cost type a pass takes upstream's own steps, and a tile may change in the middle of a search"] = function()
		local size, STEPS = 48, 300
		local impassable = Pathfinder.impassable
		local pathfinder = load({
			w = size,
			h = size,
			floors = { "stone" },
			floor = table.create(size * size, 0),
			wall = table.create(size * size, 0),
			wallBlock = "stone-wall",
			spawns = {},
			builds = {},
		})
		local tiles, rand = pathfinder.tiles, Rand.new(11)
		-- What a tile holds: mostly nothing, or a wall of the team's, of another's or of nobody's, deep, near something, hurting.
		local function change(pos: number)
			local tile = 0
			if rand:chance(0.35) then
				tile = (Pathfinder.PathTile.get :: any)(
					rand:randomInt(0, 80),
					rand:randomInt(0, 2),
					rand:chance(0.4),
					rand:chance(0.3),
					rand:chance(0.1),
					rand:chance(0.3),
					rand:chance(0.3),
					rand:chance(0.5),
					rand:chance(0.3),
					rand:chance(0.05),
					rand:chance(0.1),
					rand:chance(0.02),
					rand:chance(0.1),
					rand:chance(0.1)
				)
			end
			buffer.writei32(tiles, pos * 4, tile)
		end

		local again = 0
		for costType = 0, Pathfinder.costTypes.size - 1 do
			for pos = 0, size * size - 1 do
				change(pos)
			end
			local cost = Pathfinder.costTypes:get(costType)
			local field = pathfinder:getField(Team.get(1), costType, Pathfinder.fieldCore)
			withSteps(STEPS, function()
				pathfinder:run()
			end)

			local weights, searches = {}, {}
			for i = 0, size * size - 1 do
				weights[i], searches[i] = impassable, 0
			end
			local frontier, search = IntQueue.new(), field.search
			local function pass()
				for _ = 1, STEPS do
					if frontier.size == 0 then
						return
					end
					local tile = frontier:removeLast()
					local x, y = tile % size, tile // size
					for _, d in { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } } do
						local dx, dy = x + d[1], y + d[2]
						if dx < 0 or dy < 0 or dx >= size or dy >= size then
							continue
						end
						local pos = dx + dy * size
						local other = cost(1, buffer.readi32(tiles, pos * 4))
						if other ~= impassable and (weights[pos] > weights[tile] + other or searches[pos] < search) then
							again += if searches[pos] == search then 1 else 0
							frontier:addFirst(pos)
							weights[pos], searches[pos] = weights[tile] + other, search
						end
					end
				end
			end

			for round = 1, 3 do
				field.targets:clear()
				search += 1
				for _ = 1, 2 do
					local pos = rand:randomInt(0, size * size - 1)
					field.targets:add(pos)
					weights[pos], searches[pos] = 0, search
					frontier:addFirst(pos)
				end
				field.dirty = true
				repeat
					withSteps(STEPS, function()
						pathfinder:run()
					end)
					pass()
					local at = `cost type {costType}, round {round}`
					assert.equal(field.frontier:toString(), frontier:toString(), at)
					for i = 0, size * size - 1 do
						if buffer.readi32(field.weights, i * 4) ~= weights[i] then
							error(`{at}: tile {i}`)
						end
					end
					for _ = 1, 20 do
						change(rand:randomInt(0, size * size - 1))
					end
				until frontier.size == 0
			end
		end
		assert.truthy(again > 1000, `{again} tiles were reached again at a lower cost`)
	end,

	["a changed tile refreshes the fields 100 ms after the last refresh"] = function()
		local w = worlds[1]
		local pathfinder = load(w)
		local field = pathfinder:getField(Team.get(2), Pathfinder.costGround, Pathfinder.fieldCore)
		pathworlds.put(w.edits[1])
		Events.fire(afterGameUpdate)
		assert.equal(field.search, 2, "the first refresh is at once")
		pathworlds.put(w.edits[2])
		for i = 1, 5 do
			Events.fire(afterGameUpdate)
			assert.equal(field.search, 2, `after {i} ticks`)
		end
		Events.fire(afterGameUpdate)
		assert.equal(field.search, 3, "after 6 ticks, which are 100 ms")
		for _ = 1, 20 do
			Events.fire(afterGameUpdate)
		end
		assert.equal(field.search, 3, "nothing changed since")
	end,

	["a changed tile refreshes the targets of the fields without a refresh rate, and tells ControlPathfinder"] = function()
		withSteps(-1, function()
			local w = worlds[1]
			local pathfinder = load(w)
			local field = pathfinder:getField(Team.get(2), Pathfinder.costGround, Pathfinder.fieldCore)
			local position = { x = 200, y = 160 }
			local timed = Pathfinder.PositionTarget.new({
				getX = function()
					return position.x
				end,
				getY = function()
					return position.y
				end,
			})
			timed:updateTargetPositions()
			pathfinder.mainList:add(timed)
			position.x = 40

			local core = field.targets:get(0)
			local moved = { tile = Vars.world:tile(20, 20) }
			Vars.indexer.getEnemy = function()
				return Seq.with(moved)
			end
			pathworlds.put(w.edits[1])
			assert.equal(#Vars.controlPath.updated, 1)
			assert.equal(Vars.controlPath.updated[1], Vars.world:tile(w.edits[1][2], w.edits[1][3]))
			assert.equal(field.targets:get(0), core, "not until the refresh")
			Events.fire(afterGameUpdate)
			assert.equal(field.targets.size, 1)
			assert.equal(field.targets:get(0), 20 + 20 * 34)
			assert.equal(timed.targets:get(0), 25 + 20 * 34, "a PositionTarget has its own rate")
			assert.equal(field:getNextTile(moved.tile), moved.tile, "there already")

			field.targets:clear()
			local tile = Vars.world:tile(20, 4)
			assert.truthy(buffer.readi32(field.completeWeights, tile:array() * 4) > 0)
			assert.equal(field:getNextTile(tile), tile, "no targets, nowhere to go")
		end)
	end,

	["a field being updated answers with its last complete weights, and isn't started again until it's done"] = function()
		local w = worlds[1]
		local pathfinder
		local field
		withSteps(-1, function()
			pathfinder = load(w)
			field = pathfinder:getField(Team.get(2), Pathfinder.costGround, Pathfinder.fieldCore)
			pathfinder:run()
		end)
		withSteps(100, function()
			local want = w.snapshots[1].fields[1]
			local search = field.search
			field.dirty = true
			pathfinder:run()
			assert.equal(field.search, search + 1)
			field.dirty = true
			pathfinder:run()
			assert.equal(field.search, search + 1, "still at it")
			-- The weights in progress, which nothing should follow.
			buffer.fill(field.weights, 0, 255)
			for i = 0, #want.wide - 1 do
				assert.equal(field:getNextTile(Vars.world.tiles:geti(i)):array(), want.wide[i + 1], `from {i}`)
			end
			field.frontier:clear()
			pathfinder:run()
			assert.equal(field.search, search + 2)
		end)
	end,

	["search numbers start over before they overflow a short"] = function()
		withSteps(-1, function()
			local w = worlds[1]
			local pathfinder = load(w)
			local field = pathfinder:getField(Team.get(2), Pathfinder.costGround, Pathfinder.fieldCore)
			-- A field's first search doesn't number its targets, so a neighbour's path back overwrites their 0 (Java's
			-- weights as loaded have that). A later search numbers them.
			local want = table.clone(w.snapshots[1].fields[1].weights)
			for _, target in w.snapshots[1].fields[1].targets do
				want[target + 1] = 0
			end
			field.search = 32765
			for _, search in { 32766, 1, 2 } do
				field.dirty = true
				pathfinder:run()
				assert.equal(field.search, search)
				same(field.completeWeights, want, `search {search}`)
			end

			-- Starting over forgets the old numbers: a wall that raises the weights behind it still counts.
			pathworlds.put(w.edits[1])
			field.search = 32766
			field.dirty = true
			pathfinder:run()
			assert.equal(field.search, 1)
			same(field.completeWeights, w.snapshots[2].fields[1].weights, "after a wall")
		end)
	end,

	["nothing runs while the game is paused, or after a reset"] = function()
		local pathfinder = load(worlds[1])
		local field = pathfinder:getField(Team.get(1), Pathfinder.costGround, Pathfinder.fieldCore)
		Vars.state.state = GameState.State.paused
		pathfinder:run()
		assert.equal(field.initialized, false)
		local tile = Vars.world.tiles:geti(40)
		assert.equal(pathfinder:getTargetTile(tile, field), tile, "a field that isn't ready sends nobody anywhere")
		assert.equal(pathfinder:getTargetTile(nil, field), nil)
		Events.fire(EventType.ResetEvent.new())
		Vars.state.state = GameState.State.playing
		Events.fire(afterGameUpdate)
		assert.equal(field.initialized, false)
		assert.equal(pathfinder.running, false)
	end,

	["the editor doesn't update the grid"] = function()
		local w = worlds[1]
		local pathfinder = load(w)
		Vars.state.rules.editor = true
		for _, edit in w.edits do
			pathworlds.put(edit)
		end
		same(pathfinder.tiles, w.snapshots[1].tiles, "tiles")
		assert.equal(pathfinder.needsRefresh, false)
	end,

	["a PositionTarget follows its position every 900 ms"] = function()
		withSteps(-1, function()
			local pathfinder = load(worlds[1])
			local position = { x = 200, y = 160 }
			local target: any = {
				getX = function()
					return position.x
				end,
				getY = function()
					return position.y
				end,
			}
			local field = Pathfinder.PositionTarget.new(target)
			field.team = Team.get(2)
			field:updateTargetPositions()
			assert.equal(field.targets:get(0), 25 + 20 * 34)
			field:setup()
			field.lastUpdateTime = PathClock.ticks
			position.x = 40
			local tile = Vars.world.tiles:geti(0)
			for i = 1, 54 do
				PathClock.advance()
				pathfinder:getTargetTile(tile, field)
				assert.equal(field.targets:get(0), 25 + 20 * 34, `after {i} ticks`)
			end
			PathClock.advance()
			pathfinder:getTargetTile(tile, field)
			assert.equal(field.targets:get(0), 5 + 20 * 34)
			assert.equal(field:needsRefresh(), false)
			assert.equal(#pathfinder.queue, 1)
			assert.equal(field.lastUpdateTime, PathClock.ticks)
			pathfinder:getTargetTile(tile, field)
			assert.equal(#pathfinder.queue, 1, "the next is 900 ms after this one")
			pathfinder:run()
			assert.equal(buffer.readi32(field.weights, (5 + 20 * 34) * 4), 0, "it starts from the new place")
			assert.equal(field.search, 2)
			field.frontier:clear()

			-- Not while it is still being worked out.
			position.x = 200
			for _ = 1, 60 do
				PathClock.advance()
			end
			field.frontier:addFirst(0)
			pathfinder:getTargetTile(tile, field)
			assert.equal(field.targets:get(0), 5 + 20 * 34)
			field.frontier:clear()
			pathfinder:getTargetTile(tile, field)
			assert.equal(field.targets:get(0), 25 + 20 * 34)
		end)
	end,

	["units avoid the tiles of units with a higher id"] = function()
		withSteps(-1, function()
			local w = worlds[1]
			local pathfinder = load(w)
			local field = pathfinder:getField(Team.get(2), Pathfinder.costNone, Pathfinder.fieldCore)
			pathfinder:run()
			local avoid = buffer.create(w.w * w.h * 4)
			Vars.avoidance = {
				getAvoidance = function()
					return avoid
				end,
			}
			local tile = Vars.world:tile(20, 4)
			local next = field:getNextTile(tile)
			assert.equal(field:getNextTileInt(tile, 5), next, "nothing to avoid")
			local diagonal = 0
			for i = 0, w.w * w.h - 1 do
				local at = Vars.world.tiles:geti(i)
				assert.equal(field:getNextTileInt(at, 5), field:getNextTile(at), `from {i}`)
				diagonal += if field:getNextTile(at) ~= field:getNextTile(at, false) then 1 else 0
			end
			assert.truthy(diagonal > 20, `{diagonal} go on a diagonal`)
			buffer.writei32(avoid, next:array() * 4, 2147483647 - 5)
			assert.equal(field:getNextTileInt(tile, 5), next, "its own")
			buffer.writei32(avoid, next:array() * 4, 2147483647 - 4)
			assert.truthy(field:getNextTileInt(tile, 5) ~= next, "another's")
			assert.equal(field:getNextTileInt(tile, 0), next, "id 0 avoids nothing")
			buffer.writei32(avoid, next:array() * 4, 2147483647)
			assert.truthy(field:getNextTileInt(tile, 1) ~= next, "id 1 does")
			buffer.writei32(avoid, next:array() * 4, 2147483647 - 4)
			-- Nowhere is left that isn't avoided, so it stays.
			for i = 0, w.w * w.h - 1 do
				buffer.writei32(avoid, i * 4, 2147483647 - 4)
			end
			local ground = pathfinder:getField(Team.get(2), Pathfinder.costGround, Pathfinder.fieldCore)
			pathfinder:run()
			for i = 0, w.w * w.h - 1 do
				local at = Vars.world.tiles:geti(i)
				assert.equal(field:getNextTileInt(at, 5), at, "every way is another's")
				assert.equal(ground:getNextTileInt(at, 5), at, "every way is another's, also a much cheaper one")
			end
			Vars.avoidance = nil
		end)
	end,

	["Astar finds Java's paths"] = function()
		for _, w in worlds do
			load(w)
			local tiles = Vars.world.tiles
			local function open(t: any): boolean
				return not t:solid()
			end
			for i, case in w.astar do
				local from, to = tiles:geti(case.from), tiles:geti(case.to)
				local path
				if case.kind == 2 then
					path = Astar.pathfind(from.x, from.y, to.x, to.y, function(t: any): number
						return (if t:solid() then 70 else 0) + 1.1
					end, function()
						return 0
					end, function()
						return true
					end)
				else
					local cost: Astar.TileHeuristic = if case.kind == 0
						then function(): number
							return 1
						end
						elseif case.kind == 1 then function(t: any): number
							return Num.imod(t.x * 7 + t.y * 13, 11) / 3
						end
						else function(b: any, a: any): number
							return if a:floor() == b:floor() then 0.3 else 2.7
						end
					path = Astar.pathfind(from, to, cost, open)
				end
				local at = `{w.name}, path {i}`
				assert.equal(path.size, #case.path, `{at}: length`)
				for j, pos in case.path do
					assert.equal(path:get(j - 1):array(), pos, `{at}: step {j}`)
				end
				if case.kind == 0 then
					local again = Astar.pathfind(from.x, from.y, to.x, to.y, function(): number
						return 1
					end, open)
					assert.equal(again.size, #case.path, `{at}: by coordinates`)
				end
			end
		end
	end,
})
