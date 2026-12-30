--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's server as another place starts it (roblox/server, docs/API.md, "Places"): what it takes, what it gives back, and
-- that a place's own functions can neither stop the world nor hold it up.

local assert = require("../assert")
local Api = require("../../src/api")
local EntityDeltas = require("../../src/net/EntityDeltas") :: any
local Appearance = require("../../src/net/Appearance")
local Core = require("../../src/core/arc/Core") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local host = require("./host")
local hosted = require("./hosted")
local keep = require("../keep")
local place = require("./place")
local roblox: any = require("@lune/roblox")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

type Hosted = hosted.Hosted

local setup, options = hosted.setup, hosted.options

-- What the calls of this name that a machine has heard since the last time say, and forgets all it has heard.
local function told(machine: place.Machine, call: string): { any }
	local out = {}
	for _, data in machine.packets do
		local packet = machine.read(data)
		if packet.call == call then
			packet:handled()
			table.insert(out, packet)
		end
	end
	table.clear(machine.packets)
	return out
end

local function reasons(machine: place.Machine): { any }
	local out: { any } = {}
	for i, packet in told(machine, "kick") do
		out[i] = if type(packet.reason) == "string" then packet.reason else packet.reason.name
	end
	return out
end

local function names(it: Hosted): { string }
	local out = {}
	for i, info in it.server:players() do
		out[i] = info.name
	end
	return out
end

-- Rounds of the same small world, which note for which number they were asked.
local function noting(asked: { number }): (round: number) -> (any, string?)
	return function(round: number): (any, string?)
		table.insert(asked, round)
		return options(), `Map {round}`
	end
end

local function lose()
	Team.sharded:core():kill()
end

