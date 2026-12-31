--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's server as a program of its own, which a place's scripts start and use by messages alone, and never require
-- (docs/API.md, "By messages"). It is a Script, beside roblox/server in a place, and makes the folder RodustryMessages in
-- ServerStorage:
--
--   Ask        a BindableFunction that this program answers: Ask:Invoke(what, ...) returns true and the answer, or false and why.
--   Question   a BindableFunction that the place answers: what this program wants to know, if the place said that it does.
--   Told       a BindableEvent, what this program says: "event" and an event, or "left" and the user id of who is done here.
--
-- A message is plain data: texts, numbers, booleans, buffers, and tables of them. Roblox copies each on its way, so neither side
-- ever holds anything of the other's. Players are their user ids.
--
-- The game is loaded at once, which takes a server some seconds, so that it is there by the time that the place starts it. With the attribute
-- RodustryLater on this script, by the place's project, it is loaded only as the place does: for one that may never need it. If that is for
-- a world behind a menu (`backdrop`), it is loaded piece by piece, for the place has players to answer then (roblox/server/Ahead).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Server: any = nil

local function load(beside: boolean?)
	if Server == nil then
		if beside then
			local Ahead = require(ServerScriptService:WaitForChild("RodustryServer"):WaitForChild("Ahead")) :: any
			Ahead.load()
		end
		local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
		Server = require(ServerScriptService:WaitForChild("RodustryServer")) :: any
		print(`Rodustry server, built on Mindustry {Rodustry.upstream.MINDUSTRY_TAG} by Anuke and contributors`)
	end
end

if script:GetAttribute("RodustryLater") ~= true then
	load()
end

local FOLDER = "RodustryMessages"
-- What the place may answer. Each is about a player, but for "round": what the round of a number is, as start's `rounds` says.
local QUESTIONS = {
	"deleteSchematic",
	"isAdmin",
	"isOwner",
	"launchData",
	"listSchematics",
	"mayEnter",
	"mostSchematics",
	"renameSchematic",
	"round",
	"saveSchematic",
}
-- Those about the schematics in a store of the place's own: start's `schematics`.
local SCHEMATICS: { [string]: string } =
	{ list = "listSchematics", save = "saveSchematic", rename = "renameSchematic", delete = "deleteSchematic" }

local folder = Instance.new("Folder")
folder.Name = FOLDER
local ask = Instance.new("BindableFunction")
ask.Name = "Ask"
ask.Parent = folder
local question = Instance.new("BindableFunction")
question.Name = "Question"
question.Parent = folder
local told = Instance.new("BindableEvent")
told.Name = "Told"
told.Parent = folder

local PLAIN = { ["nil"] = true, string = true, number = true, boolean = true, buffer = true }

-- Whether a value is what a message may hold.
local function isPlain(value: unknown): boolean
	if type(value) ~= "table" then
		return PLAIN[type(value)] == true
	end
	for key, inner in value :: any do
		if not (isPlain(key) and isPlain(inner)) then
			return false
		end
	end
	return true
end

-- The player with a user id, a number or a text as events have it, or nil if they have left.
local function playerOf(id: unknown): Player?
	local userId = tonumber(id)
	if userId == nil then
		error("Rodustry: a player is a user id here", 0)
	end
	return Players:GetPlayerByUserId(userId)
end

-- What the place answers.
local function answerOf(what: string, about: number, ...: any): ...any
	local answer = table.pack(question:Invoke(what, about, ...))
	for i = 1, answer.n do
		if not isPlain(answer[i]) then
			error(`Rodustry: a message has data only, and the answer to {what} was something else`, 0)
		end
	end
	return table.unpack(answer, 1, answer.n)
end

-- One of start's functions, whose answer the place has.
local function asks(what: string): (player: Player, ...any) -> ...any
	return function(player: Player, ...: any): ...any
		return answerOf(what, player.UserId, ...)
	end
end

