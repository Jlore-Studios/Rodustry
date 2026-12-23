--!strict
-- Rodustry: original file (GPL-3.0).
-- WaveSpawner (src/core/ai/WaveSpawner.luau) against Java's: pathspawner.json has where ground and air units come from
-- on two worlds under each rule, and every unit a few waves ask their groups for.

local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local pathworlds = require("../../pathworlds")
local Difficulty = require("../../../src/core/game/Difficulty")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local Fx = require("../../../src/core/content/Fx")
local Mathf = require("../../../src/core/arc/math/Mathf")
local Num = require("../../../src/core/java/Num")
local Seq = require("../../../src/core/arc/struct/Seq")
local SpawnGroup = require("../../../src/core/game/SpawnGroup")
local StatusEffects = require("../../../src/core/content/StatusEffects")
local Team = require("../../../src/core/game/Team")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local WaveSpawner = require("../../../src/core/ai/WaveSpawner")

local worlds: any = json.decode(fs.readFile("data/upstream/vectors/pathspawner.json"))

local function bits(x: number): number
	return bit32.band(Num.floatToRawIntBits(x), 0xffffffff)
end

local function load(w: any): any
	pathworlds.load(w)
	pathworlds.loaded()
	return Vars.spawner
end

local function check(spawner: any, want: any, where: string)
	local spawns = {}
	for _, tile in spawner:getSpawns() do
		table.insert(spawns, tile:array())
	end
	assert.equal(spawns, want.spawns, `{where}: spawns`)
	local first = spawner:getFirstSpawn()
	assert.equal(if first == nil then -1 else first:array(), want.first, `{where}: first`)
	assert.equal(spawner:countGroundSpawns(), want.ground, `{where}: ground spawns`)
	assert.equal(spawner:countFlyerSpawns(), want.flyers, `{where}: flyer spawns`)
	assert.equal(spawner:countSpawns(), want.count, `{where}: count`)
	local tiles = {}
	spawner:eachGroundSpawn(function(x: number, y: number)
		table.insert(tiles, { x, y })
	end)
	assert.equal(tiles, want.tiles, `{where}: tiles`)
	for _, each in want.each do
		local ground, air = {}, {}
		spawner:eachGroundSpawn(each.filter, function(x: number, y: number, shockwave: boolean)
			table.insert(ground, { bits(x), bits(y), shockwave } :: { any })
		end)
		spawner:eachFlyerSpawn(each.filter, function(x: number, y: number)
			table.insert(air, { bits(x), bits(y) })
		end)
		assert.equal(ground, each.ground, `{where}, filter {each.filter}: ground`)
		assert.equal(air, each.air, `{where}, filter {each.filter}: air`)
	end
end

-- The groups of the Java's wave(), which record the units they are asked for in out.
local function groups(w: any, out: { any }): Seq.Seq
	local function group(name: string): any
		local type = Vars.content:unit(name)
		local made: any = SpawnGroup.new(type)
		made.createUnitAt = function(
			_self: any,
			team: any,
			x: number,
			y: number,
			rotation: number,
			wave: number,
			_cons: any
		)
			table.insert(out, { name, team.id, bits(x), bits(y), bits(rotation), wave } :: { any })
		end
		return made
	end
	local ground, boss, air, one, other =
		group("dagger"), group("fortress"), group("flare"), group("crawler"), group("mace")
	ground.unitScaling = 2
	ground.unitAmount = 3
	boss.effect = StatusEffects.boss
	boss.begin = 2
	air.unitScaling = 1
	air.spacing = 2
	one.spawn = Vars.world:tile(w.spawns[1][1], w.spawns[1][2]):pos()
	other.team = Team.green
	other["end"] = 3
	local none: any = SpawnGroup.new()
	none.type = nil
	return Seq.with(ground, none, boss, air, one, other)
end

