--!strict
-- Rodustry: original file (GPL-3.0).
-- Those who watch a world without taking part in it (docs/API.md, "Watching"). One has a connection as a player has, and a
-- player entity that says to their client who they are and whose view they have. But that entity is never added to the
-- game: nothing that counts, asks or goes over the players has them. A world that is watched is the same to the bit as one
-- that isn't: their entity takes no id from the game and their coming draws no random number.
--
-- What they are sent is what a player of the team they watch is sent, no more: `con.player.team` is that team, and where
-- there is fog Connections gives them its snapshots. One who follows nobody and may see everything has the world as if it
-- had no fog (`open`).
--
-- update() costs nothing while there are none.
local Connections = require("./Connections")
local EntityGroup: any = require("../core/entities/EntityGroup")
local Plain = require("./Plain")
local Seq = require("../core/arc/struct/Seq")
local Team: any = require("../core/game/Team")
local Time = require("../core/arc/util/Time")
local Vars: any = require("../core/Vars")
local WatchNews = require("../net/WatchNews")

local Watchers = {}
Watchers.__index = Watchers

-- What the host lets one do who watches (docs/API.md).
export type Watches = {
	-- the host's id of whom they follow, for as long as that player is there. If neither this nor `everything` is given, it is
	-- whoever plays
	player: string?,
	-- whether they may see everything, following nobody. They do so at once if no player is given
	everything: boolean?,
	-- whether they may step to other players, with fog only to those of the same team, unless they may see everything
	canStep: boolean?,
	-- whether their client offers them to play, which the host decides once they ask
	canPlay: boolean?,
}

export type Watcher = {
	id: string,
	name: string,
	-- whom they follow; nil for nobody
	watches: string?,
	-- whose view they have; nil if they see everything
	team: string?,
	everything: boolean,
	canStep: boolean,
	canPlay: boolean,
	-- where they look
	x: number,
	y: number,
}

type Watching = {
	everything: boolean,
	canStep: boolean,
	canPlay: boolean,
	-- whom they were given or chose, and follow whenever that one is there; nil if they chose to see everything, or it is
	-- whoever plays
	asked: string?,
	-- whether they chose to see everything
	overview: boolean,
	-- the connection of whom they follow now
	follows: any?,
	-- the last team that one of those they followed played in. Who is out of a round has none
	home: any?,
	-- the place of the last one among the connections, so that the next is known once that one is gone
	place: number,
	-- whether they have loaded the world they were sent last
	loaded: boolean,
	-- whether they are sent everything
	open: boolean,
	-- when they were sent the world last, in milliseconds
	shownAt: number,
	-- the next id of the game's entities before theirs was made
	nextId: number,
	-- what they were last told of what they see
	told: string?,
	-- called once they are gone
	left: () -> (),
}

export type Watchers = typeof(setmetatable(
	{} :: {
		connections: any,
		-- in the order they came, those who still load too
		all: { any },
		push: (event: { [string]: any }) -> (),
		-- what everyone was last told of who watches, and when
		told: string,
		toldAt: number,
	},
	Watchers
))

-- How long a watcher has a world with one team's fog before they get another's, in milliseconds: each is a whole world to send.
local SHOWN = 3000
-- How long between two lists of who watches, in milliseconds.
local LISTED = 1000

local NONE = WatchNews.writeAll({})

local refuse = Plain.refuse

function Watchers.new(connections: any, push: (event: { [string]: any }) -> ()): Watchers
	return setmetatable({ connections = connections, all = {}, push = push, told = NONE, toldAt = -LISTED }, Watchers)
end

--#region whom they can follow

-- Whether this is a player who has been in the game. One who loads a new round is.
local function isThere(con: any): boolean
	return con.watching == nil and con.player ~= nil and con.hasConnected and not con.hasDisconnected
end

