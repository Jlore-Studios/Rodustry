--!strict
-- Rodustry: original file (GPL-3.0).
-- Those who only watch a world: the game is the same to the bit with them and without, whatever a changed client of theirs
-- sends, they get what the team they watch does and no more, and whom they follow is whom docs/API.md says.
local Api = require("../../src/api") :: any
local CallData: any = require("../../src/core/gen/CallData")
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local Groups: any = require("../../src/core/gen/Groups")
local Rand = require("../../src/core/arc/math/Rand")
local Team: any = require("../../src/core/game/Team")
local Vars: any = require("../../src/core/Vars")
local WatchNews = require("../../src/net/WatchNews")
local assert = require("../assert")
local gameclient = require("../gameclient")
local hostcampaign = require("../hostcampaign")
local hostile = require("../hostile")
local keep = require("../keep")

local open: { any } = {}

local function closeAll()
	for _, world in open do
		world:close()
	end
	table.clear(open)
end

local function closing(fn: () -> ()): () -> ()
	return function()
		local ok, err = pcall(fn :: any)
		closeAll()
		if not ok then
			error(err, 0)
		end
	end
end

local function make(options: any): any
	local world = Api.createWorld(options)
	table.insert(open, world)
	return world
end

local function create(rules: { [string]: any }?): any
	return make({
		map = {
			width = 120,
			height = 100,
			blocks = {
				{ block = "core-shard", x = 10, y = 10 },
				{ block = "core-shard", x = 110, y = 90, team = "crux" },
				{ block = "duo", x = 14, y = 10 },
				{ block = "router", x = 16, y = 10 },
			},
		},
		rules = rules,
		seed = 3,
	})
end

local function confirm(world: any, id: string)
	assert.equal({ world:apply(id, { type = "connectConfirm" }) }, { true })
end

local function play(world: any, id: string, team: string?)
	assert.equal({ world:join({ id = id, name = `{id}'s name`, team = team, client = true }) }, { true })
	confirm(world, id)
end

local function watch(world: any, id: string, watches: any)
	assert.equal({ world:join({ id = id, name = `{id}'s name`, watches = watches, client = true }) }, { true })
	confirm(world, id)
end

-- The events of these types, without their ticks.
local function heard(world: any, ...: string): { any }
	local out, types = {}, { ... }
	for _, event in world:events() do
		if table.find(types, event.type) ~= nil then
			local plain = table.clone(event)
			plain.tick = nil
			table.insert(out, plain)
		end
	end
	return out
end

local function entity(id: string): any
	return Groups.player:find(function(player: any): boolean
		return player:uuid() == id
	end)
end

-- What was sent: whether a world was, the entities' and the hidden ones' ids, and what was said of watching last.
local function got(world: any, id: string): any
	local out = { worlds = 0, begins = 0, entities = {}, hidden = {}, calls = {} } :: any
	for _, one in world:packets(id) do
		local packet = Api.readPacket(one.data)
		if packet.call == nil then
			out.worlds += 1
			continue
		end
		out.calls[packet.call] = (out.calls[packet.call] or 0) + 1
		if packet.call == "worldDataBegin" then
			out.begins += 1
		elseif packet.call == "hiddenSnapshot" then
			packet:handled()
			for i = 0, packet.ids.size - 1 do
				out.hidden[packet.ids:get(i)] = true
			end
		elseif packet.call == "clientPacketReliable" then
			packet:handled()
			if packet.type == WatchNews.TYPE then
				local me, all = WatchNews.read(packet.contents)
				out.me, out.all = me or out.me, all or out.all
			end
		end
	end
	return out
end

-- To the next moment that the server sends its snapshots.
local function toSnapshot(world: any)
	local before = Vars.netServer.snapshotSyncTime
	repeat
		world:step(1)
	until Vars.netServer.snapshotSyncTime ~= before
