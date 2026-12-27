--!strict
-- Rodustry: original file (GPL-3.0).
-- A world is written as a player joins, and packed for them bit by bit while the game goes on (World.packets, WorldJobs): what they get is
-- the world of when they joined, to the byte, and all that comes after it comes after it.
local Api = require("../../src/api")
local BuildingComp = require("../../src/core/entities/comp/BuildingComp") :: any
local ByteArrayOutputStream = require("../../src/core/java/ByteArrayOutputStream") :: any
local Core: any = require("../../src/core/arc/Core")
local DataOutputStream = require("../../src/core/java/DataOutputStream") :: any
local Groups: any = require("../../src/core/gen/Groups")
local Team: any = require("../../src/core/game/Team")
local Threads = require("../../src/core/arc/util/Threads")
local Vars: any = require("../../src/core/Vars")
local WorldJobs = require("../../src/net/WorldJobs")
local WorldPack = require("../../src/net/WorldPack")
local Writes = require("../../src/core/arc/util/io/Writes") :: any
local assert = require("../assert")
local keep = require("../keep")

local function always(): boolean
	return true
end

local function create(): any
	return Api.createWorld({
		map = {
			width = 60,
			height = 50,
			ground = { { x = 4, y = 4, x2 = 8, y2 = 8, overlay = "ore-copper" } },
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "core-shard", x = 50, y = 40, team = "crux" },
				{ block = "duo", x = 14, y = 10 },
				{ block = "router", x = 16, y = 10 },
			},
		},
		seed = 3,
	})
end

local reader = Api.packetReader()

local function join(world: any, id: string)
	assert.equal({ world:join({ id = id, name = id, client = true, deltas = true, names = reader.names }) }, { true })
end

-- Has the world differ from what it was, in its map and in its buildings.
local function change(world: any)
	Vars.world:tile(20, 20):setNet(Vars.content:block("router"), Team.sharded, 0)
	Vars.world:build(14, 10).health -= 1
	Vars.world:tile(30, 30):setOverlay(Vars.content:block("ore-lead"))
	world:step(3)
end

local function bytes(sent: { any }): { string }
	local out = {}
	for i, one in sent do
		assert.truthy(table.isfrozen(one))
		out[i] = `{one.reliable}{buffer.tostring(one.data)}`
	end
	return out
end

local function closing(fn: (world: any) -> ()): () -> ()
	return function()
		local world = create()
		local ok, err = (pcall :: any)(fn, world)
		world:close()
		if not ok then
			error(err, 0)
		end
	end
end

