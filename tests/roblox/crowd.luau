--!strict
-- Rodustry: original file (GPL-3.0).
-- A full place: the demo place's own server script, and players who come, build, shoot, write, send junk and too much,
-- leave in the middle of something and come back. tools/place measures with it, and FullPlace.spec is a short form.
--
--   local crowd = Crowd.new({ players = 30, seed = 1, arrive = 60 * 180 })
--   crowd:tick()          a sixtieth of a second, for the server and then for everyone else
--   crowd:endRound()      the players' core is lost
--   crowd:close()
--
-- The clock is the crowd's own, so an hour takes as long as its ticks do. What happens follows from the seed. The players
-- are not whole clients: each has the client's end of the remotes, and says what a client would (Outbox).
--
-- In Hex PvP each builds in the hex they got, and nobody takes another's but by chance. A round ends when all cores fall.
--
-- For the world to stay as full as a good game's, the crowd fills the core and the turrets, and makes the team's units.
local host = require("./host")
local place = require("./place")
local roblox: any = require("@lune/roblox")
local task = require("@lune/task")
local Class = require("../../src/core/java/Class") :: any
local Groups = require("../../src/core/gen/Groups") :: any
local Host = require("../../src/api/Host")
local Log = require("../../src/core/arc/util/Log") :: any
local LogicBlock = require("../../src/core/world/blocks/logic/LogicBlock") :: any
local NetServer = require("../../src/core/core/NetServer") :: any
local EntityDeltas = require("../../src/net/EntityDeltas") :: any
local PacketCodec = require("../../src/net/PacketCodec") :: any
local Rand = require("../../src/core/arc/math/Rand") :: any
local Seq = require("../../src/core/arc/struct/Seq") :: any
local Team = require("../../src/core/game/Team") :: any
local Vars = require("../../src/core/Vars") :: any
local WorldPack = require("../../src/net/WorldPack")
local Version = require("../../src/core/core/Version") :: any

local Crowd = {}
Crowd.__index = Crowd

local TICK = 1 / 60
-- Ticks between two of a client's snapshots: NetClient's playerSyncTime.
local SNAPSHOT = 4
-- How far a player flies between two of them at most, in world units: less than the slowest core unit can.
local STEP = 8
-- What a client sees at once, in world units.
local VIEW_WIDTH, VIEW_HEIGHT = 700, 400
-- Tiles from one player's plot to the next, and the plots' first corner, for a core at 34, 34, where the demo's is. On
-- another map they are as far from its core.
local PLOT, FIRST, PLOTS_PER_ROW = 10, 4, 7
local CORE = 34

type Placed = { x: number, y: number, block: string, rotation: number?, config: any }

-- What a player builds on their plot, and takes down again.
local LAYOUT: { Placed } = {}
for i = 0, 5 do
	table.insert(LAYOUT, { x = i, y = 0, block = "conveyor", rotation = 0 })
	table.insert(LAYOUT, { x = i, y = 7, block = "copper-wall" })
end
table.insert(LAYOUT, { x = 0, y = 2, block = "duo", rotation = 1 })
table.insert(LAYOUT, { x = 2, y = 2, block = "duo", rotation = 1 })
table.insert(LAYOUT, { x = 4, y = 2, block = "hail", rotation = 1 })
table.insert(LAYOUT, { x = 6, y = 2, block = "sorter", config = { item = "copper" } })
table.insert(LAYOUT, { x = 0, y = 4, block = "message" })
table.insert(LAYOUT, { x = 2, y = 4, block = "micro-processor" })
table.insert(LAYOUT, { x = 4, y = 4, block = "power-node" })
table.insert(LAYOUT, { x = 6, y = 4, block = "battery" })
table.insert(LAYOUT, { x = 5, y = 5, block = "mender" })
table.insert(LAYOUT, { x = 2, y = 5, block = "solar-panel" })
table.insert(LAYOUT, { x = 7, y = 0, block = "unloader", config = { item = "lead" } })
local MESSAGE, PROCESSOR, SORTER = { 0, 4 }, { 2, 4 }, { 6, 2 }

local WORDS = { "iron", "west", "help", "bad", "core", "wave", "more", "duo", "here", "north" }
-- A processor that prints, and never stops.
local CODE = 'set n 0\nop add n n 1\nprint "wave"\nprint n\nprintflush message1\njump 1 always 0 0'

