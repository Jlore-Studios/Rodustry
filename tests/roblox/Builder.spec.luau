--!strict
-- Rodustry: original file (GPL-3.0).
-- A small place of its own, made by docs/API.md ("Places") alone: each mode from round to round, once by the functions that
-- start returns and once by messages. What the page says of either has to be so in every mode, and the same by both ways.

local assert = require("../assert")
local Build = require("../../src/core/world/Build") :: any
local campaigns = require("./campaigns")
local Core = require("../../src/core/arc/Core") :: any
local FileSystem = require("../../src/core/java/FileSystem") :: any
local hosted = require("./hosted")
local keep = require("../keep")
local messaging = require("./messaging")
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any

type Hosted = hosted.Hosted

-- A place's server script, whichever way it has the server.
type Place = {
	start: (options: { [string]: any }) -> (),
	ask: (what: string, ...any) -> ...any,
	-- What it has heard since the last time.
	news: () -> { any },
	enter: (name: string, id: number) -> any,
	-- What it calls a player.
	is: (machine: any) -> any,
}

-- By functions. options: Server.start's, but for playlist, which is Server.playlist's.
local function byFunctions(it: Hosted): Place
	local heard: { any } = {}
	return {
		start = function(options)
			options.rounds = if options.playlist ~= nil then it.Server.playlist(options.playlist) else options.rounds
			options.playlist = nil
			options.onEvent = function(event: any)
				table.insert(heard, event)
			end
			it.start(options)
		end,
		ask = function(what, ...)
			return it.server[what](it.server, ...)
		end,
		news = function()
			local out = table.clone(heard)
			table.clear(heard)
			return out
		end,
		enter = it.enter,
		is = function(machine)
			return machine.player
		end,
	}
end

local function byMessages(it: Hosted): Place
	local place = messaging.begin(it)
	place.answers.isOwner = function(userId: number): boolean
		return userId == 101
	end
	return {
		start = function(options)
			if options.rounds ~= nil then
				place.answers.round = options.rounds
				options.rounds, options.questions = nil, { "round" }
			end
			place.ask("start", options)
		end,
		ask = place.ask,
		news = function()
			local out = {}
			for i, one in place.told do
				assert.equal(one[1], "event")
				out[i] = one[2]
			end
			table.clear(place.told)
			return out
		end,
		enter = place.enter,
		is = function(machine)
			return machine.player.UserId
		end,
	}
end

-- A map with the cores of two teams.
local function sides(mode: string): (round: number) -> (any, string?)
	return function(round: number): (any, string?)
		return {
			mode = mode,
			map = {
				width = 60,
				height = 50,
				floor = "stone",
				blocks = {
					{ block = "core-shard", x = 10, y = 10 },
					{ block = "core-shard", x = 50, y = 40, team = "crux" },
				},
			},
			seed = round,
		},
			"Two sides"
	end
end

local MODES: { { mode: string, own: boolean?, over: string, maps: { string }, options: () -> { [string]: any } } } = {
	{
		mode = "survival",
		over = "roundOver",
		maps = { "Ridges", "Ridges" },
		options = function()
			return { playlist = { mode = "survival", seed = 3 } }
		end,
	},
	{
		mode = "attack",
		over = "roundOver",
		maps = { "Two sides", "Two sides" },
		options = function()
			return { rounds = sides("attack") }
		end,
	},
	{
		mode = "pvp",
		over = "roundOver",
		maps = { "Two sides", "Two sides" },
		options = function()
			return { rounds = sides("pvp") }
		end,
	},
	{
		mode = "hexPvp",
		own = true,
		over = "hexRoundOver",
		maps = { "Hexes", "Hexes" },
		options = function()
			return { playlist = { mode = "hexPvp", seed = 3 } }
		end,
	},
	{
		mode = "towerDefense",
		own = true,
		over = "towerRoundOver",
		maps = { "Switchback", "Spiral", "Longshore" },
		options = function()
			return { playlist = { mode = "towerDefense", seed = 3 } }
		end,
	},
	{
		mode = "sandbox",
		over = "roundOver",
		maps = { "Ridges", "Ridges" },
		options = function()
			return { playlist = { mode = "sandbox", seed = 3 } }
		end,
	},
}

local function only(events: { any }, kind: string): any
	local found: any = nil
	for _, event in events do
		if event.type == kind then
			assert.equal(found, nil, `one {kind}`)
			found = event
		end
	end
	assert.truthy(found ~= nil, `a {kind}`)
	return found