return keep({ Core, Vars }, {
	["the world that comes bit by bit is the one of when they joined, and the rest comes after it"] = function()
		local expected
		do
			local world = create()
			join(world, "a")
			expected = bytes(world:packets("a"))
			assert.equal(#expected, 1)
			change(world)
			for _, one in bytes(world:packets("a")) do
				table.insert(expected, one)
			end
			assert.truthy(#expected > 1)
			world:close()
		end
		closing(function(world)
			join(world, "a")
			local got, calls = {}, 0
			assert.equal(world:packets("a", always), {})
			change(world)
			while #got < #expected do
				local sent = world:packets("a", always)
				assert.truthy(table.isfrozen(sent))
				for _, one in bytes(sent) do
					table.insert(got, one)
				end
				calls += 1
				assert.truthy(calls < 10000)
			end
			-- It took several of them (the grids are kept from the world before), and nothing came before it.
			assert.truthy(calls > 5, `{calls}`)
			assert.truthy(got[1] == expected[1])
			-- The rest too, but for the number of a snapshot, which goes on from world to world.
			for i, one in expected do
				assert.equal(#got[i], #one, `{i} of {#expected}`)
			end
			assert.equal(world:packets("a", always), {})
		end)()
	end,

	["without `enough` all is there, also where it was begun"] = closing(function(world)
		join(world, "a")
		for _ = 1, 5 do
			assert.equal(world:packets("a", always), {})
		end
		change(world)
		local sent = world:packets("a")
		assert.truthy(#sent > 1)
		assert.truthy(WorldPack.is(sent[1].data))
		-- And with one that never has enough.
		join(world, "b")
		assert.equal(#world:packets("b", function(): boolean
			return false
		end), 1)
	end),

	["those who come together get theirs in turn"] = closing(function(world)
		join(world, "a")
		join(world, "b")
		-- b's waits for a's, whoever asks.
		local calls = 0
		local got
		repeat
			got = world:packets("b", always)
			calls += 1
		until #got > 0
		assert.equal(#got, 1)
		assert.truthy(calls > 5)
		local first = world:packets("a", always)
		assert.truthy(#first >= 1)
		assert.truthy(WorldPack.is(first[1].data))
		assert.truthy(WorldPack.is(got[1].data))
	end),

	["one who is out hears why, and gets no world"] = closing(function(world)
		join(world, "a")
		join(world, "b")
		assert.equal(world:packets("a", always), {})
		world:leave("a", "enough of you")
		local sent = world:packets("a", always)
		for _, one in sent do
			assert.equal(WorldPack.is(one.data), false)
		end
		assert.equal(Api.readPacket(sent[#sent].data).call, "kick")
		assert.equal(world:packets("a", always), {})
		-- The next one's comes all the same, and so does theirs once they are back.
		assert.equal(#world:packets("b"), 1)
		join(world, "a")
		assert.truthy(WorldPack.is(world:packets("a")[1].data))
	end),

	["what isn't a function is no `enough`"] = closing(function(world)
		join(world, "a")
		assert.errors(function()
			world:packets("a", 5)
		end, "enough is a function")
	end),

	["a world that can't be packed says why, and is in nobody's way"] = function()
		local jobs = WorldJobs.new()
		local bad = jobs:add(function(): buffer
			Threads.rest()
			error("no such grid", 0)
		end)
		local good = jobs:add(function(): buffer
			return buffer.fromstring("good")
		end)
		assert.equal(jobs:finish(good, always), false)
		assert.equal(jobs:finish(good, always), true)
		assert.errors(function()
			jobs:finish(bad)
		end, "no such grid")
		-- What rest() did before, it does again.
		local rested = 0
		Threads.setRest(function()
			rested += 1
		end)
		local third = jobs:add(function(): buffer
			Threads.rest()
			return buffer.create(1)
		end)
		assert.equal(jobs:finish(third), true)
		assert.equal(rested, 0)
		Threads.rest()
		assert.equal(rested, 1)
		Threads.setRest(nil)
		local dropped = jobs:add(function(): buffer
			return buffer.create(1)
		end)
		jobs:drop(dropped)
		assert.errors(function()
			jobs:finish(dropped)
		end, "it was dropped")
	end,

	["writeAllTo writes what writeAll does"] = closing(function(world)
		local blocks =
			{ "copper-wall", "conveyor", "battery", "conduit", "graphite-press", "door", "container", "power-node" }
		for i, name in blocks do
			Vars.world:tile(16 + i * 4, 20):setNet(Vars.content:block(name), Team.sharded, i % 4)
		end
		world:step(20)
		Vars.world:build(20, 20).health = 0 / 0
		Vars.world:build(24, 20):applyBoost(1.5, 100)
		Vars.world:build(32, 20):applySlowdown(0.5, 100)
		Vars.world:build(36, 20).efficiency = 0.3
		Vars.world:build(36, 20).optionalEfficiency = 7
		Vars.world:build(40, 20).enabled = false
		Vars.world:build(44, 20).items:add(Vars.content:item("lead"), 12)
		Vars.world:build(44, 20).items:add(Vars.content:item("blast-compound"), 70000)
		local held = Vars.world:build(32, 20)
		assert.truthy(held.liquids ~= nil and Vars.world:build(28, 20).power ~= nil, "a conduit and a battery")
		held.liquids:add(Vars.content:liquid("cryofluid"), 0.1)
		held.liquids:add(Vars.content:liquid("water"), 3)
		Vars.world:build(28, 20).power.status = 0 / 0
		Vars.world:build(28, 20).power.links:add(-5)
		Vars.world:build(28, 20).power.links:add(0x7fffffff)
		Vars.world:build(48, 20).lastDisabler = Vars.world:build(10, 10)
		local function both(build: any)
			local out, own = ByteArrayOutputStream.new(), ByteArrayOutputStream.new()
			local write = Writes.new(DataOutputStream.new(out))
			write:b(build:version())
			build:writeAll(write)
			BuildingComp.writeAllTo(build, Writes.new(DataOutputStream.new(own)), own)
			assert.equal(
				buffer.tostring(own:toByteArray()) == buffer.tostring(out:toByteArray()),
				true,
				build.block.name
			)
		end
		local seen = 0
		for _, fog in { false, true } do
			Vars.state.rules.fog = fog
			for _, tile in Vars.world.tiles do
				if tile.build ~= nil and tile:isCenter() then
					tile.build.visibleFlagsLo = 2
					both(tile.build)
					seen += 1
				end
			end
		end
		Vars.state.rules.fog = false
		assert.equal(seen, 2 * (#blocks + 4))
		assert.truthy(Groups.build:size() > 0)
	end),
})