export type Options = {
	players: number,
	seed: number,
	-- Ticks over which they come the first time.
	arrive: number,
	-- The least and the most ticks that one stays before they leave, and how long they are away.
	stay: { number }?,
	away: { number }?,
	-- Units of the players' team that the crowd keeps up.
	army: number?,
	-- Every so many players, one who sends junk and too much.
	troll: number?,
	-- Whether each visit is another person's.
	strangers: boolean?,
	-- What the place plays, as ServerStorage's attributes say it (roblox/server/Playlist).
	mode: string?,
	maps: string?,
	-- Whether the server has the classes settled, as it does in Roblox. Only for a process that runs nothing else.
	settle: boolean?,
	-- Whether to count what the entity snapshots are made of. It takes time that `took` then has in it.
	look: boolean?,
}

-- One of those who come and go. Theirs is a plot, and each visit a machine.
type Visitor = {
	id: number,
	name: string,
	plot: { number },
	troll: boolean,
	machine: place.Machine?,
	state: "away" | "loading" | "playing" | "out",
	-- When the state ends.
	till: number,
	leaves: number,
	x: number,
	y: number,
	-- Where the core they build around is, in tiles.
	core: { number },
	visits: number,
	round: number,
}

-- What was sent, of one kind of packet.
export type Tally = { packets: number, bytes: number, reliable: boolean }

export type Crowd = typeof(setmetatable({} :: { [string]: any }, Crowd))

--#region the place

-- An event whose listeners each run in a thread of their own, as Roblox's do.
local function event(self: any): any
	local signal = host.signal()
	function signal.fire(_self: any, ...: any)
		for _, listener in table.clone(signal.heard) do
			self:spawn(listener, ...)
		end
	end
	return signal
end

function Crowd.spawn(self: Crowd, run: (...any) -> (), ...: any)
	self:resume(
		coroutine.create(function(...: any)
			local ok, problem: any = xpcall(run, debug.traceback, ...)
			if not ok then
				table.insert(self.failures, problem)
			end
		end),
		...
	)
end

function Crowd.resume(self: Crowd, thread: thread, ...: any)
	coroutine.resume(thread, ...)
	while coroutine.status(thread) == "suspended" and not self.waits[thread] do
		-- Lune's require, which yields the first time that a place asks for a module. Roblox's doesn't.
		task.wait()
	end
end

-- Has the running thread wait so many seconds.
function Crowd.wait(self: Crowd, seconds: number?)
	local thread = coroutine.running()
	table.insert(self.sleeping, { at = self.place.now + math.max(seconds or 0, TICK), thread = thread })
	self.waits[thread] = true
	coroutine.yield()
	self.waits[thread] = nil
end

-- What the server's remotes, services and clock are.
local function furnish(self: Crowd)
	local it, server = self.place, self.place.server
	server.os = setmetatable({ clock = it.clock }, { __index = os })
	server.task = {
		wait = function(seconds: number?)
			self:wait(seconds)
		end,
		spawn = function(run: (...any) -> (), ...: any)
			self:spawn(run, ...)
		end,
	}
	self.heartbeat = host.signal()
	server.services.RunService = { Heartbeat = self.heartbeat }
	local storage = roblox.Instance.new("Folder")
	storage:SetAttribute("RodustryMode", self.options.mode or "survival")
	storage:SetAttribute("RodustryMaps", self.options.maps or "")
	server.services.ServerStorage = storage
	if self.options.settle then
		server.modules["src/api"] = nil
	end
	server.services.Players.PlayerRemoving = event(self)
	it.remotes.Intents.OnServerEvent = event(self)
	local Plain = server.load("roblox/shared/Plain")
	local pass = it.remotes.Intents.OnServerEvent.fire
	function it.remotes.Intents.OnServerEvent.fire(signal: any, player: any, intent: any, ...: any)
		local began = os.clock()
		pass(signal, player, intent, ...)
		local took = os.clock() - began
		self.took.intents += took
		local decoded = if type(intent) == "buffer" then Plain.decode(intent) else nil
		local name = if type(decoded) == "table" then tostring(decoded.type) else "no intent"
		local tally = self.intents[name]
		if tally == nil then
			tally = { count = 0, took = 0, worst = 0 }
			self.intents[name] = tally
		end
		tally.count += 1
		tally.took += took
		tally.worst = math.max(tally.worst, took)
	end
	-- Roblox's filter takes its time.
	local filter = server.services.TextService.FilterStringAsync
	function server.services.TextService.FilterStringAsync(service: any, ...: any): any
		self:wait(0.1 + self:part(4) / 10)
		return filter(service, ...)
	end
	local data = self.data
	server.services.DataStoreService = {
		GetDataStore = function(): any
			return {
				UpdateAsync = function(_store: any, key: string, change: (any) -> any): any
					self:wait(0.1 + self:part(5) / 10)
					local kept = change(data[key]) or data[key]
					-- What a stranger leaves behind isn't the server's memory, and nobody comes back for it.
					data[key] = if self.options.strangers and kept.holder == nil then nil else kept
					return kept
				end,
			}
		end,
	}
	server.game.JobId = "this server"
	function server.game.BindToClose(_self: any, close: () -> ())
		self.closing = close
	end
	self.keeping = event(self)
	function server.makers.RemoteEvent(): any
		return { OnServerEvent = self.keeping }
	end
	-- What the server fires at a player is on its way until the server's step is over.
	for _, name in { "Events", "Packets", "Snapshots" } do
		local remote = it.remotes[name]
		local fire = remote.FireClient
		remote.FireClient = function(_remote: any, player: any, ...: any)
			table.insert(self.wire, { fire = fire, remote = remote, player = player, args = { ... } })
		end
	end
