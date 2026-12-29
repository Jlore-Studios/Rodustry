--!strict
-- Rodustry: original file (GPL-3.0).
-- Tower Defense (src/core/modes/), on real worlds: the maps and their paths, what the enemies do and don't, the waves
-- cleared, the round's end and the next map.
local assert = require("../../assert")
local modegames = require("../../modegames")
local Blocks = require("../../../src/core/content/Blocks") :: any
local Build = require("../../../src/core/world/Build") :: any
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType") :: any
local Groups = require("../../../src/core/gen/Groups") :: any
local Items = require("../../../src/core/content/Items") :: any
local ModeEvents = require("../../../src/core/modes/ModeEvents")
local PathAI = require("../../../src/core/modes/PathAI")
local StatusEffects = require("../../../src/core/content/StatusEffects") :: any
local Team = require("../../../src/core/game/Team") :: any
local TowerConfig = require("../../../src/core/modes/TowerConfig")
local TowerDefense = require("../../../src/core/modes/TowerDefense")
local TowerMaps = require("../../../src/core/modes/TowerMaps")
local TowerPath = require("../../../src/core/modes/TowerPath")
local UnitTypes = require("../../../src/core/content/UnitTypes") :: any
local Vars = require("../../../src/core/Vars") :: any

local player, heard = modegames.player, modegames.heard

-- A path that goes right, up, and back left: its two long runs are 8 tiles apart.
local bend: TowerMaps.TowerMap = {
	name = "Bend",
	width = 30,
	height = 20,
	floor = "stone",
	path = { { 5, 5 }, { 24, 5 }, { 24, 13 }, { 8, 13 } },
	patches = {
		{ kind = "ore", block = "ore-copper", x = 14, y = 9, radius = 1 },
		{ kind = "floor", block = "sand-floor", x = 18, y = 9, radius = 1 },
		{ kind = "wall", block = "stone-wall", x = 10, y = 9, radius = 0 },
		{ kind = "wall", block = "stone-wall", x = 28, y = 5, radius = 1 },
	},
}
local straight: TowerMaps.TowerMap = {
	name = "Straight",
	width = 24,
	height = 12,
	floor = "basalt",
	path = { { 4, 5 }, { 18, 5 } },
	patches = {},
}

local function config(changes: { [string]: any }?): TowerConfig.TowerConfig
	local all: { [string]: any } = {
		firstWave = 10,
		waveSpacing = 100000,
		waves = { { unit = "dagger", begin = 0, amount = 1 } },
		core = "core-shard",
	}
	for field, value in changes or {} :: { [string]: any } do
		all[field] = value
	end
	return TowerConfig.with(all)
end

local function started(logic: any, changes: { [string]: any }?): TowerDefense.TowerDefense
	local mode = TowerDefense.new(logic, config(changes), { bend, straight })
	mode:start()
	return mode
end

local function frames(logic: any, count: number)
	for _ = 1, count do
		logic:update()
	end
end

-- Plays until something is so, and returns how many frames that took.
local function untilTrue(logic: any, limit: number, done: () -> boolean): number
	for i = 1, limit do
		logic:update()
		if done() then
			return i
		end
	end
	error(`not within {limit} frames`)
end

local function wave(logic: any, mode: TowerDefense.TowerDefense): { any }
	untilTrue(logic, 20, function()
		return #mode.enemies > 0
	end)
	local units = {}
	for i, enemy in mode.enemies do
		units[i] = enemy.unit
	end
	return units
end

