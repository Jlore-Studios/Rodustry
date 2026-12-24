--!strict
-- Rodustry: original file (GPL-3.0).
-- Those whom a place lets in to watch only (docs/API.md, "Who watches"): who they are, whom they follow, when they are let
-- out, and that a round goes on as if they weren't there.

local assert = require("../assert")
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local hosted = require("./hosted")
local keep = require("../keep")
local messaging = require("./messaging")
local place = require("./place")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any
local WatchNews = require("../../src/net/WatchNews")

type Hosted = hosted.Hosted

-- What the calls of this name that a machine has heard since the last time say, and forgets all it has heard.
local function told(machine: place.Machine, call: string): { any }
	local out = {}
	for _, data in machine.packets do
		local packet = machine.read(data)
		if packet ~= nil and packet.call == call then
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

-- Everyone in the world: a name, and of one who watches whom they follow, too.
local function names(it: Hosted): { string }
	local out, byId = {}, {}
	for i, info in it.server:players() do
		byId[info.id] = info.name
		out[i] = if info.watcher then `{info.name} > {byId[info.watches] or "?"}` else info.name
	end
	return out
end

local function idOf(machine: place.Machine): string
	return tostring(machine.player.UserId)
end

type Answers = { [string]: any }

-- A place whose mayEnter answers true, and with it what `answers` has for a player's name. events hears what is told.
local function begin(it: Hosted, answers: Answers, more: any?): { any }
	local events: { any } = {}
	local options: any = {
		rounds = function(round: number): (any, string?)
			return hosted.options(), `Map {round}`
		end,
		mayEnter = function(player: any): (boolean, any)
			return true, answers[player.Name]
		end,
		onEvent = function(event: any)
			table.insert(events, event)
		end,
	}
	for name, value in more or {} do
		options[name] = value
	end
	it.start(options)
	return events
end

local function count(events: { any }, kind: string): number
	local n = 0
	for _, event in events do
		n += if event.type == kind then 1 else 0
	end
	return n
end

local function confirm(it: Hosted, ...: place.Machine)
	it.beat(1)
	for _, machine in { ... } do
		machine.link:send({ type = "connectConfirm" })
	end
	it.beat(1)
end

-- A round of one of Rodustry's own modes, which one watches, up to its last player's leaving.
local function playsAlone(mode: string)
	hosted.setup(function(it)
		local answers: Answers = {}
		local events = begin(it, answers, { rounds = it.Server.playlist({ mode = mode, seed = 3 }) })
		local ana, bo = it.enter("ana"), it.enter("bo")
		it.beat(2)
		local teams = it.server:status().teams
		answers.wil = { watch = ana.player.UserId }
		local wil = it.enter("wil")
		it.beat(130)
		assert.equal(names(it), { "ana", "bo", "wil > ana" })
		local round = it.server:status().round
		assert.truthy(round ~= nil)
		if mode == "hexPvp" then
			assert.equal(it.server:status().teams, teams)
			local rule = told(wil, "setRule")
			assert.truthy(string.find(rule[1].jsonData, "Their hexes: [accent]1[]", 1, true), rule[1].jsonData)
		end
		-- With the last ones who play the world stands still.
		it.leave(bo)
		it.beat(1)
		it.leave(ana)
		it.beat(2)
		assert.equal(names(it), {})
		for _, event in events do
			for _, row in event.placements or {} do
				assert.truthy(row.player ~= idOf(wil))
			end
		end
		assert.equal(it.warnings, {})
	end)
end