-- What a round is made of, and its name. In a message that can also be a round of a playlist: { playlist, round }.
local function madeOf(made: any, name: string?): (any, string?)
	if type(made) ~= "table" or made.playlist == nil then
		return made, name
	end
	local round = if made.round == nil then 1 else made.round
	if type(round) ~= "number" or round < 1 or round % 1 ~= 0 then
		error(`Rodustry: a playlist's round is a whole number from 1, not {tostring(round)}`, 0)
	end
	local out, own = Server.playlist(made.playlist)(round)
	return out, name or own
end

local server: any = nil

-- The options of Server.start that aren't data, and what there is in their place. Passed over, one would leave the place without
-- what it asked for: a server that everyone may enter, say.
local NOT_DATA: { [string]: string } = {
	rounds = "name it in questions as round, or give a playlist",
	mayEnter = "name it in questions",
	isAdmin = "name it in questions, or give admins",
	mostSchematics = "name it in questions",
	launchData = "name it in questions",
	schematics = "name its four in questions",
	packs = "they are in ServerStorage.RodustryPacks",
	onLeave = "it is leaves, and Told says who",
	onEvent = "listen to Told",
}

local function check(said: any)
	if type(said) ~= "table" then
		error("Rodustry: start takes a table of options", 0)
	end
	for name, instead in NOT_DATA do
		if said[name] ~= nil then
			error(`Rodustry: "{name}" isn't data: {instead}`, 0)
		end
	end
	for name, kind in { campaign = "table", questions = "table", leaves = "boolean" } :: { [string]: string } do
		if said[name] ~= nil and type(said[name]) ~= kind then
			local is = if name == "questions" then "a list" elseif kind == "table" then "a table" else "true or false"
			error(`Rodustry: {name} is {is}, not a {type(said[name])}`, 0)
		end
	end
	if said.campaign ~= nil and said.campaign.isOwner ~= nil then
		error(`Rodustry: a campaign's "isOwner" isn't data: name it in questions`, 0)
	end
	local store = said.store
	if store ~= nil and store ~= true and type(store) ~= "string" then
		error(`Rodustry: store is true or a data store's name, not {tostring(store)}`, 0)
	end
end

-- Server.start by a message: its options, but for what isn't data.
local function start(said: any)
	check(said)
	load(said.backdrop == true)
	local options = table.clone(said)
	options.playlist, options.admins, options.leaves, options.questions = nil, nil, nil, nil

	local answers: { [string]: boolean } = {}
	for _, what in said.questions or {} do
		if table.find(QUESTIONS, what) == nil then
			error(`Rodustry: there is no question "{tostring(what)}"`, 0)
		end
		answers[what] = true
	end
	for what, name in { round = "playlist", isAdmin = "admins" } :: { [string]: string } do
		if answers[what] and said[name] ~= nil then
			error(
				`Rodustry: start takes {if name == "playlist" then "a playlist" else name} or answers {what}, not both`,
				0
			)
		end
	end
	if answers.round then
		options.rounds = function(round: number): (any, string?)
			return madeOf(answerOf("round", round))
		end
	elseif said.playlist ~= nil then
		options.rounds = Server.playlist(said.playlist)
	end
	if answers.isAdmin then
		options.isAdmin = asks("isAdmin")
	elseif said.admins ~= nil then
		options.isAdmin = Server.admins(said.admins)
	end
	options.mayEnter = if answers.mayEnter then asks("mayEnter") else nil
	options.mostSchematics = if answers.mostSchematics then asks("mostSchematics") else nil
	options.launchData = if answers.launchData then asks("launchData") else nil
	local schematics: { [string]: any } = {}
	for name, what in SCHEMATICS do
		schematics[name] = if answers[what] then asks(what) else nil
	end
	for _, name in { "list", "save", "delete" } do
		if next(schematics) ~= nil and schematics[name] == nil then
			error(`Rodustry: a place that has the schematics itself answers "{SCHEMATICS[name]}" too`, 0)
		end
	end
	options.schematics = if next(schematics) ~= nil then schematics else nil
	if said.campaign ~= nil then
		local campaign = table.clone(said.campaign)
		campaign.isOwner = if answers.isOwner then asks("isOwner") else nil
		campaign.store = if campaign.store ~= nil then Server.campaignStore(campaign.store) else nil
		options.campaign = campaign
	end
	if said.store ~= nil then
		options.store = Server.dataStore(if said.store == true then nil else said.store)
	end
	options.packs = Server.packsIn(ServerStorage:FindFirstChild("RodustryPacks"))
	options.onLeave = if said.leaves
		then function(player: Player)
			told:Fire("left", player.UserId)
		end
		else nil
	options.onEvent = function(event: any)
		told:Fire("event", event)
	end
	server = Server.start(options)