return keep({ Core, Vars }, {
	["a place starts the game, and has it by what start returns"] = function()
		setup(function(it)
			local events: { any } = {}
			local server = it.start({
				rounds = noting({}),
				name = "My place",
				most = 5,
				isAdmin = it.Server.admins("7"),
				onEvent = function(event: any)
					table.insert(events, event)
				end,
			})
			assert.equal(it.place.server.services.Players.CharacterAutoLoads, false)
			assert.equal(it.place.settled, 1)
			assert.equal(server:players(), {})
			local ana, bo = it.enter("ana"), it.enter("bo")
			local boss = it.place.machine("boss", nil, 7)
			boss.link:enter({})
			boss.link:send({ type = "connectConfirm" })
			it.beat(30)
			local status = server:status()
			assert.equal(
				{ status.number, status.map, status.left, status.tick, status.wave, status.teams, status.gameOver },
				{ 1, "Map 1", nil, 30, 1, { "sharded" }, false } :: { any }
			)
			assert.truthy(table.isfrozen(status))
			local infos = server:players()
			assert.equal(names(it), { "ana", "bo", "boss" })
			assert.truthy(rawequal(infos[1].player, ana.player) and rawequal(infos[2].player, bo.player))
			assert.equal(
				{ infos[1].id, infos[1].team, infos[1].admin },
				{
					tostring(ana.player.UserId),
					"sharded",
					false,
				} :: { any }
			)
			assert.equal(infos[3].admin, true)
			assert.truthy(infos[1].unit ~= nil)

			-- What happened, in order, the world's own begin first.
			assert.equal(events[1], { type = "world", tick = 0, round = 1, map = "Map 1" })
			assert.equal({ events[2].type, events[2].player, events[3].player }, {
				"joined",
				tostring(ana.player.UserId),
				tostring(bo.player.UserId),
			})
			it.leave(bo)
			assert.equal(events[#events].type, "left")
			assert.equal(names(it), { "ana", "boss" })
			assert.equal(it.warnings, {})
		end)
	end,

	["an option that can't be is an error, and the place may start again with others"] = function()
		setup(function(it)
			for _, case in
				{
					{ nil, "a table of options" },
					{ {}, "needs rounds, or a save" },
					{ { rounds = 5 }, `"rounds" is a function, not a number` },
					{ { rounds = noting({}), maps = "a" }, `no option "maps"` },
					{ { rounds = noting({}), most = 0 }, "a whole number from 1" },
					{ { rounds = noting({}), most = 2.5 }, "a whole number from 1" },
					{ { rounds = noting({}), straight = "yes" }, `"straight" is a boolean, not a string` },
					{ { rounds = noting({}), menu = { "join", "workshop" } }, `"menu" has no entry "workshop"` },
					{ { rounds = noting({}), paused = { "join" } }, `"paused" has no entry "join"` },
					{ { save = buffer.create(5) }, "World" },
					{
						{
							rounds = function()
								return { save = "a save" }
							end,
						},
						"as save() gives it",
					},
					{
						{
							rounds = function()
								error("no maps today", 0)
							end,
						},
						"no maps today",
					},
					{
						{
							rounds = function()
								return { mode = "nothing" }
							end,
						},
						"nothing",
					},
					{
						{
							rounds = function()
								return nil
							end,
						},
						"",
					},
				} :: { any }
			do
				assert.errors(function()
					it.start(case[1])
				end, case[2])
				-- A client that waits for the server finds nothing of it.
				assert.equal(next(it.place.functions), nil)
				assert.equal(it.closing, {})
			end
			it.start({ rounds = noting({}) })
			assert.equal(it.server:status().number, 1)
			assert.errors(function()
				it.start({ rounds = noting({}) })
			end, "started before")
			assert.equal(it.server:status().number, 1)
		end)
	end,

	["functions of the place's that error stop nothing"] = function()
		setup(function(it)
			local function fail()
				error("a fault of the place's", 0)
			end
			local round = 0
			it.start({
				rounds = function(number: number): any
					round = number
					if number == 2 then
						fail()
					elseif number == 3 then
						return { map = 5 }
					elseif number == 4 then
						return nil
					end
					return options()
				end,
				isAdmin = fail,
				onEvent = fail,
			})
			local ana = it.enter("ana")
			it.beat(5)
			assert.equal(it.server:status().tick, 5)
			assert.equal(it.server:players()[1].admin, false)
			assert.equal(#it.warnings, 3)
			assert.truthy(
				string.find(it.warnings[1], "the place's isAdmin failed: a fault of the place's", 1, true) ~= nil
			)
			assert.truthy(string.find(it.warnings[2], "the place's onEvent failed", 1, true) ~= nil)

			-- A round that can't be is what the last one was.
			for number = 2, 5 do
				table.clear(it.warnings)
				lose()
				it.beat(12 * 60 + 5)
				assert.equal(round, number)
				local status = it.server:status()
				assert.equal({ status.number, status.gameOver, status.left }, { number, false, nil } :: { any })
				assert.equal(Vars.world:width(), 50)
				ana.link:send({ type = "connectConfirm" })
				it.beat(1)
				assert.equal(names(it), { "ana" })
				local said = table.concat(it.warnings, "\n")
				assert.equal(string.find(said, "rounds failed", 1, true) ~= nil, number == 2)
				assert.equal(
					string.find(said, "is as the last one was", 1, true) ~= nil,
					number == 3 or number == 4,
					said
				)
			end
		end)
	end,

	["functions of the place's that yield hold nothing up"] = function()
		setup(function(it)
			local wait = it.place.server.task.wait
			local heard: { string } = {}
			it.start({
				rounds = function(round: number): (any, string?)
					if round > 1 then
						wait(3)
					end
					return options(), `Map {round}`
				end,
				isAdmin = function(player: any): boolean
					wait(1)
					return player.Name == "ana"
				end,
				mayEnter = function(_player: any): boolean
					wait(1)
					return true
				end,
				onEvent = function(event: any)
					wait(1)
					table.insert(heard, event.type)
				end,
			})
			local bo = it.enter("bo")
			local ana = it.enter("ana")
			assert.equal(ana.packets, {})
			-- One who changes their mind meanwhile, and one who leaves the place.
			local cy, dee = it.enter("cy"), it.enter("dee")
			it.beat(90)
			cy.link:leave()
			it.leave(dee)
			it.beat(60)
			for _, machine in { ana, bo } do
				machine.link:send({ type = "connectConfirm" })
			end
			it.beat(1)
			assert.equal(#cy.packets + #dee.packets, 0)
			assert.equal(names(it), { "bo", "ana" })
			local infos = it.server:players()
			assert.equal({ infos[1].admin, infos[2].admin }, { false, true })
			it.beat(70)
			assert.equal(heard, { "world", "joined", "joined" })

			-- The old round stays on while the next has yet to be thought of.
			lose()
			it.beat(12 * 60 + 5)
			local tick = it.server:status().tick
			assert.equal({ it.server:status().number, it.server:status().left }, { 1, 0 })
			it.beat(60)
			assert.equal(it.server:status().tick, tick + 60)
			it.beat(125)
			assert.equal({ it.server:status().number, it.server:status().map }, { 2, "Map 2" } :: { any })
			assert.equal(it.server:status().left, nil)
			assert.equal(it.warnings, {})
		end)
	end,

	["entering twice while the place thinks lets a player in once"] = function()
		setup(function(it)
			local wait = it.place.server.task.wait
			local asked = 0
			it.start({
				rounds = noting({}),
				mayEnter = function(): boolean
					asked += 1
					wait(1)
					return true
				end,
			})
			local ana = it.place.machine("ana")
			ana.link:enter({})
			it.beat(30)
			ana.link:enter({})
			it.beat(40)
			-- The first answer is for a session that is over.
			assert.equal(#ana.packets, 0)
			it.beat(30)
			local worlds = 0
			for _, data in ana.packets do
				local kind = ana.read(data).kind
				worlds += if kind ~= nil and kind.name == "WorldStream" then 1 else 0
			end
			assert.equal(worlds, 1)
			assert.equal(asked, 2)
			ana.link:send({ type = "connectConfirm" })
			assert.equal(names(it), { "ana" })
		end)
	end,

	["nobody plays under an advertisement"] = function()
		setup(function(it)
			local asked: { string } = {}
			it.start({
				rounds = noting({}),
				mayEnter = function(player: any): boolean
					table.insert(asked, player.Name)
					return true
				end,
			})
			-- A player with an advertisement before the game, and what ends it.
			local function under(name: string): (any, () -> ())
				local machine = it.place.machine(name)
				local changed = host.signal()
				machine.player.Presence = { Name = "Loading" }
				function machine.player.GetPropertyChangedSignal(_self: any, property: string): any
					assert.equal(property, "Presence")
					return changed
				end
				return machine,
					function()
						machine.player.Presence = { Name = "Connected" }
						changed:fire()
						assert.equal(#changed.heard, 0)
					end
			end
			local ana, ended = under("ana")
			ana.link:enter({})
			assert.equal(ana.player:GetAttribute("RodustryHeld"), true)
			it.beat(120)
			assert.equal({ #ana.packets, #asked, #names(it) }, { 0, 0, 0 })
			-- Who has none isn't held back, whether the engine knows of it or not.
			it.enter("bo")
			local cy = it.place.machine("cy")
			cy.player.Presence = { Name = "Connected" }
			cy.link:enter({})
			cy.link:send({ type = "connectConfirm" })
			assert.equal({ names(it), asked } :: any, { { "bo", "cy" }, { "bo", "cy" } } :: any)
			-- Entered twice meanwhile, she is let in once, for the later one.
			ana.link:enter({})
			ended()
			assert.equal(asked, { "bo", "cy", "ana" })
			assert.equal(ana.player:GetAttribute("RodustryHeld"), nil)
			local worlds = 0
			for _, data in ana.packets do
				local kind = ana.read(data).kind
				worlds += if kind ~= nil and kind.name == "WorldStream" then 1 else 0
			end
			assert.equal(worlds, 1)
			ana.link:send({ type = "connectConfirm" })
			assert.equal(names(it), { "bo", "cy", "ana" })

			-- Who gave up before it ended doesn't come in.
			local dee, over = under("dee")
			dee.link:enter({})
			dee.link:leave()
			assert.equal(dee.player:GetAttribute("RodustryHeld"), nil)
			over()
			it.beat(2)
			assert.equal({ #dee.packets, #asked }, { 0, 3 })
			assert.equal(it.warnings, {})
		end)
	end,

	["the place says who may come in, and why not"] = function()
		setup(function(it)
			local answers: { [string]: () -> ...any } = {
				ana = function(): ...any
					return true
				end,
				bo = function(): ...any
					return false, "Bo is on holiday."
				end,
				cy = function(): ...any
					return false
				end,
				dee = function(): ...any
					error("no idea", 0)
				end,
				eve = function(): ...any
					return "yes"
				end,
				fay = function(): ...any
					return nil, 5
				end,
			}
			local asked = 0
			it.start({
				rounds = noting({}),
				mayEnter = function(player: any): ...any
					asked += 1
					return answers[player.Name]()
				end,
			})
			local Game = it.place.server.load("roblox/server/Game")
			local ana = it.enter("ana")
			for name, why in
				{
					bo = "Bo is on holiday.",
					cy = Game.NOT_NOW,
					dee = Game.UNSURE,
					eve = Game.NOT_NOW,
					fay = Game.NOT_NOW,
				}
			do
				local machine = it.enter(name)
				assert.equal(reasons(machine), { why }, name)
			end
			it.beat(2)
			assert.equal(names(it), { "ana" })
			assert.equal(asked, 6)
			-- Who is in goes along to the next round without being asked.
			it.server:nextRound()
			it.beat(1)
			ana.link:send({ type = "connectConfirm" })
			it.beat(1)
			assert.equal(names(it), { "ana" })
			assert.equal(asked, 6)
		end)
	end,

	["only so many players may be in the world, besides admins"] = function()
		setup(function(it)
			it.start({ rounds = noting({}), most = 2, isAdmin = it.Server.admins("7, 8") })
			local ana, bo = it.enter("ana"), it.enter("bo")
			assert.equal(reasons(it.enter("cy")), { "playerLimit" })
			local boss = it.place.machine("boss", nil, 7)
			boss.link:enter({})
			boss.link:send({ type = "connectConfirm" })
			assert.equal(names(it), { "ana", "bo", "boss" })
			ana.link:leave()
			assert.equal(reasons(it.enter("cy")), { "playerLimit" })
			boss.link:leave()
			-- One who is in and enters anew is no more than they were.
			bo.link:enter({})
			bo.link:send({ type = "connectConfirm" })
			assert.equal(names(it), { "bo" })
			it.enter("dee")
			assert.equal(names(it), { "bo", "dee" })
			-- Between two rounds nobody takes the place of one who was in.
			it.server:nextRound()
			assert.equal(reasons(it.enter("eve")), { "playerLimit" })
		end)
	end,

	["a player is let out, and told why"] = function()
		setup(function(it)
			local left: { any } = {}
			it.start({
				rounds = noting({}),
				onEvent = function(event: any)
					if event.type == "left" then
						table.insert(left, event)
					end
				end,
			})
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.beat(1)
			assert.equal(it.server:letOut(ana.player, "Your turn is over."), true)
			assert.equal(reasons(ana), { "Your turn is over." })
			assert.equal(names(it), { "bo" })
			assert.equal({ left[1].player, left[1].reason }, { tostring(ana.player.UserId), "Your turn is over." })
			-- They aren't there any more, and nor was one who never came.
			assert.equal(it.server:letOut(ana.player, "Again."), false)
			assert.equal(it.server:letOut(it.place.machine("cy").player, "Who?"), false)
			it.beat(5)
			assert.equal(#ana.packets, 0)
			-- They may be back at once.
			ana.link:enter({})
			assert.equal(it.server:letOut(ana.player, "While they load."), true)
			assert.equal(reasons(ana), { "While they load." })
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			assert.equal(names(it), { "bo", "ana" })
			-- And one who waits for the next world.
			it.server:nextRound()
			told(bo, "")
			assert.equal(it.server:letOut(bo.player, "Not this one."), true)
			assert.equal(reasons(bo), { "Not this one." })
			it.beat(5)
			assert.equal(#bo.packets, 0)
			assert.errors(function()
				it.server:letOut(ana.player, nil)
			end, "the reason as a text")
		end)
	end,

	["a player says by which name the world has them"] = function()
		setup(function(it)
			it.start({ rounds = noting({}) })
			local Remotes = it.place.server.load("roblox/shared/Remotes")
			local function comes(name: string): any
				local machine = it.place.machine(name, "Ana")
				machine.link:enter({})
				machine.link:send({ type = "connectConfirm" })
				return machine
			end
			local ana = comes("ana")
			it.beat(1)
			assert.equal(ana.player:GetAttribute(Remotes.NAME), "Ana")
			local other = comes("ana_2")
			it.beat(1)
			assert.equal(other.player:GetAttribute(Remotes.NAME), "@ana_2")
			it.leave(ana)
			it.beat(1)
			assert.equal(ana.player:GetAttribute(Remotes.NAME), nil)
		end)
	end,

	["a line that goes away by itself is told as a text to read is, in its order"] = function()
		setup(function(it)
			it.start({ rounds = noting({}) })
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.beat(1)
			assert.equal(it.server:tell(ana.player, "Well built."), true)
			it.server:say(ana.player, "Read this.")
			assert.equal(ana.events, { { "told", "Well built." }, { "said", "Read this." } })
			assert.equal(bo.events, {})
			local cy = it.place.machine("cy")
			it.server:tell(cy.player, "Welcome.")
			it.beat(5)
			assert.equal(cy.events, {})
			cy.link:enter({})
			cy.link:send({ type = "connectConfirm" })
			it.beat(2)
			assert.equal(cy.events, { { "told", "Welcome." } })
			for text, why in { [""] = "tell has nothing to say", ["\255"] = "tell takes a text, in UTF-8" } do
				assert.errors(function()
					it.server:tell(ana.player, text)
				end, why)
			end
			assert.errors(function()
				it.server:tell(ana.player, string.rep("a", 10001))
			end, "a text to tell has 10000 bytes at most, not 10001")
			assert.errors(function()
				it.server:tell(5, "Hello.")
			end, "tell takes a Player")
			it.leave(ana)
			assert.equal(it.server:tell(ana.player, "Later."), false)
		end)
	end,

	["the place gives players values with names, which Roblox's list and others read too"] = function()
		setup(function(it)
			it.start({ rounds = noting({}) })
			local ana = it.enter("ana")
			local player = ana.player
			host.makesValues(it.place.server)
			local function stats(): { any }
				local out, folder = {}, player:FindFirstChild("leaderstats")
				for _, value in if folder == nil then {} else folder:GetChildren() do
					table.insert(out, { value.ClassName, value.Name, value.Value })
				end
				return out
			end
			local given =
				{ { name = "Wins", value = 12 }, { name = "Rank", value = "Gold" }, { name = "K/D", value = 1.5 } }
			assert.equal(it.server:setStats(player, given), true)
			local shown = {
				{ "IntValue", "Wins", 12 },
				{ "StringValue", "Rank", "Gold" },
				{ "NumberValue", "K/D", 1.5 },
			}
			assert.equal(stats(), shown)
			-- Other numbers go into the same values.
			local wins = player:FindFirstChild("leaderstats"):FindFirstChild("Wins")
			given[1].value, shown[1][3] = 13, 13
			it.server:setStats(player, given)
			assert.equal(stats(), shown)
			assert.equal(wins.Value, 13)
			-- What the place put there itself stays.
			local own = host.child("IntValue")
			own.Name, own.Value, own.Parent = "Own", 1, player:FindFirstChild("leaderstats")
			it.server:setStats(player, { { name = "Wins", value = 2 ^ 60 } })
			assert.equal(stats(), { { "IntValue", "Own", 1 }, { "NumberValue", "Wins", 2 ^ 60 } } :: { any })
			it.server:setStats(player, nil)
			assert.equal(stats(), { { "IntValue", "Own", 1 } } :: { any })
			own:Destroy()
			it.server:setStats(player, given)
			it.server:setStats(player, {})
			assert.equal(player:FindFirstChild("leaderstats"), nil)

			local one = { name = "Wins", value = 1 }
			for why, wrong in
				{
					["a list of { name, value }"] = 5,
					['has no "Wins"'] = { Wins = 5 },
					["4 at most"] = { one, one, one, one, one },
					["there are two stats named Wins"] = { one, one },
					["a stat's name is a text of 1 to 16 letters"] = { { name = "", value = 1 } },
					["Wins is no number"] = { { name = "Wins", value = 0 / 0 } },
					["Rank, if it is no number, is a text of 1 to 16 letters"] = { { name = "Rank", value = true } },
				} :: { [string]: any }
			do
				assert.errors(function()
					it.server:setStats(player, wrong)
				end, why)
			end
			assert.errors(function()
				it.server:setStats(5, { one })
			end, "setStats takes a Player")
			it.leave(ana)
			assert.equal(it.server:setStats(player, { one }), false)
		end)
	end,

	["the place gives a player's invite its text, and hears that the window was closed"] = function()
		setup(function(it)
			local answer: (player: any, friend: number?) -> any = function()
				return nil
			end
			local closed = {}
			it.start({
				rounds = noting({}),
				launchData = function(player: any, friend: number?): any
					return answer(player, friend)
				end,
				onEvent = function(event: any)
					if event.type == "inviteClosed" then
						table.insert(closed, event)
					end
				end,
			})
			local invite = it.place.functions.RodustryInvite.OnServerInvoke
			local ana = it.enter("ana")
			it.beat(1)
			local player = ana.player
			local function open(): any
				-- For the limit of how often.
				it.beat(3 * 60)
				local got: { any } = { "waits" }
				coroutine.wrap(function()
					got[1] = invite(player, "open")
				end)()
				return got
			end

			-- One that was never opened can't be closed.
			invite(player, "closed")
			local asked: { any } = {}
			function answer(who: any, friend: number?): any
				asked = { who, friend }
				return `from {who.UserId}`
			end
			assert.equal(open(), { `from {player.UserId}` })
			assert.equal(asked, { player })
			invite(player, "closed")
			invite(player, "closed")
			it.beat(1)
			assert.equal(#closed, 1)
			assert.equal({ closed[1].player, type(closed[1].tick) }, { tostring(player.UserId), "number" })
			assert.equal(it.warnings, {})

			-- 200 letters are what Roblox takes, however many bytes they have.
			function answer(): any
				return string.rep("é", 200)
			end
			assert.equal(open(), { string.rep("é", 200) })
			function answer(): any
				return nil
			end
			assert.equal(open(), {})
			assert.equal(it.warnings, {})

			-- One that takes its time is waited for.
			function answer(): any
				it.place.server.task.wait(2)
				return "late"
			end
			local got = open()
			it.beat(60)
			assert.equal(got, { "waits" })
			it.beat(90)
			assert.equal(got, { "late" })

			-- Whatever goes wrong, there is an answer, and the log says why it has nothing.
			local function goesWrong(why: string)
				local now = open()
				it.beat(4 * 60)
				assert.equal(now, {})
				assert.equal(#it.warnings, 1)
				assert.truthy(string.find(it.warnings[1], why, 1, true), it.warnings[1])
				table.clear(it.warnings)
			end
			function answer(): any
				it.place.server.task.wait(60)
				return "too late"
			end
			goesWrong("there was no answer in 3 seconds")
			function answer(): any
				error("no idea", 0)
			end
			goesWrong("no idea")
			for why, wrong in
				{
					["it has 201 letters, and Roblox takes 200"] = string.rep("a", 201),
					["it is a number, not a text"] = 5,
					["it isn't UTF-8"] = "\255",
				} :: { [string]: any }
			do
				function answer(): any
					return wrong
				end
				goesWrong(why)
			end

			-- A client that asks without end doesn't have the place asked as often.
			local count = 0
			function answer(): any
				count += 1
				return nil
			end
			it.beat(20 * 60)
			for _ = 1, 50 do
				invite(player, "open")
			end
			assert.equal(count, 5)
			invite(player, "anything")
			invite(player, nil)
		end)
	end,

	["without launchData an invite is only heard of"] = function()
		setup(function(it)
			local closed = 0
			it.start({
				rounds = noting({}),
				onEvent = function(event: any)
					closed += if event.type == "inviteClosed" then 1 else 0
				end,
			})
			local ana = it.enter("ana")
			local invite = it.place.functions.RodustryInvite.OnServerInvoke
			assert.equal(invite(ana.player, "open"), nil)
			invite(ana.player, "closed")
			it.beat(1)
			assert.equal(closed, 1)
			assert.equal(it.warnings, {})
		end)
	end,

	["a player is told something, once they are in the world"] = function()
		setup(function(it)
			it.start({ rounds = noting({}) })
			local Game = it.place.server.load("roblox/server/Game")
			local function said(machine: any): string
				local texts = {}
				for i, event in machine.events do
					assert.equal(event[1], "said")
					texts[i] = event[2]
				end
				table.clear(machine.events)
				return table.concat(texts, "|")
			end
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.beat(1)
			assert.equal(it.server:say(ana.player, "Hello."), true)
			assert.equal({ said(ana), said(bo) }, { "Hello.", "" })
			assert.equal(names(it), { "ana", "bo" })

			-- One who has just come to the place, and then loads the world.
			local cy = it.place.machine("cy")
			assert.equal(it.server:say(cy.player, "Welcome."), true)
			it.beat(5)
			cy.link:enter({})
			it.beat(5)
			assert.equal(it.server:say(cy.player, "Twice."), true)
			assert.equal(said(cy), "")
			cy.link:send({ type = "connectConfirm" })
			it.beat(2)
			assert.equal(said(cy), "Welcome.|Twice.")
			it.beat(60)
			assert.equal(said(cy), "")

			-- Who hadn't got it in the old round gets it in the new one, and who still loads that waits.
			it.server:letOut(bo.player, "Out.")
			it.server:say(bo.player, "Back?")
			it.server:nextRound()
			it.server:say(ana.player, "Next.")
			it.beat(5)
			assert.equal({ said(ana), said(bo) }, { "", "" })
			ana.link:send({ type = "connectConfirm" })
			bo.link:enter({})
			it.beat(5)
			bo.link:send({ type = "connectConfirm" })
			it.beat(2)
			assert.equal({ said(ana), said(bo) }, { "Next.", "Back?" })

			-- Only so many wait, and none for who left.
			local dee = it.place.machine("dee")
			for i = 1, Game.MOST_WAITING + 2 do
				it.server:say(dee.player, `{i}`)
			end
			dee.link:enter({})
			dee.link:send({ type = "connectConfirm" })
			it.beat(2)
			assert.equal(said(dee), "3|4|5|6|7|8|9|10|11|12")
			it.server:letOut(dee.player, "Out.")
			it.server:say(dee.player, "Late.")
			it.leave(dee)
			assert.equal(it.server:say(dee.player, "Later."), false)
			assert.equal(next((it.server.game :: any).saying), nil)

			for _, case in
				{
					{ ana.player, "", "the text is empty" },
					{ ana.player, " \n", "the text is empty" },
					{ ana.player, "\255", "takes a text, in UTF-8" },
					{ ana.player, 5, "takes a text, in UTF-8" },
					{ ana.player, string.rep("a", 10001), "10000 bytes at most, not 10001" },
					{ ana.player.UserId, "Hello.", "takes a Player" },
				} :: { { any } }
			do
				assert.errors(function()
					it.server:say(case[1], case[2])
				end, case[3])
			end
			assert.equal(it.server:say(ana.player, string.rep("a", 10000)), true)
			assert.equal(#said(ana), 10000)
			it.server:stop()
			assert.equal(it.server:say(ana.player, "Hello."), false)
		end)
	end,

	["one who is told something while a world is made hears it in that"] = function()
		setup(function(it)
			it.start({ rounds = noting({}) })
			local ana = it.enter("ana")
			it.beat(1)
			it.look = 0.05
			local over = false
			coroutine.wrap(function()
				it.server:nextRound()
				over = true
			end)()
			assert.equal(over, false)
			-- It doesn't wait for the world.
			assert.equal(it.server:say(ana.player, "Soon."), true)
			assert.equal({ over, #ana.events } :: { any }, { false, 0 } :: { any })
			for _ = 1, 2000 do
				if over then
					break
				end
				it.beat(1)
			end
			assert.equal(over, true)
			it.look = 0
			it.beat(5)
			assert.equal(#ana.events, 0)
			ana.link:send({ type = "connectConfirm" })
			it.beat(2)
			assert.equal(ana.events, { { "said", "Soon." } })
		end)
	end,

	["the clients hear how the place has them come and go"] = function()
		setup(function(it)
			it.start({ rounds = noting({}) })
			assert.equal(it.place.said, { straight = false, leaves = false, menu = nil, paused = nil } :: any)
		end)
		setup(function(it)
			it.start({
				rounds = noting({}),
				straight = true,
				menu = it.Server.MENU,
				paused = it.Server.PAUSED,
				onLeave = function() end,
			})
			assert.equal(
				it.place.said,
				{ straight = true, leaves = true, menu = it.Server.MENU, paused = it.Server.PAUSED }
			)
		end)
	end,

	["the place hears of a player who is done here, and sends them elsewhere"] = function()
		setup(function(it)
			local left: { string }, inside = {}, {}
			local server
			server = it.start({
				rounds = noting({}),
				onLeave = function(player: any)
					table.insert(left, player.Name)
					table.insert(inside, #server:players())
					if player.Name == "bo" then
						error("no teleport today", 0)
					end
				end,
			})
			local ana, bo, cy = it.enter("ana"), it.enter("bo"), it.enter("cy")
			it.beat(1)
			-- Out of the world is not yet away: their client may only be about to enter again.
			ana.link:leave()
			assert.equal(left, {})
			ana.link:send({ type = "quit" })
			assert.equal({ left, inside } :: any, { { "ana" }, { 2 } } :: any)
			-- One who says no more than that is out of the world too.
			bo.link:send({ type = "quit" })
			assert.equal({ left, inside } :: any, { { "ana", "bo" }, { 2, 1 } } :: any)
			assert.equal(#it.warnings, 1)
			assert.truthy(string.find(it.warnings[1], "the place's onLeave failed: no teleport today", 1, true))
			assert.equal(names(it), { "cy" })
			-- Who never was in the world may be done here as well, by the main menu's Quit.
			local dan = it.place.machine("dan")
			dan.link:send({ type = "quit" })
			assert.equal(left, { "ana", "bo", "dan" })

			-- Someone who says it over and over is heard now and then.
			for _ = 1, 50 do
				dan.link:send({ type = "quit" })
			end
			assert.equal(#left, 4)
			it.beat(60 * 11)
			dan.link:send({ type = "quit" })
			assert.equal(#left, 5)

			-- And once the server has stopped, those who have read why.
			server:stop("closing")
			cy.link:send({ type = "quit" })
			assert.equal(left[6], "cy")
			assert.equal(#it.warnings, 1)
		end)
		-- A place that doesn't ask hears nothing, and nobody is let out.
		setup(function(it)
			it.start({ rounds = noting({}) })
			local ana = it.enter("ana")
			ana.link:send({ type = "quit" })
			assert.equal(names(it), { "ana" })
			assert.equal(it.warnings, {})
		end)
	end,

	["the place begins the next round, or another world, whenever it likes"] = function()
		setup(function(it)
			local asked: { number }, events: { any } = {}, {}
			it.start({
				rounds = noting(asked),
				onEvent = function(event: any)
					table.insert(events, event)
				end,
			})
			local ana = it.enter("ana")
			it.beat(10)
			assert.equal(it.server:nextRound(), true)
			assert.equal(asked, { 1, 2 })
			assert.equal({ it.server:status().number, it.server:status().map }, { 2, "Map 2" } :: { any })
			it.beat(1)
			assert.equal(#told(ana, "worldDataBegin"), 1)
			ana.link:send({ type = "connectConfirm" })
			it.beat(1)
			assert.equal(names(it), { "ana" })

			local other = options()
			other.map.width = 60
			assert.equal(it.server:nextRound(other, "Another"), true)
			assert.equal(
				{ Vars.world:width(), it.server:status().map, it.server:status().number },
				{
					60,
					"Another",
					3,
				} :: { any }
			)
			-- What `rounds` has for round 3 was never asked for.
			assert.equal(asked, { 1, 2 })

			-- One that can't be is the last one again.
			local ok, why = it.server:nextRound({ map = { width = 0, height = 5 } })
			assert.equal(ok, false)
			assert.truthy(type(why) == "string")
			assert.equal({ Vars.world:width(), it.server:status().number }, { 60, 4 })
			assert.equal(#it.warnings, 1)
			it.beat(1)
			assert.equal(it.server:nextRound(), true)
			assert.equal(asked, { 1, 2, 5 })
			it.beat(1)
			local worlds = {}
			for _, event in events do
				if event.type == "world" then
					table.insert(worlds, event.round)
				end
			end
			assert.equal(worlds, { 1, 2, 3, 4, 5 })
		end)
	end,

	["the place hears the rest of a round before the next one, which comes with nobody there too"] = function()
		setup(function(it)
			local events: { string }, there = {}, {}
			local wait = it.place.server.task.wait
			it.start({
				rounds = function(round: number): any
					if round == 3 then
						wait(1)
					end
					return options()
				end,
				onEvent = function(event: any)
					table.insert(events, event.type)
					if event.type == "left" then
						table.insert(there, it.server:status() ~= nil)
					end
				end,
			})
			local ana = it.enter("ana")
			it.beat(60)
			table.clear(events)
			local cy = it.enter("cy")
			assert.equal(it.server:nextRound(), true)
			-- By the time it returns.
			assert.equal(events, { "joined", "world" })
			ana.link:leave()
			cy.link:leave()
			it.beat(1)

			assert.equal(it.server:nextRound(), true)
			assert.equal(it.server:status().number, 2)
			it.beat(70)
			assert.equal(it.server:status().number, 3)

			-- Of who is let out as the server stops it hears once that is done.
			it.enter("bo")
			it.beat(1)
			table.clear(there)
			it.server:stop()
			assert.equal(there, { false })
			assert.equal(it.warnings, {})
		end)
	end,

	["a place that begins a world as it hears of one doesn't stop the server"] = function()
		setup(function(it)
			local worlds = 0
			it.start({
				rounds = noting({}),
				onEvent = function(event: any)
					if event.type == "world" then
						worlds += 1
						it.server:nextRound()
					end
				end,
			})
			for i = 1, 3 do
				it.beat(1)
				assert.equal(worlds, i)
			end
		end)
	end,

	["a world is saved, and another server goes on with it"] = function()
		local saved: buffer
		setup(function(it)
			it.start({ rounds = noting({}) })
			it.enter("ana")
			it.beat(5)
			Team.sharded:core().items:set(Vars.content:item("copper"), 321)
			Vars.state.wave = 9
			saved = it.server:save()
		end)
		setup(function(it)
			local asked: { number } = {}
			it.start({ save = saved, rounds = noting(asked) })
			assert.equal(asked, {})
			assert.equal({ it.server:status().number, it.server:status().wave }, { 1, 9 })
			assert.equal(Team.sharded:core().items:get(Vars.content:item("copper")), 321)
			it.enter("ana")
			it.beat(5)
			assert.equal(names(it), { "ana" })
			it.server:nextRound()
			assert.equal(asked, { 2 })
			assert.equal(it.server:status().wave, 1)
			-- And back to it, with what the packs may show.
			assert.equal(it.server:nextRound({ save = saved, seed = 5, planets = { "serpulo" } }, "Back"), true)
			assert.equal({ it.server:status().wave, it.server:status().map }, { 9, "Back" } :: { any })
			assert.equal(it.server.game:planets(), { "serpulo" })
			assert.equal(it.server:nextRound({ save = saved, mode = "pvp" }), false)
			assert.equal(it.server:nextRound({ save = "text" }), false)
			assert.equal(it.server:status().wave, 9)
		end)
		-- Without rounds, it begins from the save each time.
		setup(function(it)
			it.start({ save = saved })
			it.server:nextRound()
			assert.equal({ it.server:status().number, it.server:status().wave }, { 2, 9 })
			assert.equal(it.warnings, {})
		end)
	end,

	["a player keeps their looks through worlds and visits, until they leave the place"] = function()
		setup(function(it)
			it.start({ rounds = noting({}) })
			local ana, bo = it.place.machine("ana"), it.enter("bo")
			local gold = { skin = "gold", nameStyle = "royal" }
			-- What a client was told of players' looks.
			local function looks(machine: place.Machine): { any }
				local known: any = {}
				for _, packet in told(machine, "clientPacketReliable") do
					if packet.type == Appearance.TYPE then
						Appearance.read(packet.contents, known)
					end
				end
				local out = {}
				for of, look in known do
					if string.sub(of, 1, 1) == "P" then
						table.insert(out, look)
					end
				end
				return out
			end
			-- Before they come in.
			assert.equal(it.server:setAppearance({ player = ana.player }, gold), true)
			local function enter()
				it.place.now += 30
				ana.link:enter({})
				ana.link:send({ type = "connectConfirm" })
				it.beat(1)
			end
			enter()
			assert.equal(looks(ana), { gold })
			assert.equal(looks(bo), { gold })
			ana.link:leave()
			enter()
			assert.equal(looks(ana), { gold })
			it.server:nextRound()
			for _ = 1, 2 do
				it.beat(1)
				ana.link:send({ type = "connectConfirm" })
				bo.link:send({ type = "connectConfirm" })
			end
			it.beat(1)
			assert.equal(looks(ana), { gold })

			-- By their id, and taken away again.
			local id = tostring(ana.player.UserId)
			assert.equal(it.server:setAppearance({ player = id }, {}), true)
			assert.equal(it.server.game.looks, {})
			assert.equal(it.server:setAppearance({ player = id }, gold), true)
			assert.equal(next(it.server.game.looks), id)
			it.leave(ana)
			assert.equal(it.server.game.looks, {})
			-- Nothing is kept of one who isn't in the place.
			assert.equal(
				{ it.server:setAppearance({ player = ana.player }, gold) },
				{
					false,
					"no player has this id",
				} :: { any }
			)
			assert.equal(
				{ it.server:setAppearance({ player = "5" }, gold) },
				{ false, "no player has this id" } :: { any }
			)
			assert.equal(it.server.game.looks, {})
			-- What else has looks is the world's.
			local unit = it.server:players()[1].unit
			assert.equal(it.server:setAppearance({ unit = unit }, gold), true)
			assert.equal(it.server:setAppearance({ building = { x = 10, y = 10 } }, gold), true)
			assert.equal(it.server:setAppearance({ building = { x = 1, y = 1 } }, gold), false)
			assert.errors(function()
				it.server:setAppearance({ player = bo.player }, { skin = "no spaces" })
			end, "skin is an id")
			assert.equal(it.server.game.looks, {})
		end)
	end,

	["a name's style is the place's, wherever the name is"] = function()
		setup(function(it)
			local Remotes = it.place.server.load("roblox/shared/Remotes")
			local fire = { colors = { "ff0000", "ffff00" } }
			local wave = { colors = { "00ffff", "ffff00" }, moves = 4 }
			it.start({ rounds = noting({}), nameStyles = { fire = fire, wave = wave } })
			assert.equal(it.place.said.nameStyles, "fire - ff0000,ffff00\nwave 4 00ffff,ffff00")
			local ana, bo = it.place.machine("ana", "Al"), it.enter("bo")
			local function chat(machine: any): { string }
				local out = {}
				for i, packet in told(machine, "sendMessage") do
					out[i] = packet.message
				end
				return out
			end
			it.beat(1)
			told(bo, "")
			-- As they come to the place. The chat window of Roblox's goes by the player, in the main menu too.
			assert.equal(it.server:setAppearance({ player = ana.player }, { nameStyle = "fire" }), true)
			assert.equal(ana.player:GetAttribute(Remotes.NAME_STYLE), "fire")
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			it.beat(1)
			assert.equal(chat(bo), { "[accent][#ff0000]A[][#ffff00]l[][accent] has connected." })
			-- Their name itself is what it was, for commands and for the place.
			assert.equal(names(it), { "bo", "Al" })
			it.server:nextRound()
			assert.equal(it.server.game.looks[tostring(ana.player.UserId)], { nameStyle = "fire" })
			ana.link:send({ type = "connectConfirm" })
			bo.link:send({ type = "connectConfirm" })
			it.beat(2)
			told(bo, "")
			-- By their id too. One that moves stands still in the chat.
			local id = tostring(ana.player.UserId)
			assert.equal(it.server:setAppearance({ player = id }, { nameStyle = "wave" }), true)
			assert.equal(ana.player:GetAttribute(Remotes.NAME_STYLE), "wave")
			told(bo, "")
			it.leave(ana)
			it.beat(1)
			assert.equal(chat(bo), { "[accent][#00ffff]A[][#ffff00]l[][accent] has disconnected." })
			-- On their next visit they have none, until the place gives them one.
			assert.equal(it.server.game.looks, {})
			ana = it.enter("Al")
			it.beat(1)
			assert.equal(chat(bo), { "[accent]Al[accent] has connected." })
			it.server:setAppearance({ player = ana.player }, { nameStyle = "wave" })
			it.server:setAppearance({ player = ana.player }, {})
			assert.equal(ana.player:GetAttribute(Remotes.NAME_STYLE), nil)

			-- A title too, with a style and without.
			it.server:setAppearance({ player = ana.player }, { nameStyle = "fire", title = "[VIP]" })
			assert.equal(ana.player:GetAttribute(Remotes.TITLE), "[VIP]")
			it.server:nextRound()
			ana.link:send({ type = "connectConfirm" })
			bo.link:send({ type = "connectConfirm" })
			it.beat(2)
			told(bo, "")
			ana.link:leave()
			it.beat(1)
			local styled = "[#ff0000]A[][#ffff00]l[]"
			assert.equal(chat(bo), { `[accent]{styled} [#bfbfbf][[VIP][][accent] has disconnected.` })
			it.server:setAppearance({ player = ana.player }, { title = "New" })
			it.place.now += 30
			ana.link:enter({})
			ana.link:send({ type = "connectConfirm" })
			it.beat(1)
			assert.equal(chat(bo), { "[accent]Al [#bfbfbf]New[][accent] has connected." })
			assert.equal(it.server.game.world:appearance({ player = tostring(ana.player.UserId) }), { title = "New" })
			assert.errors(function()
				it.server:setAppearance({ player = ana.player }, { title = "New\nline" })
			end, "title has a letter that it can't have: U+000A")
			-- What was wrong has changed nothing.
			assert.equal(ana.player:GetAttribute(Remotes.TITLE), "New")
			it.server:setAppearance({ player = ana.player }, {})
			assert.equal(ana.player:GetAttribute(Remotes.TITLE), nil)

			-- One that there isn't is told of.
			assert.errors(function()
				it.server:setAppearance({ player = ana.player }, { nameStyle = "gold" })
			end, `the option "nameStyles" has no "gold"`)
			assert.equal(ana.player:GetAttribute(Remotes.NAME_STYLE), nil)
			assert.equal(it.warnings, {})
		end)
		setup(function(it)
			for _, case in
				{
					{ "fire", `the option "nameStyles" is a table, not a string` },
					{ { fire = { colors = { "0000ff" } } }, "too dark to read on every floor" },
				} :: { { any } }
			do
				local ok, why = pcall(it.Server.start, { rounds = noting({}), nameStyles = case[1] })
				assert.equal(ok, false)
				assert.truthy(string.find(why :: any, case[2], 1, true), why :: any)
			end
			-- And nothing had begun.
			assert.equal(it.place.said, nil)
			it.start({ rounds = noting({}) })
			assert.equal(it.place.said.nameStyles, nil)
		end)
	end,

	["the place says when its worlds have music, and nothing else than what there is"] = function()
		setup(function(it)
			for _, case in
				{
					{ "loud", `the option "music" is "always" or "sometimes"` },
					{ true, `the option "music" is a string, not a boolean` },
				} :: { { any } }
			do
				local ok, why = pcall(it.Server.start, { rounds = noting({}), music = case[1] })
				assert.equal(ok, false)
				assert.truthy(string.find(why :: any, case[2], 1, true), why :: any)
			end
			assert.equal(it.place.said, nil)
			it.start({ rounds = noting({}), music = "sometimes" })
			assert.equal(it.place.said.music, "sometimes")
		end)
		setup(function(it)
			it.start({ rounds = noting({}) })
			assert.equal(it.place.said.music, nil)
		end)
	end,

	["a team's things keep their skins from round to round, and a skin that can't be is an error"] = function()
		setup(function(it)
			it.start({ rounds = noting({}), skins = { lava = { colors = { "000000", "ff0000" } } } })
			assert.equal(it.place.said.skins, "lava - 0 000000,ff0000 -")
			it.enter("ana")
			it.beat(1)
			local team = { team = "sharded" }
			assert.equal(it.server:setAppearance(team, { turrets = "lava" }), true)
			local first = it.server.game.world
			assert.equal(first:appearance(team), { turrets = "lava" })
			it.server:nextRound()
			it.beat(2)
			assert.truthy(it.server.game.world ~= first)
			assert.equal(it.server.game.world:appearance(team), { turrets = "lava" })
		end)
		setup(function(it)
			local ok, why = pcall(it.Server.start, { rounds = noting({}), skins = { lava = { colors = {} } } })
			assert.equal(ok, false)
			assert.truthy(string.find(why :: any, `the skin "lava" needs colors`, 1, true), why :: any)
			assert.equal(it.place.said, nil)
		end)
	end,

	["a server that stops lets everyone out, saves their files and is gone"] = function()
		setup(function(it)
			local events: { string } = {}
			it.start({
				rounds = noting({}),
				store = it.Server.dataStore("Mine"),
				onEvent = function(event: any)
					table.insert(events, event.type)
				end,
			})
			assert.equal((it :: any).dataName, "Mine")
			local ana, bo = it.enter("ana"), it.enter("bo")
			local get = it.place.functions.RodustryKept.OnServerInvoke
			assert.equal({ select(2, get(ana.player, 1)) }, { 1, true } :: { any })
			local KeptFiles = it.place.server.load("roblox/shared/KeptFiles")
			for _, chunk in KeptFiles.packChanges({ { name = "settings.bin", bytes = buffer.create(3) } }) do
				(it :: any).keeping:fire(ana.player, chunk)
			end
			it.beat(1)
			it.server:stop("Back tomorrow.")
			assert.equal({ reasons(ana), reasons(bo) }, { { "Back tomorrow." }, { "Back tomorrow." } })
			assert.equal({ events[#events - 1], events[#events] }, { "left", "left" })
			local saved = it.data[`player_{ana.player.UserId}`]
			assert.equal({ saved.files["settings.bin"], saved.holder }, { "AAAA", nil } :: { any })
			-- From here on there is nothing to have.
			assert.equal({ it.server:status(), it.server:save() }, {})
			assert.equal(it.server:players(), {})
			assert.equal(it.server:letOut(ana.player, "Again."), false)
			assert.equal(it.server:nextRound(), false)
			assert.equal(it.server:setAppearance({ player = ana.player }, {}), false)
			it.beat(20 * 60)
			ana.link:enter({})
			ana.link:leave()
			assert.equal(#ana.packets, 0)
			it.leave(ana)
			-- And no files are held that nobody would save.
			assert.equal({ select(2, get(bo.player, 1)) }, { 1, false } :: { any })
			assert.equal(it.data[`player_{bo.player.UserId}`], nil)
			-- Again is no more, and so is Roblox's own close.
			it.server:stop()
			for _, close in it.closing do
				close()
			end
			assert.equal(it.warnings, {})
			local world = Api.createWorld(options())
			world:close()
		end)
	end,

	["a place may stop the server as it hears of something"] = function()
		setup(function(it)
			it.start({
				rounds = noting({}),
				onEvent = function(event: any)
					if event.type == "roundOver" then
						it.server:stop()
					end
				end,
			})
			local ana = it.enter("ana")
			it.beat(1)
			lose()
			it.beat(5)
			assert.equal(it.server:status(), nil)
			assert.equal(reasons(ana), { "The server has stopped." })
			assert.equal(it.warnings, {})
		end)
	end,

	["a place that keeps no files says so, and it is no fault"] = function()
		setup(function(it)
			it.start({ rounds = noting({}) })
			local ana = it.enter("ana")
			local get = it.place.functions.RodustryKept.OnServerInvoke
			assert.equal({ select(2, get(ana.player, 1)) }, { 1, false, true } :: { any })
			it.beat(10 * 60)
			it.leave(ana)
			assert.equal(it.warnings, {})
			assert.equal(it.data, {})
		end)
	end,

	["a game that fails for good says so, and another world gets it going"] = function()
		setup(function(it)
			local failed: { any } = {}
			it.start({
				rounds = noting({}),
				onEvent = function(event: any)
					if event.type == "failed" then
						table.insert(failed, event)
					end
				end,
			})
			local ana = it.enter("ana")
			it.beat(1)
			local logic = Vars.logic
			local update = logic.update
			logic.update = function()
				error("a fault of the game's", 0)
			end
			for _ = 1, 5 do
				it.beat(1)
				ana.link:send({ type = "connectConfirm" })
			end
			it.beat(10)
			assert.equal(#failed, 1)
			assert.truthy(string.find(failed[1].problem, "a fault of the game's", 1, true) ~= nil)
			logic.update = update
			local number = it.server:status().number
			it.beat(5)
			assert.equal(it.server:status().number, number)
			assert.equal(it.server:nextRound(), true)
			it.beat(1)
			ana.link:send({ type = "connectConfirm" })
			it.beat(5)
			assert.equal(it.server:status().number, number + 1)
			assert.equal(it.server:status().tick, 5)
			-- Its first fault is a first one again.
			logic.update = function()
				error("a fault of the game's", 0)
			end
			it.beat(1)
			logic.update = update
			assert.equal(it.server:status().number, number + 2)
			assert.equal(#failed, 1)
		end)
	end,

	["a world that failed isn't saved while the next one has yet to be thought of"] = function()
		setup(function(it)
			local wait = it.place.server.task.wait
			it.start({
				rounds = function(round: number): any
					if round > 1 then
						wait(1)
					end
					return options()
				end,
			})
			local ana = it.enter("ana")
			it.beat(1)
			local logic = Vars.logic
			local update = logic.update
			logic.update = function()
				error("a fault of the game's", 0)
			end
			it.beat(1)
			logic.update = update
			assert.equal(it.server:save(), nil)
			local tick = it.server:status().tick
			-- Who comes now is let into the next.
			local bo = it.enter("bo")
			assert.equal(#bo.packets, 0)
			it.beat(30)
			assert.equal(it.server:status().tick, tick)
			it.beat(40)
			for _ = 1, 2 do
				ana.link:send({ type = "connectConfirm" })
				bo.link:send({ type = "connectConfirm" })
				it.beat(1)
			end
			assert.equal(it.server:status().number, 2)
			assert.equal(names(it), { "ana", "bo" })
			assert.truthy(it.server:save() ~= nil)
		end)
	end,

	["players who all come at once get the world one after another, and it doesn't wait for them"] = function()
		setup(function(it)
			it.start({ rounds = noting({}) })
			local machines = {}
			for i = 1, 16 do
				machines[i] = it.place.machine(`player{i}`)
				machines[i].link:enter({})
			end
			local function loaded(): number
				local count = 0
				for _, machine in machines do
					count += if #machine.packets > 0 then 1 else 0
				end
				return count
			end
			assert.equal(loaded(), 5)
			-- One who doesn't want to wait, and one who is in line and leaves the place.
			machines[7].link:leave()
			it.leave(machines[8])
			for tick = 1, 9 do
				it.beat(1)
				assert.equal(loaded(), 5 + tick)
				assert.equal(it.server:status().tick, tick)
			end
			assert.equal(#machines[7].packets + #machines[8].packets, 0)
			for _, machine in machines do
				machine.link:send({ type = "connectConfirm" })
			end
			assert.equal(#it.server:players(), 14)

			-- Those who come as a new round begins are after those who go along, and the world stands still for the latter alone.
			it.server:nextRound()
			local late = {}
			for i = 1, 8 do
				late[i] = it.place.machine(`late{i}`)
				late[i].link:enter({})
			end
			it.beat(14)
			assert.equal(it.server:status().tick, 0)
			local function waiting(): number
				local count = 0
				for _, machine in late do
					count += if #machine.packets == 0 then 1 else 0
				end
				return count
			end
			assert.equal(waiting(), 3)
			it.beat(3)
			assert.equal({ it.server:status().tick, waiting() }, { 3, 0 })
			assert.equal(it.warnings, {})
		end)
	end,

	["a client is sent only what has changed, once it says what came"] = function()
		setup(function(it)
			it.start({ rounds = noting({}) })
			local ana = it.enter("ana")
			local function snapshots(): number
				local bytes = 0
				table.clear(ana.packets)
				it.beat(36)
				for _, data in ana.packets do
					if buffer.readu8(data, 0) == EntityDeltas.PACKET then
						assert.truthy(ana.read(data) ~= nil)
						bytes += buffer.len(data)
					end
				end
				return bytes
			end
			local whole = snapshots()
			ana.confirm()
			local less = snapshots()
			assert.truthy(less > 0 and less < whole / 2, `{less} of {whole}`)
		end)
	end,

	["what is still on its way from one who has left the place brings nobody back"] = function()
		setup(function(it)
			local quits = 0
			it.start({
				rounds = noting({}),
				store = it.Server.dataStore(),
				onLeave = function()
					quits += 1
				end,
			})
			local ana = it.enter("ana")
			it.beat(1)
			local get = it.place.functions.RodustryKept
			assert.equal(select(3, get.OnServerInvoke(ana.player, 1)), true)
			it.leave(ana)
			ana.link:enter({})
			ana.link:send({ type = "quit" })
			assert.equal({ #it.server.game.seats, quits }, { 0, 0 })
			assert.equal({ get.OnServerInvoke(ana.player, 1) } :: any, { nil, 0, false } :: any)
			assert.equal(next(it.server.kept.shelves), nil)
			-- No server holds their files, or the next one would wait for this one.
			local json = it.data[`player_{ana.player.UserId}`]
			assert.equal(json ~= nil and json.holder, nil)
		end)
	end,

	["a world's own content packs have their sprites there for its players, and the next world has its own"] = function()
		setup(function(it)
			it.start({
				rounds = function(round: number): any
					return {
						map = { width = 50, height = 50, blocks = { { block = "core-shard", x = 10, y = 10 } } },
						packs = if round == 3
							then nil
							else {
								`\{"name": "tin", "content": [\{"type": "item", "name": "tin", "data": \{"color": "aabbcc"}}], "sprites": \{"tin": \{"image": "rbxassetid://{round}", "width": 32, "height": 32}}}`,
							},
					}
				end,
			})
			local ana = it.enter("ana")
			local get = it.place.functions.RodustryPacks
			local function tin(): (any, string?)
				local listed = get.OnServerInvoke(ana.player)
				if #listed == 0 then
					return listed
				end
				return listed, get.OnServerInvoke(ana.player, listed[1].name).sprites["dp-tin"].image
			end
			assert.equal({ tin() }, { { { name = "", key = "1" } }, "rbxassetid://1" } :: any)
			it.server:nextRound()
			assert.equal({ tin() }, { { { name = "", key = "2" } }, "rbxassetid://2" } :: any)
			it.server:nextRound()
			assert.equal({ tin() }, { {} } :: any)
			assert.equal(it.warnings, {})
		end)
	end,

	["who is an admin is for the place to say, and nobody is if it doesn't"] = function()
		setup(function(it)
			it.start({
				rounds = noting({}),
				most = 1,
				mayEnter = function(player: any): boolean
					return player.Name ~= "bo"
				end,
			})
			local bo = it.enter("bo")
			assert.equal(reasons(bo), { "You can't enter this world now." })
			-- One who was turned away isn't there to be let out, nor told twice.
			assert.equal(it.server:letOut(bo.player, "Again."), false)
			assert.equal(reasons(bo), {})
			local ana = it.enter("ana")
			assert.equal(it.server:players()[1].admin, false)
			assert.equal(it.server:letOut(ana.player, "Bye."), true)
			assert.equal(it.server:letOut(ana.player, "Bye."), false)
		end)
	end,

	["one who is no admin any more has no admin tools on their next visit"] = function()
		setup(function(it)
			local admins = { ana = true }
			it.start({
				rounds = options,
				isAdmin = function(player: any): boolean
					return admins[player.Name] == true
				end,
			})
			local ana, bo = it.enter("ana"), it.enter("bo")
			assert.equal(it.server:players()[1].admin, true)
			assert.equal(it.server:players()[2].admin, false)
			it.leave(ana)
			it.leave(bo)
			admins = { bo = true }
			it.enter("ana")
			it.enter("bo")
			assert.equal(it.server:players()[1].admin, false)
			assert.equal(it.server:players()[2].admin, true)
		end)
	end,

	["it says how often its snapshots come, also when that changes"] = function()
		setup(function(it)
			it.start({ rounds = options })
			it.enter("ana")
			local function said(): any
				return it.place.remotes.About:GetAttribute("Interval")
			end
			assert.equal(said(), 200)
			-- Many units are as if each player could be sent less.
			local Game = it.place.server.load("roblox/server/Game")
			local bytes = Game.SNAPSHOT_BYTES
			-- What a client gets in all is to stay under 30 KB a second.
			assert.truthy(bytes <= 28000, tostring(bytes))
			Game.SNAPSHOT_BYTES = 100
			it.beat(130)
			local many = said()
			Game.SNAPSHOT_BYTES = bytes
			assert.truthy(many > 200, tostring(many))
			it.beat(400)
			assert.equal(said(), 200)
		end)
	end,

	["they come as often when each is written in parts, as all of its bytes count"] = function()
		local intervals = {}
		for _, parts in { 1, 3 } do
			setup(function(it)
				it.start({ rounds = options })
				local Connections = it.place.server.load("src/api/Connections")
				Connections.PARTS, Connections.PARTS_FROM = parts, 1
				it.enter("ana")
				local itsVars, itsTeam =
					it.place.server.load("src/core/Vars"), it.place.server.load("src/core/game/Team")
				for i = 1, 40 do
					itsVars.content:unit("flare"):spawn(itsTeam.sharded, 60 + i % 8 * 20, 60 + i // 8 * 20)
				end
				local Game = it.place.server.load("roblox/server/Game")
				local bytes = Game.SNAPSHOT_BYTES
				Game.SNAPSHOT_BYTES = 1500
				local all, times = 0, 0
				it.beat(130)
				-- What each asks for differs a little.
				for _ = 1, 30 do
					it.beat(20)
					all += it.place.remotes.About:GetAttribute("Interval")
					times += 1
				end
				Game.SNAPSHOT_BYTES = bytes
				table.insert(intervals, all / times)
			end)
		end
		assert.truthy(intervals[1] > 220 and intervals[1] < 1000, `{intervals[1]}`)
		assert.near(intervals[2], intervals[1], intervals[1] * 0.2)
	end,

	["besides its world a server has its players' files, the filter and its name"] = function()
		setup(function(it)
			it.start({
				rounds = function(): any
					local made = options()
					table.insert(made.map.blocks, { block = "message", x = 14, y = 10 })
					return made
				end,
				store = it.Server.dataStore(),
			})
			assert.truthy(string.find(buffer.tostring(it.server.game:about()), "Rodustry", 1, true))
			for _, name in { "RodustryFiles", "RodustryPrinted", "RodustryPacks", "RodustryKept" } do
				assert.truthy(it.place.functions[name] ~= nil, name)
			end

			-- What a player writes too often is taken back.
			local ana = it.enter("ana")
			for _, text in { "a", "b" } do
				ana.link:send({ type = "tileConfig", build = { x = 14, y = 10 }, value = text })
			end
			assert.equal(ana.events, { { "textRefused", "soon" } })
			table.clear(ana.events)

			-- Their files are saved now and then, whatever the place does.
			local key = `player_{ana.player.UserId}`
			local KeptFiles = it.place.server.load("roblox/shared/KeptFiles")
			local function change(name: string, size: number)
				for _, chunk in KeptFiles.packChanges({ { name = name, bytes = buffer.create(size) } }) do
					(it :: any).keeping:fire(ana.player, chunk)
				end
			end
			it.place.functions.RodustryKept.OnServerInvoke(ana.player, 1)
			change("a", 3)
			assert.equal(next(it.data[key].files), nil)
			it.beat(40 * 60)
			assert.equal(it.data[key].files.a, "AAAA")

			-- One there is no room for is told, and it alone.
			change("large", 3000000)
			assert.equal(#ana.events, 1)
			assert.equal(ana.events[1][1], "notKept")
			table.clear(ana.events)

			-- And as they leave, or as the server closes, whichever is first.
			local bo = it.enter("bo")
			it.place.functions.RodustryKept.OnServerInvoke(bo.player, 1)
			change("b", 3)
			it.leave(ana)
			assert.equal({ it.data[key].files.b, it.data[key].holder }, { "AAAA", nil } :: { any })
			local other = `player_{bo.player.UserId}`
			assert.truthy(it.data[other].holder ~= nil)
			assert.equal(#it.closing, 1)
			it.closing[1]()
			assert.equal(it.data[other].holder, nil)
			assert.equal(it.warnings, {})
		end)
	end,

	["a place says how many schematics a player may keep, and hears of who wants more"] = function()
		setup(function(it)
			local may: { [string]: any } = { ana = 1 }
			local heard: { any } = {}
			it.start({
				rounds = noting({}),
				store = it.Server.dataStore(),
				mostSchematics = function(player: any): any
					return may[player.Name]
				end,
				onEvent = function(event: any)
					if event.type == "schematicsFull" then
						table.insert(heard, event)
					end
				end,
			})
			local KeptFiles = it.place.server.load("roblox/shared/KeptFiles")
			local ana, bo = it.enter("ana"), it.enter("bo")
			local get = it.place.functions.RodustryKept.OnServerInvoke
			local function keeps(machine: any, files: { string })
				local changes = {}
				for i, name in files do
					changes[i] = { name = `schematics/{name}.msch`, bytes = buffer.create(3) }
				end
				for _, chunk in KeptFiles.packChanges(changes) do
					(it :: any).keeping:fire(machine.player, chunk)
				end
			end
			assert.equal({ select(2, get(ana.player, 1)) }, { 1, true, nil, 1 } :: { any })
			assert.equal((select(5, get(bo.player, 1))), nil)
			keeps(bo, { "a", "b", "c" })
			keeps(ana, { "a", "b" })
			assert.equal(ana.events[#ana.events], { "notKept", { name = "schematics/b.msch", most = 1 } } :: any)
			assert.equal(get(ana.player, KeptFiles.MORE, 1), 1)
			it.beat(10)
			assert.equal(#heard, 2)
			for _, event in heard do
				assert.equal(
					{ event.player, event.count, event.most },
					{ tostring(ana.player.UserId), 1, 1 } :: { any }
				)
				assert.equal(type(event.tick), "number")
			end
			-- They are given more, and it counts at once.
			may.ana = 2
			assert.equal(get(ana.player, KeptFiles.MORE, 1), 2)
			assert.equal(ana.events[#ana.events], { "mostSchematics", 2 } :: any)
			keeps(ana, { "b" })
			it.beat(10)
			assert.equal(#heard, 2)
			assert.equal(#bo.events, 0)
			it.leave(ana)
			assert.truthy(it.data[`player_{ana.player.UserId}`].files["schematics/b.msch"] ~= nil)
			assert.equal(it.warnings, {})
		end)
	end,

	["the playlist and the packs are there for a place too"] = function()
		setup(function(it)
			local storage = it.place.server.services.ServerStorage
			it.start({
				rounds = it.Server.playlist({ mode = "sandbox", seed = 4 }),
				packs = it.Server.packsIn(storage:FindFirstChild("Nothing")),
			})
			assert.equal(it.server:status().map, "Ridges")
			assert.equal(it.server.game:about() ~= nil, true)
			assert.equal(it.place.functions.RodustryPacks.OnServerInvoke({ UserId = 1 }), {})
			assert.equal(it.Server.playlist()(1).mode, "survival")
		end)
		setup(function(it)
			local sprites = { button = { image = "rbxassetid://1", width = 32, height = 32 } }
			it.start({ rounds = noting({}), name = "Ana's place", packs = { { name = "mine", sprites = sprites } } })
			assert.truthy(string.find(buffer.tostring(it.server.game:about()), "Ana's place", 1, true))
			local packs = it.place.functions.RodustryPacks
			assert.equal(packs.OnServerInvoke({ UserId = 1 })[1].name, "mine")
			assert.equal(packs.OnServerInvoke({ UserId = 1, FindFirstChild = function() end }, "mine").sprites, sprites)
		end)
	end,

	["players talk with everyone, or with their team, and nobody hears themselves"] = function()
		setup(function(it: Hosted)
			local world = it.place.server
			local here: { any } = {}
			world.services.Players.GetPlayers = function(): { any }
				return table.clone(here)
			end
			local rollout, access = roblox.Enum.AudioApiRollout, roblox.Enum.AccessModifierType
			world.services.VoiceChatService = { UseAudioApi = rollout.Enabled, EnableDefaultVoice = false }
			local devices: { [any]: any }, wires, speakers = {}, {}, nil :: any
			function world.makers.AudioDeviceInput(): any
				return setmetatable({
					SetUserIdAccessList = function(self: any, ids: { number })
						self.asked, self.ids = (self.asked or 0) + 1, ids
					end,
				}, {
					__newindex = function(self: any, name: string, value: any)
						rawset(self, name, value)
						if name == "Parent" then
							-- Settled before anyone could hear it.
							assert.equal({ value == self.Player, self.ids ~= nil }, { true, true })
							devices[value] = self
						end
					end,
				})
			end
			function world.makers.AudioDeviceOutput(): any
				speakers = {}
				return speakers
			end
			function world.makers.Wire(): any
				local wire = {}
				table.insert(wires, wire)
				return wire
			end
			assert.errors(function()
				it.Server.start({ rounds = options, voice = "loudly" })
			end, `the option "voice" is "everyone" or "team"`)

			it.start({ rounds = options, voice = "team" })
			assert.equal({ #it.warnings, speakers.Parent == world.services.SoundService }, { 0, true } :: { any })
			local ana, bo, cy = it.enter("Ana", 1).player, it.enter("Bo", 2).player, it.enter("Cy", 3).player
			-- In the place, and not in the world.
			local dee: any = { UserId = 4 }
			here = { ana, bo, cy, dee }
			it.beat(70)
			local function heard(player: any): any
				local device = devices[player]
				assert.equal(device.AccessType, access.Allow)
				return device.ids
			end
			assert.equal({ heard(ana), heard(bo), heard(cy), heard(dee) }, { { 2, 3 }, { 1, 3 }, { 1, 2 }, {} })
			assert.equal(#wires, 4)
			for _, wire in wires do
				assert.equal({ wire.TargetInstance == speakers, wire.Parent == wire.SourceInstance }, { true, true })
			end

			-- Said again only when it changes.
			it.beat(130)
			assert.equal(devices[ana].asked, 1)
			Groups.player:each(function(one: any)
				if one.name == "Bo" then
					one:setTeam(Team.crux)
				end
			end)
			it.beat(70)
			assert.equal({ heard(ana), heard(bo), heard(cy) }, { { 3 }, {}, { 1 } })

			-- Who comes back has a new one.
			here = { bo, cy }
			it.beat(70)
			local old = devices[ana]
			here = { ana, bo, cy }
			it.beat(70)
			assert.equal(devices[ana] ~= old, true)
		end)
	end,

	["with voice for everyone, whoever is in the place is heard, and a place that isn't set up for it reads so"] = function()
		setup(function(it: Hosted)
			local world = it.place.server
			local ana: any = { UserId = 1 }
			world.services.Players.GetPlayers = function(): { any }
				return { ana }
			end
			world.services.VoiceChatService =
				{ UseAudioApi = roblox.Enum.AudioApiRollout.Automatic, EnableDefaultVoice = true }
			local device: any = {
				SetUserIdAccessList = function(self: any, ids: { number })
					self.ids = ids
				end,
			}
			function world.makers.AudioDeviceInput(): any
				return device
			end
			function world.makers.AudioDeviceOutput(): any
				return {}
			end
			function world.makers.Wire(): any
				return {}
			end
			it.start({ rounds = options, voice = "everyone" })
			assert.equal(#it.warnings, 1)
			assert.truthy(string.find(it.warnings[1], "UseAudioApi", 1, true))
			assert.equal(
				{ device.AccessType, device.ids, device.Parent } :: { any },
				{ roblox.Enum.AccessModifierType.Deny, { 1 }, ana } :: { any }
			)
		end)
	end,
})