-- Whether they have a team in it too, and so are somebody to go on to.
local function plays(con: any): boolean
	return isThere(con) and con.player.team ~= Team.derelict
end

-- Whether a watcher may go on to a player of any team. If not, only to one of the team they have watched: with fog, another's
-- shows what this one can't see.
local function anyTeam(con: any): boolean
	return not Vars.state.rules.fog or con.watching.everything or con.watching.home == nil
end

local function mayFollow(con: any, other: any): boolean
	return plays(other) and (anyTeam(con) or other.player.team == con.watching.home)
end

-- The next after this place among the connections that pass, or the first of them.
local function nextOne(self: Watchers, place: number, passes: (other: any) -> boolean): any?
	local first
	for _, other in self.connections:getConnections() do
		if passes(other) then
			if other.number > place then
				return other
			end
			first = first or other
		end
	end
	return first
end

-- Whom this one follows now: the one they were given or chose as long as that player is there, who may have lost. After them,
-- the next of the same team for who may step, and for the others it is the host's to say.
local function choose(self: Watchers, con: any): any?
	local watching: Watching = con.watching
	if watching.overview then
		return nil
	end
	local now, asked = watching.follows, watching.asked
	if asked ~= nil and (now == nil or now.uuid ~= asked) then
		local other = self.connections:find(asked)
		if other ~= nil and isThere(other) then
			return other
		end
	end
	if now ~= nil and isThere(now) then
		return now
	end
	if asked ~= nil and not watching.canStep then
		return nil
	end
	local home = watching.home
	local mate = if home == nil
		then nil
		else nextOne(self, watching.place, function(other): boolean
			return plays(other) and other.player.team == home
		end)
	if mate ~= nil or asked ~= nil then
		return mate
	end
	return nextOne(self, watching.place, function(other): boolean
		return mayFollow(con, other)
	end)
end

--#endregion
--#region what they see

local function refresh(self: Watchers)
	local loaded = {}
	for _, con in self.all do
		if con.watching.loaded then
			table.insert(loaded, con)
		end
	end
	self.connections.watchers = loaded
	Vars.netServer.watchersOf = if #loaded == 0
		then nil
		else function(team: any): { any }
			local of = {}
			for _, con in loaded do
				if not con.watching.open and con.player.team == team then
					table.insert(of, con)
				end
			end
			return of
		end
end

-- Sends a watcher the world again, as another view has it.
local function show(self: Watchers, con: any)
	if con.sent == nil then
		return
	end
	con.watching.loaded = false
	refresh(self)
	con:send({ call = "worldDataBegin" }, true)
	Vars.netServer:sendWorldData(con.player)
end

-- Whom a watcher follows and what they see, brought up to date. entering: before a world is sent to them.
local function look(self: Watchers, con: any, entering: boolean?)
	local watching: Watching = con.watching
	local before, now = watching.follows, choose(self, con)
	if not rawequal(before, now) then
		watching.follows = now
		if now ~= nil then
			watching.place = now.number
		end
		if con.hasConnected then
			self.push({
				type = "watches",
				player = con.uuid,
				watches = if now ~= nil then now.uuid else nil,
				before = if before ~= nil then before.uuid else nil,
			})
		end
	end
	local open = now == nil and watching.everything
	local team = if now ~= nil then now.player.team else con.player.team
	if now ~= nil and team ~= Team.derelict then
		watching.home = team
	end
	if open == watching.open and (open or team == con.player.team) then
		return
	elseif not entering and Vars.state.rules.fog then
		if not watching.loaded or Time.millis() - watching.shownAt < SHOWN then
			return
		end
		watching.open, con.player.team, watching.shownAt = open, team, Time.millis()
		show(self, con)
		return
	end
	watching.open, con.player.team = open, team
end

--#endregion
--#region coming and going