end

-- The clients load the world that they were sent.
local function inAgain(it: Hosted, machines: { any })
	for _ = 1, 3 do
		it.beat(1)
		for _, machine in machines do
			machine.link:send({ type = "connectConfirm" })
		end
	end
	it.beat(1)
end

-- Plays a mode: a round, the next one after the core of a player has fallen, and one that the place asks for. Returns what the
-- place could tell of it all.
local function play(it: Hosted, place: Place, one: any): { any }
	local log: { any } = {}
	local function status(number: number): any
		local now = place.ask("status")
		assert.equal({ now.number, now.map }, { number, one.maps[(number - 1) % #one.maps + 1] } :: { any })
		if one.own then
			assert.equal({ now.round.mode, now.round.number }, { one.mode, number } :: { any })
		else
			assert.equal(now.round, nil)
		end
		table.insert(log, now)
		return now
	end
	-- The news of a round that has begun, with both players in it.
	local function begun(number: number): { any }
		local news = place.news()
		assert.equal(news[1].type, "world")
		assert.equal({ news[1].round, news[1].map }, { number, one.maps[(number - 1) % #one.maps + 1] } :: { any })
		if one.own then
			assert.equal(only(news, "roundStart").round, number)
		end
		local joined = {}
		for _, event in news do
			assert.truthy(event.type ~= "left")
			if event.type == "joined" then
				table.insert(joined, event.player)
			end
		end
		assert.equal(joined, { "101", "102" })
		table.insert(log, news)
		return news
	end

	local options = one.options()
	options.name, options.straight = "A place", true
	options.nameStyles = { gold = { colors = { "ffd700" } } }
	place.start(options)
	local ana, bo = place.enter("ana", 101), place.enter("bo", 102)
	local both = { ana, bo }
	inAgain(it, both)
	begun(1)
	assert.equal(status(1).left, nil)
	local looks = { nameStyle = "gold", title = "First" }
	assert.equal(place.ask("setAppearance", { player = place.is(ana) }, looks), true)
	assert.equal(place.ask("say", place.is(ana), "Welcome."), true)
	assert.equal(ana.events[#ana.events], { "said", "Welcome." })

	-- What it can go on with: a round of Rodustry's own modes is in no save.
	local save = place.ask("save")
	assert.equal(type(save), if one.own then "nil" else "buffer")

	-- A core falls. The mode says that the round is over, and the next one comes by itself.
	local players = place.ask("players")
	assert.equal({ #players, players[1].id, players[1].name }, { 2, "101", "ana" } :: { any })
	for _, team in Team.all do
		if team.name == players[1].team then
			team:core():kill()
		end
	end
	it.beat(3)
	local news = place.news()
	local over = only(news, one.over)
	if one.own then
		assert.equal(over.round, 1)
	end
	table.insert(log, news)
	local left = status(1).left
	assert.truthy(left > 11 * 60 and left <= 12 * 60)
	if one.mode == "hexPvp" then
		-- Who is out watches, and is a player all the same.
		assert.equal(place.ask("players")[1].team, "derelict")
		assert.equal(place.ask("setAppearance", { player = place.is(ana) }, looks), true)
		place.ask("say", place.is(ana), "Well played.")
		assert.equal(ana.events[#ana.events], { "said", "Well played." })
	end
	it.beat(left + 1)
	inAgain(it, both)
	begun(2)
	status(2)
	assert.equal(place.ask("players")[1].id, "101")

	-- One that it asks for.
	assert.equal(place.ask("nextRound"), true)
	inAgain(it, both)
	begun(3)
	status(3)
	if save ~= nil then
		assert.equal(place.ask("nextRound", { save = save }, one.maps[2]), true)
		inAgain(it, both)
		begun(4)
		status(4)
	end

	-- What they were given is still theirs.
	assert.equal(
		{ ana.player:GetAttribute("RodustryNameStyle"), ana.player:GetAttribute("RodustryTitle") },
		{ "gold", "First" }
	)

	-- One who is let out, and one who leaves.
	assert.equal(place.ask("letOut", place.is(bo), "Enough."), true)
	it.leave(ana)
	it.beat(1)
	local out = {}
	for _, event in place.news() do
		if event.type == "left" then
			table.insert(out, `{event.player} {event.reason}`)
		end
	end
	assert.equal(out, { "102 Enough.", "101 left" })
	assert.equal(place.ask("say", place.is(ana), "Gone."), false)
	place.ask("stop", "Good night.")
	assert.equal({ place.ask("status"), place.ask("save") }, {})
	assert.equal(place.ask("players"), {})
	assert.equal(it.warnings, {})
	return log
end

local tests: { [string]: () -> () } = {}

for _, one in MODES do
	tests[`{one.mode} is played from round to round, the same by functions and by messages`] = function()
		local logs: { any } = {}
		for i, by in { byFunctions, byMessages } do
			hosted.setup(function(it)
				logs[i] = play(it, by(it), one)
			end)
		end
		assert.equal(logs[2], logs[1])
	end
end

-- Starts the page's campaign server, with a store.
local function startCampaign(it: Hosted, place: Place, messages: boolean)
	local campaign: { [string]: any } = { planets = { "serpulo" }, seed = 3 }
	local options: { [string]: any } = { name = "A campaign", straight = true, campaign = campaign }
	if messages then
		campaign.store, options.questions = "ana", { "isOwner" }
	else
		campaign.store = it.Server.campaignStore("ana")
		campaign.isOwner = it.Server.admins(101)
	end
	place.start(options)
end

tests["a campaign is played from sector to sector, the same by functions and by messages"] = function()
	local logs: { any } = {}
	local stores: { any } = {}
	for i, by in { byFunctions, byMessages } do
		local log: { any } = {}
		logs[i] = log
		campaigns.setup(function(it: any)
			local place = by(it)
			startCampaign(it, place, i == 2)
			local ana, bo = place.enter("ana", 101), place.enter("bo", 102)
			inAgain(it, { ana, bo })
			table.insert(log, place.news())
			table.insert(log, place.ask("campaignStatus"))
			-- Hours of play.
			campaigns.capture()
			it.beat(1)
			-- A guest can't; the owner can, from their own machine.
			bo.link:send({ type = "research", content = "conveyor" })
			it.beat(1)
			assert.equal(table.find(place.ask("campaignStatus").researched, "conveyor"), nil)
			ana.link:send({ type = "research", content = "conveyor" })
			ana.link:send(campaigns.LAUNCH)
			inAgain(it, { ana, bo })
			table.insert(log, place.news())
			assert.equal(place.ask("campaignStatus").sector.preset, "frozenForest")
			assert.equal(#place.ask("players"), 2)
			-- Another world in between, and then the campaign again, where it was.
			assert.equal(place.ask("nextRound", hosted.options(), "A break"), true)
			inAgain(it, { ana, bo })
			assert.equal({ place.ask("status").map, place.ask("campaignStatus") } :: any, { "A break" })
			assert.equal(place.ask("nextRound"), true)
			inAgain(it, { ana, bo })
			assert.equal(place.ask("campaignStatus").sector.preset, "frozenForest")
			table.insert(log, place.news())
			assert.equal(type(place.ask("saveCampaign")), "buffer")
			assert.equal(place.ask("letOut", place.is(bo), "Enough."), true)
			place.ask("stop", "Good night.")
			table.insert(log, place.news())
			assert.equal(it.warnings, {})
			stores[i] = it.data
		end)()
		-- The next server has it from the store.
		campaigns.setup(function(it: any)
			for key, value in stores[i] do
				it.data[key] = value
			end
			local place = by(it)
			startCampaign(it, place, i == 2)
			local status = place.ask("campaignStatus")
			assert.equal(status.sector.preset, "frozenForest")
			assert.truthy(table.find(status.researched, "conveyor") ~= nil)
			table.insert(log, status)
			place.ask("stop")
		end)()
	end
	assert.equal(logs[2], logs[1])
end

tests["rounds of its own: a mode's map has its name, and each round says which"] = function()
	hosted.setup(function(it)
		local place = byFunctions(it)
		local modes = { "towerDefense", "hexPvp", "towerDefense" }
		place.start({
			rounds = function(round: number): any
				return { mode = modes[round], seed = round, round = if round == 3 then "Longshore" else nil }
			end,
		})
		assert.equal(place.ask("status").map, "Switchback")
		place.ask("nextRound")
		assert.equal(place.ask("status").map, "Hexes")
		place.ask("nextRound")
		assert.equal(place.ask("status").map, "Longshore")
	end)
end

tests["what a player builds is told in every mode, the same by functions and by messages"] = function()
	for _, one in { MODES[1], MODES[4], MODES[5] } do
		local logs: { any } = {}
		for i, by in { byFunctions, byMessages } do
			hosted.setup(function(it)
				local place = by(it)
				place.start(one.options())
				local ana, bo = place.enter("ana", 101), place.enter("bo", 102)
				inAgain(it, { ana, bo })
				place.news()
				assert.equal(place.ask("watch", place.is(bo), { watch = 101 }), true)
				inAgain(it, { bo })
				-- All around where they are, as far as the mode lets them build.
				local me = place.ask("players")[1]
				local team = nil
				for _, each in Team.all do
					team = if each.name == me.team then each else team
				end
				local block, plans = if one.mode == "towerDefense" then "duo" else "conveyor", {}
				local x, y = me.x // 8, me.y // 8
				for dx = -8, 8 do
					for dy = -8, 8 do
						if #plans < 10 and Build.validPlace(Vars.content:block(block), team, x + dx, y + dy, 0) then
							table.insert(plans, { x = x + dx, y = y + dy, block = block, rotation = 0 })
						end
					end
				end
				local heard: { any } = {}
				for _ = 1, 10 do
					ana.link:send({ type = "clientSnapshot", plans = plans, building = true })
					it.beat(30)
					for _, event in place.news() do
						table.insert(heard, event)
					end
				end
				local joined, count = only(heard, "joined"), 0
				assert.equal({ joined.player, joined.watcher, joined.watches }, { "102", true, "101" } :: { any })
				for _, event in heard do
					if event.type == "blocksBuilt" then
						assert.equal(event.player, "101")
						count += event.blocks[block]
					end
				end
				assert.truthy(count > 0, one.mode)
				assert.equal(it.warnings, {})
				logs[i] = heard
			end)
		end
		assert.equal(logs[2], logs[1])
	end
end

-- Whether something is refused with these words, and with no more before them than who says so.
local function refuses(why: string, fn: () -> ...any)
	local ok, said = pcall(fn)
	assert.equal(ok, false, why)
	assert.truthy(string.find(said :: any, why, 1, true), said :: any)
	assert.truthy(string.find(said :: any, "^Rodustry: ") or string.find(said :: any, ":%d+: Rodustry: "), said :: any)
end

tests["what can't be is refused at the start, and nothing has begun"] = function()
	hosted.setup(function(it)
		local Server = it.Server
		-- A playlist that would play something else than it says.
		for _, case in
			{
				{ "hexPvp", "a playlist is a table with mode, maps and seed, not a string" },
				{ { map = "fork" }, `a playlist has no "map": it has mode, maps and seed` },
				{ { maps = { "fork" } }, "a playlist's maps are a text, with commas between them, not a table" },
				{ { mode = 5 }, "a playlist's mode is a text, not a number" },
				{ { seed = "x" }, "a playlist's seed is a whole number, not x" },
				{ { seed = 1.5 }, "a playlist's seed is a whole number, not 1.5" },
			} :: { { any } }
		do
			refuses(case[2], function()
				Server.playlist(case[1])
			end)
		end
		for _, name in { 5, false, "" } :: { any } do
			refuses("a data store's name is a text", function()
				Server.dataStore(name)
			end)
		end
		for _, store in { {}, { load = print }, { load = print, save = true } } :: { any } do
			refuses(`the option "store" has the functions load and save`, function()
				Server.start({ rounds = hosted.options, store = store })
			end)
		end
		it.start({ rounds = hosted.options })
		-- Nobody is let out for a stop that can't be.
		local ana = it.enter("ana")
		refuses("stop takes the reason as a text", function()
			it.server:stop(5)
		end)
		it.beat(1)
		assert.equal({ #it.server:players(), it.server:players()[1].player == ana.player } :: any, { 1, true })
	end)
end

tests["by messages too, and what would be a question isn't passed over"] = function()
	hosted.setup(function(it)
		local place = messaging.begin(it)
		local function start(options: any): () -> ()
			return function()
				local ok, why = place.try("start", options)
				if not ok then
					error(why, 0)
				end
			end
		end
		for _, name in { "mayEnter", "isAdmin", "mostSchematics", "launchData", "rounds" } do
			refuses(`"{name}" isn't data: name it in questions`, start({ playlist = {}, [name] = true }))
		end
		refuses(`"schematics" isn't data: name its four in questions`, start({ playlist = {}, schematics = true }))
		refuses(`"onEvent" isn't data: listen to Told`, start({ playlist = {}, onEvent = true }))
		refuses(`"onLeave" isn't data: it is leaves, and Told says who`, start({ playlist = {}, onLeave = true }))
		refuses(`"packs" isn't data: they are in ServerStorage.RodustryPacks`, start({ playlist = {}, packs = {} }))
		refuses("questions is a list, not a string", start({ playlist = {}, questions = "mayEnter" }))
		refuses(`there is no question "true"`, start({ playlist = {}, questions = { mayEnter = true } }))
		refuses("a playlist is a table", start({ playlist = "hexPvp" }))
		refuses("campaign is a table, not a string", start({ campaign = "mine" }))
		refuses(`a campaign's "isOwner" isn't data: name it in questions`, start({ campaign = { isOwner = 5 } }))
		refuses("store is true or a data store's name, not 5", start({ playlist = {}, store = 5 }))
		refuses("store is true or a data store's name, not false", start({ playlist = {}, store = false }))
		refuses("leaves is true or false, not a string", start({ playlist = {}, leaves = "no" }))
		refuses("start takes a playlist or answers round, not both", start({ playlist = {}, questions = { "round" } }))
		refuses(
			"start takes admins or answers isAdmin, not both",
			start({ playlist = {}, admins = "1", questions = { "isAdmin" } })
		)
		assert.equal(it.place.said, nil)
		place.ask("start", { playlist = {} })
		local ok, why = place.try("nextRound", { playlist = {}, round = "x" })
		assert.equal({ ok, why } :: any, { false, "Rodustry: a playlist's round is a whole number from 1, not x" })
		ok, why = place.try("nextRound", { playlist = {}, round = 0 })
		assert.equal({ ok, why } :: any, { false, "Rodustry: a playlist's round is a whole number from 1, not 0" })
		assert.equal(place.ask("status").number, 1)
	end)
end

-- What a client was last told as it was let out or not let in.
local function reasonOf(machine: any): any
	local reason = nil
	for _, data in machine.packets do
		local packet = machine.read(data)
		if packet.call == "kick" then
			packet:handled()
			reason = packet.reason
		end
	end
	table.clear(machine.packets)
	return reason
end

tests["an answer of mayEnter that is none is in the log, and an empty reason isn't shown"] = function()
	hosted.setup(function(it)
		local answer: { any } = {}
		it.start({
			rounds = hosted.options,
			mayEnter = function(): ...any
				return table.unpack(answer, 1, 2)
			end,
		})
		local none = "You can't enter this world now."
		for i, case in
			{
				{ {}, none, "the place's mayEnter returned nil, not true or false: the player is kept out." },
				{ { "yes" }, none, "the place's mayEnter returned yes, not true or false: the player is kept out." },
				{ { false, "" }, none, nil },
				{ { false, "Come at noon." }, "Come at noon.", nil },
				{ { false, 5 }, none, "mayEnter returned can't be shown: it is a text, not a number" },
				{ { false, "\255" }, none, "mayEnter returned can't be shown: it isn't UTF-8" },
				-- More than a packet can hold: nobody would have heard anything.
				{
					{ false, string.rep("x", 70000) },
					none,
					"mayEnter returned can't be shown: it has 10000 bytes at most, not 70000",
				},
			} :: { { any } }
		do
			answer = case[1]
			table.clear(it.warnings)
			local machine = it.enter(`player{i}`, 200 + i)
			it.beat(1)
			assert.equal(reasonOf(machine), case[2])
			assert.equal(#it.warnings, if case[3] == nil then 0 else 1, `case {i}`)
			if case[3] ~= nil then
				assert.truthy(string.find(it.warnings[1], case[3], 1, true), it.warnings[1])
			end
		end
		assert.equal(it.server:players(), {})
	end)
end

tests["a player who is none and a reason that can't be shown are errors before anything is done"] = function()
	hosted.setup(function(it)
		it.start({ rounds = hosted.options })
		local ana = it.enter("ana", 101)
		it.beat(1)
		local long = string.rep("x", 70000)
		for _, one in { 101, "101", false } :: { any } do
			refuses("letOut takes a Player", function()
				it.server:letOut(one, "Out.")
			end)
			refuses("say takes a Player", function()
				it.server:say(one, "Hello.")
			end)
			refuses("tell takes a Player", function()
				it.server:tell(one, "Hello.")
			end)
			refuses("watch takes a Player", function()
				it.server:watch(one, {})
			end)
		end
		refuses("letOut takes a Player", function()
			it.server:letOut(nil, "Out.")
		end)
		for _, case in
			{ { 5, "it is a text" }, { "\255", "it isn't UTF-8" }, { long, "it has 10000 bytes at most" } } :: { any }
		do
			refuses(`letOut takes the reason as a text: {case[2]}`, function()
				it.server:letOut(ana.player, case[1])
			end)
			refuses(`stop takes the reason as a text: {case[2]}`, function()
				it.server:stop(case[1])
			end)
		end
		for _, case in
			{
				{ 5, "takes a text, in UTF-8" },
				{ "\255", "takes a text, in UTF-8" },
				{ " ", "has nothing to say: the text is empty" },
				{ long, "has 10000 bytes at most, not 70000" },
			} :: { any }
		do
			for _, what in { "say", "tell" } do
				refuses(case[2], function()
					it.server[what](it.server, ana.player, case[1])
				end)
			end
		end
		for _, how in { 101, "101", true } :: { any } do
			refuses("watch takes how they watch, a table, or false", function()
				it.server:watch(ana.player, how)
			end)
		end
		refuses("watch takes how they watch, a table, or false", function()
			it.server:watch(ana.player, nil)
		end)
		refuses(`one who watches has no "canstep"`, function()
			it.server:watch(ana.player, { canstep = true })
		end)
		it.beat(1)
		assert.equal({ #it.server:players(), it.server:status() ~= nil } :: any, { 1, true })
		assert.equal(it.server:players()[1].watcher, nil)
		assert.equal(it.server:letOut(ana.player, string.rep("x", 10000)), true)
		assert.equal(#reasonOf(ana), 10000)
	end)
end

tests["a player's looks go by their user id too, as a number or a text"] = function()
	hosted.setup(function(it)
		it.start({ rounds = hosted.options })
		local ana = it.enter("ana", 101)
		it.beat(1)
		for i, player in { 101, "101", ana.player } :: { any } do
			assert.equal(it.server:setAppearance({ player = player }, { title = `Title {i}` }), true)
			assert.equal(ana.player:GetAttribute("RodustryTitle"), `Title {i}`)
		end
		assert.equal((it.server:setAppearance({ player = 5 }, { title = "Nobody" })), false)
		local ok, why = pcall(it.server.setAppearance, it.server, { player = true }, {})
		assert.equal({ ok, string.find(why, "a player is given by their id, a text", 1, true) ~= nil }, { false, true })
	end)
end

tests["what a round's map and the server are called is a text that a client can be sent"] = function()
	hosted.setup(function(it)
		local wrong = {
			{ 5, "it is a text, not a number" },
			{ {}, "it is a text, not a table" },
			{ "\255", "it isn't UTF-8" },
			{ string.rep("x", 70000), "it has 10000 bytes at most, not 70000" },
		} :: { { any } }
		local name: any = nil
		local function rounds(): (any, any)
			return hosted.options(), name
		end
		for i, case in wrong do
			name = case[1]
			refuses(`what a round's map is called: {case[2]}`, function()
				it.Server.start({ rounds = rounds })
			end)
			if i > 2 then
				for _, option in { "name", "source" } do
					refuses(`the option "{option}": {case[2]}`, function()
						it.Server.start({ rounds = hosted.options, [option] = case[1] })
					end)
				end
			end
		end
		name = "Home"
		it.start({ rounds = rounds })
		-- Later on the last round is played again, as for any other that can't be.
		for _, case in wrong do
			for _, given in { false, true } do
				name = if given then "Home" else case[1]
				local ok, why
				if given then
					ok, why = it.server:nextRound(hosted.options(), case[1])
				else
					ok, why = it.server:nextRound()
				end
				assert.equal(ok, false)
				assert.truthy(string.find(why, case[2], 1, true), why)
				assert.equal(it.server:status().map, "Home")
			end
		end
		name = "Away"
		assert.equal(it.server:nextRound(), true)
		assert.equal(it.server:status().map, "Away")
	end)
end

return keep({ Core, Vars, FileSystem.current }, tests)
