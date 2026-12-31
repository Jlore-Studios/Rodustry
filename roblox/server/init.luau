--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's server for a Roblox place, started by the place's own script (docs/API.md, "Places"):
--
--   local Server = require(ServerScriptService.RodustryServer)
--   local server = Server.start({ rounds = Server.playlist({ mode = "survival" }), name = "My place" })
--   local server = Server.start({ campaign = { isOwner = Server.admins(12), store = Server.campaignStore("12") } })
--
-- It is this folder as a ModuleScript, wherever the place has it on its server, and does nothing until start(). The rest of
-- Rodustry is in ReplicatedStorage: `src` as Rodustry and `roblox/shared` as RodustryShared. The demo place's script
-- (roblox/demo/server.server) is the shortest whole caller.
--
-- What is one place's own comes as options. The functions among them run in threads of their own (Guard): one may yield, and
-- if one errors, it is a warning in the log and the world goes on.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- What each step of this start takes, for whoever asks (roblox/shared/Marks).
local Marks = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Marks")) :: any
Marks.listen()
Marks.say("the server's first line")
local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local core = rodustry:WaitForChild("core")
local Api = require(rodustry:WaitForChild("api")) :: any
local Version = require(core:WaitForChild("core"):WaitForChild("Version")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any
local Teams = require(core:WaitForChild("game"):WaitForChild("Teams")) :: any
local Time = require(core:WaitForChild("arc"):WaitForChild("util"):WaitForChild("Time")) :: any
local Admins = require("@self/Admins")
local Campaign = require("@self/Campaign")
local CampaignStore = require("@self/CampaignStore")
local Files = require("@self/Files")
local FrameReport = require("@self/FrameReport")
local Game = require("@self/Game")
local Guard = require("@self/Guard")
local Invites = require("@self/Invites")
local Iconc = require(core:WaitForChild("gen"):WaitForChild("Iconc")) :: any
local Kept = require("@self/Kept")
local Link = require("@self/Link")
local Packs = require("@self/Packs")
local NameStyles = require(rodustry:WaitForChild("net"):WaitForChild("NameStyles")) :: any
local Skins = require(rodustry:WaitForChild("net"):WaitForChild("Skins")) :: any
local Pauses = require("@self/Pauses")
local Playlist = require("@self/Playlist")
local Runner = require("@self/Runner")
local SchematicStore = require("@self/SchematicStore")
local Stats = require("@self/Stats")
local Steady = require(rodustry:WaitForChild("net"):WaitForChild("Steady")) :: any
local Store = require("@self/Store")
local TextFilter = require("@self/TextFilter")
local Texts = require("@self/Texts")
local Entries = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Entries")) :: any
local Views = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Views")) :: any
local Voice = require("@self/Voice")
local Writing = require("@self/Writing")
Marks.say("the modules")

-- How often what players changed is looked at. Kept says how often it is saved.
local KEEP_SECONDS = 5
-- How long saveCampaign waits at most for a world that is being made as the server closes.
local CLOSING_SECONDS = 15
-- What the players hear when the server stops, if the place says nothing.
local STOPPED = "The server has stopped."

local Server = {}

-- What a round's world is made of: createWorld's options, or { save, seed?, planets? } to go on with a save.
export type Made = Game.Made

export type Options = {
	-- What each round plays, from round 1: what its world is made of, and its map's name if the world has none.
	rounds: ((round: number) -> (Made, string?))?,
	-- A save to go on with, as the first round. Without rounds, each round begins from it anew.
	save: buffer?,
	-- A campaign that this server plays, in place of rounds and a save (docs/API.md, "A campaign's server").
	campaign: Campaign.Options?,
	-- What the server is called: "Rodustry", if nil.
	name: string?,
	-- How many players may be in the world at once, besides admins: as many as the place takes, if nil.
	most: number?,
	-- How many may watch besides (mayEnter, server:watch), admins aside: no limit of its own, if nil.
	mostWatchers: number?,
	-- Who may use the game's own admin tools: nobody, if nil. Asked each time a player enters.
	isAdmin: ((player: Player) -> boolean)?,
	-- Whether a player may enter the world, and if not, why, for them to read: everyone may, if nil. Asked each time. True and a
	-- Watches lets them in to watch only.
	mayEnter: ((player: Player) -> (boolean, (string | Game.Watches)?))?,
	-- Where the players' files (settings, saves, schematics) are between visits: nowhere, if nil.
	store: Store.Interface?,
	-- How many schematics a player may keep, a whole number: as many as there is room for, if nil. Asked as their files are
	-- loaded, and again whenever they want more than the last answer. Only with a store, or the next one.
	mostSchematics: ((player: Player) -> number?)?,
	-- Where the players' schematics are, if the place has them itself: with the other files, if nil.
	schematics: SchematicStore.Functions?,
	-- Images and Instances that show the content (server/Packs). A world's own content is an option of its round.
	packs: { Packs.Pack }?,
	-- Whether the world is only there to be looked at, behind a menu of the place's own (docs/API.md, "A world behind a menu"): whoever may enter
	-- sees all of it and plays no part, and it goes on without anyone who plays. Without rounds, a save and a campaign it is Rodustry's own show.
	backdrop: boolean?,
	-- Whether players go straight into the world, without the main menu: they don't, if nil.
	straight: boolean?,
	-- Whether the players' games load while the first world is made (docs/API.md, "A server that is found early"): they wait for it, if nil.
	early: boolean?,
	-- Which entries the main menu has, by name (Server.MENU), and the menu in the world (Server.PAUSED): all, if nil. The second may
	-- have some of the place's own among them (roblox/shared/Entries): onEvent hears "pressed" when a player presses one.
	menu: { string }?,
	paused: { string | { id: string, text: string, icon: string? } }?,
	-- Blocks, by name, that this server has in no world, whatever its rules, its map, its save or its campaign say.
	bannedBlocks: { string }?,
	-- Where the source code of what this place runs is, a text for its credits: this repository, if nil. A place that changed
	-- Rodustry names where its own is.
	source: string?,
	-- The colors that a player's name can have, by the ids that setAppearance takes (src/net/NameStyles).
	nameStyles: { [string]: { colors: { string }, moves: number? } }?,
	-- The skins that units and turrets can have, by the ids that setAppearance takes, which the clients paint (src/net/Skins).
	skins: { [string]: { colors: { string }, pattern: string?, paint: { string }?, glows: boolean? } }?,
	-- Whether players have Roblox's own list of who plays, with its tabs for friends and the whole world, in place of the game's.
	robloxList: boolean?,
	-- The least light there is at night, for those who look, from 0 to 1: 0, as dark as Mindustry has it, if nil.
	leastLight: number?,
	-- Has the players' clients count their frames, and say now and then how it runs for them: the event "frameReport" of onEvent (server/FrameReport).
	frameReport: FrameReport.Options?,
	-- Who hears a player who talks: "everyone", or "team" for those of the same one. Nobody, if nil.
	voice: string?,
	-- When a world has music, if the place has any: "always", a track after another from its beginning, or "sometimes", as upstream has it,
	-- which is what counts if nil. A backdrop is silent if nil.
	music: string?,
	-- What a friend whom a player invites from the game brings along, a text of 200 letters at most (Player:GetJoinData().LaunchData):
	-- nothing, if nil. Asked as the player presses the button for it, and may yield for a second or two. friend is the user id of whom
	-- the invite is for, or nil if the player has yet to choose.
	launchData: ((player: Player, friend: number?) -> string?)?,
	-- Hears a player who has left the world and is done here, for the place to send them elsewhere. Their screen waits for it.
	-- Those who leave see the main menu, if nil.
	onLeave: ((player: Player) -> ())?,
	-- Hears each event of the world.
	onEvent: ((event: any) -> ())?,
}

local OPTIONS: { [string]: string } = {
	rounds = "function",
	save = "buffer",
	campaign = "table",
	bannedBlocks = "table",
	name = "string",
	most = "number",
	mostWatchers = "number",
	isAdmin = "function",
	mayEnter = "function",
	store = "table",
	mostSchematics = "function",
	schematics = "table",
	packs = "table",
	backdrop = "boolean",
	straight = "boolean",
	early = "boolean",
	menu = "table",
	paused = "table",
	source = "string",
	nameStyles = "table",
	skins = "table",
	robloxList = "boolean",
	leastLight = "number",
	frameReport = "table",
	voice = "string",
	music = "string",
	launchData = "function",
	onLeave = "function",
	onEvent = "function",
}

export type PlayerInfo = {
	player: Player,
	id: string,
	name: string,
	team: string,
	admin: boolean,
	unit: number?,
	x: number,
	y: number,
	-- Whether they only watch: then x and y are where they look, and `watches` is the id of whom they follow, if anyone.
	watcher: boolean?,
	watches: string?,
}

local Running = {}
Running.__index = Running

-- What start() returns. Its fields are its own: a place uses the functions.
export type Server = typeof(setmetatable(
	{} :: {
		game: Game.Game,
		kept: Kept.Kept,
		campaign: Campaign.Campaign?,
		runner: Runner.Runner,
		connections: { RBXScriptConnection },
		stopped: boolean,
		-- Whether Roblox is closing the server.
		closing: boolean,
		-- Where a world behind a menu can be looked at. Nil if this one isn't behind any.
		views: { any }?,
		-- Where each player looks at it, and the same as a list, or nil while that is nobody.
		looks: { [Player]: any },
		sees: { any }?,
		-- What was written last for who asked, by the world's function for it.
		writings: { [string]: Writing.Writing },
		-- The view that they saw last: a client has that one ready.
		saw: { [Player]: string },
		-- Where each may look next (prepare), and what the place asked for them, as asksOf has it.
		nexts: { [Player]: any },
		asks: { [Player]: any },
	},
	Running
))

-- One place has one server, and its remotes one pair of ends.
local started = false

-- The names of the menus' entries. Rodustry's main menu has no Steam workshop.
Server.MENU = table.freeze({
	"campaign",
	"join",
	"custom",
	"load",
	"schematics",
	"database",
	"about",
	"editor",
	"mods",
	"settings",
	"quit",
})
-- On a phone "database" is in the place of "load", and "invite" is in that of "host" for who can invite.
Server.PAUSED = table.freeze({ "settings", "save", "load", "database", "host", "invite", "players", "quit" })
-- What the option music can be.
local MUSIC = table.freeze({ "always", "sometimes" })

local function checkEntries(name: string, entries: { string }?, all: { string })
	if entries == nil then
		return
	end
	for _, entry in entries do
		if table.find(all, entry) == nil then
			error(`Rodustry: the option "{name}" has no entry "{tostring(entry)}"`, 0)
		end
	end
end

local function check(options: Options)
	if type(options) ~= "table" then
		error("Rodustry: start takes a table of options", 0)
	end
	for name, value in options :: any do
		local kind = OPTIONS[name]
		if kind == nil then
			error(`Rodustry: start has no option "{tostring(name)}"`, 0)
		elseif type(value) ~= kind then
			error(`Rodustry: the option "{name}" is a {kind}, not a {type(value)}`, 0)
		end
	end
	if options.campaign ~= nil then
		if options.rounds ~= nil or options.save ~= nil then
			error("Rodustry: start takes a campaign, or rounds and a save, not both", 0)
		end
		Campaign.check(options.campaign)
	elseif options.rounds == nil and options.save == nil and options.backdrop ~= true then
		error("Rodustry: start needs rounds, or a save to go on with, or a campaign", 0)
	end
	if options.early and options.backdrop then
		-- Its clients need to know where they may look, which the world says.
		error(`Rodustry: the option "early" is not for a backdrop`, 0)
	end
	if options.most ~= nil and not (options.most >= 1 and options.most % 1 == 0) then
		error(`Rodustry: the option "most" is a whole number from 1`, 0)
	end
	if options.mostWatchers ~= nil and not (options.mostWatchers >= 0 and options.mostWatchers % 1 == 0) then
		error(`Rodustry: the option "mostWatchers" is a whole number from 0`, 0)
	end
	if options.leastLight ~= nil and not (options.leastLight >= 0 and options.leastLight <= 1) then
		error(`Rodustry: the option "leastLight" is a number from 0 to 1`, 0)
	end
	if options.frameReport ~= nil then
		FrameReport.check(options.frameReport)
	end
	local store: any = options.store
	if store ~= nil and (type(store.load) ~= "function" or type(store.save) ~= "function") then
		error(`Rodustry: the option "store" has the functions load and save`, 0)
	end
	if options.schematics ~= nil then
		SchematicStore.check(options.schematics)
	end
	for _, name in { "name", "source" } do
		local text = (options :: any)[name]
		local wrong = if text ~= nil then Guard.wrongText(text) else nil
		if wrong ~= nil then
			error(`Rodustry: the option "{name}": {wrong}`, 0)
		end
	end
	if options.nameStyles ~= nil then
		NameStyles.check(options.nameStyles)
	end
	if options.skins ~= nil then
		Skins.check(options.skins)
	end
	if options.packs ~= nil then
		Packs.check(options.packs)
	end
	if options.voice ~= nil and table.find(Voice.WHO, options.voice) == nil then
		error(`Rodustry: the option "voice" is "everyone" or "team"`, 0)
	end
	if options.music ~= nil and table.find(MUSIC, options.music) == nil then
		error(`Rodustry: the option "music" is "always" or "sometimes"`, 0)
	end
	checkEntries("menu", options.menu, Server.MENU)
	Entries.check(options.paused, Server.PAUSED, Iconc.NAMES)
end

-- What a playlist (server/Playlist) plays, as `rounds`: { mode?, maps?, seed?, read? }.
function Server.playlist(options: Playlist.Options?): (round: number) -> (any, string?)
	local given = (if options == nil then {} else options) :: Playlist.Options
	Playlist.check(given)
	return Playlist.new({ mode = given.mode, maps = given.maps, seed = given.seed, read = given.read or Files.read })
end

-- The players' files in a data store of this experience, as `store`: "RodustryFiles", if it has no name.
function Server.dataStore(name: string?): Store.Interface
	if name ~= nil and (type(name) ~= "string" or name == "") then
		error("Rodustry: a data store's name is a text", 0)
	end
	return Store.new(game.JobId, task.wait, name) :: any
end

-- Where a campaign is between servers, as a campaign's `store`: the one of this id in a data store of this experience,
-- "RodustryCampaigns", if it has no name. One server at a time has it.
function Server.campaignStore(id: string, name: string?): CampaignStore.Interface
	return CampaignStore.new(id, game.JobId, task.wait, os.time, name) :: any
end

-- The packs in a folder of ModuleScripts (server/Packs), as `packs`.
function Server.packsIn(folder: Instance?): { Packs.Pack }
	Packs.checkFolder(folder)
	return Packs.read(folder)
end

-- Those with these user ids, "12, 34", as `isAdmin`.
function Server.admins(ids: unknown): (player: Player) -> boolean
	return Admins.of(ids)
end

-- Makes the first world, before there is a game, and rests meanwhile after so many seconds.
local function making(seconds: number): (made: any, name: any) -> any
	return function(made: any, name: any): any
		Api.setRest(Pauses.new(seconds))
		local ok, world = pcall(Game.make :: any, made, name)
		Api.setRest(nil)
		return if ok then world else error(world, 0)
	end
end

-- What this server's campaign is played in, or nil: there is another world, or one that failed. Not while the game loads.
local function campaignOf(playing: Game.Game, runner: Runner.Runner): any
	return if playing.campaign
			and not playing.broken
			and not playing.closed
			and runner.failure == nil
		then playing.world
		else nil
end

-- Saves for the last time what is kept of the players and the campaign, at once. Yields until it is.
local function keep(self: Server)
	local campaign = self.campaign
	local kept = campaign == nil
	if campaign ~= nil then
		task.spawn(function()
			self.game:settle()
			campaign:close(campaignOf(self.game, self.runner))
			kept = true
		end)
	end
	self.kept:close()
	while not kept do
		task.wait()
	end
end

-- The rounds of a backdrop that has none of its own.
local function show(_round: number): (Made, string?)
	return { mode = "show" }, nil
end

-- Keeps where a player looks, or nil once they don't, and where they may look next, for the world to know which parts of it are seen. Until the first of
-- them looks somewhere nothing is known.
local function looksAt(self: any, player: Player, view: any, next: any)
	if self.looks[player] == view and self.nexts[player] == next then
		return
	end
	self.looks[player], self.nexts[player] = view, next
	local sees = {}
	for _, all in { self.looks, self.nexts } do
		for _, one in all do
			if table.find(sees, one) == nil then
				table.insert(sees, one)
			end
		end
	end
	self.sees = sees
end

-- A player's client has all of a view there. The place hears it once for each that it asked for, in each world.
local function whole(self: any, player: Player, view: string, next: boolean)
	local asks, game_ = self.asks[player], self.game
	if asks == nil or view ~= if next then asks.next else asks.look then
		return
	elseif asks.round ~= game_.round then
		asks.round, asks.toldLook, asks.toldNext = game_.round, false, false
	end
	if if next then asks.toldNext else asks.toldLook then
		return
	elseif next then
		asks.toldNext = true
	else
		asks.toldLook = true
	end
	game_:tell({ type = "whole", tick = game_.world:status().tick, player = tostring(player.UserId), view = view })
end

-- Lets whoever may enter a backdrop in to look, whatever else the place says of them.
local function looks(mayEnter: ((player: Player) -> (boolean, any))?): (player: Player) -> (boolean, any)
	return function(player: Player): (boolean, any)
		if mayEnter ~= nil then
			local may, why = mayEnter(player)
			if not may then
				return false, why
			end
		end
		return true, { everything = true }
	end
end

-- What a client finds of this server: its remotes, and what answers them. The world is asked for in `current`, and has what came before it.
type Front = {
	-- Those of the start that has it now.
	options: Options,
	current: Game.Game?,
	link: Link.Link,
	texts: any,
	kept: Kept.Kept,
	-- The players who have left the place. What of theirs is still on its way is for nobody, and would seat them for good.
	gone: { [Player]: boolean },
	leaving: RBXScriptConnection,
	-- What the clients sent before there was a world, in its order.
	waiting: { { player: Player, intent: buffer } },
}

-- Makes them. views: where one may look, of a world behind a menu.
local function serve(options: Options, views: any): Front
	local self: any = {
		options = options,
		current = nil,
		gone = setmetatable({}, { __mode = "k" }),
		waiting = {},
	}
	local gone: { [Player]: boolean } = self.gone
	-- Has the place hear an event of the world, or of a player before there is one: then without a tick.
	function self.tell(_self: any, event: any)
		local current: Game.Game? = self.current
		if current ~= nil then
			event.tick = if current.world:isClosed() then nil else current.world:status().tick
			current:tell(event)
		end
	end
	if options.frameReport ~= nil then
		-- Before the remotes, which a client waits for: it looks for this one once.
		FrameReport.new(options.frameReport, {
			tell = function(player: Player, report: any)
				self:tell({
					type = "frameReport",
					player = tostring(player.UserId),
					input = report.input,
					display = report.display,
					screen = report.screen,
					quality = report.quality,
					memory = report.memory,
					seconds = report.seconds,
					states = report.states,
				})
			end,
			clock = os.clock,
		}):serve()
	end

	Files.serve(os.clock)
	local texts = Texts.new(
		TextFilter.new(),
		os.clock,
		function(player: Player, why: Texts.Refusal, intent: any, waited: boolean)
			if self.current ~= nil then
				self.current:refuse(player, why, intent, waited)
			end
		end,
		function()
			if self.current ~= nil then
				self.current:settle()
			end
		end
	)
	texts:serve()
	local link = Link.new(
		function(player: Player, intent: buffer)
			if gone[player] then
				return
			elseif self.current ~= nil then
				self.current:take(player, intent)
			else
				table.insert(self.waiting, { player = player, intent = intent })
			end
		end,
		os.clock,
		{
			straight = options.straight == true,
			leaves = options.onLeave ~= nil,
			menu = options.menu,
			paused = options.paused,
			source = options.source,
			nameStyles = if options.nameStyles ~= nil
				then NameStyles.write(NameStyles.check(options.nameStyles))
				else nil,
			skins = if options.skins ~= nil then Skins.write(Skins.check(options.skins)) else nil,
			robloxList = options.robloxList,
			leastLight = options.leastLight,
			bannedBlocks = options.bannedBlocks,
			views = if views ~= nil then Views.write(views) else nil,
			music = options.music,
		}
	)
	-- The world, for a client that asks what is in it.
	local function world(): Game.Game
		while self.current == nil do
			task.wait()
		end
		return self.current
	end
	Packs.new(
		options.packs or {},
		function(_player: Player): { string }?
			return world():planets()
		end,
		os.clock,
		function(): any
			local playing = world()
			playing:settle()
			return { key = tostring(playing.round), packs = playing.world:packs(), own = playing:hasOwnContent() }
		end
	):serve()
	Invites.new({
		launchData = if options.launchData ~= nil
			then function(player: Player, friend: number?): string?
				local ask = self.options.launchData
				return if ask ~= nil then ask(player, friend) else nil
			end
			else nil,
		closed = function(player: Player)
			self:tell({ type = "inviteClosed", player = tostring(player.UserId) })
		end,
		clock = os.clock,
		wait = task.wait,
		spawn = task.spawn,
	}):serve()
	local kept = Kept.new({
		store = options.store,
		clock = os.clock,
		wait = task.wait,
		spawn = task.spawn,
		refused = function(player: Player, name: string?, most: number?)
			link:event(player, "notKept", if most == nil then name else { name = name, most = most })
		end,
		mostSchematics = if options.mostSchematics ~= nil
			then function(player: Player): number?
				local ask = self.options.mostSchematics
				return if ask ~= nil then ask(player) else nil
			end
			else nil,
		may = function(player: Player, most: number | false | nil)
			link:event(player, "mostSchematics", most)
		end,
		full = function(player: Player, count: number, most: number)
			self:tell({ type = "schematicsFull", player = tostring(player.UserId), count = count, most = most })
		end,
		schematics = if options.schematics == nil
			then nil
			else SchematicStore.new(options.schematics, {
				clock = os.clock,
				wait = task.wait,
				newId = function(): string
					return game:GetService("HttpService"):GenerateGUID(false)
				end,
			}),
		back = function(player: Player, files: { any }, why: string?, most: number?)
			link:event(player, "schematicsBack", { files = files, why = why, most = most })
		end,
	})
	-- Last: whoever finds this one finds all of them.
	kept:serve()
	self.link, self.texts, self.kept = link, texts, kept
	self.leaving = Players.PlayerRemoving:Connect(function(player: Player)
		gone[player] = true
		kept:leave(player)
	end)
	return self
end

-- The one of a start that was `early` and whose world couldn't be. Its clients wait for the next start.
local front: Front? = nil

local function start(given: Options): Server
	local options = given
	if given.backdrop then
		options = table.clone(given)
		options.straight, options.mayEnter = true, looks(given.mayEnter)
		if given.rounds == nil and given.save == nil and given.campaign == nil then
			options.rounds = show
		end
	end
	Marks.say("the place's own script, up to start()")
	-- As the client's launcher does: both ends name the same version, and so do the saves.
	Version.init(Version.RODUSTRY)
	-- Players are units of the simulation, not Roblox characters.
	Players.CharacterAutoLoads = false
	-- The world has no clock of its own to know the date by.
	Time.setMillis(DateTime.now().UnixTimestampMillis)
	Files.use()
	Api.banBlocks(options.bannedBlocks or {})

	local campaign: Campaign.Campaign? = nil
	if options.campaign ~= nil then
		campaign = Campaign.new(options.campaign, {
			clock = os.clock,
			wait = task.wait,
			spawn = task.spawn,
			notKept = function(problem: string, over: boolean)
				warn(`Rodustry: the campaign wasn't saved: {problem}`)
				local current = if front ~= nil then front.current else nil
				if current == nil then
					return
				end
				if over and current.campaign then
					for _, info in current:players() do
						current.options.link:event(info.player, "notKept", nil)
					end
				end
				current:tell({
					type = "campaignNotKept",
					tick = if current.closed then nil else current.world:status().tick,
					problem = problem,
					over = over,
				})
			end,
		})
	end
	local rounds = options.rounds
	local first: Game.Given
	if campaign ~= nil then
		first = { options = campaign.made, name = nil, world = nil }
	elseif options.save ~= nil then
		first = { options = { save = options.save }, name = nil, world = nil }
	else
		local made, name = (rounds :: any)(1)
		first = { options = made, name = name, world = nil }
	end
	-- Whatever the place does as it closes, the players' files are saved, and the campaign.
	local running: Server? = nil
	local function closing()
		if running ~= nil then
			running.closing = true
			keep(running)
			return
		end
		local kept = front == nil
		if front ~= nil then
			task.spawn(function()
				(front :: Front).kept:close()
				kept = true
			end)
		end
		if campaign ~= nil then
			campaign:close()
		end
		while not kept do
			task.wait()
		end
	end
	if campaign ~= nil or options.early then
		-- Already now: a server can close while its first world is still being made, and has the campaign by then, or players' files.
		game:BindToClose(closing)
	end
	if options.early and front == nil then
		local made = serve(options, nil)
		front = made
		-- Whoever is done loading before the world is hears that it is on its way.
		made.link:making(true)
		Marks.say("a client finds the server")
	end
	-- Before anything that a client can find: if this can't be, the place may start with something else.
	local pause = if options.backdrop then Pauses.BESIDE else Pauses.SECONDS
	local make = making(pause)
	first.world = if campaign ~= nil then campaign:begin(make) else make(first.options, first.name)
	Marks.say("the content and the first world")

	local views = if options.backdrop then first.world:views() else nil
	local self: any = nil
	local early = front ~= nil
	local served = front or serve(options, views)
	served.options, front = options, served
	local link, texts, kept = served.link, served.texts, served.kept
	local playing = Game.new({
		link = link,
		texts = texts,
		clock = os.clock,
		first = first,
		rounds = rounds or function(_round: number): (any, string?)
			return if campaign ~= nil then campaign.made else { save = options.save }, nil
		end,
		name = options.name or "Rodustry",
		most = options.most or Players.MaxPlayers,
		mostWatchers = options.mostWatchers,
		goesOn = options.backdrop,
		sees = if options.backdrop
			then function(): { any }?
				return if self ~= nil then self.sees else nil
			end
			else nil,
		onWhole = if options.backdrop
			then function(player: Player, view: string, next: boolean)
				if self ~= nil then
					whole(self, player, view, next)
				end
			end
			else nil,
		entries = Entries.ids(options.paused),
		deltas = true,
		isAdmin = options.isAdmin,
		mayEnter = options.mayEnter,
		onLeave = options.onLeave,
		nameStyles = if options.nameStyles ~= nil then NameStyles.check(options.nameStyles) else nil,
		isOwner = if options.campaign ~= nil then options.campaign.isOwner else nil,
		campaign = campaign,
		onEvent = if campaign == nil
			then options.onEvent
			else function(event: any)
				campaign:hear(event)
				if options.onEvent ~= nil then
					options.onEvent(event)
				end
			end,
		rest = function(waits: () -> ()): () -> ()
			return Pauses.new(pause, waits)
		end,
	})
	-- With as many units, clients aren't told in each snapshot of one that goes on as it went. math.huge turns it off, while the game runs too.
	Steady.FROM = 60
	-- A base of thousands that is lost falls within some seconds, as many buildings in a tick. In one tick it was half a second of nothing for everybody.
	Teams.FALLS = 100
	-- With a world the content is there, and from here on nothing changes a class.
	Api.settleClasses()
	if early then
		link:making(false)
	end
	served.current = playing
	for _, sent in served.waiting do
		if not served.gone[sent.player] then
			-- Each as the event it came with: what goes wrong with one is no fault of this start.
			task.spawn(playing.take, playing, sent.player, sent.intent)
		end
	end
	table.clear(served.waiting)

	local runner = Runner.new(function(ticks: number): number
		return playing:tick(ticks)
	end, function(problem: string)
		local tick = if playing.world:isClosed() then 0 else playing.world:status().tick
		playing:tell({ type = "failed", tick = tick, problem = problem })
	end)
	self = setmetatable({
		game = playing,
		kept = kept,
		campaign = campaign,
		runner = runner,
		connections = { served.leaving },
		stopped = false,
		closing = false,
		views = views,
		looks = {},
		nexts = {},
		asks = {},
		sees = nil :: { any }?,
		writings = {},
		saw = {},
	}, Running)
	table.insert(
		self.connections,
		Players.PlayerRemoving:Connect(function(player: Player)
			playing:remove(player)
			looksAt(self, player, nil, nil)
			self.saw[player], self.asks[player] = nil, nil
		end)
	)
	running = self
	if campaign == nil and not options.early then
		game:BindToClose(closing)
	end
	runner:start()
	Marks.say("the world runs, and lets players in")
	if options.voice ~= nil then
		local voice = Voice.new(options.voice, function(): { any }
			return playing:players()
		end)
		task.spawn(function()
			while not self.stopped do
				voice:update()
				task.wait(Voice.PAUSE)
			end
		end)
	end
	task.spawn(function()
		while not self.stopped do
			task.wait(KEEP_SECONDS)
			kept:update()
			playing:settle()
			if campaign ~= nil and not self.stopped then
				campaign:update(campaignOf(playing, runner), function(run: () -> ())
					playing:later(run)
				end)
			end
		end
	end)
	return self
end

-- Starts the game, once for each server, and returns what the place has it by. Errors, saying why, if an option can't be, or
-- if the first world can't: then nothing has begun, and the place may start it with something else. It yields, for the first
-- world takes seconds to make.
function Server.start(options: Options): Server
	check(options)
	if started then
		error("Rodustry: this server has been started before", 0)
	end
	started = true
	local ok, server = pcall(start, options)
	if not ok then
		started = false
		error(server, 0)
	end
	return server
end

-- Whether there is a world: none once the server has stopped, or if the last one failed for good. While one is being made,
-- this waits for it, and with it whoever asks for anything below.
local function there(self: Server): boolean
	self.game:settle()
	return not self.stopped and not self.game.world:isClosed()
end

-- The world that is played, or nil: it failed, or the server has stopped. Not while one is made.
local function worldOf(self: Server): any
	local playing = self.game
	return if self.stopped
			or playing.closed
			or playing.broken
			or self.runner.failure ~= nil
			or playing.world:isClosed()
		then nil
		else playing.world
end

-- How the world stands (docs/API.md, "A world"), and besides: `number`, the round's, from 1, `map`, its map's name, and
-- `left`, the ticks until the next round once this one is over, and `length`, how many ticks each update has now (Beats). Nil once the server
-- has stopped.
function Running.status(self: Server): any
	if not there(self) then
		return nil
	end
	local status = table.clone(self.game.world:status())
	status.number, status.map, status.left = self.game.round, self.game:mapName(), self.game.left
	status.length = self.runner.beats.length
	if status.round ~= nil then
		-- As the events have it (Game).
		local round = table.clone(status.round)
		round.number = self.game.round
		status.round = table.freeze(round)
	end
	return table.freeze(status)
end

-- Those in the world, in the order they came, as the world has them, each with their Player.
function Running.players(self: Server): { PlayerInfo }
	return if there(self) then self.game:players() else {}
end

-- The game as it is now, as a buffer of a save. Nil when there is no world to save: the server has stopped, or the world has
-- just failed or is being made. A place writes what it gets over the save it has, so this doesn't wait for a world that may
-- not be the one it means. Nor is there one of a round of Rodustry's own modes, Hex PvP and Tower Defense: its map would come back
-- without the round, as a world that nobody can win or lose and that never ends.
function Running.save(self: Server): buffer?
	if self.stopped or self.game:isBusy() or self.game.broken then
		return nil
	end
	local world = self.game.world
	return if world:status().round == nil then world:save() else nil
end

-- How the campaign stands that is played (docs/API.md, "The campaign"), or nil.
function Running.campaignStatus(self: Server): any
	self.game:settle()
	local world = campaignOf(self.game, self.runner)
	return if world == nil then nil else world:campaign()
end

-- The campaign as it is now, as a buffer: a campaign's `state`. While a world is being made it is the last whole one that this
-- server has of the campaign that it was given last. As Roblox closes the server, this waits for that world. Nil if none is
-- played, or there is none yet.
function Running.saveCampaign(self: Server): buffer?
	local campaign = self.campaign
	local waits = self.closing and not self.stopped and self.game:isBusy()
	if waits then
		-- It is the last time that anyone asks, so the sector that is on its way counts. But Roblox gives a server 30 seconds
		-- to close, and whoever asks has yet to write it somewhere.
		local till = os.clock() + CLOSING_SECONDS
		while self.game:isBusy() and os.clock() < till do
			task.wait()
		end
	end
	local busy = self.game:isBusy()
	local world = if busy then nil else campaignOf(self.game, self.runner)
	if world ~= nil then
		return world:saveCampaign()
	elseif campaign ~= nil and (waits or (busy and not self.stopped)) then
		-- For one who waited also if the launch failed, or if someone has stopped the server by now.
		return campaign.made.campaign.state
	end
	return nil
end

-- Waits for what is written of this world, and gives it. Nil if there is another world before that, a campaign's next sector too, or none. Errors if
-- it can't be written.
local function written(self: Server, writing: Writing.Writing): buffer?
	local state = Vars.state
	local function same(): boolean
		-- Each world has a state of its own.
		return worldOf(self) == writing.world and rawequal(Vars.state, state)
	end
	writing.waiting += 1
	while same() and not writing:isOver() do
		task.wait()
	end
	writing.waiting -= 1
	if not same() then
		return nil
	elseif writing.problem ~= nil then
		error(`Rodustry: the world can't be written: {writing.problem}`, 0)
	end
	return writing.state
end

-- What one of the two below waits for, if the server's campaign doesn't see to it: what is under way, or else a new one.
local function writes(self: Server, what: "capture" | "captureCampaign", world: any): Writing.Writing
	local last: any = self.writings[what]
	if last ~= nil and last:isOpen(world) then
		return last
	end
	-- After one that failed all in one tick, as this one might fail the same way.
	local ahead = last == nil or last.problem == nil
	local writing = Writing.new(world, os.clock())
	self.writings[what] = writing
	self.game:later(function()
		writing:run(function(): () -> buffer
			return world[what](world, ahead)
		end)
	end)
	return writing
end

-- save() for one who can wait: the world is written beside the game, some ms after each tick, and this yields until it is. What it gives is never older
-- than the call, and who asks before the world is taken gets the same. Nil when save() would be, and if the world ends meanwhile or is another.
function Running.writeSave(self: Server): buffer?
	self.game:settle()
	local world = worldOf(self)
	if world == nil or world:status().round ~= nil then
		return nil
	end
	return written(self, writes(self, "capture", world))
end

-- saveCampaign() for one who can wait, the same way. It shares the work with the server's own saves.
function Running.writeCampaign(self: Server): buffer?
	self.game:settle()
	local world, campaign = worldOf(self), self.campaign
	if world == nil or not self.game.campaign then
		return nil
	elseif campaign == nil then
		-- One that nextRound brought.
		return written(self, writes(self, "captureCampaign", world))
	end
	return written(
		self,
		campaign:write(world, function(run: () -> ())
			self.game:later(run)
		end)
	)
end

-- Has a player, a unit or a building ({ player = Player }, { unit = id }, { building = { x, y } }) shown with a skin and a name
-- style (docs/API.md, "Appearance"). Returns whether it is there, or why not. A player keeps theirs until they leave
-- the place.
function Running.setAppearance(self: Server, target: any, look: any): (boolean, string?)
	if not there(self) then
		return false, "the server has stopped"
	end
	local styles, style = self.game.options.nameStyles, if type(look) == "table" then look.nameStyle else nil
	if styles ~= nil and style ~= nil and styles[style] == nil then
		error(`Rodustry: the option "nameStyles" has no "{tostring(style)}"`, 2)
	end
	return self.game:setAppearance(target, look)
end

local function checkPlayer(what: string, player: any)
	if type(player) ~= "userdata" and type(player) ~= "table" then
		error(`Rodustry: {what} takes a Player`, 3)
	end
end

local function checkReason(what: string, reason: any)
	local wrong = Guard.wrongText(reason)
	if wrong ~= nil then
		error(`Rodustry: {what} takes the reason as a text: {wrong}`, 3)
	end
end

-- Gives a player up to four short values with names, { { name = "Wins", value = 12 } }, in place of those they had: in the list of
-- players under their name, and as `leaderstats` on the Player. nil or none takes them away. Returns whether they are still in
-- the place. This never yields.
function Running.setStats(_self: Server, player: Player, stats: { Stats.Stat }?): boolean
	checkPlayer("setStats", player)
	local ok, why: any = pcall(Stats.check :: any, stats)
	if not ok then
		error(`Rodustry: setStats: {why}`, 2)
	end
	if player.Parent == nil then
		return false
	end
	Stats.set(player, stats)
	return true
end

-- Lets a player out of the world, whose game shows them the reason. They stay in the place, and may enter again if
-- `mayEnter` lets them. Returns whether they were in.
function Running.letOut(self: Server, player: Player, reason: string): boolean
	checkPlayer("letOut", player)
	checkReason("letOut", reason)
	return self.game:letOut(player, reason)
end

-- The place of a view that a player is to see, or nil if there is none or they are gone.
local function placeOf(self: any, what: string, player: Player, view: string): any
	checkPlayer(what, player)
	if type(view) ~= "string" then
		error(`Rodustry: {what} takes the view as a text`, 3)
	elseif self.views == nil then
		error(`Rodustry: {what} is for a server with the option backdrop`, 3)
	end
	return if player.Parent ~= nil then Views.find(self.views, view) else nil
end

-- What the place asked for a player, as they call it, and what of that they were told is whole.
local function asksOf(self: any, player: Player): any
	local asks = self.asks[player]
	if asks == nil then
		asks = { look = nil, next = nil, toldLook = false, toldNext = false, round = self.game.round }
		self.asks[player] = asks
	end
	return asks
end

-- Has the client of a player look at another part of a world behind a menu (docs/API.md, "A world behind a menu"): a view of
-- `world:views()` by its name, or a place of its own, "x,y,width,height" in tiles. Returns whether there is such a view. A client loads the
-- game once it is told for the first time, so they needn't be in the world. This never yields.
-- seen: how much of it they see, "all", "dimmed" or "none". Nobody looks at a battle of which they see none, but for one that they haven't seen yet: their
-- client makes that one ready.
function Running.look(self: Server, player: Player, view: string, seen: string?): boolean
	local place = placeOf(self, "look", player, view)
	if seen ~= nil and table.find(Views.HOW, seen) == nil then
		error('Rodustry: look takes how much is seen as "all", "dimmed" or "none"', 2)
	elseif place == nil then
		return false
	end
	local none = seen == "none"
	looksAt(self, player, if none and self.saw[player] == view then nil else place, nil)
	local asks = asksOf(self, player)
	if asks.look ~= view then
		asks.look, asks.toldLook = view, false
	end
	asks.next, asks.toldNext = nil, false
	if not none then
		self.saw[player] = view
	end
	player:SetAttribute(Views.NEXT, nil)
	player:SetAttribute(Views.SEEN, seen)
	player:SetAttribute(Views.LOOK, view)
	return true
end

-- Has the client of a player make another view ready, for a look that may come, while it goes on showing what it shows. It takes, checks and returns what look
-- does, and never yields. The next one takes this one's place, and a look ends it. The battle of that view goes on meanwhile, as the one that is seen.
function Running.prepare(self: Server, player: Player, view: string): boolean
	local place = placeOf(self, "prepare", player, view)
	if place == nil then
		return false
	end
	looksAt(self, player, self.looks[player], place)
	local asks = asksOf(self, player)
	if asks.next ~= view then
		asks.next, asks.toldNext = view, false
	end
	player:SetAttribute(Views.NEXT, view)
	return true
end

-- Has a player who is in the world watch from now on, as mayEnter can have them enter (docs/API.md, "Who watches"), or play again,
-- for false. Returns whether they do, or false and why not. They are sent the world anew.
function Running.watch(self: Server, player: Player, how: Game.Watches | false): (boolean, string?)
	checkPlayer("watch", player)
	if how ~= false and type(how) ~= "table" then
		error("Rodustry: watch takes how they watch, a table, or false", 2)
	end
	return self.game:watch(player, how)
end

local function checkText(what: string, player: Player, text: string)
	if type(player) ~= "userdata" and type(player) ~= "table" then
		error(`Rodustry: {what} takes a Player`, 3)
	elseif type(text) ~= "string" or utf8.len(text) == nil then
		error(`Rodustry: {what} takes a text, in UTF-8`, 3)
	elseif not string.find(text, "%S") then
		error(`Rodustry: {what} has nothing to say: the text is empty`, 3)
	elseif #text > Guard.MOST_TEXT then
		error(`Rodustry: a text to {what} has {Guard.MOST_TEXT} bytes at most, not {#text}`, 3)
	end
end

-- Shows a player a text over their game, which stays until they press OK. Who isn't in the world yet sees it once they are.
-- Returns whether they are still in the place. This never yields.
function Running.say(self: Server, player: Player, text: string): boolean
	checkText("say", player, text)
	return self.game:say(player, text)
end

-- Shows a player a line that goes away by itself after some seconds, under the same rules. Returns the same.
function Running.tell(self: Server, player: Player, text: string): boolean
	checkText("tell", player, text)
	return self.game:say(player, text, true)
end

-- Ends the round now. The next one is what `rounds` says, or this world, given as `rounds` gives it. Those who play go
-- along. A campaign that is given here is the server's own as soon as the old world is gone, if this server plays one. Returns
-- true, or false and why.
function Running.nextRound(self: Server, made: Made?, name: string?): (boolean, string?)
	self.game:settle()
	local campaign, given = self.campaign, made
	if campaign ~= nil then
		local world = campaignOf(self.game, self.runner)
		if world ~= nil then
			-- What it goes on from, now or after the round that comes between, or if the one that is given can't be.
			campaign:take(world)
		end
		given = campaign:given(made)
	end
	local ok, why = self.game:next(given, name)
	if not self.stopped then
		-- It may stand still since a world failed.
		self.runner:start()
	end
	return ok, why
end

-- Stops the server for good: everyone is let out of the world and told the reason, the world is gone, and the players' files
-- are saved, for which it yields. To keep the world, save() before.
function Running.stop(self: Server, reason: string?)
	if reason ~= nil then
		checkReason("stop", reason)
	end
	if not self.stopped then
		self.stopped = true
		self.runner:stop()
		self.game:settle()
		local world = campaignOf(self.game, self.runner)
		if self.campaign ~= nil and world ~= nil then
			self.campaign:take(world)
		end
		self.game:close(reason or STOPPED)
	end
	keep(self)
	for _, connection in self.connections do
		connection:Disconnect()
	end
	table.clear(self.connections)
end

return table.freeze(Server)
