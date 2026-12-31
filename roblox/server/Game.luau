--!strict
-- Rodustry: original file (GPL-3.0).
-- The game on a Roblox server: one world of the public API after another, a round each, and the players in it.
--
--   local game_ = Game.new({ link = link, texts = texts, rounds = function(round) return options end })
--   game_:take(player, intent)        what a player's client sent (Link's onIntent)
--   game_:tick(ticks)                 the ticks that are due, 1 to 4 at once (Runner)
--   game_:remove(player)              who left the place
--   game_:about()                     what the server says of itself, which every client in the place gets
--   game_:next(options, name)         ends the round and begins the next, or this world
--   game_:letOut(player, reason)      out of the world, and told why
--   game_:say(player, text)           a text over their game until they press OK, once they are in the world
--   game_:close(reason)               everyone, and the world is gone
--
-- A player of the place is in the world once their client asks to "enter", and until it asks to "leave", the world lets
-- them go (a kick), or they leave the place. Every other intent is the world's (docs/API.md), after the text filter.
--
-- The world is still while nobody is in it: its waves wait for the first player. A new round's world is still, too, until
-- all who were in the last one have been sent it. Rodustry's own modes, which could play on in one world, get a new one for
-- each round too: the players come into it the same way. That takes a tick for each: writing the world for one player takes
-- longer than any tick should, and for a full place at once it would stop the server for a second.
--
-- The functions in the options are the place's (Guard): they may yield and they may error. Nothing here waits for one but
-- what it is about. While `rounds` has no answer, the old round stays on, and while `mayEnter` has none, that player waits.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local shared = ReplicatedStorage:WaitForChild("RodustryShared")
local Views = require(shared:WaitForChild("Views"))
local Marks = require(shared:WaitForChild("Marks")) :: any
local Api = require(rodustry:WaitForChild("api")) :: any
local core = rodustry:WaitForChild("core")
local Config = (require(core:WaitForChild("net"):WaitForChild("Administration")) :: any).Config
local Groups = require(core:WaitForChild("gen"):WaitForChild("Groups")) :: any
local Map = require(core:WaitForChild("maps"):WaitForChild("Map")) :: any
local NetworkIO = require(core:WaitForChild("net"):WaitForChild("NetworkIO")) :: any
local PacketCodec = require(rodustry:WaitForChild("net"):WaitForChild("PacketCodec")) :: any
local KickReason = (require(core:WaitForChild("net"):WaitForChild("Packets")) :: any).KickReason
local Plain = require(shared:WaitForChild("Plain")) :: any
local RateLimit = require(shared:WaitForChild("RateLimit")) :: any
local StringMap = require(core:WaitForChild("arc"):WaitForChild("struct"):WaitForChild("StringMap")) :: any
local Team = require(core:WaitForChild("game"):WaitForChild("Team")) :: any
local Units = require(core:WaitForChild("entities"):WaitForChild("Units")) :: any
local Code = require("./Code")
local Guard = require("./Guard")
local Modes = require("./Modes")
local Packs = require("./Packs")
local NameStyles = require(rodustry:WaitForChild("net"):WaitForChild("NameStyles")) :: any
local Presence = require("./Presence")
local Remotes = require(shared:WaitForChild("Remotes")) :: any
local Texts = require("./Texts")
local Time = require(core:WaitForChild("arc"):WaitForChild("util"):WaitForChild("Time")) :: any
local Title = require(rodustry:WaitForChild("net"):WaitForChild("Title")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Game = {}
Game.__index = Game

-- How long a round that is over still shows, in ticks: upstream's Config.roundExtraTime, 12 seconds.
Game.EXTRA_TICKS = 12 * 60
-- What the map of a round of Hex PvP is called.
Game.HEXES = "Hexes"
-- How often a player may enter: a burst, and how many more each second. Each time, the server sends them all the world.
Game.ENTERS, Game.ENTERS_PER_SECOND = 3, 0.1
-- How many bytes of what a player does the server takes: a burst, in which the largest intent there can be (Link.MOST_BYTES)
-- has room, and as many again each second. Most of it goes on to everyone as it came, and a command to a thousand units
-- costs the server 4 ms: without this, one machine could fill everyone's connection. A thousand units commanded are 5 KB.
Game.ACT_BYTES, Game.ACT_BYTES_PER_SECOND = 65536, 8192
-- How often the server tells one player what a building holds: a burst, and how many more each second. A client asks as its
-- player opens one, in a few bytes, and a processor's 100 KB of code are 20 ms to pack.
Game.LOOKS, Game.LOOKS_PER_SECOND = 10, 2
-- How many players who come at once are sent the world in one tick. Writing it takes some 20 ms for each, and the players of a
-- place that others are teleported to all come together: the rest get it in the next ticks, one in each.
Game.ENTERS_AT_ONCE = 5
-- For how many seconds of an update the server packs the worlds that it has written for them (World.packets), at least, beside those who
-- play already: what the update's step left of a tick, or such a share of what it took, if that is more. And as long as nobody plays, after
-- which others hear of it again.
Game.PACK_SECONDS, Game.PACK_SHARE, Game.PACK_SECONDS_ALONE = 0.008, 0.25, 0.25
-- For how many seconds after an update it goes on with what nobody waits for (Game.later): what is left of a tick, but at least so many, or a
-- server that is late would never be through, and at most.
Game.WORK_LEAST, Game.WORK_MOST = 0.003, 0.012
-- After how many seconds of that a step that takes some ms by itself waits for the next update.
Game.WORK_BEGUN = 0.001
-- Of how many belts and pipes that come to their view the server tells one player what they hold: a burst, and as many again each second. A
-- client asks for 256 at once and 320 a second at most (src/view/Asks), and each is some 40 bytes.
Game.SHOWS, Game.SHOWS_PER_SECOND = 640, 320
-- How often the place hears that a player wants to leave, the same way.
Game.QUITS, Game.QUITS_PER_SECOND = 2, 0.1
-- How often the place hears that a player pressed an entry of its own in the menu, the same way.
Game.PRESSES, Game.PRESSES_PER_SECOND = 3, 2
-- How many of Tower Defense's votes a player may call: a burst, and how many more each second. Everyone is told of each in
-- the chat, and who calls one can end it at once by voting against it.
Game.VOTES, Game.VOTES_PER_SECOND = 3, 1 / 60
-- A world whose update fails is given up for a new round. When so many rounds in a row fail within this many ticks, the
-- next one would too.
Game.MOST_FAILURES, Game.FAILED_EARLY = 3, 60 * 60
-- How often the clients are told anew what the server says of itself, in ticks.
Game.ABOUT_TICKS = 60
-- How often the players of a mode with a clock see how the round stands, in ticks.
Game.STANDING_TICKS = 60
-- How many ticks each update of a world has that goes on while nobody plays, for those who watch. Their clients move everything in between.
Game.WATCHED_TICKS = 2
-- The bytes a second of snapshots that a player may get. Roblox gives no figure, but drops an unreliable event that waits
-- too long to be sent, and what players have measured is some 50 KB for a client and second, with all else that is sent.
-- In a large battle the snapshots come at a longer interval, and clients take longer from one to the next. This is the
-- longest, in milliseconds.
Game.SNAPSHOT_BYTES, Game.LONGEST_INTERVAL = 40000, 1000
-- What a player is told whom the place's mayEnter doesn't let in, if it gives no reason, and if it fails.
Game.NOT_NOW = "You can't enter this world now."
Game.UNSURE = "The server couldn't find out whether you may enter. Try again later."
-- What one who watches is told as they are let out, or aren't let in.
Game.GONE = "The player you watched has left the game."
Game.NOT_THERE = "The player you want to watch isn't in the game."
Game.NOBODY = "Nobody plays now whom you could watch."
Game.MOST_WATCH = "This server has no room for more who watch."
-- And who would play, but may not now: a text of upstream's, in their language.
Game.MOST_PLAY = "@server.kicked.playerLimit"
-- How many texts of the place's wait for one player who isn't in the world. Of more, the first are dropped.
Game.MOST_WAITING = 10

-- What the place lets somebody do who watches, as it says it (docs/API.md, "Who watches"): `watch` is the user id of the player
-- whom they follow, or true for whoever plays.
export type Watches = {
	watch: (number | string | boolean)?,
	everything: boolean?,
	canStep: boolean?,
	canPlay: boolean?,
}

type Seat = {
	player: Player,
	id: string,
	-- Which of their client's sessions the world's packets are for.
	session: number,
	mobile: boolean,
	color: string?,
	-- Which names of content their client has (the API's packetReader), if it said so.
	names: string?,
	inside: boolean,
	-- Whether they were in the last round, and are still to be let into this one.
	waiting: boolean,
	-- Whether they wait because many came at once. The world doesn't stand still for them.
	fresh: boolean,
	-- What the place is asked of them, as long as it hasn't answered. Another table for each time.
	asking: any,
	-- Whether the place said that they are an admin, and that the campaign is theirs, as they entered.
	admin: boolean,
	owner: boolean,
	-- What the others know them by, once they were told that they are here.
	name: string?,
	-- What the place lets them do, if they only watch: with the id of whom they follow as `watch`, if it says one.
	watches: { watch: string?, everything: boolean, canStep: boolean, canPlay: boolean }?,
	-- Whom one who may step has gone to, by id, or false for nobody. Nil as long as they have done nothing yet.
	at: (string | boolean)?,
}

-- What a round's world is made of: createWorld's options (docs/API.md), or a save to go on with (loadWorld).
--   { save = data, seed = 5, planets = { "serpulo" } }      planets, for the packs (Packs): all of them, if nil
export type Made = any

-- A round's world, its map's name if the world has none for it, and the world itself if it is there already.
export type Given = { options: Made, name: string?, world: any }

export type Options = {
	link: any,
	texts: Texts.Texts,
	-- The time in seconds.
	clock: () -> number,
	-- The world of each round, from 1, and its map's name if the world has none for it. Clients show that name: one that a
	-- player gave goes through the text filter first.
	rounds: (round: number) -> (Made, string?),
	-- The first round's, in place of what `rounds` would say.
	first: Given?,
	-- What the server is called, and how many players may be in its world, admins aside. Without them it is upstream's
	-- "Server", and has no limit.
	name: string?,
	most: number?,
	-- How many may watch, admins aside. No limit, if nil.
	mostWatchers: number?,
	-- Whether the world goes on while nobody plays and somebody watches. It stands still, if nil.
	goesOn: boolean?,
	-- For such a world: where those look who look at it, as World.look takes it, or nil if nobody knows. The same table until that is another.
	sees: (() -> { any }?)?,
	-- For such a world: hears that a player's client has all of a view there, the one that it was to make ready (next) or the one that it shows.
	onWhole: ((player: Player, view: string, next: boolean) -> ())?,
	-- The ids of the place's own entries in the menu (roblox/shared/Entries). None, if nil.
	entries: { [string]: boolean }?,
	-- Whether the clients read with the API's packetReader, as roblox/client does: they are sent a third as many bytes.
	deltas: boolean?,
	-- Who may use the game's own admin tools. Nobody, if nil.
	isAdmin: ((player: Player) -> boolean)?,
	-- Whose a round's campaign is (docs/API.md, "The campaign"). Nobody's, if nil.
	isOwner: ((player: Player) -> boolean)?,
	-- A Campaign, or nil. It hears what each round's world is made of: as the one before is gone, as it is there, and that it
	-- couldn't be, so that the last one is made again.
	campaign: any,
	-- Whether a player may enter, and if not, why, for them to read. Everyone may, if nil. With true, a Watches lets them in to
	-- watch, and no more.
	mayEnter: ((player: Player) -> (boolean, (string | Watches)?))?,
	-- Hears a player whose client says that they are done here. They are out of the world then.
	onLeave: ((player: Player) -> ())?,
	-- Returns what Threads.rest does during one piece of the game's work, which calls `waits` before it yields. As long as that
	-- isn't done, nothing else gets to the game: no tick comes through, and what the players send waits. Without it a world is
	-- made in one go.
	rest: ((waits: () -> ()) -> () -> ())?,
	-- The name styles that the place has (src/net/NameStyles), if it says which.
	nameStyles: any,
	-- Hears the world's events (docs/API.md), and "world" as each one begins.
	onEvent: ((event: any) -> ())?,
}

export type Game = typeof(setmetatable(
	{} :: {
		options: Options,
		world: any,
		allowed: { string }?,
		round: number,
		-- Whether the world is a campaign, and whether the sector that it began with has yet to be heard of.
		campaign: boolean,
		first: boolean,
		-- What the world is made of, and what the next one is to be, if that is known already.
		given: Given?,
		coming: Given?,
		-- While `rounds` is asked for the next: its answer, once it is there.
		asked: { done: boolean, given: Given?, why: string? }?,
		-- Why the last world that was to begin couldn't, and the one before it is played again.
		refused: string?,
		-- Whether the world failed, and only waits for the next one.
		broken: boolean,
		-- The thread of the piece of work that may rest: a world that is made, a step, or what a player does, for any of these
		-- can take a campaign to another sector. What waits for it, in order, and why no world can be made any more.
		loading: thread?,
		-- Whether the clients were told that it takes longer.
		making: boolean,
		after: { () -> () },
		fault: string?,
		-- Whether there is no world any more, and never will be.
		closed: boolean,
		-- What the place has yet to hear, and whether it is being told.
		heard: { any },
		telling: boolean,
		-- What the place has given players to look like, by their id, for as long as they are in the place.
		looks: { [string]: any },
		-- And teams, by their names, through every world.
		teamLooks: { [string]: any },
		-- What the place has to say to players who aren't in the world yet, by their id.
		saying: { [string]: { player: Player, texts: { { text: string, passes: boolean } } } },
		-- Ticks this round has run, and those left once it is over.
		age: number,
		left: number?,
		failures: number,
		-- Ticks since the clients were told what the server says of itself.
		told: number,
		-- When the world last wrote its snapshots.
		synced: number,
		-- how many times any part of one was written, and the bytes of this one so far
		passes: number,
		snapshotBytes: number,
		enters: any,
		-- How many have been sent the world as they came since the last tick, and when the first was. If no tick comes, for
		-- the game stands still, a second is as good.
		entered: number,
		enteredAt: number,
		quits: any,
		-- And how much they do, in bytes.
		acts: any,
		presses: any,
		looked: any,
		shows: any,
		votes: any,
		-- The tile that each player tapped last in this world, by id.
		taps: { [string]: any },
		-- When the world's date was last seen to.
		dated: number,
		-- Who was kicked, by their id: how long they stay out, in the clock's seconds. For ever, if they were banned.
		out: { [string]: number },
		-- What is to run a bit after each update (Game.later), in its order, and the thread that is at the first of it.
		works: { () -> () },
		working: thread?,
		-- In the order they came.
		seats: { Seat },
		-- Of a world that goes on for those who watch: the ticks that its next update has yet to wait for, and what it was told of where
		-- they look.
		owed: number,
		seen: { any }?,
		seenIn: any,
	},
	Game
))

function Game.new(options: Options): Game
	local self = setmetatable({
		options = options,
		world = nil :: any,
		allowed = nil :: { string }?,
		round = 0,
		campaign = false,
		first = false,
		given = nil :: Given?,
		coming = options.first :: Given?,
		asked = nil :: any,
		refused = nil :: string?,
		broken = false,
		loading = nil :: thread?,
		making = false,
		after = {},
		fault = nil :: string?,
		closed = false,
		heard = {},
		telling = false,
		looks = {},
		teamLooks = {},
		saying = {},
		age = 0,
		left = nil :: number?,
		failures = 0,
		told = 0,
		synced = 0,
		passes = 0,
		snapshotBytes = 0,
		enters = RateLimit.new(Game.ENTERS, Game.ENTERS_PER_SECOND),
		quits = RateLimit.new(Game.QUITS, Game.QUITS_PER_SECOND),
		presses = RateLimit.new(Game.PRESSES, Game.PRESSES_PER_SECOND),
		acts = RateLimit.new(Game.ACT_BYTES, Game.ACT_BYTES_PER_SECOND),
		looked = RateLimit.new(Game.LOOKS, Game.LOOKS_PER_SECOND),
		shows = RateLimit.new(Game.SHOWS, Game.SHOWS_PER_SECOND),
		votes = RateLimit.new(Game.VOTES, Game.VOTES_PER_SECOND),
		taps = {},
		entered = 0,
		enteredAt = -math.huge,
		dated = options.clock(),
		out = {},
		works = {},
		working = nil :: thread?,
		seats = {},
		owed = 0,
		seen = nil :: { any }?,
		seenIn = nil :: any,
	}, Game)
	if self.coming == nil then
		-- Whoever makes the game can wait, and hears what is wrong.
		local made, name = options.rounds(1)
		self.coming = { options = made, name = name, world = nil }
	end
	self:begin()
	return self
end

local function seatOf(self: Game, player: Player): Seat?
	for _, seat in self.seats do
		if seat.player == player then
			return seat
		end
	end
	return nil
end

-- Whether they are somebody who plays, or will as soon as the world is there for them.
local function isPlaying(seat: Seat): boolean
	return seat.watches == nil and (seat.inside or seat.waiting)
end

local function seatById(self: Game, id: any): Seat?
	for _, seat in self.seats do
		if seat.id == id then
			return seat
		end
	end
	return nil
end

local WATCHES: { [string]: string } = { everything = "boolean", canStep = "boolean", canPlay = "boolean" }

-- What a place's Watches says. Errors if that is nothing one can go by: what was meant is somebody who doesn't play.
local function watchesOf(given: any): any
	if type(given) ~= "table" then
		error(`Rodustry: how one watches is a table, not a {type(given)}`, 0)
	end
	for name, value in given do
		if name == "watch" then
			local id = if type(value) == "string" then tonumber(value) else value
			if value ~= true and not (type(id) == "number" and id % 1 == 0) then
				error("Rodustry: whom one watches is a user id, or true for whoever plays", 0)
			end
		elseif WATCHES[name] == nil then
			error(`Rodustry: one who watches has no "{tostring(name)}"`, 0)
		elseif type(value) ~= WATCHES[name] then
			error(`Rodustry: "{name}" of one who watches is true or false`, 0)
		end
	end
	local watch = given.watch
	return {
		watch = if watch == nil or watch == true then nil else string.format("%d", tonumber(watch) :: number),
		everything = given.everything == true,
		canStep = given.canStep == true,
		canPlay = given.canPlay == true,
	}
end

local function send(self: Game, seat: Seat, call: any)
	self.options.link:send(seat.player, seat.session, { { data = PacketCodec.write(call, true), reliable = true } })
end

-- Returns how many bytes went that may be lost. enough is World.packets'.
local function flush(self: Game, seat: Seat, enough: (() -> boolean)?): number
	local sent = self.world:packets(seat.id, enough)
	return if #sent > 0 then self.options.link:send(seat.player, seat.session, sent) else 0
end

-- For how long an update may pack the worlds of those who just came (World.packets), where its step took so many seconds: next to those who
-- play, or without any. Then they are the sooner in.
local function packing(self: Game, took: number): () -> boolean
	local clock = self.options.clock
	-- From when it is first asked.
	local ends = -1
	return function(): boolean
		if ends < 0 then
			local plays = #self.world:players() + #self.world:watchers() > 0
			ends = clock()
				+ if plays
					then math.max(1 / 60 - took, took * Game.PACK_SHARE, Game.PACK_SECONDS)
					else Game.PACK_SECONDS_ALONE
		end
		return clock() >= ends
	end
end

-- Has the next snapshots wait as long as these, of so many bytes to one player, take of a second's.
local function pace(bytes: number)
	local config = Config.snapshotInterval
	local interval = math.ceil(bytes / Game.SNAPSHOT_BYTES * 1000)
	config:set(math.clamp(interval, config.defaultValue, Game.LONGEST_INTERVAL))
end

-- What the world is told of one who watches: whom they follow is whom they went to last, if that one still plays.
local function apiWatches(self: Game, seat: Seat): any
	local watches = seat.watches :: any
	local player: string? = watches.watch
	if seat.at ~= nil then
		local other = seatById(self, seat.at)
		player = if other ~= nil and isPlaying(other) then other.id else nil
	end
	return {
		player = player,
		everything = watches.everything,
		canStep = watches.canStep,
		canPlay = watches.canPlay,
	}
end

-- Lets a player into the world, whose client waits for it.
local function join(self: Game, seat: Seat)
	Marks.say("the place lets a player in")
	local player = seat.player
	local function try(name: string): (boolean, string?)
		return self.world:join({
			id = seat.id,
			name = name,
			color = seat.color,
			locale = player.LocaleId,
			mobile = seat.mobile,
			admin = seat.admin and seat.watches == nil,
			owner = self.campaign and seat.owner and seat.watches == nil,
			watches = if seat.watches ~= nil then apiWatches(self, seat) else nil,
			client = true,
			deltas = self.options.deltas == true,
			names = if self.options.deltas == true then seat.names else nil,
		})
	end
	local shown = if player.DisplayName ~= "" and utf8.len(player.DisplayName) ~= nil
		then player.DisplayName
		else player.Name
	local ok, why = try(shown)
	if not ok and why == "nameInUse" then
		-- Two players can be shown by the same name, but no two have the same user name. This way the client never hears
		-- of the first try: what the world wrote for it is dropped as the second begins.
		ok = try(`@{player.Name}`)
	end
	seat.inside = ok
	if ok and seat.watches == nil and self.looks[seat.id] ~= nil then
		self.world:setAppearance({ player = seat.id }, self.looks[seat.id])
	end
	-- The world, or why not.
	flush(self, seat, packing(self, 0))
	Marks.say("the world is written for them")
end

-- Has the place hear an event, once the game is between two things that it does.
local function push(self: Game, event: any)
	if self.options.onEvent == nil then
		return
	end
	if event.round ~= nil and event.round ~= self.round then
		-- Rodustry's own modes count the rounds of their world, and here each world has one.
		event = table.clone(event)
		event.round = self.round
		table.freeze(event)
	end
	table.insert(self.heard, event)
end

-- Tells the place what it has yet to hear. It may do anything to the game as it hears of it. What comes of that, it hears
-- the next time: a place that begins another world as it hears of one doesn't hold up the server for good.
local function deliver(self: Game)
	local onEvent = self.options.onEvent
	if onEvent == nil or self.telling then
		return
	end
	local heard = self.heard
	self.heard, self.telling = {}, true
	for _, event in heard do
		Guard.tell("onEvent", onEvent, event)
	end
	self.telling = false
end

-- The planets whose content the round's world allows, by name; nil for all.
function Game.planets(self: Game): { string }?
	return self.allowed
end

-- Whether the round's world has content of its own: its packs', or what a save or a map's file brought.
function Game.hasOwnContent(_self: Game): boolean
	return not Vars.state.data:getContent():isEmpty()
end

-- What upstream's server answers who asks what it is: its name, the map, the wave, the mode and who plays.
function Game.about(self: Game): buffer
	local admins = Vars.netServer.admins
	-- Only said here, and seen to by enter(): the world would count those who still load too, and by another name.
	local limit = admins:getPlayerLimit()
	admins:setPlayerLimit(self.options.most or 0)
	local data = NetworkIO.writeServerData()
	admins:setPlayerLimit(limit)
	local out = buffer.create(data:position())
	buffer.copy(out, 0, data:array(), 0, data:position())
	return out
end

local function tell(self: Game)
	self.told = 0
	self.options.link:about(self:about(), Config.snapshotInterval:num())
end

-- A world that stands still has no time, but whoever was kicked from it waits for theirs to be up. So the date moves on by
-- what it missed, if that is more than `least` seconds.
local function keepDate(self: Game, least: number)
	local now = self.options.clock()
	if now - self.dated > least then
		Time.setMillis(Time.millis() + math.floor((now - self.dated) * 1000))
	end
	self.dated = now
end

-- The players whom the world keeps out. The next one wouldn't: it knows nothing of this one.
local function rememberKicked(self: Game)
	local now = self.options.clock()
	for _, info in Vars.netServer.admins.playerInfo:values() do
		local left = (info.lastKicked - Time.millis()) / 1000
		if info.banned or left > 0 then
			self.out[info.id] = if info.banned then math.huge else now + left
		end
	end
end

local function keepOut(self: Game)
	local admins, now = Vars.netServer.admins, self.options.clock()
	for id, till in self.out do
		if till == math.huge then
			admins:banPlayerID(id)
		elseif till > now then
			admins:handleKicked(id, id, math.ceil((till - now) * 1000))
		else
			self.out[id] = nil
		end
	end
end

local SAVE = { save = true, seed = true, planets = true }

-- The world of a round. Errors, saying what is wrong, if there can be none.
function Game.make(options: Made, name: any): any
	local wrong = if name ~= nil then Guard.wrongText(name) else nil
	if wrong ~= nil then
		error(`Rodustry: what a round's map is called: {wrong}`, 0)
	end
	if type(options) ~= "table" or options.save == nil then
		local world = Api.createWorld(options)
		local ok, problem = (pcall :: any)(Packs.checkWorld, world:packs())
		if not ok then
			world:close()
			error(problem, 0)
		end
		return world
	end
	for option in options do
		if not SAVE[option] then
			error(
				`Rodustry: a round that goes on with a save has a seed and planets besides, and no "{tostring(option)}"`,
				0
			)
		end
	end
	if type(options.save) ~= "buffer" then
		error("Rodustry: a round's save is a buffer, as save() gives it", 0)
	end
	return Api.loadWorld(options.save, { seed = options.seed })
end

-- Whether it is known what the next world is made of. Asks `rounds`, if nobody has.
local function ready(self: Game): boolean
	if self.coming ~= nil then
		return true
	elseif self.asked == nil then
		local asked: any = { done = false, given = nil }
		self.asked = asked
		Guard.ask("rounds", self.options.rounds, function(ok: boolean, options: any, name: any)
			asked.done = true
			-- What it was before, if it has no answer.
			asked.given = if ok then { options = options, name = name, world = nil } else self.given
			-- Its first line. The others are where it was.
			asked.why = if ok then nil else `rounds failed: {string.match(tostring(options), "^[^\n]*")}`
		end, self.round + 1)
	end
	local asked = self.asked :: any
	if not asked.done then
		return false
	end
	self.asked, self.coming, self.refused = nil, asked.given, asked.why
	return true
end

-- Begins a piece of work that may rest, in this thread.
local function shut(self: Game)
	local rest, state = self.options.rest, Vars.state
	if rest == nil then
		return
	end
	self.loading = coroutine.running()
	Api.setRest(rest(function()
		if not self.making then
			self.making = true
			self.options.link:making(true)
		end
		if not rawequal(Vars.state, state) and self.world ~= nil and not self.world:isClosed() then
			-- It goes to another sector. The players hear that first, and their clients show that a world loads.
			local enough = packing(self, 0)
			for _, seat in self.seats do
				flush(self, seat, enough)
			end
		end
	end))
end

local withWorld: (self: Game, run: () -> ()) -> ()

-- Ends it, and lets in what waited.
local function reopen(self: Game)
	if self.loading == nil then
		return
	end
	Api.setRest(nil)
	self.loading = nil
	if self.making then
		self.making = false
		self.options.link:making(false)
	end
	if #self.after > 0 then
		local after = self.after
		self.after = {}
		for _, run in after do
			-- Each for itself: one that errors is no reason to forget the others, and one may have the next world made.
			task.spawn(withWorld, self, run)
		end
		deliver(self)
	end
end

-- Has another round begin, for the world is half done. Too often in a row, and the next tick errors.
local function unmade(self: Game, problem: string)
	self.failures += 1
	self.broken = true
	if self.failures >= Game.MOST_FAILURES then
		self.fault = problem
	end
	warn(`Rodustry: round {self.round} failed, and a new one begins: {problem}`)
end

-- Whether something is at work on the game, which rests.
local function busy(self: Game): boolean
	if self.loading == nil then
		return false
	elseif coroutine.status(self.loading) ~= "dead" then
		return true
	end
	-- Roblox stopped its thread, for going on too long.
	unmade(self, "its script was stopped")
	reopen(self)
	return false
end

-- Does something to the game, or once it can.
function withWorld(self: Game, run: () -> ())
	if busy(self) then
		table.insert(self.after, run)
	else
		run()
	end
end

-- Whether something is at work on the game, a world that is being made or a long step. What there is by then is half done.
function Game.isBusy(self: Game): boolean
	return busy(self)
end

-- Yields as long as something is at work on the game.
function Game.settle(self: Game)
	while busy(self) do
		task.wait()
	end
end

-- Makes a world in a thread of its own. If it rests, this returns before the world is there. Errors if it can't be made
-- and that is known by then. Otherwise the next tick does.
local function load(self: Game, make: () -> ())
	self.fault = nil
	if self.options.rest == nil then
		make()
		return
	end
	-- Whoever asked for this round may stop its thread as it waits, which would leave the server without a world.
	task.spawn(function()
		shut(self)
		local ok, problem = pcall(make :: () -> any)
		if not ok then
			-- Whoever enters waits for a world that the place may yet have made.
			self.fault, self.broken = tostring(problem), true
		end
		reopen(self)
	end)
	if self.fault ~= nil then
		error(self.fault, 0)
	end
end

-- Calls one of Tower Defense's votes for a player, as world:apply does, but only so many. One that can't be isn't counted.
local function callVote(self: Game, id: string, intent: any): (boolean, string?)
	local now = self.options.clock()
	if not self.votes:has(id, 1, now) then
		return false, "the player has called enough votes for now"
	end
	local called, why = self.world:apply(id, intent)
	if called then
		self.votes:take(id, 1, now)
	end
	return called, why
end

-- Runs this after the updates, some ms after each. It rests as Api's own work does, and what it reads of the game may have changed each time that
-- it did. Once the world is another one, what isn't through is dropped.
function Game.later(self: Game, run: () -> ())
	table.insert(self.works, run)
end

-- Goes on with the first of it, for so many seconds.
local function work(self: Game, seconds: number)
	local clock = self.options.clock
	local began = clock()
	local till = began + seconds
	local thread = self.working or coroutine.create(self.works[1])
	self.working = thread
	Api.setRest(function(long: boolean?)
		-- What takes long begins with a tick's whole time.
		if coroutine.running() == thread and clock() >= (if long then began + Game.WORK_BEGUN else till) then
			coroutine.yield()
		end
	end)
	local ok, problem = coroutine.resume(thread)
	Api.setRest(nil)
	if coroutine.status(thread) == "dead" then
		self.working = nil
		table.remove(self.works, 1)
		if not ok then
			warn(debug.traceback(thread, `Rodustry: {problem}`))
		end
	end
end

local function dropWorks(self: Game)
	self.works, self.working = {}, nil
end

-- Has the game go on with a world that was just made.
local function open(self: Game, given: Given, world: any)
	self.world, self.given = world, given
	dropWorks(self)
	if self.options.campaign ~= nil then
		self.options.campaign:begun(given.options)
	end
	local options, name = given.options, given.name
	self.campaign = options.campaign ~= nil
	self.first = self.campaign
	keepOut(self)
	-- The world forgot what the one before it was told.
	if self.options.name ~= nil then
		Config.serverName:set(self.options.name)
	end
	local round = world:status().round
	if name == nil and round ~= nil then
		-- Theirs are made, and have no file that would say it.
		name = round.map or Game.HEXES
	end
	if name ~= nil then
		Vars.state.map = Map.new(StringMap.of("name", name))
	end
	-- A mode of Rodustry's own says its planet in its config.
	self.allowed = if round ~= nil then { Vars.state.rules.planet.name } else options.planets
	-- Upstream's message of the day.
	Config.motd:set(Modes.goal(self.world) or "off")
	for team, look in self.teamLooks do
		world:setAppearance({ team = team }, look)
	end
	self.taps = {}
	Modes.serve(self.world, function(id: string, intent: any): (boolean, string?)
		return callVote(self, id, intent)
	end, self.taps)
	-- So that /help doesn't offer what isn't taken.
	for command in Texts.CHAT do
		Vars.netServer.clientCommands:removeCommand(command)
	end
	push(self, table.freeze({ type = "world", tick = 0, round = self.round, map = self:mapName() }))
	tell(self)
end

-- Ends the round, if there is one, and begins the next with the same players. If `rounds` has yet to say what it is, that is
-- once it has (tick).
function Game.begin(self: Game)
	if self.closed or not ready(self) then
		return
	end
	local given, campaign = self.coming :: Given, self.options.campaign
	self.coming = nil
	if self.world ~= nil and not self.world:isClosed() then
		keepDate(self, 0)
		rememberKicked(self)
		self.world:close()
	end
	if campaign ~= nil then
		campaign:begins(given.options)
	end
	self.round += 1
	self.age, self.left, self.broken = 0, nil, false
	for _, seat in self.seats do
		-- What waited was for the old one.
		self.options.texts:leave(seat.player)
		if seat.inside then
			-- As upstream's WorldReloader has the clients leave the old world, before it sends them the new one.
			send(self, seat, { call = "worldDataBegin" })
			-- Who watches comes after those who play, and the round doesn't wait for them.
			seat.inside, seat.waiting, seat.fresh = false, true, seat.watches ~= nil
		end
	end
	if given.world ~= nil then
		local world = given.world
		given.world = nil
		open(self, given, world)
		return
	end
	load(self, function()
		local ok, made: any = pcall(Game.make :: any, given.options, given.name)
		if not ok then
			-- One can only try it: there is one world at a time, and the last one is gone.
			local last = self.given
			if last == nil then
				error(made, 0)
			end
			if campaign ~= nil then
				campaign:back()
			end
			self.refused = tostring(made)
			warn(`Rodustry: round {self.round} can't be what the place says, and is as the last one was: {made}`)
			given, made = last, Game.make(last.options, last.name)
		end
		open(self, given, made)
	end)
end

local function tellAll(self: Game, call: any)
	for _, seat in self.seats do
		if seat.inside then
			send(self, seat, call)
		end
	end
end

local function newGameIn(ticks: number): string
	return `New game begins in {math.ceil(ticks / 60)} seconds.`
end

-- A player's name for the chat, in the style and with the title that the place gave them. The chat shows a line as it came, so
-- none moves.
local function shown(self: Game, id: string, name: string): string
	local look, styles = self.looks[id], self.options.nameStyles
	local style = if look ~= nil and styles ~= nil and look.nameStyle ~= nil then styles[look.nameStyle] else nil
	local text = if style ~= nil then NameStyles.markup(name, style) else name
	return if look ~= nil and look.title ~= nil then `{text} {Title.markup(look.title)}` else text
end

-- Tells everyone who comes and who goes, as upstream's server does. The API doesn't, and it would once for each round.
local function connected(self: Game, seat: Seat)
	for _, player in self.world:players() do
		if player.id == seat.id then
			seat.player:SetAttribute(Remotes.NAME, player.name)
			if seat.name == nil then
				seat.name = player.name
				tellAll(self, {
					call = "sendMessage",
					message = `[accent]{shown(self, seat.id, player.name)}[accent] has connected.`,
				})
			end
			local x, y = Modes.view(self.world, seat.id)
			if x ~= nil then
				send(self, seat, { call = "setCameraPosition", x = x, y = y })
			end
		end
	end
	if self.left ~= nil then
		-- They see a world without a core, and nothing they do counts.
		send(self, seat, { call = "infoMessage", message = `This game is over.\n{newGameIn(self.left)}` })
	end
end

local function disconnected(self: Game, seat: Seat)
	local name = seat.name
	if name ~= nil then
		seat.name = nil
		seat.player:SetAttribute(Remotes.NAME, nil)
		tellAll(
			self,
			{ call = "sendMessage", message = `[accent]{shown(self, seat.id, name)}[accent] has disconnected.` }
		)
	end
end

local function nextRound(text: string): any
	return { call = "infoMessage", message = `{text}\n{newGameIn(Game.EXTRA_TICKS)}` }
end

-- What an event of Rodustry's own modes tells the players.
local function announce(self: Game, event: any)
	local over = Modes.over(event)
	if over ~= nil then
		self.left = Game.EXTRA_TICKS
		tellAll(self, nextRound(over))
		return
	end
	local players = self.world:players()
	local text = Modes.chat(event, players, function(id: string, name: string): string
		return shown(self, id, name)
	end)
	if text ~= nil then
		tellAll(self, { call = "sendMessage", message = text })
	end
	local ping = Modes.ping(event)
	if ping ~= nil then
		tellAll(self, ping)
	end
	for _, player in players do
		local toast = Modes.toast(event, player)
		for _, seat in self.seats do
			if toast ~= nil and seat.inside and seat.id == player.id then
				send(self, seat, { call = "infoToast", message = toast, duration = Modes.TOAST_SECONDS })
			end
		end
	end
end

-- What ServerControl's gameOverListener tells the clients.
local function gameOver(self: Game, event: any)
	self.left = Game.EXTRA_TICKS
	local winner: any = nil
	for _, team in Team.all do
		if team.name == event.winner then
			winner = team
		end
	end
	local how = if Vars.state.rules.pvp
		then `[accent]The {winner:coloredName()} team is victorious![]\n`
		else "[scarlet]Game over![]\n"
	tellAll(self, nextRound(how))
	tellAll(self, { call = "updateGameOver", winner = winner })
end

-- Goes over what has happened in the world.
local function hear(self: Game)
	for _, event in self.world:events() do
		if event.type == "joined" or event.type == "left" then
			for _, seat in self.seats do
				if seat.id ~= event.player then
					continue
				elseif event.type == "joined" then
					connected(self, seat)
				else
					-- The world let them go.
					seat.inside = false
					self.options.texts:leave(seat.player)
					disconnected(self, seat)
				end
			end
		elseif event.type == "roundOver" then
			gameOver(self, event)
		elseif event.type == "sectorStarted" then
			-- In a campaign the round goes on, but for the place it is another world.
			if not self.first then
				push(
					self,
					table.freeze({ type = "world", tick = event.tick, round = self.round, map = self:mapName() })
				)
			end
			self.first = false
			-- The programs that wait for their minute were for the blocks of the one before.
			for _, seat in self.seats do
				self.options.texts:leave(seat.player)
			end
			tell(self)
		else
			announce(self, event)
		end
		push(self, event)
	end
end

-- Nothing is asked of a player any more.
local function unasked(seat: Seat)
	if seat.asking ~= nil then
		seat.asking = nil
		seat.player:SetAttribute(Remotes.HELD, nil)
	end
end

local function leave(self: Game, seat: Seat, reason: string?)
	seat.waiting, seat.fresh = false, false
	unasked(seat)
	if seat.inside then
		seat.inside = false
		self.options.texts:leave(seat.player)
		self.world:leave(seat.id, reason)
		if reason ~= nil then
			-- With what they heard before it, but for a world that is still to be packed.
			flush(self, seat, packing(self, 0))
		end
		-- Now, since they may be in again before the next tick.
		hear(self)
	end
	-- One whose client was still to load the new round's world: the world had no player to let go.
	disconnected(self, seat)
	if not self.world:isClosed() then
		-- What was still for them is for nobody.
		self.world:packets(seat.id, function(): boolean
			return true
		end)
	end
end

local function isColor(value: any): boolean
	return type(value) == "string" and string.match(value, "^%x%x%x%x%x%x$") ~= nil
end

-- Tells a player who isn't in the world why, a text or a KickReason, as upstream's server does whom it doesn't take.
local function turnAway(self: Game, seat: Seat, why: any)
	send(self, seat, { call = "kick", overload = if type(why) == "string" then 1 else 2, reason = why })
end

-- Whether there is no room for one more who plays, or who watches: neither counts for the other. Admins always have some.
local function isFull(self: Game, seat: Seat, watching: boolean): boolean
	local most = if watching then self.options.mostWatchers else self.options.most
	if most == nil or seat.admin or (self.campaign and seat.owner) then
		return false
	end
	local count = 0
	for _, other in self.seats do
		if other ~= seat and (other.inside or other.waiting) and (other.watches ~= nil) == watching then
			count += 1
		end
	end
	return count >= most
end

-- Why one can't begin to watch this way, or nil.
local function cantWatch(self: Game, seat: Seat, watches: any): string?
	if not watches.everything then
		local someone = false
		for _, other in self.seats do
			someone = someone or (other ~= seat and isPlaying(other) and (watches.watch or other.id) == other.id)
		end
		if not someone then
			return if watches.watch ~= nil then Game.NOT_THERE else Game.NOBODY
		end
	end
	return if seat.watches == nil and isFull(self, seat, true) then Game.MOST_WATCH else nil
end

-- Lets in a player of whom the place has said what they are.
local function admit(self: Game, seat: Seat, may: any, why: any)
	local now = self.options.clock()
	if now - self.enteredAt >= 1 then
		self.entered, self.enteredAt = 0, now
	end
	local watches: any = nil
	if may == true and type(why) == "table" then
		local ok, said = pcall(watchesOf, why)
		if not ok then
			warn(`Rodustry: the place's mayEnter failed: {said}`)
			may, why = false, Game.UNSURE
		else
			watches = said
			why = cantWatch(self, seat, watches)
			may = why == nil
		end
	end
	seat.watches, seat.at = watches, nil
	if may ~= true then
		turnAway(self, seat, why or Game.NOT_NOW)
	elseif watches == nil and isFull(self, seat, false) then
		turnAway(self, seat, KickReason.playerLimit)
	elseif self.broken then
		-- This world is gone in a moment.
		seat.waiting = true
	elseif self.entered >= Game.ENTERS_AT_ONCE then
		seat.waiting, seat.fresh = true, true
	else
		self.entered += 1
		keepDate(self, 0)
		join(self, seat)
	end
end

-- Asks the place whether a player is an admin, whether the campaign is theirs and whether they may enter, and lets them in
-- once it has answered, if they still want to.
local function ask(self: Game, seat: Seat)
	local asking = {}
	seat.asking, seat.admin, seat.owner = asking, false, false
	seat.watches, seat.at = nil, nil
	local function still(): boolean
		return seat.asking == asking and not self.closed
	end
	local function answered(may: any, why: any)
		withWorld(self, function()
			if still() then
				unasked(seat)
				admit(self, seat, may, why)
			end
		end)
	end
	local function whether()
		local mayEnter = self.options.mayEnter
		if mayEnter == nil then
			answered(true)
			return
		end
		Guard.ask("mayEnter", mayEnter :: any, function(ok: boolean, may: any, why: any)
			if not ok then
				answered(false, Game.UNSURE)
				return
			end
			local wrong = if may ~= true and why ~= nil then Guard.wrongText(why) else nil
			if type(may) ~= "boolean" then
				-- Most likely a way through the function that returns nothing. Else nobody would know why no one gets in.
				warn(
					`Rodustry: the place's mayEnter returned {tostring(may)}, not true or false: the player is kept out.`
				)
			elseif wrong ~= nil then
				warn(`Rodustry: the reason that the place's mayEnter returned can't be shown: {wrong}`)
			end
			answered(may, if wrong == nil and why ~= "" then why else nil)
		end, seat.player)
	end
	local function whose()
		local isOwner = self.options.isOwner
		if isOwner == nil then
			whether()
			return
		end
		Guard.ask("isOwner", isOwner :: any, function(ok: boolean, is: any)
			if still() then
				seat.owner = ok and is == true
				whether()
			end
		end, seat.player)
	end
	local isAdmin = self.options.isAdmin
	if isAdmin == nil then
		whose()
		return
	end
	Guard.ask("isAdmin", isAdmin :: any, function(ok: boolean, is: any)
		if still() then
			seat.admin = ok and is == true
			whose()
		end
	end, seat.player)
end

local function enter(self: Game, player: Player, intent: any)
	if type(intent.session) ~= "number" or not self.enters:take(player.UserId, 1, self.options.clock()) then
		return
	end
	local seat = seatOf(self, player)
	if seat == nil then
		seat = {
			player = player,
			id = tostring(player.UserId),
			session = 0,
			mobile = false,
			inside = false,
			waiting = false,
			fresh = false,
			asking = nil,
			admin = false,
			owner = false,
			watches = nil,
			at = nil,
		} :: Seat
		table.insert(self.seats, seat :: Seat)
	end
	local seated = seat :: Seat
	leave(self, seated)
	seated.session = intent.session
	seated.mobile = intent.mobile == true
	seated.color = if isColor(intent.color) then intent.color else nil
	seated.names = if type(intent.names) == "string" and #intent.names <= 64 then intent.names else nil
	-- Nobody plays under an advertisement. The place isn't asked before it has ended either: its answer can be another by then.
	local waits = {}
	seated.asking = waits
	Presence.ready(player, function()
		if seated.asking == waits and not self.closed then
			ask(self, seated)
		end
	end)
	if seated.asking ~= nil then
		player:SetAttribute(Remotes.HELD, true)
	end
end

-- Has one who is in the world, or waits for it, watch from now on, or play again (nil). To the world they leave and come back:
-- their client is sent it anew, in the next tick.
local function turn(self: Game, seat: Seat, watches: any)
	if seat.inside then
		send(self, seat, { call = "worldDataBegin" })
		leave(self, seat)
	end
	seat.watches, seat.at = watches, nil
	seat.waiting, seat.fresh = true, true
end

-- One who watches would play, and the place lets them (canPlay).
local function play(self: Game, seat: Seat)
	if not self.enters:take(seat.player.UserId, 1, self.options.clock()) then
		return
	elseif isFull(self, seat, false) then
		send(self, seat, { call = "infoMessage", message = Game.MOST_PLAY })
		return
	end
	turn(self, seat, nil)
end

-- The building that a tileConfig is for, if the player may set it.
local function buildingOf(seat: Seat, intent: any): any?
	local at = intent.build
	if type(at) ~= "table" or type(at.x) ~= "number" or type(at.y) ~= "number" then
		return nil
	end
	local build = Vars.world:build(at.x, at.y)
	if build == nil then
		return nil
	end
	for _, player in Groups.player do
		if player:uuid() == seat.id then
			return if Units.canInteract(player, build) then build else nil
		end
	end
	return nil
end

-- When the player had the whole world sent again last (/sync).
local function syncedAt(seat: Seat): number?
	for _, player in Groups.player do
		if player:uuid() == seat.id then
			return player:getInfo().lastSyncTime
		end
	end
	return nil
end

-- A program that waited, with the links its processor has now: the editor doesn't change them, and what was linked since
-- is.
local function relinked(intent: any): any
	local build = Vars.world:build(intent.build.x, intent.build.y)
	local bytes = if build.relativeConnections == nil
		then nil
		else Code.relink(intent.value.bytes, build:relativeConnections())
	if bytes == nil then
		return intent
	end
	local out = table.clone(intent)
	out.value = { bytes = bytes }
	return out
end

-- A player who is done here. Also after the game was closed: they have read why, and may still be sent elsewhere.
local function quit(self: Game, player: Player)
	local onLeave = self.options.onLeave
	if onLeave == nil or not self.quits:take(player.UserId, 1, self.options.clock()) then
		return
	end
	local seat = seatOf(self, player)
	if seat ~= nil and not self.closed then
		leave(self, seat)
		deliver(self)
	end
	Guard.tell("onLeave", onLeave :: any, player)
end

-- A player pressed an entry of the place's own in the menu. Only one that there is.
local function pressed(self: Game, seat: Seat, id: any)
	local entries = self.options.entries
	if
		entries == nil
		or type(id) ~= "string"
		or not entries[id]
		or not self.presses:take(seat.player.UserId, 1, self.options.clock())
	then
		return
	end
	self:tell({ type = "pressed", tick = self.world:status().tick, player = seat.id, id = id })
end

-- Tells a player's client what a building holds.
local function tellOf(self: Game, seat: Seat, place: any)
	if self.looked:take(seat.player.UserId, 1, self.options.clock()) then
		self.world:apply(seat.id, { type = "requestBlockSnapshot", pos = place })
	end
end

-- Does what a player's client sent. Whatever makes no sense, or can't be done, is left undone: the client has its own
-- game, and the server's packets put that right.
function Game.take(self: Game, player: Player, data: buffer)
	local intent = Plain.decode(data)
	if type(intent) ~= "table" or type(intent.type) ~= "string" then
		return
	elseif busy(self) then
		table.insert(self.after, function()
			self:take(player, data)
		end)
		return
	elseif intent.type == "quit" then
		quit(self, player)
		return
	elseif self.closed then
		return
	elseif intent.type == "enter" then
		enter(self, player, intent)
		deliver(self)
		return
	end
	local seat = seatOf(self, player)
	if seat == nil then
		return
	elseif intent.type == "leave" then
		leave(self, seat)
		deliver(self)
		return
	elseif not seat.inside then
		return
	end
	if intent.type == "pressed" then
		pressed(self, seat, intent.id)
		return
	elseif intent.type == Views.WHOLE then
		local onWhole = self.options.onWhole
		if
			onWhole ~= nil
			and type(intent.view) == "string"
			and self.presses:take(player.UserId, 1, self.options.clock())
		then
			onWhole(player, intent.view, intent.next == true)
		end
		return
	elseif intent.type == "packetsReceived" then
		-- What the filter has of theirs doesn't matter to it.
		self.world:apply(seat.id, intent)
		return
	elseif intent.type == "showBuildings" then
		-- It is only for them, and changes nothing.
		local count = if type(intent.places) == "table" then #intent.places else 0
		if count > 0 and self.shows:take(player.UserId, count, self.options.clock()) then
			self.world:apply(seat.id, intent)
		end
		return
	elseif
		-- These come many times a second whatever the player does, and the world sends on what it makes of them in its own time.
		intent.type ~= "clientSnapshot"
		and intent.type ~= "clientPlanSnapshot"
		and not self.acts:take(player.UserId, buffer.len(data), self.options.clock())
	then
		if intent.type == "tileConfig" then
			-- Their client shows it as done.
			tellOf(self, seat, intent.build)
		end
		return
	elseif intent.type == "requestBlockSnapshot" then
		tellOf(self, seat, intent.pos)
		return
	elseif seat.watches ~= nil then
		if intent.type == "play" and seat.watches.canPlay then
			play(self, seat)
			deliver(self)
		else
			-- The world takes next to nothing from them, and none of it has a text.
			self.world:apply(seat.id, intent)
		end
		return
	elseif intent.type == "breakVote" then
		callVote(self, seat.id, intent)
		return
	end
	local session, round, state = seat.session, self.round, Vars.state
	local synced = if intent.type == "tileConfig" then syncedAt(seat) else nil
	-- While the filter had it, they may have left, or a new round or another sector of the campaign begun, which has another
	-- state.
	local function here(): boolean
		return seat.inside and seat.session == session and self.round == round and rawequal(Vars.state, state)
	end
	self.options.texts:pass(player, intent, function(clean: any, waited: boolean)
		if not here() then
			return
		end
		local function apply()
			local taken, why = self.world:apply(seat.id, if waited then relinked(clean) else clean)
			if not rawequal(Vars.state, state) then
				if not taken then
					-- It went wrong halfway, and nobody should play what is there, or save it.
					unmade(self, tostring(why))
				end
				-- Their campaign goes on in another sector. Before anyone writes there.
				hear(self)
			elseif taken and clean.type == "tileTap" then
				self.taps[seat.id] = clean.tile
			elseif taken and waited and syncedAt(seat) ~= synced then
				-- The world hears of it but for its writer, whose client has lost it with the world it had then.
				self.world:apply(seat.id, { type = "requestBlockSnapshot", pos = intent.build })
			end
		end
		if self.loading ~= nil then
			-- A program whose minute is over, in a step.
			apply()
			return
		end
		shut(self)
		local ok, problem = pcall(apply :: () -> any)
		reopen(self)
		if not ok then
			error(problem, 0)
		end
	end, {
		build = function(): any
			return if here() then buildingOf(seat, intent) else nil
		end,
		waits = function()
			if here() then
				self.options.link:event(player, "textWaits", intent.build)
			end
		end,
	})
end

-- Tells a player's client that a text of theirs wasn't taken, and what the building they set it on really says. If it is a
-- program that waited, others may have been written since: the client hears which building it was for.
function Game.refuse(self: Game, player: Player, why: Texts.Refusal, intent: any, waited: boolean?)
	local seat = seatOf(self, player)
	if seat == nil or not seat.inside then
		return
	end
	local told: any = if waited then { why = why, build = intent.build } else why
	self.options.link:event(player, "textRefused", told)
	if intent.type == "tileConfig" then
		tellOf(self, seat, intent.build)
	elseif intent.type == "renameSector" then
		-- Without a name the world refuses it, and tells them what the sector is called.
		self.world:apply(seat.id, { type = "renameSector", sector = intent.sector })
	end
end

-- Takes out a player who left the place.
function Game.remove(self: Game, player: Player)
	if busy(self) then
		table.insert(self.after, function()
			self:remove(player)
		end)
		return
	end
	local seat = seatOf(self, player)
	if seat ~= nil then
		if not self.closed then
			leave(self, seat)
		end
		table.remove(self.seats, table.find(self.seats, seat))
	end
	self.looks[tostring(player.UserId)] = nil
	self.saying[tostring(player.UserId)] = nil
	self.options.texts:forget(player)
	-- Their enters stay counted: they could come back at once.
	deliver(self)
end

-- Has one who is in the world, or on their way, out of it, and tells them why.
local function dismiss(self: Game, seat: Seat, reason: string)
	local loaded = seat.inside
	leave(self, seat, reason)
	if not loaded then
		turnAway(self, seat, reason)
	end
end

-- Lets a player out of the world, whose client shows them why. They are still in the place, and may enter again. Returns
-- whether they were there. This and what follows yields while the game is at work on something (settle).
function Game.letOut(self: Game, player: Player, reason: string): boolean
	self:settle()
	local seat = seatOf(self, player)
	if self.closed or seat == nil or not (seat.inside or seat.waiting or seat.asking ~= nil) then
		return false
	end
	dismiss(self, seat, reason)
	deliver(self)
	return true
end

-- Tells those in the world what waited for them. One whose game still loads it isn't in yet.
local function sayWaiting(self: Game)
	if next(self.saying) == nil or self.world:isClosed() then
		return
	end
	for _, all in { self.world:players(), self.world:watchers() } do
		for _, info in all do
			local one = self.saying[info.id]
			if one ~= nil then
				self.saying[info.id] = nil
				for _, said in one.texts do
					-- Not in the world's packets: a notice in those closes as the next world comes (roblox/client/host/HostNet).
					self.options.link:event(one.player, if said.passes then "told" else "said", said.text)
				end
			end
		end
	end
end

-- Has one who is in the world only watch from now on, as the place says it, or play again (false). For one who watches already it
-- is said anew. Returns whether that is so, or false and why not. Errors if it says nothing one can go by.
function Game.watch(self: Game, player: Player, how: Watches | false): (boolean, string?)
	local watches = if how == false then nil else watchesOf(how)
	self:settle()
	local seat = seatOf(self, player)
	if self.closed or seat == nil or not (seat.inside or seat.waiting) then
		return false, "the player isn't in the world"
	elseif watches == nil then
		if seat.watches == nil then
			return true
		elseif isFull(self, seat, false) then
			return false, "the world is full"
		end
	else
		local why = cantWatch(self, seat, watches)
		if why ~= nil then
			return false, why
		elseif seat.watches ~= nil then
			seat.watches, seat.at = watches, nil
			if seat.inside then
				return self.world:watch(seat.id, apiWatches(self, seat))
			end
			return true
		end
	end
	turn(self, seat, watches)
	deliver(self)
	return true
end

-- Shows a player a text that stays until they press OK, or one that `passes` by itself, now or once they are in the world, this one or a later one. Returns
-- whether they are in the place. This never yields.
function Game.say(self: Game, player: Player, text: string, passes: boolean?): boolean
	if self.closed or player.Parent == nil then
		return false
	end
	local id = tostring(player.UserId)
	local one = self.saying[id] or { player = player, texts = {} }
	self.saying[id] = one
	table.insert(one.texts, { text = text, passes = passes == true })
	if #one.texts > Game.MOST_WAITING then
		table.remove(one.texts, 1)
	end
	if not busy(self) then
		sayWaiting(self)
	end
	return true
end

-- Ends the round now, and begins the next one, or this world in its place. Returns whether that is what is on now or as soon as
-- `rounds` has answered, or why the world can't be: then the last one is played again.
function Game.next(self: Game, options: Made?, name: string?): (boolean, string?)
	self:settle()
	if self.closed then
		return false, "the server has stopped"
	end
	if not self.world:isClosed() then
		hear(self)
	end
	local given: Given? = nil
	if options ~= nil then
		given = { options = options, name = name, world = nil }
		-- What `rounds` says now would be for the round that this one is.
		self.coming, self.asked = given, nil
	end
	self.failures = 0
	self.left = 0
	self.refused = nil
	self:begin()
	self:settle()
	if self.fault ~= nil then
		error(self.fault, 0)
	end
	-- Before the place hears of it, and may have another one begin.
	local refused = self.refused
	deliver(self)
	if refused ~= nil then
		return false, refused
	elseif given ~= nil and self.given ~= given then
		return false, "another world has begun by now"
	end
	return true
end

-- Has the place hear something of the server's own, besides the world's events.
function Game.tell(self: Game, event: any)
	push(self, table.freeze(event))
	deliver(self)
end

-- The name of the map that is played.
function Game.mapName(_self: Game): string
	return Vars.state.map:name()
end

-- Those in the world, as world:players() has them, each with their Player. After those who play come those who watch, with
-- watcher = true, whom they follow as `watches`, and where they look as x and y.
function Game.players(self: Game): { any }
	self:settle()
	local out = {}
	if self.world:isClosed() then
		return out
	end
	for _, info in self.world:players() do
		for _, seat in self.seats do
			if seat.id == info.id then
				local one = table.clone(info)
				one.player = seat.player
				table.insert(out, table.freeze(one))
			end
		end
	end
	for _, info in self.world:watchers() do
		local seat = seatById(self, info.id)
		if seat ~= nil then
			table.insert(
				out,
				table.freeze({
					player = seat.player,
					id = info.id,
					name = info.name,
					team = Team.derelict.name,
					admin = false,
					x = info.x,
					y = info.y,
					watcher = true,
					watches = info.watches,
				})
			)
		end
	end
	return out
end

-- Ends the game, for good. Everyone is let out, and their clients show them why.
function Game.close(self: Game, reason: string)
	self:settle()
	if self.closed then
		return
	end
	-- The place hears of it once it is done.
	local telling = self.telling
	self.telling = true
	for _, seat in table.clone(self.seats) do
		self:letOut(seat.player, reason)
	end
	self.closed = true
	self.world:close()
	dropWorks(self)
	self.telling = telling
	deliver(self)
end

-- Gives a player, a unit or a building a skin and a name style (docs/API.md, "Appearance"). A player keeps theirs as long as
-- they are in the place, through every world and whether they are in it now or not.
function Game.setAppearance(self: Game, target: any, look: any): (boolean, string?)
	self:settle()
	local player = if type(target) == "table" then target.player else nil
	local isPlayer = type(player) == "userdata" or type(player) == "table"
	-- The world says what is wrong with one that is neither a Player nor an id.
	local id = if isPlayer then tostring(player.UserId) elseif type(player) == "number" then tostring(player) else player
	local ok, why = self.world:setAppearance(if id == nil then target else { player = id }, look)
	if id == nil then
		if ok and target.team ~= nil then
			self.teamLooks[target.team] = if next(look) == nil then nil else table.clone(look)
		end
		return ok, why
	end
	-- One who has left the place would have theirs kept for good.
	local there: Player? = if isPlayer and player.Parent ~= nil then player else nil
	for _, seat in self.seats do
		if seat.id == id then
			there = seat.player
		end
	end
	local here = there ~= nil
	if there ~= nil then
		self.looks[id] = if next(look) == nil then nil else table.clone(look)
		-- For the chat window, which knows players and no world, and for whatever of the place's shows names.
		there:SetAttribute(Remotes.NAME_STYLE, look.nameStyle)
		there:SetAttribute(Remotes.TITLE, look.title)
	end
	return ok or here, if here then nil else why
end

-- Whether this step of so many ticks passed a whole number of `every` ticks of the round.
local function passed(self: Game, every: number, ticks: number): boolean
	return self.age // every ~= (self.age - ticks) // every
end

-- Goes after whom those who watch follow now, and lets out who has nobody left: whom the place gave them doesn't play any more, or
-- for who may step nobody does. One whom they follow may be loading the world again.
local function follow(self: Game)
	local now: { [string]: any }? = nil
	for i = #self.seats, 1, -1 do
		local seat = self.seats[i]
		local watches = seat.watches
		if watches == nil or not (seat.inside or seat.waiting) then
			continue
		end
		if now == nil then
			local all: { [string]: any } = {}
			for _, info in self.world:watchers() do
				all[info.id] = info
			end
			now = all
		end
		local info = (now :: any)[seat.id]
		if info ~= nil and watches.canStep then
			if info.watches ~= nil or watches.everything then
				seat.at = info.watches or false
			end
		end
		if watches.everything or (info ~= nil and info.watches ~= nil) then
			continue
		end
		-- Whom the place said, or else whom they went to themselves. The world has nobody else for them.
		local coming = false
		for _, other in self.seats do
			local theirs = watches.watch == nil or other.id == watches.watch
			if theirs and isPlaying(other) then
				coming = true
				if info ~= nil then
					seat.at = nil
					self.world:watch(seat.id, apiWatches(self, seat))
				end
				break
			elseif other.asking ~= nil and (other.id == watches.watch or other.id == seat.at) then
				coming = true
			end
		end
		if not coming then
			dismiss(self, seat, if watches.watch ~= nil then Game.GONE else Game.NOBODY)
		end
	end
end

-- The next one who waits for the world: those of the last round before those who have just come.
local function nextWaiting(self: Game): Seat?
	local next_: Seat? = nil
	for _, seat in self.seats do
		if seat.waiting and (next_ == nil or (next_.fresh and not seat.fresh)) then
			next_ = seat
		end
	end
	return next_
end

-- Nobody plays, so the world stands still, but somebody watches it.
local function idle(self: Game)
	self.entered, self.enteredAt = 0, self.options.clock()
	local seat = nextWaiting(self)
	if seat ~= nil then
		seat.waiting, seat.fresh = false, false
		join(self, seat)
	end
	local now = self.options.clock()
	self.world:idle(math.max(0, math.floor((now - self.dated) * 1000)))
	self.dated = now
	local enough = packing(self, 0)
	for _, one in self.seats do
		flush(self, one, enough)
	end
	hear(self)
	sayWaiting(self)
	follow(self)
end

local function update(self: Game, ticks: number)
	self.entered, self.enteredAt = 0, self.options.clock()
	local next_ = nextWaiting(self)
	if next_ ~= nil then
		local still = not next_.fresh
		next_.waiting, next_.fresh = false, false
		join(self, next_)
		if still then
			return
		end
	end
	self.options.texts:update()
	local sees = self.options.sees
	if sees ~= nil then
		local seen = sees()
		if seen ~= self.seen or self.world ~= self.seenIn then
			self.seen, self.seenIn = seen, self.world
			self.world:look(seen)
		end
	end
	-- What is due at once, as one update.
	local began = self.options.clock()
	self.world:step(ticks, ticks)
	local enough = packing(self, self.options.clock() - began)
	if passed(self, Game.STANDING_TICKS, ticks) then
		local all: { any } = self.world:players()
		local watchers = self.world:watchers()
		if #watchers > 0 then
			all = table.clone(all)
			table.move(watchers, 1, #watchers, #all + 1, all)
		end
		local standing = Modes.standing(self.world, all)
		for _, seat in self.seats do
			if standing ~= nil and seat.inside and standing[seat.id] ~= nil then
				send(self, seat, standing[seat.id])
			end
		end
	end
	local most = 0
	for _, seat in self.seats do
		most = math.max(most, flush(self, seat, enough))
	end
	-- A snapshot of many units comes in parts. As one begins, what was counted is its first and all of the last one's but that.
	local provider = Vars.net.provider
	if provider.passes ~= self.passes then
		self.passes = provider.passes
		self.snapshotBytes += most
	end
	if Vars.netServer.snapshotSyncTime ~= self.synced then
		self.synced = Vars.netServer.snapshotSyncTime
		pace(self.snapshotBytes)
		self.snapshotBytes = 0
	end
	hear(self)
	sayWaiting(self)
	follow(self)
end

local function advance(self: Game, due: number)
	self.told += due
	if self.told >= Game.ABOUT_TICKS then
		tell(self)
	end
	local anyone, watched = false, false
	for _, seat in self.seats do
		if seat.watches ~= nil then
			watched = watched or seat.inside or seat.waiting
		else
			anyone = anyone or seat.inside or seat.waiting
		end
	end
	-- Nobody is there to see how it ended.
	local over = self.broken or (self.left ~= nil and not (anyone or watched))
	if self.left ~= nil and not over then
		self.left = math.max(0, self.left - due)
		over = self.left == 0
	end
	if over and ready(self) then
		self:begin()
		return
	elseif self.broken or not (anyone or watched) then
		return
	elseif not anyone and not self.options.goesOn then
		idle(self)
		return
	elseif not anyone then
		self.owed += due
		if self.owed < Game.WATCHED_TICKS then
			return
		end
		due, self.owed = math.min(self.owed, Vars.maxDeltaServer), 0
	end
	self.age += due
	if self.age > Game.FAILED_EARLY then
		-- What failed before it isn't in a row with what may fail now, in a step or in a world that is made (unmade).
		self.failures = 0
	end
	keepDate(self, 1)
	shut(self)
	local ok, problem = xpcall(update :: any, debug.traceback, self, due)
	reopen(self)
	if ok then
		return
	end
	self.failures += 1
	if self.failures >= Game.MOST_FAILURES then
		error(problem, 0)
	end
	warn(`Rodustry: round {self.round} failed, and a new one begins: {problem}`)
	self.broken = true
	self:begin()
end

-- Runs the game on by so many ticks, 1 if nil, as one step.
function Game.tick(self: Game, ticks: number?): number
	if self.closed or busy(self) then
		return 0
	elseif self.fault ~= nil then
		error(self.fault, 0)
	end
	local began = self.options.clock()
	advance(self, ticks or 1)
	deliver(self)
	if #self.works == 0 or self.closed or busy(self) then
		return 0
	end
	local ended = self.options.clock()
	work(self, math.clamp(1 / 60 - (ended - began), Game.WORK_LEAST, Game.WORK_MOST))
	return self.options.clock() - ended
end

return Game
