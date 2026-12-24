--!strict
-- Rodustry: original file (GPL-3.0).
-- What the API's worlds tell of the blocks and units that players make (src/api/Built).

local Api = require("../../src/api")
local assert = require("../assert")
local Call: any = require("../../src/core/gen/Call")
local Core = require("../../src/core/arc/Core")
local Events: any = require("../../src/core/arc/Events")
local EventType: any = require("../../src/core/game/EventType")
local FileSystem = require("../../src/core/java/FileSystem") :: any
local Groups: any = require("../../src/core/gen/Groups")
local hostcampaign = require("../hostcampaign")
local keep = require("../keep")
local Vars: any = require("../../src/core/Vars")

local open: { any } = {}

local function create(options: { [string]: any }): any
	local blocks = { { block = "core-shard", x = 20, y = 20 } }
	for _, block in options.blocks or {} do
		table.insert(blocks, block)
	end
	local world = Api.createWorld({
		map = { width = 60, height = 60, blocks = blocks },
		mode = options.mode,
		rules = options.rules or { infiniteResources = true, waves = false },
		seed = 1,
	})
	table.insert(open, world)
	return world
end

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

local function join(world: any, id: string, name: string, team: string?)
	assert.equal({ world:join({ id = id, name = name, team = team }) }, { true })
	world:step(1)
end

-- What came of these types, without what else did.
local function heard(world: any): { any }
	local out = {}
	for _, event in world:events() do
		if event.type == "blocksBuilt" or event.type == "unitBuilt" then
			table.insert(out, event)
		end
	end
	return out
end

local function build(world: any, id: string, plans: { any })
	assert.equal({ world:apply(id, { type = "clientSnapshot", plans = plans, building = true }) }, { true })
end

local function takes(world: any, id: string, intent: any)
	assert.equal({ world:apply(id, intent) }, { true })
end