function Watchers.set(self: Watchers, con: any, watches: Watches)
	local watching: Watching = con.watching
	watching.everything, watching.canPlay = watches.everything == true, watches.canPlay == true
	watching.canStep = watches.canStep == true
	watching.asked = watches.player
	watching.overview = watches.player == nil and watching.everything
	if watches.player ~= nil or watching.everything then
		watching.follows = nil
	end
	-- What they may see is said anew.
	watching.home = nil
	if con.player ~= nil then
		look(self, con)
	end
end

-- Makes this connection one who watches, before the server hears of it.
function Watchers.add(self: Watchers, con: any, watches: Watches)
	con.watching = {
		everything = false,
		canPlay = false,
		canStep = false,
		overview = false,
		place = 0,
		loaded = false,
		open = false,
		shownAt = -SHOWN,
		nextId = EntityGroup.lastId,
		left = function()
			self:remove(con)
		end,
	} :: Watching
	table.insert(self.all, con)
	self:set(con, watches)
end

-- The server has made this one's player, and asks for their team, right before it sends them the world.
function Watchers.admit(self: Watchers, player: any): any
	local con = player.con
	-- An id that the game gives to none: they are below zero, and -1 stands for none in some packets.
	player.id = -1 - con.number
	EntityGroup.lastId = con.watching.nextId
	-- The server sets con.player once it is done with all that can fail, which is before this.
	player.team = Team.derelict
	look(self, con, true)
	return player.team
end

local function tell(con: any, text: string)
	con:send({ call = "clientPacketReliable", type = WatchNews.TYPE, contents = text }, true)
end

-- Their client has loaded the world.
function Watchers.confirm(self: Watchers, con: any)
	local watching: Watching = con.watching
	if watching.loaded then
		refuse("this one watches already")
	end
	watching.loaded, watching.told = true, nil
	refresh(self)
	if not con.hasConnected then
		con.hasConnected = true
		self.push({
			type = "joined",
			player = con.uuid,
			team = Team.derelict.name,
			watcher = true,
			watches = if watching.follows ~= nil then watching.follows.uuid else nil,
		})
	end
	self:greet(con)
end

function Watchers.remove(self: Watchers, con: any)
	local at = table.find(self.all, con)
	if at == nil then
		return
	end
	table.remove(self.all, at)
	refresh(self)
	if con.hasConnected then
		local follows = con.watching.follows
		self.push({
			type = "left",
			player = con.uuid,
			reason = con.refusal,
			watcher = true,
			watches = if follows ~= nil then follows.uuid else nil,
		})
	end
end

-- The game goes to another world. Whoever watches is among those who are sent it once it is there.
function Watchers.travel(self: Watchers)
	for _, con in self.all do
		con.watching.loaded = false
	end
	if #self.all > 0 then
		refresh(self)
	end
end

-- That world is there.
function Watchers.arrive(self: Watchers)
	for _, con in self.all do
		if con.player ~= nil then
			look(self, con, true)
		end
	end
end

--#endregion
--#region news

-- Tells a client that has just loaded the world who watches.
function Watchers.greet(self: Watchers, con: any)
	if con.sent ~= nil and self.told ~= NONE then
		tell(con, self.told)
	end
end

local function idOf(con: any?): number?
	return if con ~= nil then con.player.id else nil
end

-- How many play, in all and by team.
local function count(self: Watchers): (number, { [any]: number })
	local all, teams = 0, {}
	for _, con in self.connections:getConnections() do
		if plays(con) then
			local team = con.player.team
			all += 1
			teams[team] = (teams[team] or 0) + 1
		end
	end
	return all, teams
end

local function tellMe(con: any, all: number, teams: { [any]: number })
	local watching: Watching = con.watching
	local others = if anyTeam(con) then all else teams[watching.home] or 0
	if watching.follows ~= nil and mayFollow(con, watching.follows) then
		others -= 1
	end
	local steps = watching.canStep and (others > 0 or (watching.everything and not watching.overview))
	local text = WatchNews.writeMe({
		follows = idOf(watching.follows),
		team = con.player.team.id,
		steps = steps,
		canPlay = watching.canPlay,
		everything = watching.open,
	})
	if text ~= watching.told then
		watching.told = text
		tell(con, text)
	end