return pathworlds.tests({
	["finds the places Java's does, under every rule and as overlays change"] = function()
		for i, w in worlds do
			local spawner = load(w)
			local rules = Vars.state.rules
			for _, case in w.cases do
				rules.attackMode = case.attackMode
				rules.airUseSpawns = case.airUseSpawns
				rules.wavesSpawnAtCores = case.wavesSpawnAtCores
				check(
					spawner,
					case.result,
					`{w.name}, attack {case.attackMode}, air {case.airUseSpawns}, cores {case.wavesSpawnAtCores}`
				)
			end
			rules.attackMode = true
			rules.airUseSpawns = false
			rules.wavesSpawnAtCores = true
			rules.waveTeam:core().commandPos = Vec2.new(100.5, 60.25)
			check(spawner, w.command, `{w.name}, a command position`)
			for j, op in w.overlayOps do
				pathworlds.apply(op.op)
				check(spawner, op.result, `{w.name}, overlay {j}`)
			end
			assert.truthy(i > 0)
		end
	end,

	["a wave asks each group for Java's units, in its order"] = function()
		for _, w in worlds do
			local spawner = load(w)
			-- The shockwaves are small here, as Java's were: they would destroy the player's core.
			local shocks = 0
			spawner.doShockwave = function(...: any)
				shocks += 1
				WaveSpawner.doShockwave(...)
			end
			local state = Vars.state
			state.rules.attackMode = true
			state.rules.dropZoneRadius = 4
			for _, want in w.waves do
				local out: { any } = {}
				state.rules.spawns = groups(w, out)
				state.wave = want.wave
				if want.difficulty ~= nil then
					local difficulty = (Difficulty :: any)[want.difficulty]
					state.rules.sector = { planet = { campaignRules = { difficulty = difficulty } } } :: any
				end
				Mathf.rand:setSeed(want.wave)
				shocks = 0
				spawner:spawnEnemies()
				state.rules.sector = nil
				Time.clear()
				local at = `{w.name}, wave {want.wave}, {want.difficulty}`
				assert.equal(#out, #want.units, `{at}: count`)
				for i, unit in want.units do
					assert.equal(out[i], unit, `{at}: unit {i}`)
				end
				assert.equal(shocks, #w.spawns, `{at}: shockwaves, at the spawns alone`)
			end
		end
	end,

	["is spawning for 121 ticks, and not on a client"] = function()
		local spawner = load(worlds[1])
		spawner.doShockwave = function() end
		local delta = Time.delta
		Time.clear()
		assert.equal(spawner:isSpawning(), false)
		spawner:spawnEnemies()
		assert.equal(spawner:isSpawning(), true)
		local client = true
		Vars.net = {
			client = function(): boolean
				return client
			end,
		}
		assert.equal(spawner:isSpawning(), false, "a client")
		client = false
		assert.equal(spawner:isSpawning(), true, "a server")
		local ticks = 0
		Time.delta = 1
		while spawner:isSpawning() do
			Time.update()
			ticks += 1
			assert.truthy(ticks < 200)
		end
		Time.delta = delta
		assert.equal(ticks, 121)
		spawner:spawnEnemies()
		spawner:reset()
		assert.equal(spawner:isSpawning(), false, "reset")
		assert.equal(spawner:countSpawns(), 2)
		Time.clear()
	end,

	["ground units look for room by a core in 30 steps toward the players' core"] = function()
		local size = 90
		local spawner = load({
			w = size,
			h = size,
			floors = { "stone" },
			floor = table.create(size * size, 0),
			wall = table.create(size * size, 0),
			wallBlock = "stone-wall",
			spawns = {},
			builds = { { "core-shard", 5, 45, 1 }, { "core-shard", 80, 45, 2 } },
		})
		local rules = Vars.state.rules
		rules.attackMode, rules.wavesSpawnAtCores = true, true
		local core = rules.waveTeam:core()
		-- As if everything within so many tiles of the core were a wall.
		local around = 0
		(Vars.world :: any).solid = function(_self: any, x: number, y: number): boolean
			return math.sqrt((x - 80) ^ 2 + (y - 45) ^ 2) < around
		end
		-- How many times the way was made longer, or -1.
		local function steps(): number
			local found = -1
			spawner:eachGroundSpawn(-1, function(x: number, y: number)
				assert.equal(y, core.y)
				found = (core.x - x - (16 + 12 * Mathf.sqrt2)) / 8.8
			end)
			return found
		end
		local most, ended = 0, false
		for tiles = 0, 60 do
			around = tiles
			local found = steps()
			if found < 0 and tiles > 0 then
				ended = true
			else
				assert.equal(ended, false)
				assert.truthy(math.abs(found - math.round(found)) < 0.001, `{found} steps`)
				most = math.max(most, math.round(found))
			end
		end
		assert.equal(ended, true)
		assert.equal(most, 29, "the first of the 30 is the place itself")
	end,

	["a player is near a spawn inside its drop zone, unless they're of the wave team"] = function()
		local spawner = load(worlds[1])
		local dead = false
		local player: any = {
			team = Team.get(1),
			x = 33 * 8 - 299,
			y = 25 * 8,
			dead = function(): boolean
				return dead
			end,
		}
		(Vars :: any).player = player
		Vars.state.rules.attackMode = true
		assert.equal(spawner:playerNear(), true)
		player.x -= 1
		spawner:getSpawns():remove(Vars.world:tile(4, 27))
		assert.equal(spawner:playerNear(), false, "300 units away")
		player.x += 1
		assert.equal(spawner:playerNear(), true)
		dead = true
		assert.equal(spawner:playerNear(), false, "dead")
		dead = false
		player.team = Vars.state.rules.waveTeam
		assert.equal(spawner:playerNear(), false, "the wave team's")
		player.team = Team.get(1)
		Vars.state.rules.waves = false
		assert.equal(spawner:playerNear(), false, "no waves");
		(Vars :: any).player = nil
	end,

	["a spawned unit can't move or be hurt at first"] = function()
		local spawner = load(worlds[1])
		local log: { any } = {}
		local unit: any = {
			x = 10,
			y = 20,
			rotation = 30,
			type = "dagger",
			apply = function(_self: any, effect: any, duration: number)
				table.insert(log, { effect.name, duration } :: { any })
			end,
			unloaded = function()
				table.insert(log, "unloaded")
			end,
		}
		Events.on(EventType.UnitSpawnEvent, function(e: any)
			assert.equal(e.unit, unit)
			table.insert(log, "event")
		end)
		local spawn, unitSpawn = Fx.spawn, Fx.unitSpawn
		local function effect(name: string): any
			return {
				at = function(_self: any, ...: any)
					table.insert(log, { name, ... } :: { any })
				end,
			}
		end
		Fx.spawn, Fx.unitSpawn = effect("spawn"), effect("unitSpawn")
		local delta = Time.delta
		Time.clear()
		local ok, err = pcall(function()
			local group: any = SpawnGroup.new(Vars.content:unit("dagger"))
			local args: { any }
			group.createUnitAt = function(_self: any, ...: any)
				args = { ... }
				(select(6, ...) :: any)(unit)
			end
			Vars.state.wave = 5
			spawner:spawnUnit(group, 160, 0)
			assert.equal({ args[1], args[2], args[3], args[4], args[5] } :: { any }, { Team.get(2), 160, 0, 90, 4 })
			local before =
				{ { "unmoving", 30 }, { "invincible", 60 }, "unloaded", "event", { "unitSpawn", 10, 20, 30, "dagger" } }
			assert.equal(log, before :: any)
			Time.delta = 29.5
			Time.update()
			assert.equal(log, before :: any, "not before 30 ticks")
			Time.delta = 0.5
			Time.update()
			table.insert(before :: any, { "spawn", 10, 20 })
			assert.equal(log, before :: any)
		end)
		Time.delta = delta
		Fx.spawn, Fx.unitSpawn = spawn, unitSpawn
		if not ok then
			error(err, 0)
		end
	end,

	["a loaded world has a prebuild AI's plans in Java's order, if its team has a core"] = function()
		local planned = {
			"router",
			"duo",
			"conveyor",
			"mechanical-drill",
			"core-shard",
			"silicon-smelter",
			"conveyor",
			"combustion-generator",
			"power-node",
			"ground-factory",
			"copper-wall",
			"pneumatic-drill",
			"salvo",
			"mender",
			"duo",
			"container",
		}
		local sorted = 0
		for _, w in worlds do
			load(w)
			local teams = { Team.sharded, Team.crux, Team.green }
			for _, team in teams do
				Vars.state.rules.teams:get(team).prebuildAi = true
				local plans = Vars.state.teams:get(team).plans
				for at, name in planned do
					plans:addLast({ x = at - 1, y = 3, rotation = 0, block = Vars.content:block(name), removed = false })
				end
			end
			Events.fire(EventType.WorldLoadEvent.new())
			for i, team in teams do
				local order = {}
				for _, plan in Vars.state.teams:get(team).plans do
					table.insert(order, plan.x)
				end
				assert.equal(order, w.plans[i], `{w.name}, team {team.id}`)
				if order[1] ~= 0 then
					sorted += 1
				end
			end
		end
		assert.truthy(sorted > 0)

		-- A team that has a core but no such AI keeps its plans as they are.
		load(worlds[1])
		local plans = Vars.state.teams:get(Team.crux).plans
		for at, name in planned do
			plans:addLast({ x = at - 1, y = 3, rotation = 0, block = Vars.content:block(name), removed = false })
		end
		assert.equal(Vars.state.teams:get(Team.crux):hasCore(), true)
		Events.fire(EventType.WorldLoadEvent.new())
		for at = 0, plans.size - 1 do
			assert.equal(plans:get(at).x, at)
		end
	end,

	["a shockwave leaves the buildings Java's leaves"] = function()
		local shockwave = Fx.spawnShockwave
		local shown: any
		Fx.spawnShockwave = {
			at = function(_self: any, ...: any)
				shown = { ... }
			end,
		}
		local ok, err = pcall(function()
			for _, w in worlds do
				local spawner = load(w)
				for _, op in w.overlayOps do
					pathworlds.apply(op.op)
				end
				for _, shock in w.shocks do
					Vars.state.rules.dropZoneRadius = shock.radius
					spawner:doShockwave(100.5, 90.25)
					assert.equal(shown, { 100.5, 90.25, shock.radius })
					local left = {}
					for _, tile in Vars.world.tiles do
						if tile.build ~= nil and tile:isCenter() then
							table.insert(left, { tile.x, tile.y, tile:team().id, tile.build.health })
						end
					end
					assert.equal(left, shock.left, `{w.name}, {shock.radius}`)
				end
			end
		end)
		Fx.spawnShockwave = shockwave
		if not ok then
			error(err, 0)
		end
	end,
})