return modegames.games({
	["a path's length, its points and what is nearest to one"] = function()
		local path = TowerPath.new(bend.path)
		assert.equal(path.length, (19 + 8 + 16) * 8)
		assert.equal({ path:point(-5) }, { 40, 40 })
		assert.equal({ path:point(0) }, { 40, 40 })
		assert.equal({ path:point(80) }, { 120, 40 })
		assert.equal({ path:point(19 * 8) }, { 192, 40 })
		assert.equal({ path:point(23 * 8) }, { 192, 72 })
		assert.equal({ path:point(28 * 8) }, { 184, 104 })
		assert.equal({ path:point(9999) }, { 64, 104 })

		assert.equal({ path:nearest(100, 50, 0, path.length) }, { 60, 10 })
		assert.equal({ path:nearest(100, 100, 0, path.length) }, { 27 * 8 + 92, 4 }, "the run back is nearer")
		assert.equal({ path:nearest(100, 100, 0, 100) }, { 60, 60 }, "but not on this stretch")
		assert.equal({ path:nearest(100, 40, 80, 100) }, { 80, 20 }, "nor behind it")
		assert.equal({ path:nearest(190, 40, 80, 100) }, { 100, 50 }, "nor past it")
		assert.equal({ path:nearest(0, 40, 0, path.length) }, { 0, 40 })
		assert.equal({ path:nearest(192, 100, 0, 23 * 8) }, { 23 * 8, 28 }, "nor past it on a later run")
	end,

	["a path covers as many tiles to each side as it should"] = function()
		local path = TowerPath.new(bend.path)
		for y, covered in { [2] = false, [3] = true, [5] = true, [7] = true, [8] = false, [10] = false, [11] = true } do
			assert.equal(path:covers(12, y, 2), covered, `y {y}`)
		end
		assert.equal({ path:covers(12, 6, 0), path:covers(12, 5, 0), path:covers(12, 6, 1) }, { false, true, true })
		assert.equal({ path:covers(3, 5, 2), path:covers(2, 5, 2) }, { true, false })
		-- Its corners and its start are square.
		assert.equal({ path:covers(26, 3, 2), path:covers(27, 3, 2), path:covers(26, 2, 2) }, { true, false, false })
		assert.equal({ path:covers(3, 3, 2), path:covers(3, 7, 2), path:covers(3, 8, 2) }, { true, true, false })
	end,

	["the map of a round"] = function(logic)
		started(logic)
		local rows = {}
		for y = 19, 0, -1 do
			local row = {}
			for x = 0, 29 do
				local tile = Vars.world:tile(x, y)
				row[x + 1] = if tile.build ~= nil
					then "@"
					elseif tile:block().name == "dark-metal" then "|"
					elseif tile:block() ~= Blocks.air then "#"
					elseif tile:overlay() == Blocks.spawn then "X"
					elseif tile:floor().name == "metal-floor" then "="
					elseif tile:drop() == Items.copper then "c"
					elseif tile:drop() == Items.sand then "s"
					else "."
			end
			table.insert(rows, table.concat(row))
		end
		assert.equal(rows, {
			"##############################",
			"#............................#",
			"#............................#",
			"#..........|||||||||||||||||.#",
			"#.....=====================|.#",
			"#.....=@@@=================|.#",
			"#.....=@@@=================|.#",
			"#.....=@@@=================|.#",
			"#.....=====================|.#",
			"#..........|||||||||||=====|.#",
			"#.........#..ccc.sss.|=====|.#",
			"#.||||||||||||||||||||=====|.#",
			"#.|========================|.#",
			"#.|========================|##",
			"#.|==X=====================|##",
			"#.|========================|##",
			"#.|========================|.#",
			"#.||||||||||||||||||||||||||.#",
			"#............................#",
			"##############################",
		})
		local core = Vars.world:build(8, 13)
		assert.equal({ core.block.name, core.team.name }, { "core-shard", "sharded" })
		assert.equal(core.items:get(Items.copper), 1500)
	end,

	["three of the core's sides are free on every map, and walls all along them stop nobody"] = function(logic)
		-- With coreSides.
		local mode = TowerDefense.new(logic, TowerConfig.with({ coreSides = true }))
		local team = Vars.state.rules.defaultTeam
		for index, map in TowerMaps do
			mode:start(index)
			local core = mode:core()
			local size, x0 = core.block.size, core.tile.x + core.block.sizeOffset
			local y0 = core.tile.y + core.block.sizeOffset
			local free = 0
			for i = 0, size - 1 do
				for _, at in { { x0 + i, y0 - 1 }, { x0 + i, y0 + size }, { x0 - 1, y0 + i }, { x0 + size, y0 + i } } do
					if Build.validPlace(Blocks.copperWall, team, at[1], at[2], 0) then
						free += 1
						Vars.world:tile(at[1], at[2]):setBlock(Blocks.copperWall, team)
					end
				end
			end
			assert.equal({ map.name, free }, { map.name, size * 3 } :: { any })

			-- The widest there is, a little way before the end.
			local x, y = mode.path:point(mode.path.length - 120)
			local unit = UnitTypes.reign:spawn(Vars.state.rules.waveTeam, x, y)
			mode:spawned(unit)
			unit.controller.along = mode.path.length - 120
			local health = core.health
			untilTrue(logic, 600, function()
				return not unit:isAdded()
			end)
			assert.truthy(core.health < health, `{map.name}: it didn't reach the core`)
		end
	end,

	["every map has room for its path, its core and what lies on it"] = function(logic)
		local mode = TowerDefense.new(logic)
		local reach = mode.config.pathReach
		local names = {}
		for index, map in TowerMaps do
			assert.equal(names[map.name], nil)
			names[map.name] = true
			mode:start(index)
			local tiles = Vars.world.tiles
			assert.equal({ Vars.world:width(), Vars.world:height() }, { map.width, map.height })

			for i, corner in map.path do
				local x, y = corner[1], corner[2]
				assert.truthy(x > reach and y > reach and x < map.width - 1 - reach and y < map.height - 1 - reach)
				local before = map.path[i - 1]
				if before ~= nil then
					assert.truthy((x == before[1]) ~= (y == before[2]), `{map.name}: corner {i} is straight on`)
				end
			end
			-- Two of its passes never touch: a turret fits between any two.
			for i = 1, #map.path - 1 do
				for j = i + 2, #map.path - 1 do
					local a = TowerPath.new({ map.path[i], map.path[i + 1] })
					local b = TowerPath.new({ map.path[j], map.path[j + 1] })
					for along = 0, a.length, 8 do
						local x, y = a:point(along)
						local _, dst = b:nearest(x, y, 0, b.length)
						assert.truthy(dst / 8 >= 2 * reach + 1 + 4, `{map.name}: runs {i} and {j} are {dst / 8} apart`)
					end
				end
			end
			-- All of a patch shows.
			local has = {}
			for _, patch in map.patches do
				for x = patch.x - patch.radius, patch.x + patch.radius do
					for y = patch.y - patch.radius, patch.y + patch.radius do
						if (x - patch.x) ^ 2 + (y - patch.y) ^ 2 <= patch.radius ^ 2 then
							local tile = tiles:get(x, y)
							local there = if patch.kind == "ore"
								then tile:overlay()
								elseif patch.kind == "floor" then tile:floor()
								else tile:block()
							assert.equal(there.name, patch.block, `{map.name}: {x}, {y}`)
						end
					end
				end
				has[patch.block] = true
			end
			for _, need in { "ore-copper", "ore-lead", "ore-coal", "ore-titanium", "sand-floor", "shallow-water" } do
				assert.truthy(has[need], `{map.name} has no {need}`)
			end
			assert.equal(mode:core().block.name, "core-foundation")
			assert.equal(Vars.spawner.spawns.size, 1)
		end
	end,

	["a wall goes along both sides of every map's path, and leaves the core open"] = function(logic)
		for _, sides in { false, true } do
			-- What could be built right at the core without the walls.
			local free: { [string]: boolean } = {}
			for _, wall in { "air", "dark-metal" } do
				local mode = TowerDefense.new(logic, TowerConfig.with({ coreSides = sides, pathWall = wall }))
				for index, map in TowerMaps do
					mode:start(index)
					local world, team, path = Vars.world, Vars.state.rules.defaultTeam, mode.path
					local core = mode:core()
					local size = core.block.size
					-- Where the path's walls end: a tile before the first enemy is at the core.
					local last = path.length - size * 8 / 2 - 8
					local walls, wrong = 0, {}
					for _, tile in world.tiles do
						local x, y = tile.x, tile.y
						if tile:block().name == "dark-metal" then
							walls += 1
							if mode:onPath(x, y) or Build.validPlace(Blocks.duo, team, x, y, 0) then
								table.insert(wrong, `a wall at {x}, {y}`)
							end
						elseif wall ~= "air" and mode:onPath(x, y) then
							-- Who leaves the path meets a wall, at its corners too, but for where the core is.
							for by = 0, 8 do
								local toX, toY = x + by % 3 - 1, y + by // 3 - 1
								if
									not mode:onPath(toX, toY)
									and path:nearest(x * 8, y * 8, 0, path.length) < last - 8
									and world:tile(toX, toY):block().name ~= "dark-metal"
								then
									table.insert(wrong, `no wall at {toX}, {toY}`)
								end
							end
						end
					end
					assert.equal({ map.name, wrong } :: { any }, { map.name, {} } :: { any })
					assert.equal(walls > 200, wall ~= "air", `{map.name}: {walls} walls`)

					local first = core.block.sizeOffset
					for x = core.tile.x + first - 1, core.tile.x + first + size do
						for y = core.tile.y + first - 1, core.tile.y + first + size do
							local at, fits = `{map.name}: {x}, {y}`, Build.validPlace(Blocks.conveyor, team, x, y, 0)
							if wall == "air" then
								free[at] = fits
							else
								assert.equal(fits, free[at], at)
							end
						end
					end
				end
				mode:stop()
			end
		end
	end,

	["a late wave gets by between the walls as it did without them"] = function(logic)
		local ways: { { number } } = {}
		for i, wall in { "air", "dark-metal" } do
			local mode = TowerDefense.new(
				logic,
				TowerConfig.with({ pathWall = wall, coreDamage = 0, firstWave = 5, waveSpacing = 1e6, stuckTicks = 1e6 }),
				{ bend }
			)
			mode:start()
			Vars.state.wave = 45
			local reached = heard(ModeEvents.CoreReachedEvent)
			local count = #wave(logic, mode)
			assert.truthy(count > 50, `{count} came`)
			local last = untilTrue(logic, 6000, function()
				return #mode.enemies == 0
			end)
			assert.equal(#reached, count, `{wall}: not all of them got to the core`)
			ways[i] = { count, last }
			mode:stop()
		end
		assert.equal(ways[2][1], ways[1][1])
		assert.truthy(ways[2][2] <= ways[1][2] * 1.05, `{ways[2][2]} ticks for {ways[1][2]}`)
	end,

	["the rules of a round"] = function(logic)
		local mode = TowerDefense.new(logic)
		mode:start()
		local rules = Vars.state.rules
		assert.equal(
			{ rules.waves, rules.waveTimer, rules.waitEnemies, rules.canGameOver, rules.pvp, rules.attackMode },
			{ true, true, false, false, false, false }
		)
		assert.equal({ rules.waveSpacing, rules.initialWaveSpacing, rules.winWave }, { 2700, 5400, 0 })
		assert.equal(Vars.state.wavetime, 5400)
		assert.equal(rules.modeName, "Tower Defense")
		assert.equal({ rules.dropZoneRadius, rules.coreIncinerates }, { 0, true } :: { any })
		assert.truthy(rules.bannedBlocks:contains(Blocks.breach), "Erekir's")
		assert.truthy(not rules.bannedBlocks:contains(Blocks.duo))

		assert.equal(rules.spawns.size, #mode.config.waves)
		for i, group in mode.config.waves do
			local made = rules.spawns:get(i - 1)
			assert.equal(made.type.name, group.unit)
			local type = made.type
			assert.truthy(not type.flying and not type.naval, `{type.name} walks`)
			assert.equal(made.effect, if group.boss then StatusEffects.boss else nil)
		end
		-- The first wave's 4 daggers, the 13th's, and none from the group once it is over.
		local daggers = rules.spawns:get(0)
		assert.equal({ daggers:getSpawned(0), daggers:getSpawned(12), daggers:getSpawned(13) }, { 4, 14, 0 })
		-- Crawlers every third wave from the 4th, 2 more each time.
		local crawlers = rules.spawns:get(1)
		assert.equal(
			{ crawlers:getSpawned(2), crawlers:getSpawned(3), crawlers:getSpawned(4), crawlers:getSpawned(6) },
			{ 0, 8, 0, 10 }
		)
		assert.equal(crawlers:getShield(5), 8)
		local late = rules.spawns:get(4)
		assert.equal({ late:getShield(13), late:getShield(14) }, { 40, 55 })
	end,

	["nothing can be built on the path"] = function(logic)
		started(logic)
		local team = Team.sharded
		local function fits(block: any, x: number, y: number): boolean
			return Build.validPlace(block, team, x, y, 0)
		end
		assert.equal(
			{ fits(Blocks.duo, 14, 5), fits(Blocks.duo, 14, 7), fits(Blocks.duo, 14, 8), fits(Blocks.duo, 14, 9) },
			{ false, false, false, true }
		)
		assert.equal(
			{ fits(Blocks.conveyor, 14, 7), fits(Blocks.conveyor, 14, 2), fits(Blocks.conveyor, 14, 1) },
			{ false, false, true }
		)
		-- A lancer's tiles are its own and the ones up and right of it.
		assert.equal(
			{ fits(Blocks.lancer, 12, 15), fits(Blocks.lancer, 12, 16), fits(Blocks.lancer, 12, 17) },
			{ false, false, true }
		)
		assert.equal(Build.validPlace(Blocks.duo, team, 14, 5, 0, false), false, "nor put down there")
		assert.equal(Build.validPlace(Blocks.duo, team, 14, 8, 0, false), false, "nor on the wall")

		-- Nothing at all, turned any way: no block may have one of its tiles on the path or on a wall.
		local tried = 0
		for _, block in Vars.content:blocks() do
			if not block:isPlaceable() or not block:isVisible() then
				continue
			end
			for y = 1, 10 do
				local from = y + block.sizeOffset
				if from <= 8 and from + block.size - 1 >= 2 then
					for rotation = 0, 3 do
						tried += 1
						assert.truthy(
							not Build.validPlace(block, team, 14, y, rotation)
								and not Build.validPlace(block, team, 14, y, rotation, false),
							`{block.name} at {y}`
						)
					end
				end
			end
		end
		assert.truthy(tried > 4000, `{tried} tried`)
		-- It is the rules' tag that closes the floor.
		Vars.state.rules.tags:remove(Build.closedFloorTag)
		assert.equal(fits(Blocks.duo, 14, 5), true)
	end,

	["an enemy walks the whole path and takes its size from the core"] = function(logic)
		local mode = started(logic)
		local reached = heard(ModeEvents.CoreReachedEvent)
		local apart = 0
		Events.on(ModeEvents.CoreReachedEvent, function(e: any)
			apart = e.unit:dst(mode:core())
		end)
		local unit = wave(logic, mode)[1]
		assert.truthy(PathAI.instanceOf(unit.controller))
		assert.equal(unit.team, Vars.state.rules.waveTeam)
		assert.equal(mode.cleared, 0)
		local health = mode:core().health

		local far, off = 0, 0
		untilTrue(logic, 3000, function()
			if unit.dead or not unit:isAdded() then
				return true
			end
			local along, dst = mode.path:nearest(unit.x, unit.y, 0, mode.path.length)
			assert.truthy(along >= far - 8 and along <= far + 24, `from {far} to {along}`)
			far, off = math.max(far, along), math.max(off, dst)
			assert.truthy(not unit.isShooting)
			return false
		end)
		assert.truthy(off <= 20, `{off} from the middle of the path`)
		assert.truthy(far > mode.path.length - 40, "all the way")
		-- The core's half, a tile, and the unit's half.
		assert.near(apart, 12 + 8 + unit.hitSize / 2 - 0.5, 0.5)
		assert.equal(#reached, 1)
		assert.equal({ reached[1].unit == unit, reached[1].damage }, { true, unit.hitSize * 10 })
		assert.equal(mode:core().health, health - unit.hitSize * 10)
		assert.equal(Groups.unit:size(), 0)
		assert.equal(mode.cleared, 1, "a wave that got through is over too")
	end,

	["enemies leave what stands by the path alone, and so does their end"] = function(logic)
		local mode = started(logic, {
			waves = { { unit = "dagger", begin = 0 }, { unit = "crawler", begin = 0, amount = 6 } },
		})
		local walls = {}
		for x = 8, 20 do
			local tile = Vars.world:tile(x, 8)
			tile:setBlock(Blocks.copperWall, Team.sharded, 0)
			table.insert(walls, tile.build)
		end
		local own = UnitTypes.dagger:spawn(Team.sharded, 14 * 8, 9 * 8)
		own.controller.updateUnit = function() end
		local units = wave(logic, mode)
		assert.equal(#units, 7)
		frames(logic, 200)
		for _, unit in units do
			assert.truthy(not unit.dead)
			for _, mount in unit.mounts do
				assert.equal({ mount.shoot, mount.totalShots }, { false, 0 })
			end
		end
		-- Those that go off do it right by the walls.
		for _, unit in units do
			unit:set(14 * 8, 7 * 8)
			unit:kill()
		end
		frames(logic, 60)
		for _, wall in walls do
			assert.equal(wall.health, wall.maxHealth)
		end
		assert.equal(own.health, own.maxHealth)
		assert.equal(mode.cleared, 1)
		assert.equal(mode:core().health, mode:core().maxHealth)
	end,

	["turrets by the path stop a wave"] = function(logic)
		local mode = started(logic, { waves = { { unit = "dagger", begin = 0, amount = 4 } } })
		local reached = heard(ModeEvents.CoreReachedEvent)
		for x = 11, 19, 2 do
			local tile = Vars.world:tile(x, 8)
			tile:setBlock(Blocks.duo, Team.sharded, 0)
			for _ = 1, 10 do
				tile.build:handleItem(nil, Items.graphite)
			end
		end
		wave(logic, mode)
		untilTrue(logic, 3000, function()
			return mode.cleared == 1
		end)
		assert.equal(#reached, 0)
		assert.equal(mode:core().health, mode:core().maxHealth)
	end,

	["an enemy pushed over to a later part of the path goes on from where it was"] = function(logic)
		-- Without walls, which nobody is pushed through.
		local mode = started(logic, { pathWall = "air" })
		local unit = wave(logic, mode)[1]
		untilTrue(logic, 600, function()
			return unit.x > 12 * 8
		end)
		local along = unit.controller.along
		unit:set(12 * 8, 12 * 8)
		frames(logic, 5)
		assert.truthy(unit.controller.along <= along + 24, "no short cut")
		untilTrue(logic, 600, function()
			return unit.y < 7 * 8
		end)
		assert.equal(mode:core().health, mode:core().maxHealth)
	end,

	["an enemy by the core that hasn't come the whole way takes nothing from it"] = function(logic)
		local mode = started(logic)
		local unit = wave(logic, mode)[1]
		frames(logic, 60)
		unit:set(10 * 8, 13 * 8)
		frames(logic, 3)
		assert.equal({ unit:isAdded(), mode:core().health }, { true, mode:core().maxHealth } :: { any })
	end,

	["every enemy there is gets to the core, a bigger one too"] = function(logic)
		local seen = {}
		for _, core in { "core-foundation", "core-nucleus" } do
			for _, group in TowerConfig.with().waves do
				if seen[core .. group.unit] then
					continue
				end
				seen[core .. group.unit] = true
				local mode = TowerDefense.new(
					logic,
					config({ core = core, waves = { { unit = group.unit, begin = 0 } }, stuckTicks = math.huge }),
					{ straight }
				)
				mode:start()
				local reached = heard(ModeEvents.CoreReachedEvent)
				local ok = pcall(untilTrue, logic, 3000, function()
					return #reached > 0
				end)
				assert.truthy(ok, `{group.unit} doesn't get to a {core}`)
				mode:stop()
			end
		end
	end,

	["only the enemies' units walk the path, and only in a round"] = function(logic)
		local mode = started(logic, { firstWave = 100000 })
		local own = UnitTypes.dagger:spawn(Team.sharded, 14 * 8, 9 * 8)
		Events.fire(EventType.UnitSpawnEvent.new(own))
		assert.equal({ PathAI.instanceOf(own.controller), #mode.enemies }, { false, 0 } :: { any })
		local enemy = UnitTypes.dagger:spawn(Vars.state.rules.waveTeam, 14 * 8, 5 * 8)
		mode.running = false
		Events.fire(EventType.UnitSpawnEvent.new(enemy))
		assert.equal({ PathAI.instanceOf(enemy.controller), #mode.enemies }, { false, 0 } :: { any })
		mode.running = true
		Events.fire(EventType.UnitSpawnEvent.new(enemy))
		assert.equal({ PathAI.instanceOf(enemy.controller), #mode.enemies }, { true, 1 } :: { any })
	end,

	["an enemy that can't get on is put back on the path"] = function(logic)
		local mode = started(logic, { stuckTicks = 60 })
		local unit = wave(logic, mode)[1]
		frames(logic, 120)
		-- Held off to the side of the path, where it still drifts a little.
		unit:apply(StatusEffects.unmoving, 100000)
		unit:set(14 * 8, 1 * 8)
		frames(logic, 30)
		assert.near(unit.y, 8, 1)
		frames(logic, 40)
		assert.near(unit.x, 14 * 8, 3)
		assert.near(unit.y, 5 * 8, 1)
	end,

	["waves cleared are those with none left"] = function(logic)
		local mode = started(logic, { waveSpacing = 60, waves = { { unit = "dagger", begin = 0, amount = 2 } } })
		assert.equal(mode.cleared, 0)
		untilTrue(logic, 400, function()
			return Vars.state.wave == 4
		end)
		assert.equal({ #mode.enemies, mode.cleared }, { 6, 0 })
		local function of(which: number): { any }
			local units = {}
			for _, enemy in mode.enemies do
				if enemy.wave == which then
					table.insert(units, enemy.unit)
				end
			end
			return units
		end
		local second = of(2)
		assert.equal(#second, 2)
		second[1]:kill()
		frames(logic, 1)
		assert.equal(mode.cleared, 0, "one of it is left")
		second[2]:kill()
		frames(logic, 1)
		assert.equal(mode.cleared, 1, "though the first is still out")
		for _, unit in of(1) do
			unit:kill()
		end
		frames(logic, 1)
		assert.equal(mode.cleared, 2)
	end,

	["the round ends when the core falls, and the next is on the next map"] = function(logic)
		local starts, ends = heard(ModeEvents.RoundStartEvent), heard(ModeEvents.RoundEndEvent)
		local mode = TowerDefense.new(logic, config({ coreDamage = 100000 }), { bend, straight })
		local ann, bob = player("Ann"), player("Bob")
		assert.equal(mode:join(ann), Team.derelict, "before the first round")
		mode:start()
		assert.equal({ #starts, starts[1].mode }, { 1, "towerDefense" } :: { any })
		assert.equal(ann.team, Team.sharded)
		assert.equal(mode:join(bob), Team.sharded)
		assert.equal(bob.team, Team.sharded)

		local count = untilTrue(logic, 4000, function()
			return #ends > 0
		end)
		local result = ends[1]
		assert.equal(
			{ result.mode, result.reason, result.elapsed, result.waves, result.map },
			{ "towerDefense", "coreLost", count, 0, "Bend" } :: { any }
		)
		assert.equal(result.placements, {
			{ uuid = "Ann's id", name = "Ann", team = Team.sharded.id, place = 1 },
			{ uuid = "Bob's id", name = "Bob", team = Team.sharded.id, place = 1 },
		})
		assert.equal(mode.running, false)
		frames(logic, 30)
		assert.equal(#ends, 1, "once")
		assert.equal(mode:join(player("Cat")), Team.derelict, "after it")

		mode:leave(ann)
		mode:start()
		assert.equal({ mode:map().name, Vars.world:width(), Vars.state.wave }, { "Straight", 24, 1 } :: { any })
		assert.equal({ #mode.enemies, mode.cleared, mode.elapsed, #mode.players }, { 0, 0, 0, 2 })
		assert.equal(Vars.spawner.spawns:first():pos(), Vars.world:tile(4, 5):pos())
		mode:start()
		assert.equal(mode:map().name, "Bend", "and round again")
		mode:start(2)
		assert.equal(mode:map().name, "Straight")
		assert.errors(function()
			mode:start(3)
		end, "no such map")
	end,

	["a wave that comes as the core falls doesn't count"] = function(logic)
		local mode = started(logic)
		local ends = heard(ModeEvents.RoundEndEvent)
		mode:core():kill()
		logic:runWave()
		assert.equal({ Groups.unit:size(), #mode.enemies }, { 1, 0 })
		frames(logic, 1)
		assert.equal({ #ends, ends[1].waves }, { 1, 0 })
	end,

	["the core takes nothing once the round is over"] = function(logic)
		local mode = started(logic, { waves = { { unit = "dagger", begin = 0, amount = 3 } } })
		local reached = heard(ModeEvents.CoreReachedEvent)
		wave(logic, mode)
		mode.running = false
		frames(logic, 1500)
		assert.equal(#reached, 0)
	end,

	["a player is here once, and leaving twice does nothing"] = function(logic)
		local mode = started(logic)
		local ann = player("Ann")
		mode:join(ann)
		assert.equal(ann.cleared, 1, "the unit of a new player is the core's to give")
		assert.errors(function()
			mode:join(ann)
		end, "already here")
		mode:leave(ann)
		mode:leave(ann)
		assert.equal(#mode.players, 0)
		assert.equal(mode:join(ann), Team.sharded)
	end,

	["a player's team, while a round is on"] = function(logic)
		local mode = started(logic)
		local ann = player("Ann")
		assert.equal(mode:teamOf(ann), Team.derelict, "not here yet")
		mode:join(ann)
		assert.equal(mode:teamOf(ann), Team.sharded)
		mode.running = false
		assert.equal(mode:teamOf(ann), Team.derelict)
	end,

	["a stopped mode leaves the game alone"] = function(logic)
		local mode = started(logic)
		local ends = heard(ModeEvents.RoundEndEvent)
		mode:stop()
		assert.equal(mode:join(player("Ann")), Team.derelict)
		frames(logic, 20)
		assert.equal(Groups.unit:size(), 1)
		assert.equal(#mode.enemies, 0)
		assert.equal(PathAI.instanceOf(Groups.unit:index(0).controller), false)
		mode:core():kill()
		frames(logic, 5)
		assert.equal(#ends, 0)
		-- Nor does its guard listen.
		local tile = Vars.world:tile(14, 9)
		Build.beginPlace(nil, Blocks.duo, Team.sharded, tile.x, tile.y, 0)
		assert.equal(next(mode.guard.builders), nil)
	end,

	["a config takes only fields it has"] = function()
		assert.equal(TowerConfig.with({ waveSpacing = 5 }).waveSpacing, 5)
		assert.equal(TowerConfig.with().waveSpacing, 2700)
		assert.errors(function()
			TowerConfig.with({ waveSpaceing = 5 })
		end, 'no field "waveSpaceing"')
	end,
})
