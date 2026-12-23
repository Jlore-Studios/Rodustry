--!strict
-- Rodustry: original file (GPL-3.0).
-- The game on a Roblox server: one world of the public API after another, a round each, and the players in it.
--
--   local game_ = Game.new({ link = link, texts = texts, rounds = function(round) return options end })
--   game_:take(player, intent)        what a player's client sent (Link's onIntent)
--   game_:tick(ticks)                 the ticks that are due, 1 to 4 at once (Runner)
--   game_:remove(player)              who left the place
--   game_:about()                     what the server says of itself, which every client in the place gets
--
-- A player of the place is in the world once their client asks to "enter", and until it asks to "leave", the world lets
-- them go (a kick), or they leave the place. Every other intent is the world's (docs/API.md), after the text filter.
--
-- The world is still while nobody is in it: its waves wait for the first player. A new round's world is still, too, until
-- all who were in the last one have been sent it. Rodustry's own modes, which could play on in one world, get a new one for
-- each round too: the players come into it the same way. That takes a tick for each: writing the world for one player takes
-- longer than any tick should, and for a full place at once it would stop the server for a second.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local shared = ReplicatedStorage:WaitForChild("RodustryShared")
local Api = require(rodustry:WaitForChild("api")) :: any
local core = rodustry:WaitForChild("core")
local Config = (require(core:WaitForChild("net"):WaitForChild("Administration")) :: any).Config
local Groups = require(core:WaitForChild("gen"):WaitForChild("Groups")) :: any
local Map = require(core:WaitForChild("maps"):WaitForChild("Map")) :: any
local NetworkIO = require(core:WaitForChild("net"):WaitForChild("NetworkIO")) :: any
local PacketCodec = require(rodustry:WaitForChild("net"):WaitForChild("PacketCodec")) :: any
local Plain = require(shared:WaitForChild("Plain")) :: any
local RateLimit = require(shared:WaitForChild("RateLimit")) :: any
local StringMap = require(core:WaitForChild("arc"):WaitForChild("struct"):WaitForChild("StringMap")) :: any
local Team = require(core:WaitForChild("game"):WaitForChild("Team")) :: any
local Units = require(core:WaitForChild("entities"):WaitForChild("Units")) :: any
local Code = require("./Code")
local Modes = require("./Modes")
local Texts = require("./Texts")
local Time = require(core:WaitForChild("arc"):WaitForChild("util"):WaitForChild("Time")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Game = {}
Game.__index = Game

-- How long a round that is over still shows, in ticks: upstream's Config.roundExtraTime, 12 seconds.
Game.EXTRA_TICKS = 12 * 60
-- How often a player may enter: a burst, and how many more each second. Each time, the server sends them all the world.
Game.ENTERS, Game.ENTERS_PER_SECOND = 3, 0.1
-- A world whose update fails is given up for a new round. When so many rounds in a row fail within this many ticks, the
-- next one would too.
Game.MOST_FAILURES, Game.FAILED_EARLY = 3, 60 * 60
-- How often the clients are told anew what the server says of itself, in ticks.
Game.ABOUT_TICKS = 60
-- How often the players of a mode with a clock see how the round stands, in ticks.
Game.STANDING_TICKS = 60
-- The bytes a second of snapshots that a player may get. Roblox gives no figure, but drops an unreliable event that waits
-- too long to be sent, and what players have measured is some 50 KB for a client and second, with all else that is sent.
-- In a large battle the snapshots come at a longer interval, and clients take longer from one to the next. This is the
-- longest, in milliseconds.
Game.SNAPSHOT_BYTES, Game.LONGEST_INTERVAL = 40000, 1000

type Seat = {
	player: Player,
	id: string,
	-- Which of their client's sessions the world's packets are for.
	session: number,
	mobile: boolean,
	color: string?,
	inside: boolean,
	-- Whether they were in the last round, and are still to be let into this one.
	waiting: boolean,
	-- What the others know them by, once they were told that they are here.
	name: string?,
}

export type Options = {
	link: any,
	texts: Texts.Texts,
	-- The time in seconds.
	clock: () -> number,
	-- The world of each round (docs/API.md, createWorld), from 1, and its map's name if the world has none for it. Clients
	-- show that name: one that a player gave goes through the text filter first.
	rounds: (round: number) -> (any, string?),
	-- What the server is called, and how many players the place takes, for who isn't in the world yet. Without them it is
	-- upstream's "Server", and has no limit.
	name: string?,
	most: number?,
	-- Who may use the game's own admin tools. Nobody, if nil.
	isAdmin: ((player: Player) -> boolean)?,
	-- Hears the world's events (docs/API.md).
	onEvent: ((event: any) -> ())?,
}

export type Game = typeof(setmetatable(
	{} :: {
		options: Options,
		world: any,
		allowed: { string }?,
		round: number,
		-- Ticks this round has run, and those left once it is over.
		age: number,
		left: number?,
		failures: number,
		-- Ticks since the clients were told what the server says of itself.
		told: number,
		-- When the world last wrote its snapshots.
		synced: number,
		enters: any,
		-- When the world's date was last seen to.
		dated: number,
		-- Who was kicked, by their id: how long they stay out, in the clock's seconds. For ever, if they were banned.
		out: { [string]: number },
		-- In the order they came.
		seats: { Seat },
	},
	Game
))

function Game.new(options: Options): Game
	local self = setmetatable({
		options = options,
		world = nil :: any,
		allowed = nil :: { string }?,
		round = 0,
		age = 0,
		left = nil :: number?,
		failures = 0,
		told = 0,
		synced = 0,
		enters = RateLimit.new(Game.ENTERS, Game.ENTERS_PER_SECOND),
		dated = options.clock(),
		out = {},
		seats = {},
	}, Game)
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

local function send(self: Game, seat: Seat, call: any)
	self.options.link:send(seat.player, seat.session, { { data = PacketCodec.write(call, true), reliable = true } })
end

-- Returns how many bytes went that may be lost.
local function flush(self: Game, seat: Seat): number
	local sent = self.world:packets(seat.id)
	return if #sent > 0 then self.options.link:send(seat.player, seat.session, sent) else 0
end

-- Has the next snapshots wait as long as these, of so many bytes to one player, take of a second's.
local function pace(bytes: number)
	local config = Config.snapshotInterval
	local interval = math.ceil(bytes / Game.SNAPSHOT_BYTES * 1000)
	config:set(math.clamp(interval, config.defaultValue, Game.LONGEST_INTERVAL))
end

-- Lets a player into the world, whose client waits for it.
local function join(self: Game, seat: Seat)
	local player = seat.player
	local function try(name: string): (boolean, string?)
		return self.world:join({
			id = seat.id,
			name = name,
			color = seat.color,
			locale = player.LocaleId,
			mobile = seat.mobile,
			admin = self.options.isAdmin ~= nil and self.options.isAdmin(player),
			client = true,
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
	-- The world, or why not.
	flush(self, seat)
end

-- The planets whose content the round's world allows, by name; nil for all.
function Game.planets(self: Game): { string }?
	return self.allowed
end

-- What upstream's server answers who asks what it is: its name, the map, the wave, the mode and who plays.
function Game.about(self: Game): buffer
	local admins = Vars.netServer.admins
	-- Only said, not enforced: how many get into the place is Roblox's to say, and the world takes them all.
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
	self.options.link:about(self:about())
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

-- Ends the round, if there is one, and begins the next with the same players.
function Game.begin(self: Game)
	if self.world ~= nil then
		keepDate(self, 0)
		rememberKicked(self)
		self.world:close()
	end
	self.round += 1
	self.age, self.left = 0, nil
	local options, name = self.options.rounds(self.round)
	self.world = Api.createWorld(options)
	keepOut(self)
	-- The world forgot what the one before it was told.
	if self.options.name ~= nil then
		Config.serverName:set(self.options.name)
	end
	if name ~= nil then
		Vars.state.map = Map.new(StringMap.of("name", name))
	end
	-- A mode of Rodustry's own says its planet in its config.
	self.allowed = if self.world:status().round ~= nil then { Vars.state.rules.planet.name } else options.planets
	-- Upstream's message of the day.
	Config.motd:set(Modes.goal(self.world) or "off")
	Modes.serve(self.world)
	-- So that /help doesn't offer what isn't taken.
	for command in Texts.CHAT do
		Vars.netServer.clientCommands:removeCommand(command)
	end
	for _, seat in self.seats do
		-- What waited was for the old one.
		self.options.texts:leave(seat.player)
		if seat.inside then
			-- As upstream's WorldReloader has the clients leave the old world, before it sends them the new one.
			send(self, seat, { call = "worldDataBegin" })
			seat.inside, seat.waiting = false, true
		end
	end
	tell(self)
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

-- Tells everyone who comes and who goes, as upstream's server does. The API doesn't, and it would once for each round.
local function connected(self: Game, seat: Seat)
	for _, player in self.world:players() do
		if player.id == seat.id then
			if seat.name == nil then
				seat.name = player.name
				tellAll(self, { call = "sendMessage", message = `[accent]{player.name}[accent] has connected.` })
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
		tellAll(self, { call = "sendMessage", message = `[accent]{name}[accent] has disconnected.` })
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
	local text = Modes.chat(event, players)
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
		else
			announce(self, event)
		end
		if self.options.onEvent ~= nil then
			self.options.onEvent(event)
		end
	end
end

local function leave(self: Game, seat: Seat)
	seat.waiting = false
	if seat.inside then
		seat.inside = false
		self.options.texts:leave(seat.player)
		self.world:leave(seat.id)
		-- Now, since they may be in again before the next tick.
		hear(self)
	end
	-- One whose client was still to load the new round's world: the world had no player to let go.
	disconnected(self, seat)
	-- What was still for them is for nobody.
	self.world:packets(seat.id)
end

local function isColor(value: any): boolean
	return type(value) == "string" and string.match(value, "^%x%x%x%x%x%x$") ~= nil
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
		} :: Seat
		table.insert(self.seats, seat :: Seat)
	end
	local seated = seat :: Seat
	leave(self, seated)
	keepDate(self, 0)
	seated.session = intent.session
	seated.mobile = intent.mobile == true
	seated.color = if isColor(intent.color) then intent.color else nil
	join(self, seated)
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

-- Does what a player's client sent. Whatever makes no sense, or can't be done, is left undone: the client has its own
-- game, and the server's packets put that right.
function Game.take(self: Game, player: Player, data: buffer)
	local intent = Plain.decode(data)
	if type(intent) ~= "table" or type(intent.type) ~= "string" then
		return
	elseif intent.type == "enter" then
		enter(self, player, intent)
		return
	end
	local seat = seatOf(self, player)
	if seat == nil then
		return
	elseif intent.type == "leave" then
		leave(self, seat)
		return
	elseif not seat.inside then
		return
	end
	local session, round = seat.session, self.round
	-- While the filter had it, they may have left, or a new round begun.
	local function here(): boolean
		return seat.inside and seat.session == session and self.round == round
	end
	self.options.texts:pass(player, intent, function(clean: any, waited: boolean)
		if here() then
			self.world:apply(seat.id, if waited then relinked(clean) else clean)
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
		self.world:apply(seat.id, { type = "requestBlockSnapshot", pos = intent.build })
	end
end

-- Takes out a player who left the place.
function Game.remove(self: Game, player: Player)
	local seat = seatOf(self, player)
	if seat ~= nil then
		leave(self, seat)
		table.remove(self.seats, table.find(self.seats, seat))
	end
	self.options.texts:forget(player)
	-- Their enters stay counted: they could come back at once.
end

-- Whether this step of so many ticks passed a whole number of `every` ticks of the round.
local function passed(self: Game, every: number, ticks: number): boolean
	return self.age // every ~= (self.age - ticks) // every
end

local function update(self: Game, ticks: number)
	for _, seat in self.seats do
		if seat.waiting then
			seat.waiting = false
			join(self, seat)
			return
		end
	end
	self.options.texts:update()
	-- What is due at once, as one update.
	self.world:step(ticks, ticks)
	if passed(self, Game.STANDING_TICKS, ticks) then
		local standing = Modes.standing(self.world, self.world:players())
		for _, seat in self.seats do
			if standing ~= nil and seat.inside and standing[seat.id] ~= nil then
				send(self, seat, { call = "setHudTextReliable", message = standing[seat.id] })
			end
		end
	end
	local most = 0
	for _, seat in self.seats do
		most = math.max(most, flush(self, seat))
	end
	if Vars.netServer.snapshotSyncTime ~= self.synced then
		self.synced = Vars.netServer.snapshotSyncTime
		pace(most)
	end
	hear(self)
end

-- Runs the game on by so many ticks, 1 if nil, as one step.
function Game.tick(self: Game, ticks: number?)
	local due = ticks or 1
	self.told += due
	if self.told >= Game.ABOUT_TICKS then
		tell(self)
	end
	local anyone = false
	for _, seat in self.seats do
		anyone = anyone or seat.inside or seat.waiting
	end
	if not anyone then
		if self.left ~= nil then
			-- Nobody is there to see how it ended.
			self:begin()
		end
		return
	elseif self.left ~= nil then
		self.left -= due
		if self.left <= 0 then
			self:begin()
			return
		end
	end
	self.age += due
	keepDate(self, 1)
	local ok, problem = xpcall(update :: any, debug.traceback, self, due)
	if ok then
		return
	end
	self.failures = if self.age <= Game.FAILED_EARLY then self.failures + 1 else 1
	if self.failures >= Game.MOST_FAILURES then
		error(problem, 0)
	end
	warn(`Rodustry: round {self.round} failed, and a new one begins: {problem}`)
	self:begin()
end

return Game
