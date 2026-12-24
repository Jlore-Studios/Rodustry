--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's server as a program of its own (roblox/messages, docs/API.md, "By messages"): a place starts it and has it without
-- one require, and nothing but data goes from one side to the other.

local assert = require("../assert")
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local hosted = require("./hosted")
local keep = require("../keep")
local Vars = require("../../src/core/Vars") :: any

type Hosted = hosted.Hosted

type Place = {
	-- Ask:Invoke, and what it answers.
	try: (what: any, ...any) -> ...any,
	-- The same for what can be: errors if it can't.
	ask: (what: string, ...any) -> ...any,
	-- What was told, in order.
	told: { { any } },
	-- What the place answers, by question. Its players are user ids.
	answers: { [string]: (userId: number) -> ...any },
	players: { [number]: any },
	-- Ask's own function, past the test's copies.
	raw: (what: any, ...any) -> ...any,
	enter: (name: string) -> any,
}

-- What becomes of a value on its way through a BindableFunction or a BindableEvent: tables are copies, without their
-- metatables. Roblox would lose half of a table that is a list and has names too, and it does let a function through.
local function sent(value: any): any
	if type(value) == "buffer" then
		local copy = buffer.create(buffer.len(value))
		buffer.copy(copy, 0, value)
		return copy
	elseif type(value) ~= "table" then
		assert.truthy(type(value) ~= "function" and type(value) ~= "userdata", `a {type(value)} isn't data`)
		return value
	end
	local out, count = {}, 0
	for key, inner in value do
		out[key] = sent(inner)
		count += 1
	end
	assert.truthy(#value == 0 or #value == count, "a table is a list or has names, not both")
	return out
end

local function allSent(...: any): ...any
	local values = table.pack(...)
	for i = 1, values.n do
		values[i] = sent(values[i])
	end
	return table.unpack(values, 1, values.n)
end

local function begin(it: Hosted): Place
	local world = it.place.server
	local made: { any } = {}
	function world.makers.BindableFunction(): any
		local one: any = {}
		function one.Invoke(_self: any, ...: any): ...any
			return allSent(one.OnInvoke(allSent(...)))
		end
		table.insert(made, one)
		return one
	end
	local self: any = { told = {}, answers = {}, players = {} }
	function world.makers.BindableEvent(): any
		local one: any = {}
		function one.Fire(_self: any, ...: any)
			table.insert(self.told, { allSent(...) })
		end
		table.insert(made, one)
		return one
	end
	function world.services.Players.GetPlayerByUserId(_self: any, userId: number): any
		return self.players[userId]
	end
	world.load("roblox/messages/server.server")
	assert.equal({ made[1].Name, made[2].Name, made[3].Name }, { "Ask", "Question", "Told" })
	local folder = world.services.ServerStorage:FindFirstChild("RodustryMessages")
	assert.truthy(folder ~= nil and made[1].Parent == folder and made[3].Parent == folder)
	made[2].OnInvoke = function(what: string, userId: number): ...any
		return self.answers[what](userId)
	end
	self.raw = made[1].OnInvoke
	function self.try(...: any): ...any
		return made[1]:Invoke(...)
	end
	function self.ask(...: any): ...any
		local answer = table.pack(made[1]:Invoke(...))
		assert.equal({ answer[1], if answer[1] then nil else answer[2] } :: any, { true })
		return table.unpack(answer, 2, answer.n)
	end
	function self.enter(name: string): any
		local machine = it.place.machine(name)
		self.players[machine.player.UserId] = machine.player
		machine.link:enter({})
		machine.link:send({ type = "connectConfirm" })
		return machine
	end
	return self
end

-- What was told of this kind, for "event" of these events.
local function heard(self: Place, what: string, kind: string?): { any }
	local out = {}
	for _, one in self.told do
		if one[1] == what and (kind == nil or one[2].type == kind) then
			table.insert(out, one[2])
		end
	end
	return out
end

local function names(self: Place): { string }
	local out = {}
	for i, info in self.ask("players") do
		out[i] = info.name
	end
	return out
end

local ROUNDS = { mode = "survival", maps = "ridges", seed = 3 }

return keep({ Core, Vars, FileSystem.current }, {
	["a place starts the game by a message, hears it, and has it"] = function()
		hosted.setup(function(it)
			local self = begin(it)
			self.ask(
				"start",
				{ playlist = ROUNDS, name = "Mine", most = 5, straight = true, source = "with me", store = true }
			)
			assert.equal(it.place.said, { straight = true, leaves = false, source = "with me" } :: any)
			assert.equal(it.dataName, "RodustryFiles")
			local ana, bo = self.enter("ana"), self.enter("bo")
			it.beat(30)
			local status = self.ask("status")
			assert.equal({ status.number, status.map, status.tick }, { 1, "Ridges", 30 } :: any)
			local infos = self.ask("players")
			assert.equal(
				{ infos[1].id, infos[1].player, infos[2].name },
				{ tostring(ana.player.UserId), nil, "bo" } :: any
			)
			assert.equal(heard(self, "event", "world"), { { type = "world", tick = 0, round = 1, map = "Ridges" } })
			assert.equal(#heard(self, "event", "joined"), 2)

			-- By a number, or by a text as the events have it.
			assert.equal(self.ask("setAppearance", { player = ana.player.UserId }, { nameStyle = "gold" }), true)
			assert.equal(self.ask("setAppearance", { player = infos[2].id }, { nameStyle = "gold" }), true)
			assert.equal(
				{ self.ask("setAppearance", { player = 999 }, { nameStyle = "gold" }) },
				{ false, "they left" } :: any
			)
			assert.equal(self.ask("say", ana.player.UserId, "Well done."), true)
			assert.equal(ana.events, { { "said", "Well done." } } :: any)
			assert.equal(self.ask("say", 999, "Who?"), false)
			assert.equal(self.ask("letOut", bo.player.UserId, "Your turn is over."), true)
			assert.equal(self.ask("letOut", 999, "Who?"), false)
			assert.equal(names(self), { "ana" })
			assert.equal(self.ask("campaignStatus"), nil)
			assert.equal(self.ask("saveCampaign"), nil)

			-- A save, and a round that goes on with it.
			local save = self.ask("save")
			assert.equal(type(save), "buffer")
			assert.equal({ self.ask("nextRound", { save = save }, "Again") }, { true } :: any)
			it.beat(1)
			ana.link:send({ type = "connectConfirm" })
			it.beat(1)
			status = self.ask("status")
			assert.equal({ status.number, status.map }, { 2, "Again" } :: any)

			self.ask("stop", "closing")
			assert.equal(self.ask("status"), nil)
			assert.equal(self.ask("players"), {})
			assert.equal(it.warnings, {})
		end)
	end,

	["the place answers what it said it would, and hears who is done"] = function()
		hosted.setup(function(it)
			local self = begin(it)
			local ana = 0
			function self.answers.mayEnter(userId: number): ...any
				if userId == ana then
					return true
				end
				return false, "Bo is on holiday."
			end
			function self.answers.isAdmin(userId: number): boolean
				return userId == ana
			end
			self.ask("start", { playlist = ROUNDS, leaves = true, questions = { "mayEnter", "isAdmin" } })
			assert.equal(it.place.said.leaves, true)
			-- The next one's id: the test counts them.
			ana = it.place.machine("who").player.UserId + 1
			local machine = self.enter("ana")
			self.enter("bo")
			it.beat(1)
			local infos = self.ask("players")
			assert.equal({ #infos, infos[1].name, infos[1].admin }, { 1, "ana", true } :: any)
			machine.link:send({ type = "quit" })
			assert.equal(heard(self, "left"), { ana })
			-- One that fails is a warning, and nobody waits for it.
			function self.answers.mayEnter(): ...any
				error("no idea", 0)
			end
			self.enter("cy")
			it.beat(1)
			assert.equal(names(self), {})
			assert.equal(#it.warnings, 1)
			assert.truthy(string.find(it.warnings[1], "no idea", 1, true))
		end)
	end,

	["the place says what each round is, or has the next one from a playlist"] = function()
		hosted.setup(function(it)
			local self = begin(it)
			local asked: { number } = {}
			local save: buffer? = nil
			function self.answers.round(round: number): ...any
				table.insert(asked, round)
				if save ~= nil then
					return { save = save }, "Kept"
				end
				return { playlist = ROUNDS, round = round }
			end
			self.ask("start", { questions = { "round" } })
			assert.equal({ asked, self.ask("status").map } :: any, { { 1 }, "Ridges" } :: any)
			it.beat(20)
			save = self.ask("save")
			self.ask("nextRound")
			it.beat(1)
			assert.equal({ asked, self.ask("status").map } :: any, { { 1, 2 }, "Kept" } :: any)
			assert.equal({ self.ask("nextRound", { playlist = ROUNDS }, "Mine") }, { true } :: any)
			it.beat(1)
			assert.equal({ asked, self.ask("status").map } :: any, { { 1, 2 }, "Mine" } :: any)
			assert.equal(it.warnings, {})
		end)
	end,

	["what can't be is said, and stops nothing"] = function()
		hosted.setup(function(it)
			local self = begin(it)
			local function refused(why: string, ...: any)
				local ok, problem = self.try(...)
				assert.equal(ok, false)
				assert.truthy(string.find(problem, why, 1, true), problem)
			end
			refused("hasn't been started", "status")
			refused("hasn't been started", "letOut", 5, "Who?")
			refused("hasn't been started", "say", 5, "Who?")
			refused(`no "dance"`, "dance")
			refused(`no "nil"`, nil)
			refused("takes a table of options", "start")
			refused(`no question "isRich"`, "start", { playlist = ROUNDS, questions = { "isRich" } })
			refused(`no option "maps"`, "start", { playlist = ROUNDS, maps = "a" })
			refused("needs rounds, or a save", "start", {})
			self.ask("start", { playlist = ROUNDS })
			refused("started before", "start", { playlist = ROUNDS })
			refused("a user id", "letOut", "ana", "Who?")
			refused("the text is empty", "say", tostring(self.enter("bo").player.UserId), "")
			refused("the reason as a text", "letOut", self.enter("ana").player.UserId, nil)
			assert.equal(names(self), { "bo", "ana" })
			assert.equal(it.warnings, {})
		end)
	end,

	["a function isn't taken, wherever it is in a message"] = function()
		hosted.setup(function(it)
			local self = begin(it)
			for _, given in { { rounds = print }, { playlist = { mode = "survival", read = print } }, print } :: { any } do
				local ok, problem = self.raw("start", given)
				assert.equal(
					{ ok, problem },
					{ false, "Rodustry: a message has data only, and start was given something else" } :: any
				)
			end
		end)
	end,

	["a campaign is its owner's by the place's answer, and is kept and given as data"] = campaigns.setup(function(it)
		local self = begin(it)
		local ana = it.place.machine("who").player.UserId + 1
		function self.answers.isOwner(userId: number): boolean
			return userId == ana
		end
		self.ask(
			"start",
			{ campaign = { planets = { "serpulo" }, seed = 3, store = "ana" }, questions = { "isOwner" } }
		)
		self.enter("ana")
		it.beat(2)
		local status = self.ask("campaignStatus")
		assert.equal({ status.planets, status.sector.preset }, { { "serpulo" }, "groundZero" } :: any)
		local state = self.ask("saveCampaign")
		assert.equal(type(state), "buffer")
		assert.equal(
			{ self.ask("nextRound", { campaign = { state = state }, planets = { "serpulo" }, seed = 7 }) },
			{ true } :: any
		)
		it.beat(1)
		assert.equal(self.ask("status").number, 2)
		self.ask("stop")
		-- In the store of the name that the place gave.
		assert.truthy(it.data.campaign_ana ~= nil)
	end),
})