end

local function tellAll(self: Watchers)
	if Time.millis() - self.toldAt < LISTED then
		return
	end
	local list: { WatchNews.Watcher } = {}
	for _, con in self.all do
		if con.hasConnected then
			table.insert(list, { name = con.player.name, follows = idOf(con.watching.follows) })
		end
	end
	local text = WatchNews.writeAll(list)
	if text == self.told then
		return
	end
	self.told, self.toldAt = text, Time.millis()
	for _, con in self.connections:getConnections() do
		if con.sent ~= nil and Connections.isIn(con) then
			tell(con, text)
		end
	end
end

-- After the updates of the game.
function Watchers.update(self: Watchers)
	if #self.all > 0 then
		local all, teams = count(self)
		for _, con in self.all do
			if con.player ~= nil then
				look(self, con)
				if con.sent ~= nil and con.watching.loaded then
					tellMe(con, all, teams)
				end
			end
		end
	elseif self.told == NONE then
		return
	end
	tellAll(self)
end

--#endregion
--#region what they ask

local STEP = { type = true, step = true, player = true, everything = true }

-- { type = "watch", ... } with one of
--   step = 1 or -1         the next, or the one before, everything being one of them if they may see it
--   player = <entity id>   this one
--   everything = true      everything, if they may
function Watchers.step(self: Watchers, con: any, intent: any)
	local watching: Watching = con.watching
	local fields = Plain.table_("watch", intent, STEP)
	if
		(if fields.step ~= nil then 1 else 0)
			+ (if fields.player ~= nil then 1 else 0)
			+ (if fields.everything ~= nil then 1 else 0)
		~= 1
	then
		refuse("watch has one of step, player and everything")
	elseif not watching.canStep then
		refuse("this one may watch nobody else")
	end
	local can = Seq.new()
	for _, other in self.connections:getConnections() do
		if mayFollow(con, other) then
			can:add(other)
		end
	end
	local to: any?
	if fields.everything ~= nil then
		if fields.everything ~= true or not watching.everything then
			refuse("this one may not see everything")
		end
	elseif fields.player ~= nil then
		local id = Plain.int("player", fields.player)
		to = can:find(function(other: any): boolean
			return other.player.id == id
		end) or refuse("this one can't watch such a player")
	else
		local by = Plain.int("step", fields.step)
		if by ~= 1 and by ~= -1 then
			refuse("step is 1 or -1")
		end
		-- Everything is before the first.
		local places: { any } = if watching.everything then { false } else {}
		for _, other in can do
			table.insert(places, other)
		end
		local at: number? = table.find(places, watching.follows or false)
		if #places - (if at ~= nil then 1 else 0) == 0 then
			refuse("there is nobody else to watch")
		end
		local from = at or (if by == 1 then 0 else #places + 1)
		to = places[(from + by - 1) % #places + 1] or nil
	end
	watching.asked = if to ~= nil then to.uuid else nil
	watching.overview = to == nil
	watching.follows = nil
	look(self, con)
end

--#endregion

function Watchers.list(self: Watchers): { Watcher }
	local out: { Watcher } = {}
	for _, con in self.all do
		if con.hasConnected then
			local watching: Watching = con.watching
			table.insert(
				out,
				table.freeze({
					id = con.uuid,
					name = con.player.name,
					watches = if watching.follows ~= nil then watching.follows.uuid else nil,
					team = if watching.open then nil else con.player.team.name,
					everything = watching.everything,
					canStep = watching.canStep,
					canPlay = watching.canPlay,
					x = con.viewX,
					y = con.viewY,
				})
			)
		end
	end
	return table.freeze(out)
end

return table.freeze(Watchers)