return keep({ Core, Vars, FileSystem }, {
	["the blocks that a player finishes are told together, once a second"] = closing(function()
		local world = create({})
		join(world, "a", "Ana")
		join(world, "b", "Bo")
		assert.equal(heard(world), {})
		local plans = {}
		for x = 12, 19 do
			table.insert(plans, { x = x, y = 25, block = "conveyor", rotation = 0 })
			table.insert(plans, { x = x, y = 27, block = "copper-wall", rotation = 0 })
		end
		local events: { any } = {}
		local function step(ticks: number)
			for _ = 1, ticks do
				world:step(1)
				for _, event in heard(world) do
					assert.truthy(table.isfrozen(event) and table.isfrozen(event.blocks))
					table.insert(events, event)
				end
			end
		end
		build(world, "a", plans)
		build(world, "b", { { x = 25, y = 25, block = "router", rotation = 0 } })
		step(400)
		local total = {}
		local last: { [string]: number } = {}
		for _, event in events do
			assert.equal({ event.type, event.team }, { "blocksBuilt", "sharded" })
			assert.truthy(event.tick - (last[event.player] or -60) >= 60)
			last[event.player] = event.tick
			local of = total[event.player] or {}
			total[event.player] = of
			for block, count in event.blocks do
				of[block] = (of[block] or 0) + count
			end
		end
		assert.equal(total, { a = { conveyor = 8, ["copper-wall"] = 8 }, b = { router = 1 } } :: any)
		assert.truthy(#events < 8, `{#events} events`)

		-- Nobody's: a block taken down, and one that the game sets.
		table.clear(events)
		build(world, "a", { { x = 12, y = 25, breaking = true } })
		Call.constructFinish(
			Vars.world:tile(30, 30),
			Vars.content:block("router"),
			nil,
			0,
			Vars.state.rules.defaultTeam,
			nil
		)
		step(120)
		assert.equal(Vars.world:build(12, 25), nil)
		assert.truthy(Vars.world:build(30, 30) ~= nil)
		assert.equal(events, {})
	end),

	["a player without a connection, as in a client's own game, is nobody here"] = closing(function()
		local world = create({})
		join(world, "a", "Ana")
		local player = Groups.player:first()
		local con, unit = player.con, player.unit
		assert.truthy(unit:isPlayer())
		player.con = nil
		local tile, router = Vars.world:tile(30, 30), Vars.content:block("router")
		Call.constructFinish(tile, router, unit, 0, Vars.state.rules.defaultTeam, nil)
		Events.fire(EventType.PlayerLeave.new(player))
		player.con = con
		world:step(120)
		assert.truthy(Vars.world:build(30, 30) ~= nil)
		assert.equal(heard(world), {})
	end),

	["what a player finished comes before they are gone"] = closing(function()
		local world = create({})
		join(world, "a", "Ana")
		build(world, "a", { { x = 25, y = 25, block = "conveyor", rotation = 0 } })
		for _ = 1, 200 do
			world:step(1)
			local tile = Vars.world:build(25, 25)
			if tile ~= nil and tile.block.name == "conveyor" then
				break
			end
		end
		assert.equal(heard(world), {})
		world:leave("a")
		local events = world:events()
		assert.equal({ events[1].type, events[2].type, #events }, { "blocksBuilt", "left", 2 } :: { any })
		assert.equal(events[1].blocks, { conveyor = 1 })
	end),

	["a unit that a factory makes is told, with whose factory it is"] = closing(function()
		local world = create({
			blocks = {
				{ block = "core-shard", x = 50, y = 50, team = "crux" },
				{ block = "ground-factory", x = 40, y = 50, team = "crux" },
				{ block = "ground-factory", x = 10, y = 40 },
				{ block = "power-source", x = 38, y = 50, team = "crux" },
				{ block = "power-source", x = 8, y = 40 },
			},
			rules = { infiniteResources = true, waves = false, unitBuildSpeedMultiplier = 40 },
		})
		join(world, "a", "Ana")
		join(world, "b", "Bo")
		-- With all the items that it needs.
		local function feed(x: number, y: number)
			local factory = Vars.world:build(x, y)
			for _, item in Vars.content:items() do
				factory.items:set(item, 60)
			end
		end
		-- Bo says what the one makes that stands there, and nobody touched the enemy's.
		takes(world, "b", { type = "tileConfig", build = { x = 10, y = 40 }, value = { unit = "dagger" } })
		Vars.world:build(40, 50):configureAny(Vars.content:unit("dagger"))
		feed(10, 40)
		feed(40, 50)
		local events: { any } = {}
		for _ = 1, 1200 do
			world:step(1)
			for _, event in heard(world) do
				table.insert(events, event)
			end
			if #events > 0 and Groups.unit:size() >= 4 then
				break
			end
		end
		local enemies = Groups.unit:count(function(unit: any): boolean
			return unit.team.name == "crux"
		end)
		assert.equal(enemies, 1)
		assert.equal(#events, 1)
		local event = events[1]
		local unit = Groups.unit:getByID(event.unit)
		assert.equal({ unit.type.name, unit.team.name }, { "dagger", "sharded" })
		assert.equal(
			event,
			{
				type = "unitBuilt",
				tick = event.tick,
				unit = event.unit,
				unitType = "dagger",
				block = "ground-factory",
				team = "sharded",
				player = "b",
			} :: any
		)

		-- Bo is gone: there is nobody to name.
		world:leave("b")
		world:events()
		feed(10, 40)
		events = {}
		for _ = 1, 1200 do
			world:step(1)
			events = heard(world)
			if #events > 0 then
				break
			end
		end
		assert.equal({ events[1].type, events[1].player }, { "unitBuilt" })
	end),

	["a better core gives its players another unit, which is told once"] = closing(function()
		local world = create({})
		join(world, "a", "Ana")
		join(world, "b", "Bo")
		local function respawn(id: string)
			takes(world, id, { type = "unitClear" })
			world:step(120)
		end
		respawn("a")
		assert.equal(heard(world), {})
		build(world, "a", { { x = 20, y = 20, block = "core-foundation", rotation = 0 } })
		world:step(120)
		assert.equal(Vars.world:build(20, 20).block.name, "core-foundation")
		local events = heard(world)
		assert.equal({ events[1].type, events[1].player }, { "blocksBuilt", "a" })
		assert.equal(events[1].blocks, { ["core-foundation"] = 1 })
		respawn("a")
		respawn("a")
		for _, event in heard(world) do
			table.insert(events, event)
		end
		assert.equal(#events, 2)
		assert.equal(
			events[2],
			{
				type = "unitBuilt",
				tick = events[2].tick,
				unit = events[2].unit,
				unitType = "beta",
				block = "core-foundation",
				team = "sharded",
				player = "a",
			} :: any
		)
		-- Who comes later comes with it.
		join(world, "c", "Cy")
		world:step(120)
		assert.equal(heard(world), {})
	end),

	["a sector that was captured says so when it is lost too"] = hostcampaign.closing(function()
		local world = hostcampaign.create()
		world:join({ id = "a", name = "Ana", owner = true })
		world:step(2)
		local function now(): { boolean }
			local sector = world:campaign().sector
			return { sector.captured, sector.everCaptured }
		end
		assert.equal(now(), { false, false })
		Call.sectorCapture()
		world:step(2)
		assert.equal(now(), { true, true })
		-- An invasion.
		Vars.state.rules.waves = true
		Vars.state.rules.sector.info.waves = true
		assert.equal(now(), { false, true })
	end),
})
