--!strict
-- Rodustry: original file (GPL-3.0).
-- Whole games that somebody watches: they are the same to the bit with them and without, whatever a changed client of theirs
-- sends, in every mode, and a client that watches has the server's game.
local Api = require("../../src/api") :: any
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local Groups: any = require("../../src/core/gen/Groups")
local Rand = require("../../src/core/arc/math/Rand")
local Team: any = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local gameclient = require("../gameclient")
local hostcampaign = require("../hostcampaign")
local hostile = require("../hostile")
local keep = require("../keep")
local watching = require("../watching")

local closing = watching.closing
local make = watching.make
local create = watching.create
local confirm = watching.confirm
local play = watching.play
local watch = watching.watch
local entity = watching.entity
local got = watching.got
local toSnapshot = watching.toSnapshot

-- Plays a game twice, once with two who watch: one follows a player, the other sees everything. After each part of it both have
-- the same hash.
local function same(options: () -> any, parts: { (world: any) -> () }, watchers: ((world: any) -> ())?)
	local hashes: { { string } } = {}
	for run = 1, 2 do
		closing(function()
			local world = make(options())
			hashes[run] = {}
			if run == 2 then
				watch(world, "w", { player = "a" })
				watch(world, "all", { everything = true, canPlay = true })
			end
			for _, part in parts do
				part(world)
				if run == 2 and watchers ~= nil then
					watchers(world)
				end
				table.insert(hashes[run], world:hash())
			end
		end)()
	end
	assert.equal(hashes[2], hashes[1])
	assert.truthy(hashes[1][1] ~= hashes[1][#parts])
end

return keep({ Core, Vars, FileSystem }, {
	["a game that is watched is the same to the bit, whatever those who watch send"] = function()
		-- Fog is on in the second.
		for _, seed in { 2, 6 } do
			local rand, places = Rand.new(seed), nil :: any
			local taken: { [string]: boolean } = {}
			same(function()
				return hostile.options(seed)
			end, {
				function(world)
					places = hostile.fill(Rand.new(seed))
					world:step(30)
				end,
				function(world)
					play(world, "a", "sharded")
					play(world, "b", "crux")
					world:step(60)
				end,
				function(world)
					world:apply("a", {
						type = "clientSnapshot",
						x = 200,
						y = 90,
						plans = {
							{ x = 14, y = 5, block = "duo" },
						},
					})
					world:step(90)
				end,
				function(world)
					world:leave("a")
					world:step(40)
				end,
			}, function(world)
				-- The world comes again once the one they watch is there.
				world:apply("w", { type = "connectConfirm" })
				local source = hostile.new(rand, places)
				for i = 1, 500 do
					local id = if i % 2 == 0 then "w" else "all"
					local name = hostile.INTENTS[i % #hostile.INTENTS + 1]
					local intent = source:intent(entity("a"), name)
					local ok, why = world:apply(id, if i % 7 == 0 then source:spoil(intent) else intent)
					if ok then
						taken[name] = true
					elseif
						not taken[name]
						and i % 7 ~= 0
						and name ~= "requestBlockSnapshot"
						and name ~= "clientSnapshot"
					then
						assert.equal(why, "one who watches has no part in the game", name)
					end
				end
			end)
			taken.requestBlockSnapshot = nil
			assert.equal(taken, { clientSnapshot = true })
		end
	end,

	["a client that watches has the server's game, whom it follows, and no part in either's players"] = function()
		local moments: { any } = {}
		local follows, me, x
		closing(function()
			local world = create({ waveSpacing = 200, waves = true, waveTimer = true, fog = true })
			play(world, "a")
			world:join({ id = "w", name = "Wim", watches = { player = "a" }, client = true, deltas = true })
			table.insert(moments, { sent = world:packets("w") })
			confirm(world, "w")
			local reader = Api.packetReader()
			for i = 1, 5 do
				Team.sharded:core().items:add(Vars.content:item("copper"), i * 7)
				toSnapshot(world)
				table.insert(moments, { sent = world:packets("w"), game = gameclient.seen() })
			end
			follows, x = entity("a").id, entity("a").unit.x
			me = Vars.net:getConnections()[2].player.id
			assert.truthy(reader ~= nil)
		end)()
		local reader = Api.packetReader()
		gameclient.play(moments, function(loads, confirmed)
			assert.equal({ loads, confirmed }, { 1, 1 })
			assert.equal(
				{ Vars.player.id, Vars.player.team, Vars.player:dead() },
				{ me, Team.sharded, true } :: { any }
			)
			assert.equal(Groups.player:size(), 2)
			local other = Groups.player:getByID(follows)
			assert.equal(
				{ other.name, other:dead(), math.abs(other.unit.x - x) < 1 },
				{ "a's name", false, true } :: { any }
			)
		end, function(data)
			return reader:read(data)
		end)
	end,

	["who sees everything has a game without fog, also once the rules are sent again"] = function()
		local moments: { any } = {}
		closing(function()
			local world = create({ fog = true })
			play(world, "a")
			world:join({ id = "w", name = "Wim", watches = { everything = true }, client = true, deltas = true })
			table.insert(moments, { sent = world:packets("w") })
			confirm(world, "w")
			Vars.content:unit("dagger"):spawn(Team.crux, 106 * 8, 86 * 8)
			toSnapshot(world);
			(require("../../src/core/gen/Call") :: any).setRules(Vars.state.rules)
			table.insert(moments, { sent = world:packets("w"), game = gameclient.seen() })
			assert.equal(Vars.state.rules.fog, true)
		end)()
		local reader = Api.packetReader()
		gameclient.play(moments, function(loads)
			assert.equal(loads, 1)
			assert.equal(Vars.state.rules.fog, false)
			local count = 0
			for _, unit in Groups.unit do
				count += if unit.team == Team.crux then 1 else 0
			end
			assert.equal(count, 1)
		end, function(data)
			return reader:read(data)
		end)
	end,

	["a pvp world waits for players, and none who watch"] = closing(function()
		local world = create({ pvp = true })
		play(world, "a", "sharded")
		watch(world, "w", { player = "a" })
		watch(world, "x", { everything = true })
		world:step(5)
		assert.equal(world:status().paused, true)
		-- They are sent what goes on all the same.
		world:packets("w")
		toSnapshot(world)
		assert.truthy(got(world, "w").calls.stateSnapshot > 0)
		play(world, "b", "crux")
		world:step(5)
		assert.equal(world:status().paused, false)
	end),

	["in hexPvp they hold no hex, and go along from round to round"] = function()
		local options = function()
			return { mode = "hexPvp", config = { rings = 1 }, seed = 3 }
		end
		same(options, {
			function(world)
				play(world, "a")
				world:step(60)
			end,
			function(world)
				play(world, "b")
				world:step(60)
			end,
			function(world)
				world:startRound()
				world:apply("a", { type = "connectConfirm" })
				world:apply("b", { type = "connectConfirm" })
				world:step(90)
			end,
		}, function(world)
			world:apply("w", { type = "connectConfirm" })
			world:apply("all", { type = "connectConfirm" })
			world:step(0)
		end)
		closing(function()
			local world = make(options())
			play(world, "a")
			play(world, "b")
			watch(world, "w", { player = "b" })
			watch(world, "still loading", {})
			world:step(5)
			got(world, "w")
			world:startRound()
			local w = got(world, "w")
			assert.equal({ w.begins, w.worlds }, { 1, 1 })
			assert.equal(
				{ world:apply("w", { type = "watch", step = 1 }) },
				{ false, "the player's client is still loading the world" } :: { any }
			)
			confirm(world, "w")
			world:step(5)
			w = got(world, "w")
			assert.equal(world:watchers()[1].watches, "b")
			local team = world:players()
			assert.equal(#team, 0, "the players still load")
			confirm(world, "a")
			confirm(world, "b")
			world:step(5)
			assert.equal(world:watchers()[1].team, world:players()[2].team)
			local held = 0
			for _, hex in world:hexes() do
				held += if hex.team ~= world:hexes()[1].team then 1 else 0
			end
			assert.truthy(held <= 6)

			-- Who is out is still the one they watch, also in the next round.
			local victim = entity("b")
			local core = victim.team:core()
			core.iframes = 0
			core:damageTeam(entity("a").team, core.health + 1)
			world:step(5)
			assert.equal({ world:watchers()[1].watches, world:watchers()[1].team }, { "b", "derelict" })
			world:startRound()
			for _, id in { "a", "b", "w" } do
				confirm(world, id)
			end
			world:step(5)
			assert.equal({ world:watchers()[1].watches, world:watchers()[1].team }, { "b", entity("b").team.name })
			for _, event in world:events() do
				for _, player in event.players or {} :: { string } do
					assert.truthy(player == "a" or player == "b", player)
				end
			end
		end)()
	end,

	["in towerDefense they are no part of the round, and stay for the next"] = closing(function()
		local world = make({
			mode = "towerDefense",
			config = { firstWave = 1000000, core = "core-shard" },
			maps = {
				{
					name = "Field",
					width = 40,
					height = 30,
					floor = "stone",
					path = { { 5, 5 }, { 20, 5 } },
					patches = {},
				},
			},
		})
		play(world, "a")
		watch(world, "w", { player = "a" })
		world:step(5)
		assert.equal(world:watchers()[1].watches, "a")
		assert.equal(
			{ world:apply("w", { type = "breakVote", tile = { x = 3, y = 3 } }) },
			{ false, "one who watches has no part in the game" } :: { any }
		)
		-- The round ends as the core falls: nobody plays until the next.
		local core = entity("a").team:core()
		core:kill()
		world:step(5)
		assert.equal(world:status().round.running, false)
		local team = world:watchers()[1].team
		world:startRound()
		confirm(world, "a")
		confirm(world, "w")
		world:step(5)
		assert.equal({ world:watchers()[1].watches, world:watchers()[1].team }, { "a", team })
	end),

	["in a campaign they go along to the next sector, and none of it is told to them"] = hostcampaign.closing(
		function()
			local world, ask = hostcampaign.twoBases()
			watch(world, "w", { player = "a" })
			watch(world, "x", { everything = true })
			assert.equal(
				{ pcall(world.join, world, { id = "o", name = "O", owner = true, watches = {} }) },
				{ false, "World: one who watches has no team, and is no admin and no owner" } :: { any }
			)
			world:step(5)
			assert.equal(got(world, "w").calls.clientBinaryPacketReliable, nil)
			assert.equal(
				{ world:apply("w", { type = "research", content = "conveyor" }) },
				{ false, "one who watches has no part in the game" } :: { any }
			)
			assert.equal(ask({ type = "playSector", sector = "groundZero" }), { true })
			local w = got(world, "w")
			assert.equal({ w.begins, w.worlds }, { 1, 1 })
			confirm(world, "w")
			confirm(world, "x")
			toSnapshot(world)
			assert.equal(world:watchers()[1].watches, "a")
			assert.truthy(got(world, "w").calls.stateSnapshot > 0)
		end
	),
})