return keep({ Core, Vars, FileSystem.current }, {
	["the place lets somebody in to watch, who counts for nothing"] = function()
		hosted.setup(function(it)
			local answers: Answers = {}
			local events = begin(it, answers, { most = 2, mostWatchers = 1 })
			local ana = it.enter("ana")
			answers.wil = { watch = ana.player.UserId }
			answers.xia = { watch = idOf(ana) }
			it.beat(1)
			table.clear(ana.packets)
			local wil = it.enter("wil")
			it.beat(2)
			assert.equal(names(it), { "ana", "wil > ana" })
			local info = it.server:players()[2]
			assert.truthy(rawequal(info.player, wil.player))
			assert.equal(
				{ info.id, info.team, info.admin, info.watcher, info.watches, info.unit },
				{ idOf(wil), "derelict", false, true, idOf(ana), nil } :: { any }
			)
			local joined = events[#events]
			assert.equal(
				{ joined.type, joined.player, joined.watcher, joined.watches },
				{ "joined", idOf(wil), true, idOf(ana) } :: { any }
			)
			-- Nobody reads in the chat that they came.
			assert.equal(#told(ana, "sendMessage"), 0)
			-- They have a number of their own, and the players have theirs.
			assert.equal(reasons(it.enter("xia")), { "This server has no room for more who watch." })
			it.enter("bo")
			assert.equal(reasons(it.enter("cy")), { "playerLimit" })
			assert.equal(names(it), { "ana", "bo", "wil > ana" })

			-- What they do is refused.
			local before = it.server.game.world:hash()
			wil.link:send({ type = "chat", message = "hello" })
			wil.link:send({ type = "play" })
			wil.link:send({ type = "watch", step = 1 })
			wil.link:send({ type = "tileTap", tile = { x = 10, y = 10 } })
			assert.equal(it.server.game.world:hash(), before)
			it.beat(2)
			assert.equal(names(it), { "ana", "bo", "wil > ana" })
			assert.equal(count(events, "chat"), 0)

			assert.equal(it.server:say(wil.player, "Quiet, please."), true)
			assert.equal(wil.events[#wil.events], { "said", "Quiet, please." } :: any)
			assert.equal(it.server:letOut(wil.player, "Enough."), true)
			assert.equal(reasons(wil), { "Enough." })
			local left = events[#events]
			assert.equal(
				{ left.type, left.player, left.watcher, left.watches, left.reason },
				{ "left", idOf(wil), true, idOf(ana), "Enough." } :: { any }
			)
			assert.equal(it.warnings, {})
		end)
	end,

	["whom they would watch has to be there, and what the place says has to make sense"] = function()
		hosted.setup(function(it)
			local answers: Answers = {}
			begin(it, answers)
			local Game = it.place.server.load("roblox/server/Game")
			answers.wil = {}
			assert.equal(reasons(it.enter("wil")), { Game.NOBODY })
			local ana = it.enter("ana")
			for i, watches in
				{ { watch = 999 }, { watch = "x" }, { watch = false }, { player = 5 }, { everything = 1 } } :: { any }
			do
				answers[`w{i}`] = watches
				assert.equal(reasons(it.enter(`w{i}`)), { if i == 1 then Game.NOT_THERE else Game.UNSURE }, `{i}`)
			end
			assert.equal(#it.warnings, 4)
			local wil = it.enter("wil")
			it.beat(2)
			assert.equal(names(it), { "ana", "wil > ana" })
			-- One who only watches is nobody to watch, and nobody watches themselves.
			answers.xia = { watch = wil.player.UserId }
			assert.equal(reasons(it.enter("xia")), { Game.NOT_THERE })
			assert.equal(
				{ it.server:watch(ana.player, { watch = ana.player.UserId }) },
				{ false, Game.NOT_THERE } :: { any }
			)
			assert.equal({ it.server:watch(ana.player, {}) }, { false, Game.NOBODY } :: { any })
			assert.equal(
				{ it.server:watch(it.place.machine("yi").player, false) },
				{ false, "the player isn't in the world" } :: { any }
			)
			assert.errors(function()
				it.server:watch(wil.player, { watch = 0.5 })
			end, "whom one watches is a user id")
			assert.errors(function()
				it.server:watch(wil.player, nil)
			end, "a table, or false")
			assert.errors(function()
				it.server:watch(idOf(wil), {})
			end, "watch takes a Player")
			assert.equal(names(it), { "ana", "wil > ana" })
		end)
	end,

	["whoever watches is let out as the one they watch leaves, and not before"] = function()
		hosted.setup(function(it)
			local answers: Answers = {}
			local events = begin(it, answers)
			local Game = it.place.server.load("roblox/server/Game")
			local ana = it.enter("ana")
			it.enter("bo")
			answers.wil = { watch = ana.player.UserId }
			answers.xia = { watch = ana.player.UserId, canStep = true }
			answers.yi = { watch = ana.player.UserId, everything = true }
			local wil, xia, yi = it.enter("wil"), it.enter("xia"), it.enter("yi")
			it.beat(70)
			assert.equal(names(it), { "ana", "bo", "wil > ana", "xia > ana", "yi > ana" })
			-- One who loads the world again hasn't left.
			ana.link:enter({})
			it.beat(3)
			assert.equal(names(it), { "bo", "wil > ?", "xia > bo", "yi > ?" })
			ana.link:send({ type = "connectConfirm" })
			it.beat(1)
			assert.equal(names(it), { "bo", "ana", "wil > ana", "xia > ana", "yi > ana" })

			-- Nor has one who lost.
			for _, player in it.server.game.world:players() do
				if player.id == idOf(ana) then
					for _, con in Vars.net:getConnections() do
						if con.uuid == player.id then
							con.player:setTeam(Team.derelict)
						end
					end
				end
			end
			it.beat(1)
			assert.equal(names(it)[3], "wil > ana")

			for _, machine in { wil, xia, yi } do
				table.clear(machine.packets)
			end
			it.leave(ana)
			it.beat(1)
			assert.equal(names(it), { "bo", "xia > bo", "yi > ?" })
			assert.equal(reasons(wil), { Game.GONE })
			local last = events[#events]
			assert.equal({ last.type, last.player, last.reason }, { "left", idOf(wil), Game.GONE })
		end)
	end,

	["one who may step does so, and is let out once nobody is left"] = function()
		hosted.setup(function(it)
			local answers: Answers = { wil = { canStep = true }, xia = { canStep = true, everything = true } }
			begin(it, answers)
			local Game = it.place.server.load("roblox/server/Game")
			local ana, bo = it.enter("ana"), it.enter("bo")
			local wil, xia = it.enter("wil"), it.enter("xia")
			it.beat(1)
			assert.equal(names(it), { "ana", "bo", "wil > ana", "xia > ?" })
			wil.link:send({ type = "watch", step = 1 })
			xia.link:send({ type = "watch", step = -1 })
			it.beat(1)
			assert.equal(names(it), { "ana", "bo", "wil > bo", "xia > bo" })
			-- They follow the same one into the next round.
			it.server:nextRound()
			it.beat(4)
			confirm(it, ana, bo, wil, xia)
			assert.equal(names(it), { "ana", "bo", "wil > bo", "xia > bo" })
			it.leave(bo)
			it.beat(1)
			assert.equal(names(it), { "ana", "wil > ana", "xia > ana" })
			table.clear(wil.packets)
			it.leave(ana)
			it.beat(1)
			assert.equal(names(it), { "xia > ?" })
			assert.equal(reasons(wil), { Game.NOBODY })
		end)
	end,

	["a player is made to watch, and to play again"] = function()
		hosted.setup(function(it)
			local events = begin(it, {}, { most = 2 })
			local ana, bo = it.enter("ana"), it.enter("bo")
			it.beat(1)
			local units = it.server:status().units
			table.clear(bo.packets)
			assert.equal({ it.server:watch(bo.player, { watch = ana.player.UserId, canPlay = true }) }, { true } :: any)
			it.beat(1)
			local heard = {}
			for i, data in bo.packets do
				local packet = bo.read(data)
				heard[i] = packet.call or packet.kind.name
			end
			assert.equal(heard[1], "worldDataBegin")
			assert.truthy(
				table.find(heard, "WorldStream") or table.find(heard, "StreamBegin"),
				table.concat(heard, " ")
			)
			table.clear(bo.packets)
			assert.equal(names(it), { "ana" })
			confirm(it, bo)
			assert.equal(names(it), { "ana", "bo > ana" })
			assert.equal(it.server:status().units, units - 1)
			local kinds = {}
			for _, event in events do
				if event.player == idOf(bo) then
					table.insert(kinds, `{event.type} {event.watcher == true}`)
				end
			end
			assert.equal(kinds, { "joined false", "left false", "joined true" })

			-- They ask to play, but another has their place.
			local cy = it.enter("cy")
			table.clear(bo.packets)
			bo.link:send({ type = "play" })
			local texts = told(bo, "infoMessage")
			assert.equal({ #texts, texts[1].message }, { 1, "@server.kicked.playerLimit" } :: { any })
			assert.equal({ it.server:watch(bo.player, false) }, { false, "the world is full" } :: { any })
			cy.link:leave()
			bo.link:send({ type = "play" })
			confirm(it, bo)
			assert.equal(names(it), { "ana", "bo" })
			assert.equal({ it.server:watch(bo.player, false) }, { true } :: any)
			it.beat(2)
			assert.equal(names(it), { "ana", "bo" })

			-- What is said anew of one who watches needs no other world.
			it.server:watch(bo.player, {})
			confirm(it, bo)
			table.clear(bo.packets)
			assert.equal({ it.server:watch(bo.player, { everything = true }) }, { true } :: any)
			it.beat(1)
			assert.equal(names(it), { "ana", "bo > ?" })
			assert.equal(#told(bo, "worldDataBegin"), 0)
			assert.equal(it.warnings, {})
		end)
	end,

	["a new round is the players' first, and those who watch go along"] = function()
		hosted.setup(function(it)
			local answers: Answers = {}
			local events = begin(it, answers)
			local ana = it.enter("ana")
			answers.wil = { watch = ana.player.UserId }
			local wil = it.enter("wil")
			it.beat(1)
			Team.sharded:core():kill()
			it.beat(2)
			assert.equal(count(events, "roundOver"), 1)
			-- They hear how it ended.
			assert.equal(#told(wil, "updateGameOver"), 1)
			it.beat(it.place.server.load("roblox/server/Game").EXTRA_TICKS + 2)
			assert.equal(it.server:status().number, 2)
			-- It has begun as soon as the players were sent it.
			assert.truthy(it.server:status().tick > 0)
			confirm(it, ana, wil)
			assert.equal(names(it), { "ana", "wil > ana" })
			-- One who leaves between two rounds leaves nobody waiting.
			it.server:nextRound()
			table.clear(wil.packets)
			it.leave(ana)
			it.beat(2)
			assert.equal(names(it), {})
			assert.equal(#reasons(wil), 1)
			assert.equal(it.warnings, {})
		end)
	end,

	["a world that nobody plays stands still, and is watched all the same"] = function()
		hosted.setup(function(it)
			begin(it, { wil = { everything = true } })
			local wil = it.enter("wil")
			it.beat(2)
			assert.equal(names(it), { "wil > ?" })
			local tick, hash = it.server:status().tick, it.server.game.world:hash()
			table.clear(wil.packets)
			it.beat(60)
			assert.equal({ it.server:status().tick, it.server.game.world:hash() }, { tick, hash } :: { any })
			local states = told(wil, "stateSnapshot")
			assert.truthy(#states >= 3, `{#states} snapshots`)
			assert.equal({ states[1].paused, it.server:status().paused }, { true, false })
			-- The next round comes to them too.
			it.server:nextRound()
			confirm(it, wil)
			assert.equal(names(it), { "wil > ?" })
			it.enter("ana")
			it.beat(30)
			assert.truthy(it.server:status().tick > tick)
			table.clear(wil.packets)
			it.beat(30)
			assert.equal(told(wil, "stateSnapshot")[1].paused, false)
			assert.equal(it.warnings, {})
		end)
	end,

	["Hex PvP has no place for one who watches"] = function()
		playsAlone("hexPvp")
	end,

	["Tower Defense has no place for one who watches"] = function()
		playsAlone("towerDefense")
	end,

	["who watches a campaign goes along to its next sector"] = campaigns.setup(function(it)
		local answers: Answers = {}
		local options: any = campaigns.campaign(it)
		options.mayEnter = function(player: any): (boolean, any)
			return true, answers[player.Name]
		end
		it.start(options)
		local ana = it.enter("ana")
		answers.wil = { watch = ana.player.UserId }
		local wil = it.enter("wil")
		it.beat(2)
		assert.equal(names(it), { "ana", "wil > ana" })
		campaigns.capture()
		-- The campaign isn't theirs.
		wil.link:send(campaigns.LAUNCH)
		assert.equal(campaigns.sector(it), "groundZero")
		ana.link:send(campaigns.LAUNCH)
		confirm(it, ana, wil)
		assert.equal(campaigns.sector(it), "frozenForest")
		assert.equal(names(it), { "ana", "wil > ana" })
		assert.equal(it.warnings, {})
	end),

	["it is all there by messages"] = function()
		hosted.setup(function(it)
			local self = messaging.begin(it)
			local ana = 0
			function self.answers.mayEnter(userId: number): ...any
				if userId == ana then
					return true
				end
				return true, { watch = ana, canPlay = true }
			end
			self.ask("start", {
				playlist = { mode = "survival", maps = "ridges", seed = 3 },
				questions = { "mayEnter" },
				mostWatchers = 3,
			})
			ana = it.place.machine("who").player.UserId + 1
			self.enter("ana")
			local wil = self.enter("wil")
			it.beat(1)
			local id = wil.player.UserId
			local info = self.ask("players")[2]
			assert.equal({ info.id, info.watcher, info.watches }, { tostring(id), true, tostring(ana) } :: { any })
			local news
			for _, packet in told(wil, "clientPacketReliable") do
				if packet.type == WatchNews.TYPE then
					news = news or WatchNews.read(packet.contents)
				end
			end
			assert.equal(news.canPlay, true)
			local joined = self.told[#self.told]
			assert.equal({ joined[1], joined[2].type, joined[2].watcher }, { "event", "joined", true } :: { any })
			assert.equal({ self.ask("watch", id, false) }, { true } :: any)
			confirm(it, wil)
			assert.equal(self.ask("players")[2].watcher, nil)
			assert.equal({ self.ask("watch", id, { everything = true, canStep = true }) }, { true } :: any)
			confirm(it, wil)
			assert.equal(self.ask("players")[2].watcher, true)
			assert.equal({ self.ask("watch", 999, false) }, { false, "they left" } :: { any })
			local ok, why = self.try("watch", id, { watch = {} })
			assert.equal(ok, false)
			assert.truthy(string.find(why, "whom one watches is a user id", 1, true), why)
			assert.equal(it.warnings, {})
		end)
	end,
})
