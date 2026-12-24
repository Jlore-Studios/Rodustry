--!strict
-- Rodustry: original file (GPL-3.0).
-- Those who only watch a world: they get what the team they watch does and no more, what they ask is refused, and whom they
-- follow is whom docs/API.md says.
local CallData: any = require("../../src/core/gen/CallData")
local Core: any = require("../../src/core/arc/Core")
local FileSystem = require("../../src/core/java/FileSystem")
local Groups: any = require("../../src/core/gen/Groups")
local Team: any = require("../../src/core/game/Team")
local Time: any = require("../../src/core/arc/util/Time")
local Vars: any = require("../../src/core/Vars")
local assert = require("../assert")
local keep = require("../keep")
local watching = require("../watching")

local closing = watching.closing
local create = watching.create
local confirm = watching.confirm
local play = watching.play
local watch = watching.watch
local heard = watching.heard
local entity = watching.entity
local got = watching.got
local toSnapshot = watching.toSnapshot

return keep({ Core, Vars, FileSystem }, {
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
					x = 0,
					y = 0,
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

	["a world that stands still sends what is due, and goes on as it was"] = closing(function()
		local world = create()
		watch(world, "w", { everything = true })
		world:step(5)
		got(world, "w")
		local before, status = world:hash(), world:status()
		local millis = Time.millis()
		world:idle(1000)
		assert.equal(Time.millis(), millis + 1000)
		assert.equal(got(world, "w").calls.stateSnapshot, 1)
		world:idle(0)
		assert.equal(got(world, "w").calls.stateSnapshot, nil)
		Time.setMillis(millis)
		assert.equal(world:hash(), before)
		assert.equal(world:status(), status)
		assert.errors(function()
			world:idle(-1)
		end, "the milliseconds")
	end),
})