end

local function running(): any
	if server == nil then
		error("Rodustry: the server hasn't been started", 0)
	end
	return server
end

local ANSWERS: { [string]: (...any) -> ...any } = {
	start = start,
	status = function(): any
		return running():status()
	end,
	-- As the server has them, but for the Player: `id` is their user id as a text.
	players = function(): any
		local out = {}
		for i, info in running():players() do
			local one = table.clone(info)
			one.player = nil
			out[i] = one
		end
		return out
	end,
	save = function(): buffer?
		return running():save()
	end,
	campaignStatus = function(): any
		return running():campaignStatus()
	end,
	saveCampaign = function(): buffer?
		return running():saveCampaign()
	end,
	writeSave = function(): buffer?
		return running():writeSave()
	end,
	writeCampaign = function(): buffer?
		return running():writeCampaign()
	end,
	nextRound = function(made: any, name: string?): (boolean, string?)
		return running():nextRound(madeOf(made, name))
	end,
	letOut = function(id: unknown, reason: string): boolean
		local at, player = running(), playerOf(id)
		return player ~= nil and at:letOut(player, reason)
	end,
	watch = function(id: unknown, how: any): (boolean, string?)
		local at, player = running(), playerOf(id)
		if player == nil then
			return false, "they left"
		end
		return at:watch(player, how)
	end,
	look = function(id: unknown, view: string, seen: string?): boolean
		local at, player = running(), playerOf(id)
		return player ~= nil and at:look(player, view, seen)
	end,
	prepare = function(id: unknown, view: string): boolean
		local at, player = running(), playerOf(id)
		return player ~= nil and at:prepare(player, view)
	end,
	say = function(id: unknown, text: string): boolean
		local at, player = running(), playerOf(id)
		return player ~= nil and at:say(player, text)
	end,
	tell = function(id: unknown, text: string): boolean
		local at, player = running(), playerOf(id)
		return player ~= nil and at:tell(player, text)
	end,
	setStats = function(id: unknown, stats: any): boolean
		local at, player = running(), playerOf(id)
		return player ~= nil and at:setStats(player, stats)
	end,
	setAppearance = function(target: any, look: any): (boolean, string?)
		local at = running()
		if type(target) == "table" and target.player ~= nil then
			local player = playerOf(target.player)
			if player == nil then
				return false, "they left"
			end
			return at:setAppearance({ player = player }, look)
		end
		return at:setAppearance(target, look)
	end,
	stop = function(reason: string?)
		running():stop(reason)
	end,
}

ask.OnInvoke = function(what: any, ...: any): ...any
	local answer = ANSWERS[what]
	if answer == nil then
		return false, `Rodustry: there is no "{tostring(what)}" to ask for`
	end
	for i = 1, select("#", ...) do
		if not isPlain((select(i, ...))) then
			return false, `Rodustry: a message has data only, and {what} was given something else`
		end
	end
	return (pcall :: any)(answer, ...)
end

-- Last, so that whoever finds the folder finds all of it.
folder.Parent = ServerStorage