end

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

	["no call of upstream's is theirs, nor a vote or a campaign's"] = closing(function()
		local world = create()
		play(world, "a")
		watch(world, "w", { player = "a" })
		local others = { "breakVote", "castBreakVote", "research", "playSector", "campaignRules", "skipWave" }
		local count = 0
		for name, calls in CallData do
			if calls[1].targets ~= "server" then
				table.insert(others, name)
			end
		end
		for _, name in others do
			if name == "clientSnapshot" or name == "requestBlockSnapshot" or name == "connectConfirm" then
				continue
			end
			count += 1
			assert.equal(
				{ world:apply("w", { type = name }) },
				{ false, "one who watches has no part in the game" } :: { any },
				name
			)
		end
		assert.truthy(count > 40)
		assert.equal(
			{ world:apply("w", { type = "connectConfirm" }) },
			{ false, "this one watches already" } :: { any }
		)
		assert.equal({ world:apply("w", {}) }, { false, "one who watches has no part in the game" } :: { any })
		assert.equal({ world:apply("w", "x") }, { false, "one who watches has no part in the game" } :: { any })
	end),

	["a snapshot of theirs says where they look, and nothing else"] = closing(function()
		local world = create()
		play(world, "a")
		watch(world, "w", { player = "a" })
		local con = Vars.net:getConnections()[2]
		assert.equal(con.uuid, "w")
		local x, y = con.player.x, con.player.y
		assert.equal({
			world:apply("w", {
				type = "clientSnapshot",
				x = 80,
				y = 90,
				shooting = true,
				viewX = 1,
				viewY = 2,
				viewWidth = 3,
				viewHeight = 4,
			}),
		}, { true })
		assert.equal({ con.viewX, con.viewY, con.viewWidth, con.viewHeight }, { 1, 2, 3, 4 })
		assert.equal({ con.player.x, con.player.y, con.player.shooting }, { x, y, false } :: { any })
	end),

	["who watches is none of the players, and the events say what they are"] = closing(function()
		local world = create()
		play(world, "a")
		world:events()
		watch(world, "w", { player = "a", canPlay = true })
		world:step(2)
		assert.equal(#world:players(), 1)
		assert.equal(Groups.player:size(), 1)
		assert.equal(
			world:watchers(),
			{
				{
					id = "w",
					name = "w's name",
					watches = "a",
					team = "sharded",
					everything = false,
					canStep = false,
					canPlay = true,
				},
			} :: { any }
		)
		world:leave("w", "enough")
		assert.equal(
			heard(world, "joined", "left", "chat", "watches"),
			{
				{ type = "joined", player = "w", team = "derelict", watcher = true, watches = "a" },
				{ type = "left", player = "w", reason = "enough", watcher = true, watches = "a" },
			} :: { any }
		)
		assert.equal({ #world:watchers(), Vars.netServer.watchers == nil }, { 0, true } :: { any })
		-- Nobody is told that they came or went.
		local calls = got(world, "a").calls
		assert.equal({ calls.sendMessage, calls.playerDisconnect }, {})
	end),

	["what one who watches can't be is refused"] = closing(function()
		local world = create()
		local function refused(options: any, why: string)
			local all = { id = "w", name = "W" } :: any
			for field, value in options do
				all[field] = value
			end
			local ok, err = pcall(world.join, world, all)
			assert.equal({ ok, err }, { false, `World: {why}` } :: { any })
		end
		local rights = "one who watches has no team, and is no admin and no owner"
		refused({ watches = {}, team = "sharded" }, rights)
		refused({ watches = {}, admin = true }, rights)
		refused({ watches = true }, "watches is a table")
		refused({ watches = { player = 5 } }, "whom one watches is given by their id, a text")
		refused({ watches = { who = "a" } }, 'watches has no "who"')
		play(world, "a")
		assert.equal({ world:watch("a", {}) }, { false, "nobody of this id watches" } :: { any })
		assert.equal({ world:watch("b", {}) }, { false, "nobody of this id watches" } :: { any })
		-- An id that is in already.
		assert.equal({ world:join({ id = "a", name = "A", watches = {} }) }, { false, "idInUse" } :: { any })
		assert.equal(#world:watchers(), 0)
		world:step(1)
	end),

	["with fog they are sent what the team of the one they watch sees, also while nobody of it is in the game's groups"] = closing(
		function()
			local world = create({ fog = true, pvp = true, pvpAutoPause = false })
			play(world, "a", "sharded")
			play(world, "b", "crux")
			watch(world, "w", { player = "a" })
			watch(world, "x", { player = "b" })
			watch(world, "all", { everything = true })
			local mine = Vars.content:unit("dagger"):spawn(Team.sharded, 14 * 8, 14 * 8)
			local theirs = Vars.content:unit("dagger"):spawn(Team.crux, 106 * 8, 86 * 8)
			world:step(30)
			for _, id in { "a", "w", "x", "all" } do
				world:packets(id)
			end
			toSnapshot(world)
			local a, w, x, all = got(world, "a"), got(world, "w"), got(world, "x"), got(world, "all")
			assert.equal({ a.hidden[mine.id], a.hidden[theirs.id] }, { nil, true } :: { any })
			assert.equal(w.hidden, a.hidden)
			assert.equal(w.calls.entitySnapshot, a.calls.entitySnapshot)
			assert.equal({ x.hidden[mine.id], x.hidden[theirs.id] }, { true, nil } :: { any })
			assert.equal(all.hidden, {})
			assert.truthy(all.calls.entitySnapshot > 0)

			-- Nobody plays in it any more, and what it sees still comes.
			world:leave("a")
			for _ = 1, 3 do
				toSnapshot(world)
			end
			w = got(world, "w")
			assert.equal({ w.hidden[mine.id], w.hidden[theirs.id] }, { nil, true } :: { any })
			assert.truthy(w.calls.entitySnapshot > 0)
			assert.equal(world:watchers()[1].watches, nil)
			-- And with nobody but those who watch.
			world:leave("b")
			toSnapshot(world)
			assert.equal(got(world, "w").hidden[theirs.id], true)
			assert.equal(Vars.state.rules.fog, true)
		end
	),

	["with fog, only who may see everything steps to another team, and is sent the world as that team has it"] = closing(
		function()
			local world = create({ fog = true, pvp = true, pvpAutoPause = false })
			play(world, "a", "sharded")
			play(world, "b", "crux")
			play(world, "c", "sharded")
			watch(world, "w", { player = "a", canStep = true })
			watch(world, "all", { everything = true, canStep = true })
			world:step(1)
			local function whom(id: string): any
				for _, one in world:watchers() do
					if one.id == id then
						return { one.watches or "none", one.team or "all" }
					end
				end
				return nil
			end
			assert.equal({ whom("w"), whom("all") }, { { "a", "sharded" }, { "none", "all" } })
			for _, to in { "c", "a", "c" } do
				assert.equal({ world:apply("w", { type = "watch", step = 1 }) }, { true })
				assert.equal(whom("w"), { to, "sharded" })
			end
			assert.equal(
				{ world:apply("w", { type = "watch", player = entity("b").id }) },
				{ false, "this one can't watch such a player" } :: { any }
			)
			assert.equal(
				{ world:apply("w", { type = "watch", everything = true }) },
				{ false, "this one may not see everything" } :: { any }
			)
			world:step(1)
			local w = got(world, "w")
			assert.equal({ w.worlds, w.begins }, { 1, 0 }, "one world, when they joined")

			-- This one goes over the players, with everything before the first.
			got(world, "all")
			assert.equal({ world:apply("all", { type = "watch", step = 1 }) }, { true })
			world:step(1)
			assert.equal(whom("all"), { "a", "sharded" })
			local all = got(world, "all")
			assert.equal({ all.begins, all.worlds }, { 1, 1 })
			assert.equal(
				{ world:apply("all", { type = "watch", step = 1 }) },
				{ false, "the player's client is still loading the world" } :: { any }
			)
			confirm(world, "all")
			-- The next world comes a while after the last. Until then they have what they had.
			assert.equal({ world:apply("all", { type = "watch", step = 1 }) }, { true })
			assert.equal(whom("all"), { "b", "sharded" })
			world:step(1)
			all = got(world, "all")
			assert.equal({ all.worlds, all.me.follows, all.me.team }, { 0, entity("b").id, Team.sharded.id })
			for _ = 1, 200 do
				world:step(1)
			end
			assert.equal(whom("all"), { "b", "crux" })
			assert.equal(got(world, "all").worlds, 1)
			confirm(world, "all")
			-- c, everything, c
			assert.equal({ world:apply("all", { type = "watch", step = 1 }) }, { true })
			assert.equal(whom("all")[1], "c")
			assert.equal({ world:apply("all", { type = "watch", step = 1 }) }, { true })
			assert.equal(whom("all")[1], "none")
			assert.equal({ world:apply("all", { type = "watch", step = -1 }) }, { true })
			assert.equal(whom("all")[1], "c")
		end
	),

	["who may step goes on to the next of the team once the one they follow leaves, and then it is the server's to say"] = closing(
		function()
			local world = create({ fog = true, pvp = true, pvpAutoPause = false })
			for _, id in { "a", "b", "c", "d" } do
				play(world, id, if id == "b" then "crux" else "sharded")
			end
			watch(world, "w", { player = "c", canStep = true })
			watch(world, "stays", { player = "c" })
			world:step(1)
			world:events()
			local function follows(): { any }
				local all = world:watchers()
				return { all[1].watches or "none", all[2].watches or "none", all[1].team, all[2].team }
			end
			world:leave("c")
			world:step(1)
			assert.equal(follows(), { "d", "none", "sharded", "sharded" })
			world:leave("d")
			world:step(1)
			assert.equal(follows(), { "a", "none", "sharded", "sharded" })
			world:leave("a")
			world:step(1)
			assert.equal(follows(), { "none", "none", "sharded", "sharded" })
			assert.equal(
				heard(world, "watches"),
				{
					{ type = "watches", player = "w", watches = "d", before = "c" },
					{ type = "watches", player = "stays", before = "c" },
					{ type = "watches", player = "w", watches = "a", before = "d" },
					{ type = "watches", player = "w", before = "a" },
				} :: { any }
			)
			assert.equal(
				{ world:apply("w", { type = "watch", step = 1 }) },
				{ false, "there is nobody else to watch" } :: { any }
			)
			assert.equal({ world:watch("w", { player = "b" }) }, { true })
			assert.equal(world:watchers()[1].watches, "b")
			-- Who was given to them is followed as soon as they are there again.
			play(world, "c", "sharded")
			world:step(1)
			assert.equal(world:watchers()[2].watches, "c")
		end
	),

	["who may not step has the one they were given, and no other"] = closing(function()
		local world = create({ pvp = true, pvpAutoPause = false })
		play(world, "a", "sharded")
		play(world, "b", "sharded")
		watch(world, "w", { player = "a" })
		watch(world, "e", { player = "a", everything = true })
		world:step(1)
		assert.equal(got(world, "w").me.steps, false)
		for _, intent in { { step = 1 }, { player = entity("b").id }, { everything = true } } :: { any } do
			intent.type = "watch"
			for _, id in { "w", "e" } do
				assert.equal({ world:apply(id, intent) }, { false, "this one may watch nobody else" } :: { any })
			end
		end
		-- Who loses is still the one they watch.
		entity("a"):setTeam(Team.derelict)
		world:step(1)
		assert.equal({ world:watchers()[1].watches, world:watchers()[1].team }, { "a", "derelict" })
	end),

	["with fog, who follows one that has lost sees what that one does, and steps to nobody of another team"] = closing(
		function()
			local world = create({ fog = true, pvp = true, pvpAutoPause = false })
			play(world, "a", "sharded")
			play(world, "b", "crux")
			watch(world, "w", { player = "a", canStep = true })
			entity("a"):setTeam(Team.derelict)
			world:step(1)
			confirm(world, "w")
			assert.equal({ world:watchers()[1].watches, world:watchers()[1].team }, { "a", "derelict" })
			assert.equal(
				{ world:apply("w", { type = "watch", step = 1 }) },
				{ false, "there is nobody else to watch" } :: { any }
			)
		end
	),

	["whoever plays is watched by who is given nobody"] = closing(function()
		local world = create({ pvp = true, pvpAutoPause = false })
		watch(world, "w", {})
		assert.equal(world:watchers()[1].watches, nil)
		play(world, "a", "sharded")
		play(world, "b", "crux")
		world:step(1)
		assert.equal(world:watchers()[1].watches, "a")
		world:leave("a")
		world:step(1)
		assert.equal(world:watchers()[1].watches, "b")
	end),

	["they hear what the team they watch says and points at, and nothing that only another is told"] = closing(
		function()
			local world = create({ pvp = true, pvpAutoPause = false })
			play(world, "a", "sharded")
			play(world, "b", "crux")
			watch(world, "w", { player = "a" })
			watch(world, "x", { player = "b" })
			world:step(60)
			for _, id in { "w", "x" } do
				world:packets(id)
			end
			assert.equal({ world:apply("a", { type = "pingLocation", x = 50, y = 60 }) }, { true })
			assert.equal({ world:apply("a", { type = "sendChatMessage", message = "/t to mine" }) }, { true })
			local w, x = got(world, "w").calls, got(world, "x").calls
			assert.equal({ w.pingLocation, w.sendMessage }, { 1, 1 })
			assert.equal({ x.pingLocation, x.sendMessage }, {})
			assert.equal({ world:apply("a", { type = "sendChatMessage", message = "to all" }) }, { true })
			assert.equal(got(world, "x").calls.sendMessage, 1)
		end
	),

	["everyone is told who watches whom, and one who watches what they may do"] = closing(function()
		local world = create()
		play(world, "a")
		play(world, "b")
		world:step(1)
		assert.equal(got(world, "a").calls.clientPacketReliable, nil, "nothing while nobody watches")
		watch(world, "w", { player = "a", canPlay = true, canStep = true })
		world:step(1)
		local a, b = entity("a").id, entity("b").id
		local list = { { name = "w's name", follows = a } }
		assert.equal(got(world, "a").all, list)
		local w = got(world, "w")
		assert.equal(w.me, { follows = a, team = Team.sharded.id, steps = true, canPlay = true, everything = false })
		assert.equal(w.all, list)
		world:step(5)
		assert.equal(got(world, "w").calls.clientPacketReliable, nil, "only when it changes")
		-- One who comes later is told as they are in.
		play(world, "c")
		assert.equal(got(world, "c").all, list)
		world:apply("w", { type = "watch", player = b })
		world:step(120)
		assert.equal({ got(world, "w").me.follows, got(world, "b").all[1].follows }, { b, b })
		world:leave("w")
		world:step(120)
		assert.equal(got(world, "b").all, {})
		world:step(120)
		assert.equal(got(world, "b").all, nil)
	end),

	["they hear what the team they watch plans to build, and no other's plans"] = closing(function()
		local world = create({ pvp = true, pvpAutoPause = false })
		play(world, "a", "sharded")
		play(world, "b", "crux")
		watch(world, "w", { player = "a" })
		watch(world, "x", { player = "b" })
		world:apply("a", { type = "clientPlanSnapshot", groupId = 0, plans = { { x = 20, y = 20, block = "duo" } } })
		world:apply("a", { type = "clientPlanSnapshot", groupId = 1 })
		world:step(90)
		assert.truthy((got(world, "w").calls.clientPlanSnapshotReceived or 0) > 0)
		assert.equal(got(world, "x").calls.clientPlanSnapshotReceived, nil)
	end),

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