end

-- Has `on[name]` add the time it takes to self.took[as].
local function timed(self: Crowd, on: any, name: string, as: string)
	local run = on[name]
	on[name] = function(...: any): ...any
		local began = os.clock()
		local out = table.pack(run(...))
		self.took[as] += os.clock() - began
		return table.unpack(out, 1, out.n)
	end
	table.insert(self.undo, function()
		on[name] = run
	end)
end

-- What changed is a snapshot too (src/net/EntityDeltas), and a world that is packed one too (src/net/WorldPack).
local names: { [number]: string } = {
	[EntityDeltas.PACKET] = "entitySnapshot",
	[EntityDeltas.BLOCKS] = "blockSnapshot",
	[EntityDeltas.STATE] = "stateSnapshot",
	[WorldPack.PACKET] = "WorldStream",
}

local function nameOf(data: buffer): string
	local id = buffer.readu8(data, 0)
	if names[id] == nil then
		local packet = PacketCodec.read(data, true)
		names[id] = packet.call or packet.kind.name
	end
	return names[id]
end

-- How many bytes of a text are the same at the same place in another one of its length.
local function alike(one: string, other: string?): number
	if other == nil or #other ~= #one then
		return 0
	end
	local same = 0
	for i = 1, #one do
		if string.byte(one, i) == string.byte(other, i) then
			same += 1
		end
	end
	return same
end

-- Counts what the entity snapshots are made of: by class, how many entities and bytes, how many of those bytes are what
-- they were the last time that entity was sent, how many what they were a second ago or less (once for each second), and
-- how many entities are the same altogether.
local function look(self: Crowd)
	local write = NetServer.writeEntity
	local last: { [number]: string } = {}
	local first: { [number]: { text: string, second: number } } = {}
	self.entities = {}
	function NetServer.writeEntity(server: any, entity: any, stream: any)
		local from = server.syncStream:size()
		write(server, entity, stream)
		local now = string.sub(buffer.tostring(server.syncStream:toByteArray()), from + 1)
		local class = Class.of(entity)
		local name = if entity.type ~= nil then entity.type.name elseif class ~= nil then class:getSimpleName() else "?"
		local tally = self.entities[name]
		if tally == nil then
			tally = { count = 0, bytes = 0, same = 0, second = 0, still = 0 }
			self.entities[name] = tally
		end
		tally.count += 1
		tally.bytes += #now
		tally.same += alike(now, last[entity.id])
		tally.still += if last[entity.id] == now then 1 else 0
		last[entity.id] = now
		local second = self.ticks // 60
		local before = first[entity.id]
		if before == nil or before.second ~= second then
			first[entity.id] = { text = now, second = second }
		else
			tally.second += alike(now, before.text)
		end
	end
	table.insert(self.undo, function()
		NetServer.writeEntity = write
	end)
end

