--!strict
-- Rodustry: original file (GPL-3.0).
-- The API's worlds: made from plain options, stepped, asked and closed, and the same for the same seed.

local Api = require("../../src/api")
local Blocks = require("../../src/core/content/Blocks")
local Bullets = require("../../src/core/content/Bullets")
local Core = require("../../src/core/arc/Core")
local Host = require("../../src/api/Host")
local Team = require("../../src/core/game/Team")
local UnitTypes = require("../../src/core/content/UnitTypes")
local Vars = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")

local open: { Api.World } = {}

local function create(options: any): Api.World
	local world = Api.createWorld(options)
	table.insert(open, world)
	return world
end

-- Closes a test's worlds however it ends.
local function closing(fn: () -> ()): () -> ()
	return function()
		local ok, err = pcall(fn :: any)
		for _, world in open do
			world:close()
		end
		table.clear(open)
		if not ok then
			error(err, 0)
		end
	end
end

local function map(blocks: { any }?): any
	return { width = 50, height = 50, blocks = blocks or { { block = "core-shard", x = 10, y = 10 } } }
end

-- Two cores, a drill that fills a turret by conveyor, and waves that come soon.
local function battle(seed: number?): any
	return {
		map = {
			width = 50,
			height = 50,
			ground = {
				{ x = 20, y = 20, x2 = 21, y2 = 21, overlay = "ore-copper" },
				{ x = 45, y = 5, overlay = "spawn" },
			},
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "mechanical-drill", x = 20, y = 20 },
				{ block = "conveyor", x = 22, y = 20 },
				{ block = "duo", x = 23, y = 20 },
			},
		},
		rules = { waveSpacing = 200, initialWaveSpacing = 30 },
		seed = seed,
	}
end

local function deepFrozen(value: any, path: string)
	if type(value) == "table" then
		assert.truthy(table.isfrozen(value), path)
		for key, inner in value do
			deepFrozen(inner, `{path}.{key}`)
		end
	end
end

local function refuses(change: { [string]: any }, message: string)
	local options: any = { map = map() }
	for key, value in change do
		options[key] = value
	end
	assert.errors(function()
		create(options)
	end, message)
	-- What it had begun is gone.
	assert.equal(Host.current(), nil)
end

