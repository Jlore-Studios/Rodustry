--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's server as a program of its own (roblox/messages, docs/API.md, "By messages"): a place starts it and has it without
-- one require, and nothing but data goes from one side to the other.

local assert = require("../assert")
local Base64Coder = require("../../src/core/arc/util/serialization/Base64Coder")
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local host = require("./host")
local hosted = require("./hosted")
local keep = require("../keep")
local keptcampaigns = require("./keptcampaigns")
local messaging = require("./messaging")
local Rodustry = require("../../src/api") :: any
local SaveIO = require("../../src/core/io/SaveIO") :: any
local Vars = require("../../src/core/Vars") :: any

type Hosted = hosted.Hosted

type Place = messaging.Place

local begin = messaging.begin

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
			self.ask("start", {
				playlist = ROUNDS,
				name = "Mine",
				most = 5,
				straight = true,
				source = "with me",
				store = true,
				nameStyles = { gold = { colors = { "ffd700" } } },
				skins = { lava = { colors = { "000000", "FF0000" }, pattern = "cracks", paint = { "ffff00" } } },
				bannedBlocks = { "logic-display" },
				music = "always",
			})
			assert.equal(
				it.place.said,
				{
					straight = true,
					leaves = false,
					source = "with me",
					nameStyles = "gold - ffd700",
					skins = "lava cracks 0 000000,ff0000 ffff00",
					bannedBlocks = { "logic-display" },
					music = "always",
				} :: any
			)
			assert.equal(it.dataName, "RodustryFiles")
			assert.equal(
				{ Vars.content:block("logic-display"):isPlaceable(), Vars.content:block("message"):isPlaceable() },
				{ false, true }
			)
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

			-- A style that there isn't is an error, as it is by a function.
			local styled, wrong = self.try("setAppearance", { player = ana.player.UserId }, { nameStyle = "silver" })
			assert.equal(styled, false)
			assert.truthy(string.find(wrong, `"nameStyles" has no "silver"`, 1, true), wrong)
			assert.equal(
				self.ask("setAppearance", { player = ana.player.UserId }, { units = "lava", turrets = "lava" }),
				true
			)
			assert.equal(self.ask("setAppearance", { team = "sharded" }, { turrets = "lava" }), true)
			styled, wrong = self.try("setAppearance", { player = ana.player.UserId }, { title = "" })
			assert.equal(styled, false)
			assert.truthy(string.find(wrong, "title is a text of 1 to 16 letters", 1, true), wrong)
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
			assert.equal(self.ask("tell", ana.player.UserId, "Go on."), true)
			assert.equal(ana.events[2], { "told", "Go on." })
			assert.equal(self.ask("tell", 999, "Who?"), false)
			host.makesValues(it.place.server)
			assert.equal(self.ask("setStats", ana.player.UserId, { { name = "Wins", value = 3 } }), true)
			assert.equal(ana.player:FindFirstChild("leaderstats"):FindFirstChild("Wins").Value, 3)
			assert.equal(self.ask("setStats", 999, {}), false)
			assert.equal(self.ask("letOut", bo.player.UserId, "Your turn is over."), true)
			assert.equal(self.ask("letOut", 999, "Who?"), false)
			assert.equal(names(self), { "ana" })
			assert.equal(self.ask("campaignStatus"), nil)
			assert.equal(self.ask("saveCampaign"), nil)

			-- A save, and a round that goes on with it.
			local save = self.ask("save")
			assert.equal(type(save), "buffer")
			-- And one that takes some ticks.
			local written: any = nil
			assert.truthy(coroutine.resume(coroutine.create(function()
				written = { self.ask("writeSave"), self.ask("writeCampaign") }
			end)))
			assert.equal(written, nil)
			it.beat(5)
			assert.equal({ #written, type(written[1]) }, { 1, "buffer" } :: any)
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
			function self.answers.launchData(userId: number, friend: number?): any
				return `{userId} {tostring(friend)}`
			end
			self.ask("start", { playlist = ROUNDS, leaves = true, questions = { "mayEnter", "isAdmin", "launchData" } })
			assert.equal(it.place.said.leaves, true)
			-- The next one's id: the test counts them.
			ana = it.place.machine("who").player.UserId + 1
			local machine = self.enter("ana")
			self.enter("bo")
			it.beat(1)
			local infos = self.ask("players")
			assert.equal({ #infos, infos[1].name, infos[1].admin }, { 1, "ana", true } :: any)
			local invite = it.place.functions.RodustryInvite.OnServerInvoke
			assert.equal(invite(machine.player, "open"), `{ana} nil`)
			invite(machine.player, "closed")
			it.beat(1)
			assert.equal(heard(self, "event", "inviteClosed")[1].player, tostring(ana))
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

	["the place has the schematics itself, and answers for them"] = function()
		hosted.setup(function(it)
			local self = begin(it)
			local text = Rodustry.writeSchematic({
				name = "Mine",
				width = 1,
				height = 1,
				blocks = { { block = "conveyor", x = 0, y = 0 } },
			})
			local shelf: { [string]: string } = { first = text }
			local asked: { any } = {}
			function self.answers.listSchematics(userId: number): any
				local out = {}
				for id, one in shelf do
					table.insert(out, { id = id, text = one })
				end
				table.insert(asked, { "list", userId })
				return out
			end
			function self.answers.saveSchematic(userId: number, id: string, name: string, one: string): ...any
				table.insert(asked, { "save", userId, id, name })
				if name == "No" then
					return false, "Not this one."
				end
				shelf[id] = one
				return true
			end
			function self.answers.renameSchematic(userId: number, id: string, name: string, one: string): ...any
				table.insert(asked, { "rename", userId, id, name })
				shelf[id] = one
				return true
			end
			function self.answers.deleteSchematic(userId: number, id: string): ...any
				table.insert(asked, { "delete", userId, id })
				shelf[id] = nil
				return true
			end
			local ok, why = self.try("start", { playlist = ROUNDS, questions = { "listSchematics", "saveSchematic" } })
			assert.equal(ok, false)
			assert.truthy(string.find(why, `answers "deleteSchematic" too`, 1, true), why)
			self.ask("start", {
				playlist = ROUNDS,
				questions = {
					"listSchematics",
					"saveSchematic",
					"renameSchematic",
					"deleteSchematic",
					"mostSchematics",
				},
			})
			function self.answers.mostSchematics(): number
				return 2
			end
			local ana = self.enter("ana")
			local id = ana.player.UserId
			local KeptFiles = it.place.server.load("roblox/shared/KeptFiles")
			local chunk, _, saving, none, most, listed = it.place.functions.RodustryKept.OnServerInvoke(ana.player, 1)
			assert.equal({ saving, none, most, listed } :: { any }, { false, true, 2, true } :: { any })
			local files = KeptFiles.unpack({ chunk })
			assert.equal(Base64Coder.encode(files["schematics/first.msch"]), text)
			local function change(name: string, title: string?)
				local bytes = if title == nil
					then nil
					else Base64Coder.decode(Rodustry.writeSchematic({
						name = title,
						width = 1,
						height = 1,
						blocks = { { block = "conveyor", x = 0, y = 0 } },
					}))
				for _, one in KeptFiles.packChanges({ { name = `schematics/{name}.msch`, bytes = bytes } }) do
					(it :: any).keeping:fire(ana.player, one)
				end
			end
			change("first", "Better")
			change("second", "No")
			change("second", "Yes")
			change("first")
			local new = asked[4][3]
			assert.equal(
				asked,
				{
					{ "list", id },
					{ "rename", id, "first", "Better" },
					{ "save", id, asked[3][3], "No" },
					{ "save", id, new, "Yes" },
					{ "delete", id, "first" },
				} :: { any }
			)
			assert.equal(Rodustry.readSchematic(shelf[new]).name, "Yes")
			assert.equal(shelf.first, nil)
			assert.equal(
				ana.events,
				{
					{ "schematicsBack", { files = { { name = "schematics/second.msch" } }, why = "Not this one." } },
				} :: { any }
			)
			assert.equal(it.warnings, {})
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

	["the least light at night is an option of start, by a message too"] = function()
		hosted.setup(function(it)
			local self = begin(it)
			for _, wrong in { -0.1, 1.5, 0 / 0 } do
				local ok, why = self.try("start", { playlist = ROUNDS, leastLight = wrong })
				assert.equal(ok, false)
				assert.truthy(string.find(why, `"leastLight" is a number from 0 to 1`, 1, true), why)
			end
			self.ask("start", { playlist = ROUNDS, leastLight = 0.4 })
			assert.equal(it.place.said, { straight = false, leaves = false, leastLight = 0.4 } :: any)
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
		local written: any = nil
		assert.truthy(coroutine.resume(coroutine.create(function()
			written = self.ask("writeCampaign")
		end)))
		assert.equal(written, nil)
		it.beat(5)
		assert.equal(type(written), "buffer")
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

	["a save beside the game is an answer that comes many ticks later, and none if a launch comes between"] = campaigns.setup(
		function(it)
			local self = begin(it)
			local ana = it.place.machine("who").player.UserId + 1
			function self.answers.isOwner(userId: number): boolean
				return userId == ana
			end
			self.ask("start", { campaign = { planets = { "serpulo" }, seed = 3 }, questions = { "isOwner" } })
			local machine = self.enter("ana")
			it.beat(2)
			-- So that it takes long enough for things to come between.
			it.look = keptcampaigns.LOOK
			local function asks(): { any }
				local answers: { any } = { false, false }
				for i, what in { "writeCampaign", "writeSave" } do
					assert.truthy(coroutine.resume(coroutine.create(function()
						answers[i] = table.pack(self.try(what))
					end)))
				end
				return answers
			end
			local function wait(answers: { any }): number
				for tick = 0, 5000 do
					if answers[1] and answers[2] then
						return tick
					end
					it.beat(1)
				end
				error("no answer")
			end
			local answers = asks()
			local ticks = wait(answers)
			assert.truthy(ticks >= 12, `{ticks} ticks`)
			for _, answer in answers do
				assert.equal({ answer[1], type(answer[2]) }, { true, "buffer" } :: any)
			end

			-- The owner goes to the next sector.
			campaigns.capture()
			answers = asks()
			it.beat(5)
			assert.equal(answers, { false, false })
			local landed = false
			assert.truthy(coroutine.resume(coroutine.create(function()
				machine.link:send(campaigns.LAUNCH)
				landed = true
			end)))
			wait(answers)
			-- They have their answer before the next sector is there, which needs no more looks at the clock than that.
			it.look = 0
			for _ = 1, 5000 do
				if landed then
					break
				end
				it.beat(1)
			end
			assert.truthy(landed, "the launch takes for ever")
			assert.equal(self.ask("campaignStatus").sector.preset, "frozenForest")
			for _, answer in answers do
				assert.equal({ answer[1], answer[2] }, { true })
			end

			-- What can't be written is said, too.
			local capture = SaveIO.capture
			SaveIO.capture = function(): any
				error("no room", 0)
			end
			answers = asks()
			wait(answers)
			SaveIO.capture = capture
			for _, answer in answers do
				assert.equal(answer[1], false)
				assert.truthy(string.find(answer[2], "the world can't be written: ", 1, true), answer[2])
				assert.truthy(string.find(answer[2], "no room", 1, true), answer[2])
			end
			self.ask("stop")
		end
	),
})