local function watch(self: Crowd)
	local server = self.place.server
	timed(self, NetServer, "sync", "sync")
	local Link = server.load("roblox/server/Link")
	timed(self, Link, "send", "send")
	local send = Link.send
	function Link.send(link: any, player: any, session: number, sent: { any }): number
		local bytes = 0
		for _, one in sent do
			local name = nameOf(one.data)
			local tally = self.sent[name]
			if tally == nil then
				tally = { packets = 0, bytes = 0, reliable = one.reliable }
				self.sent[name] = tally
			end
			-- With the length that Frames puts before it.
			local size = buffer.len(one.data) + (if one.reliable then 4 else 2)
			tally.packets += 1
			tally.bytes += size
			bytes += if name == "WorldStream" then 0 else size
		end
		self.second[player] = (self.second[player] or 0) + bytes
		return send(link, player, session, sent)
	end
	local Game = server.load("roblox/server/Game")
	local begin = Game.begin
	function Game.begin(game: any)
		self.round += 1
		self.game = game
		begin(game)
	end
	if self.options.look then
		look(self)
	end
end

--#endregion

function Crowd.new(options: Options): Crowd
	local self: Crowd = setmetatable({
		options = options,
		place = place.new(),
		rand = Rand.new(options.seed),
		data = {},
		sleeping = {},
		waits = {},
		wire = {},
		undo = {},
		army = {},
		-- What went wrong in a thread, and what the game logged as an error.
		failures = {},
		errors = {},
		ticks = 0,
		round = 0,
		took = { server = 0, intents = 0, sync = 0, send = 0 },
		-- By type: how many intents came, and the seconds that the server took for all of them and for the longest.
		intents = {},
		sent = {} :: { [string]: Tally },
		-- The bytes of each player in this second but for the worlds they load, the most of any, and all their seconds.
		second = {},
		peak = 0,
		seconds = 0,
		visits = 0,
		refused = 0,
		unread = 0,
		ids = 1000,
		visitors = {} :: { Visitor },
	}, Crowd) :: any

	self.version = table.clone(Version)
	self.logger = Log.logger
	Log.logger = function(level: any, text: string)
		if level.name == "warn" or level.name == "err" then
			table.insert(self.errors, text)
		end
	end
	furnish(self)
	watch(self)
	self.place.server.load("roblox/demo/server.server")
	self.code = LogicBlock.compress(CODE, Seq.new())

	-- The plots nearest to the core.
	local plots = {}
	for i = 0, PLOTS_PER_ROW * PLOTS_PER_ROW - 1 do
		local x, y = FIRST + i % PLOTS_PER_ROW * PLOT, FIRST + i // PLOTS_PER_ROW * PLOT
		local away = math.max(math.abs(x + 4 - CORE), math.abs(y + 4 - CORE))
		if away > 6 then
			table.insert(plots, { x, y, away * 1000 + i })
		end
	end
	table.sort(plots, function(a, b)
		return a[3] < b[3]
	end)
	if options.mode == "hexPvp" then
		for i = 1, options.players do
			plots[i] = { CORE - 10, CORE - 10, i * 1001 }
		end
	end
	for i = 1, options.players do
		table.insert(
			self.visitors,
			{
				id = 0,
				name = "",
				plot = plots[(i - 1) % #plots + 1],
				troll = options.troll ~= nil and i % options.troll == 0,
				machine = nil,
				state = "away",
				till = 1 + math.floor((i - 1) / options.players * options.arrive),
				leaves = 0,
				x = CORE * 8,
				y = CORE * 8,
				core = { CORE, CORE },
				visits = 0,
				round = 0,
			} :: Visitor
		)
	end
	return self
end

-- A whole number from 0 to most - 1.
function Crowd.part(self: Crowd, most: number): number
	return self.rand:randomInt(most - 1)
end

function Crowd.between(self: Crowd, range: { number }): number
	return range[1] + self:part(range[2] - range[1] + 1)
end

--#region what the players do

local function text(self: Crowd): string
	local words = {}
	for i = 1, 1 + self:part(5) do
		words[i] = WORDS[1 + self:part(#WORDS)]
	end
	return `{table.concat(words, " ")} {self:part(1000)}`
end

-- Has this visitor's machine ask one of the server's functions, whatever it answers.
local function ask(self: Crowd, visitor: Visitor, name: string, ...: any)
	local machine = visitor.machine :: place.Machine
	self:spawn(self.place.functions[name].OnServerInvoke, machine.player, ...)
end

-- The files they keep, chunk by chunk, as client/Kept gets them.
local function getKept(self: Crowd, machine: place.Machine)
	local at, count = 1, 1
	while at <= count do
		local chunk, all = self.place.functions.RodustryKept.OnServerInvoke(machine.player, at)
		if chunk == nil then
			return
		end
		at += 1
		count = all
	end
end

-- Sends the server a file of theirs that changed, but only the first so many chunks of it.
local function keep(self: Crowd, visitor: Visitor, size: number, most: number)
	local KeptFiles = self.place.server.load("roblox/shared/KeptFiles")
	local name = `saves/{self:part(3)}.msav`
	for i, chunk in KeptFiles.packChanges({ { name = name, bytes = buffer.create(size) } }) do
		if i <= most then
			self.keeping:fire((visitor.machine :: place.Machine).player, chunk)
		end
	end
end

local function come(self: Crowd, visitor: Visitor)
	if visitor.id == 0 or self.options.strangers then
		self.ids += 1
		visitor.id = self.ids
		visitor.name = `player{visitor.id}`
	end
	local machine = self.place.machine(visitor.name, nil, visitor.id)
	visitor.machine = machine
	visitor.visits += 1
	self.visits += 1
	self:spawn(getKept, self, machine)
	machine.link:enter({ mobile = self:part(3) == 0, color = "ff8000" })
	visitor.state = "loading"
	visitor.till = 0
	visitor.leaves = self.ticks + self:between(self.options.stay or { 60 * 60, 60 * 600 })
end

-- Out of the place, however much of what they were at is done.
local function go(self: Crowd, visitor: Visitor)
	local machine = visitor.machine :: place.Machine
	visitor.machine = nil
	visitor.state = "away"
	visitor.till = self.ticks + self:between(self.options.away or { 60, 60 * 60 })
	self.place.gone(machine.player)
	self.second[machine.player] = nil
	self.place.server.services.Players.PlayerRemoving:fire(machine.player)
end

local function leave(self: Crowd, visitor: Visitor)
	local machine = visitor.machine :: place.Machine
	local how = self:part(4)
	if how == 0 then
		-- Into the menu, and in again in a while.
		machine.link:leave()
		visitor.state = "out"
		visitor.till = self.ticks + 60 * (12 + self:part(20))
		visitor.leaves = self.ticks + self:between(self.options.stay or { 60 * 60, 60 * 600 })
	elseif how == 1 then
		-- In the middle of a file.
		keep(self, visitor, 150000, 1)
		go(self, visitor)
	elseif how == 2 then
		-- As their client loads the world again.
		machine.link:leave()
		machine.link:enter({})
		go(self, visitor)
	else
		go(self, visitor)
	end
end

-- Their plot's first tile, on the map there is. In Hex PvP a hex is one player's, so all have the same plot in it.
local function corner(visitor: Visitor): (number, number)
	return visitor.core[1] - CORE + visitor.plot[1], visitor.core[2] - CORE + visitor.plot[2]
end

-- The plans that a client would have in its queue now: the plot goes up for two minutes and comes down for one.
local function plansOf(self: Crowd, visitor: Visitor): { any }
	local at = (self.ticks + visitor.plot[3] * 60) // 120
	local phase = at // 60 % 3
	local plans = {}
	for i = 0, 5 do
		local one = LAYOUT[(at + i) % #LAYOUT + 1]
		local x, y = corner(visitor)
		x += one.x
		y += one.y
		if phase == 2 then
			table.insert(plans, { x = x, y = y, breaking = true })
		else
			table.insert(plans, { x = x, y = y, block = one.block, rotation = one.rotation or 0, config = one.config })
		end
	end
	return plans
end

local function snapshot(self: Crowd, visitor: Visitor)
	local machine = visitor.machine :: place.Machine
	local round = (self.ticks % 1200) / 1200 * math.pi * 2 + visitor.id
	local x, y = corner(visitor)
	local toX = (x + 4) * 8 + math.cos(round) * 60
	local toY = (y + 4) * 8 + math.sin(round) * 60
	local dx, dy = toX - visitor.x, toY - visitor.y
	local far = math.sqrt(dx * dx + dy * dy)
	local by = if far > STEP then STEP / far else 1
	visitor.x += dx * by
	visitor.y += dy * by
	machine.link:send({
		type = "clientSnapshot",
		x = visitor.x,
		y = visitor.y,
		xVelocity = dx * by / SNAPSHOT,
		yVelocity = dy * by / SNAPSHOT,
		rotation = round * 57 % 360,
		pointerX = visitor.x + math.cos(round * 5) * 120,
		pointerY = visitor.y + math.sin(round * 5) * 120,
		shooting = (self.ticks // 90 + visitor.id) % 3 == 0,
		plans = plansOf(self, visitor),
		viewX = visitor.x,
		viewY = visitor.y,
		viewWidth = VIEW_WIDTH,
		viewHeight = VIEW_HEIGHT,
	})
end

-- What a player does now and then besides. About one of these a second.
local ACTS: { (self: Crowd, visitor: Visitor, on: (spot: { number }) -> any) -> { [string]: any }? } = {
	function(self, _visitor, _on)
		return { type = "sendChatMessage", message = text(self) }
	end,
	function(self, _visitor, _on)
		local commands =
			{ "/help", "/sync", "/vote y", "/votekick", `/help {self:part(4)}`, `/{text(self)}`, "/t hello" }
		return { type = "sendChatMessage", message = commands[1 + self:part(#commands)] }
	end,
	function(self, visitor, _on)
		return {
			type = "pingLocation",
			x = visitor.x,
			y = visitor.y,
			text = if self:part(2) == 0 then text(self) else nil,
		}
	end,
	function(self, _visitor, on)
		return { type = "tileConfig", build = on(MESSAGE), value = text(self) }
	end,
	function(self, _visitor, on)
		return { type = "tileConfig", build = on(PROCESSOR), value = { bytes = self.code } }
	end,
	function(self, _visitor, on)
		local items = { "copper", "lead", "sand", "coal" }
		return { type = "tileConfig", build = on(SORTER), value = { item = items[1 + self:part(#items)] } }
	end,
	function(self, _visitor, on)
		return { type = "rotateBlock", build = on({ self:part(6), 0 }), direction = self:part(2) == 0 }
	end,
	function(_self, _visitor, on)
		return { type = "requestBlockSnapshot", pos = on(SORTER) }
	end,
	function(self, visitor, _on)
		local core = { x = visitor.core[1], y = visitor.core[2] }
		return { type = "requestItem", build = core, item = "copper", amount = 1 + self:part(30) }
	end,
	function(_self, _visitor, on)
		return { type = "transferInventory", build = on({ 0, 2 }) }
	end,
	function(self, _visitor, _on)
		return { type = "dropItem", angle = self:part(360) }
	end,
	function(_self, _visitor, on)
		return { type = "tileTap", tile = on(MESSAGE) }
	end,
	function(self, visitor, _on)
		local ids = {}
		for i, unit in self.army do
			if i % 3 == self.ticks % 3 then
				table.insert(ids, unit.id)
			end
		end
		return {
			type = "commandUnits",
			unitIds = ids,
			posTarget = { x = visitor.x + self:part(200), y = visitor.y + self:part(200) },
		}
	end,
	function(self, _visitor, _on)
		local unit = self.army[1 + self:part(math.max(1, #self.army))]
		return if unit == nil then nil else { type = "unitControl", unit = unit.id }
	end,
	function(_self, _visitor, _on)
		return { type = "unitClear" }
	end,
	function(self, visitor, _on)
		keep(self, visitor, 200 + self:part(30000), math.huge)
		return nil
	end,
	function(self, visitor, _on)
		ask(self, visitor, "RodustryPrinted", text(self))
		return nil
	end,
}

-- A value that nobody asked for, up to so many tables deep.
local function nonsense(self: Crowd, depth: number): any
	local kind = self:part(if depth == 0 then 6 else 8)
	if kind == 0 then
		return self:part(2) == 0
	elseif kind == 1 then
		return self:part(2000) - 1000
	elseif kind == 2 then
		local odd = { 0 / 0, math.huge, -math.huge, 1e300, -0.5, 2147483647, -2147483648 }
		return odd[1 + self:part(#odd)]
	elseif kind == 3 then
		return text(self)
	elseif kind == 4 then
		return buffer.create(self:part(300))
	elseif kind == 5 then
		return string.rep("x", self:part(3000))
	end
	local out: any = {}
	for i = 1, self:part(6) do
		out[if kind == 6 then i else WORDS[i]] = nonsense(self, depth - 1)
	end
	return out
end

local TYPES = {
	"clientSnapshot",
	"tileConfig",
	"rotateBlock",
	"tileTap",
	"requestItem",
	"transferInventory",
	"dropItem",
	"commandUnits",
	"setUnitCommand",
	"setUnitStance",
	"commandBuilding",
	"unitControl",
	"unitClear",
	"requestUnitPayload",
	"deletePlans",
	"connectConfirm",
	"requestBlockSnapshot",
	"menuChoose",
	"textInputResult",
	"pingLocation",
	"sendChatMessage",
	"enter",
	"nothing",
}
local FIELDS = {
	"x",
	"y",
	"build",
	"value",
	"tile",
	"item",
	"amount",
	"angle",
	"unitIds",
	"posTarget",
	"plans",
	"pos",
	"message",
	"text",
	"unit",
	"viewX",
	"viewWidth",
	"direction",
	"positions",
	"session",
	"command",
}

-- Junk, in a few ways: bytes, what a remote carries otherwise, intents of nonsense, too large, and too many.
local function junk(self: Crowd, visitor: Visitor)
	local machine = visitor.machine :: place.Machine
	local intents = machine.link.remotes.Intents
	local how = self:part(9)
	if how == 0 then
		local bytes = buffer.create(1 + self:part(200))
		for i = 0, buffer.len(bytes) - 1 do
			buffer.writeu8(bytes, i, if i % 3 == 0 then self:part(8) else self:part(256))
		end
		intents:FireServer(bytes)
	elseif how == 1 then
		intents:FireServer(nonsense(self, 2), nonsense(self, 1))
	elseif how <= 4 then
		local intent: any = { type = TYPES[1 + self:part(#TYPES)] }
		for _ = 1, self:part(5) do
			intent[FIELDS[1 + self:part(#FIELDS)]] = nonsense(self, 3)
		end
		machine.link:send(intent)
	elseif how == 5 then
		intents:FireServer(buffer.create(200000))
	elseif how == 6 then
		-- As many as the server takes, and as many again.
		for _ = 1, 240 do
			machine.link:send({ type = "clientSnapshot", x = visitor.x, y = visitor.y, plans = plansOf(self, visitor) })
		end
	elseif how == 7 then
		for _ = 1, 30 do
			ask(self, visitor, "RodustryPrinted", text(self))
			ask(self, visitor, "RodustryFiles", nonsense(self, 1))
			ask(self, visitor, "RodustryKept", nonsense(self, 1))
		end
	else
		self.keeping:fire(machine.player, nonsense(self, 1))
	end
end

local function play(self: Crowd, visitor: Visitor)
	if (self.ticks + visitor.id) % SNAPSHOT == 0 then
		snapshot(self, visitor)
	end
	if self:part(60) == 0 then
		local function on(spot: { number }): any
			local x, y = corner(visitor)
			return { x = x + spot[1], y = y + spot[2] }
		end
		local intent = ACTS[1 + self:part(#ACTS)](self, visitor, on)
		if intent ~= nil then
			(visitor.machine :: place.Machine).link:send(intent)
		end
	end
	if visitor.troll and self:part(30) == 0 then
		junk(self, visitor)
	end
end

-- Goes over what a machine heard since the last tick.
local function hear(self: Crowd, visitor: Visitor)
	local machine = visitor.machine :: place.Machine
	for _, packet in machine.packets do
		local name = nameOf(packet)
		if EntityDeltas.is(packet) and machine.read(packet) == nil then
			self.unread += 1
		end
		if name == "WorldStream" then
			-- A client takes its time to load it.
			visitor.till = self.ticks + 30 + self:part(120)
			visitor.state = "loading"
		elseif name == "kick" then
			visitor.state = "out"
			visitor.till = self.ticks + 60 * (12 + self:part(20))
		elseif name == "setPosition" then
			local to = PacketCodec.read(packet, true)
			to:handled()
			visitor.x, visitor.y = to.x, to.y
		end
	end
	table.clear(machine.packets)
	machine.confirm()
	self.refused += #machine.events
	table.clear(machine.events)
end

-- The team of a visitor who is in the world.
local function teamOf(self: Crowd, visitor: Visitor): any
	for _, player in self.game.world:players() do
		if player.id == tostring(visitor.id) then
			for _, team in Team.all do
				if team.name == player.team then
					return team
				end
			end
		end
	end
	return nil
end

local function live(self: Crowd, visitor: Visitor)
	if visitor.machine ~= nil then
		hear(self, visitor)
		if self.ticks >= visitor.leaves then
			leave(self, visitor)
			return
		end
	end
	if visitor.state == "playing" then
		play(self, visitor)
	elseif visitor.till == 0 or self.ticks < visitor.till then
		return
	elseif visitor.state == "away" then
		come(self, visitor)
	elseif visitor.state == "loading" then
		(visitor.machine :: place.Machine).link:send({ type = "connectConfirm" })
		visitor.state = "playing"
		-- Theirs, or anyone's if they watch.
		local core = (teamOf(self, visitor) or Team.sharded):core()
		if core ~= nil then
			visitor.core = { core.tile.x, core.tile.y }
		end
		visitor.x, visitor.y = visitor.core[1] * 8, visitor.core[2] * 8
	else
		(visitor.machine :: place.Machine).link:enter({})
		visitor.state = "loading"
		visitor.till = 0
	end
end

--#endregion

local STORES = { "copper", "lead", "graphite", "silicon", "titanium", "metaglass" }
local KINDS = { "dagger", "flare", "nova", "mono", "poly", "horizon" }

-- What a longer game would have brought.
local function provide(self: Crowd)
	local cores = {}
	for _, data in Vars.state.teams:getActive() do
		if data.team == Team.sharded or data.players.size > 0 then
			for _, core in data.cores do
				table.insert(cores, core)
			end
		end
	end
	if #cores == 0 then
		return
	end
	for _, core in cores do
		for _, name in STORES do
			local item = Vars.content:item(name)
			core.items:set(item, core:getMaximumAccepted(item))
		end
	end
	local graphite = Vars.content:item("graphite")
	for _, build in Groups.build do
		if (build.block.name == "duo" or build.block.name == "hail") and build:acceptItem(build, graphite) then
			build:handleItem(build, graphite)
		end
	end
	local alive = {}
	for _, unit in self.army do
		if not unit.dead and unit:isAdded() then
			table.insert(alive, unit)
		end
	end
	self.army = alive
	if #alive < (self.options.army or 0) then
		local kind = Vars.content:unit(KINDS[1 + self:part(#KINDS)])
		local core = if #cores == 1 then cores[1] else cores[1 + self:part(#cores)]
		local x, y = core.x + self:part(160) - 80, core.y + self:part(160) - 80
		table.insert(self.army, kind:spawn(core.team, x, y))
	end
end

local function deliver(self: Crowd)
	local wire = self.wire
	self.wire = {}
	for _, one in wire do
		one.fire(one.remote, one.player, table.unpack(one.args))
	end
	table.clear(self.place.loose)
	table.clear(self.place.asked)
end

-- How many are in the world.
function Crowd.inside(self: Crowd): number
	return #self.game.world:players()
end

function Crowd.tick(self: Crowd)
	self.ticks += 1
	self.place.now += TICK
	local round = self.round
	-- Threads that wake are the server's: the filter's and the data store's answers, and its own loops.
	local began = os.clock()
	local sleeping = self.sleeping
	self.sleeping = {}
	for _, one in sleeping do
		if one.at <= self.place.now then
			self:resume(one.thread)
		else
			table.insert(self.sleeping, one)
		end
	end
	self.heartbeat:fire(TICK)
	self.took.server += os.clock() - began
	if self.round ~= round then
		self.army = {}
	end
	deliver(self)
	if self.ticks % 60 == 0 then
		for player, bytes in self.second do
			self.peak = math.max(self.peak, bytes)
			self.seconds += 1
			self.second[player] = 0
		end
		provide(self)
	end
	for _, visitor in self.visitors do
		live(self, visitor)
	end
end

function Crowd.endRound(self: Crowd)
	for _, data in Vars.state.teams:getActive():copy() do
		if data.team == Team.sharded or self.options.mode == "hexPvp" then
			for _, core in data.cores:copy() do
				core:kill()
			end
		end
	end
end

-- Everyone leaves, and the server closes. Then what the crowd took is put back.
function Crowd.close(self: Crowd)
	for _, visitor in self.visitors do
		if visitor.machine ~= nil then
			go(self, visitor)
		end
	end
	local closed = false
	self:spawn(function()
		self.closing()
		closed = true
	end)
	for _ = 1, 60 * 30 do
		if closed then
			break
		end
		self.place.now += TICK
		local sleeping = self.sleeping
		self.sleeping = {}
		for _, one in sleeping do
			if one.at <= self.place.now then
				self:resume(one.thread)
			else
				table.insert(self.sleeping, one)
			end
		end
	end
	self.closed = closed
	-- What was still on its way reaches nobody.
	table.clear(self.wire)
	self:drop()
end

-- Puts back what the crowd took, however far it came.
function Crowd.drop(self: Crowd)
	for i = #self.undo, 1, -1 do
		self.undo[i]()
	end
	Log.logger = self.logger
	local current = Host.current()
	if current ~= nil then
		current:leave()
	end
	for name, value in self.version do
		Version[name] = value
	end
end

return Crowd