return keep({ Core, Vars }, {
	["a world is made from plain options, and told of in plain frozen ones"] = closing(function()
		local world = create({
			map = map({
				{ block = "core-shard", x = 10, y = 12 },
				{ block = "core-foundation", x = 40, y = 40, team = "crux" },
				{ block = "conveyor", x = 20, y = 21, rotation = 3 },
			}),
			mode = "attack",
			rules = { loadout = { lead = 70, copper = 30 }, waveSpacing = 500, waveTeam = "crux" },
		})
		assert.equal(world:status(), {
			tick = 0,
			wave = 1,
			waveCountdown = 1000,
			enemies = 0,
			gameOver = false,
			paused = false,
			units = 0,
			buildings = 3,
			teams = { "sharded", "crux" },
		})
		assert.equal(world:events(), {})
		deepFrozen(world:status(), "status")
		deepFrozen(world:events(), "events")

		local core = Team.sharded:core()
		assert.equal({ core.tile.x, core.tile.y }, { 10, 12 })
		assert.equal(core.items:get(Vars.content:item("copper")), 30)
		assert.equal(core.items:get(Vars.content:item("lead")), 70)
		assert.equal(Vars.world:build(20, 21).rotation, 3)
		assert.equal(Vars.world:tile(0, 0):floor(), Blocks.stone)
		assert.truthy(Vars.state.rules.attackMode)

		world:step()
		assert.equal(world:status().tick, 1)
		world:step(9)
		assert.equal(world:status().tick, 10)
	end),

	["the handle gives nothing of the port away, and can't be changed"] = closing(function()
		local world = create({ map = map() })
		assert.truthy(table.isfrozen(world))
		assert.equal(next(world :: any), nil)
		assert.truthy(table.isfrozen(getmetatable(world :: any)))
	end),

	["the same seed gives the same game, whatever ran before it"] = closing(function()
		local function run(seed: number?): { any }
			local world = create(battle(seed))
			local out: { any } = { world:hash() }
			for _ = 1, 4 do
				world:step(150)
				table.insert(out, world:hash())
			end
			table.insert(out, world:events())
			assert.truthy(world:status().units > 0, "a wave came")
			world:close()
			return out
		end
		local first = run(7)
		-- Another game between, which ends in the middle of a second.
		local other = create({ map = map(), mode = "sandbox", seed = 3 })
		other:step(37)
		other:close()
		assert.equal(run(7), first)
		assert.truthy(run(8)[5] ~= first[5], "another seed")
		-- 1 when it isn't said
		assert.equal(run(nil), run(1))
	end),

	["the hash sees what changes: items, health, ground, units, bullets"] = closing(function()
		local world = create({ map = map() })
		local last = world:hash()
		assert.equal(world:hash(), last)
		local function changed(what: string)
			local now = world:hash()
			assert.truthy(now ~= last, what)
			last = now
		end
		local core = Team.sharded:core()
		core.items:add(Vars.content:item("sand"), 1)
		changed("an item")
		core.health -= 1
		changed("a health")
		Vars.world:tile(3, 3):setFloor(Blocks.grass)
		changed("a floor")
		Vars.world:tile(3, 3):setBlock(Blocks.stoneWall)
		changed("a wall")
		local unit = UnitTypes.dagger:spawn(Team.sharded, 100, 100)
		changed("a unit")
		unit.x += 1
		changed("where a unit is")
		Vars.state.wavetime -= 1
		changed("the next wave")
		local bullet = Bullets.placeholder:create(nil, Team.sharded, 50, 50, 0)
		changed("a bullet")
		bullet.vel.x += 1
		changed("how a bullet flies")
	end),

	["waves, a team that is out, and the round's result are told once, in order"] = closing(function()
		local world = create({
			map = map({
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "core-shard", x = 40, y = 40, team = "crux" },
				{ block = "core-shard", x = 10, y = 40, team = "malis" },
				{ block = "core-shard", x = 40, y = 10, team = "green" },
			}),
			mode = "pvp",
			-- Nobody plays here, which it would wait for.
			rules = { pvpAutoPause = false },
		})
		world:step(5)
		assert.equal(world:events(), {})
		Team.crux:core():kill()
		world:step(3)
		local events: any = world:events()
		assert.equal(#events, 1)
		assert.equal({ events[1].type, events[1].team }, { "teamOut", "crux" })
		assert.truthy(events[1].tick >= 5 and events[1].tick <= 7)
		assert.equal(world:status().teams, { "sharded", "malis", "green" })

		-- Two at once share a place.
		Team.malis:core():kill()
		Team.green:core():kill()
		world:step(5)
		events = world:events()
		deepFrozen(events, "events")
		local types: { string } = {}
		for i, event in events do
			types[i] = event.type
		end
		assert.equal(types, { "teamOut", "teamOut", "roundOver" })
		assert.equal(events[3].winner, "sharded")
		assert.equal(events[3].placements, { { "sharded" }, { "malis", "green" }, { "crux" } })
		assert.truthy(world:status().gameOver)
		world:step(100)
		assert.equal(world:events(), {})
	end),

	["losing the last core to the waves ends the round, and its wave is told"] = closing(function()
		local world = create({ map = map(), rules = { waveSpacing = 20, initialWaveSpacing = 10 } })
		world:step(35)
		local events: any = world:events()
		assert.equal(#events, 2)
		assert.equal(
			{ events[1].type, events[1].wave, events[2].type, events[2].wave },
			{ "wave", 2, "wave", 3 } :: { any }
		)
		Team.sharded:core():kill()
		world:step(3)
		events = world:events()
		assert.equal(events[#events].type, "roundOver")
		assert.equal(events[#events].winner, "crux")
		assert.equal(events[#events].wave, 3)
		assert.equal(events[#events].placements, { { "crux" }, { "sharded" } })
	end),

	["a world allows the content of the planets it is told"] = closing(function()
		local function banned(planets: { string }?): { boolean }
			local world = create({ map = map(), planets = planets })
			local rules = Vars.state.rules
			local out = {
				rules:isBanned(Blocks.duo),
				rules:isBanned(Blocks.breach),
				rules:isBannedUnitType(UnitTypes.dagger),
				rules:isBannedUnitType(UnitTypes.stell),
				Blocks.duo:isPlaceable(),
				Blocks.breach:isPlaceable(),
			}
			world:close()
			return out
		end
		assert.equal(banned(nil), { false, false, false, false, true, true })
		assert.equal(banned({ "serpulo" }), { false, true, false, true, true, false })
		assert.equal(banned({ "erekir" }), { true, false, true, false, false, true })
		assert.equal(banned({ "serpulo", "erekir" }), { false, false, false, false, true, true })
	end),

	["one world at a time, and a closed one does nothing"] = closing(function()
		local world = create({ map = map() })
		assert.errors(function()
			create({ map = map() })
		end, "another host is in")
		-- The one that was there goes on.
		world:step(2)
		assert.equal(world:status().tick, 2)
		assert.equal(world:isClosed(), false)
		world:close()
		world:close()
		assert.equal(world:isClosed(), true)
		assert.equal(Host.current(), nil)
		for _, ask in { "step", "status", "events", "hash" } do
			assert.errors(function()
				(world :: any)[ask](world)
			end, "this world is closed")
		end
	end),

	["an option that can't be is refused, by name, and leaves no world"] = closing(function()
		refuses({ size = 3 }, 'the options has no "size"')
		refuses({ mode = "hex" }, 'no mode "hex"')
		refuses({ mode = "all" }, 'no mode "all"')
		refuses({ mode = "editor" }, 'no mode "editor"')
		refuses({ seed = 1.5 }, "the seed is a whole number from 0 to 4294967295, not 1.5")
		refuses({ planets = {} }, "planets names one planet or more")
		refuses({ planets = { "mars" } }, 'no planet "mars"')
		refuses({ rules = { waveSpacing = "soon" } }, "the rule waveSpacing is a number, not soon")
		refuses({ rules = { waveSpacing = 0 / 0 } }, "the rule waveSpacing is a number, not nan")
		refuses({ rules = { noSuchRule = 1 } }, 'no rule "noSuchRule"')
		refuses({ rules = { spawns = {} } }, 'no rule "spawns"')
		refuses({ rules = { copy = 1 } }, 'no rule "copy"')
		refuses({ rules = { defaultTeam = "purple" } }, 'no team "purple"')
		refuses({ rules = { loadout = { gold = 1 } } }, 'no item "gold"')
		refuses({ rules = { loadout = { copper = -1 } } }, "copper in loadout is a whole number from 0")

		local function badMap(change: { [string]: any }, message: string)
			local made = map()
			for key, value in change do
				made[key] = value
			end
			refuses({ map = made }, message)
		end
		badMap({ width = 0 }, "width is a whole number from 1 to 800, not 0")
		badMap({ height = 801 }, "height is a whole number from 1 to 800, not 801")
		badMap({ tiles = {} }, 'map has no "tiles"')
		badMap({ floor = "duo" }, "duo is no floor")
		badMap({ floor = "ore-copper" }, "ore-copper is no floor")
		badMap({ floor = "nothing" }, 'no floor "nothing"')
		badMap({ ground = { { x = 1, y = 1, overlay = "stone" } } }, "stone is no overlay")
		badMap({ ground = { { x = 5, y = 1, x2 = 4 } } }, "ground's x2 is a whole number from 5 to 49, not 4")
		local function badBlock(placed: any, message: string)
			badMap({ blocks = { placed } }, message)
		end
		badBlock({ block = "core", x = 5, y = 5 }, 'no block "core"')
		badBlock({ block = "stone", x = 5, y = 5 }, "stone is ground, not a block")
		badBlock({ block = "duo", x = 50, y = 5 }, "a block's x is a whole number from 0 to 49, not 50")
		badBlock({ block = "duo", x = 5, y = 5, rotation = 4 }, "a rotation is a whole number from 0 to 3, not 4")
		badBlock({ block = "duo", x = 5, y = 5, team = "none" }, 'no team "none"')
		badBlock({ block = "duo", x = 5, y = 5, tean = "crux" }, 'a block of the map has no "tean"')
		-- 3 by 3 around its origin, and 2 by 2 from it up and right.
		badBlock({ block = "core-shard", x = 0, y = 5 }, "core-shard at 0,5 sticks out of the map")
		badBlock({ block = "mechanical-drill", x = 49, y = 5 }, "mechanical-drill at 49,5 sticks out of the map")
		create({ map = map({ { block = "mechanical-drill", x = 48, y = 0 }, { block = "core-shard", x = 1, y = 1 } }) })
	end),
})
