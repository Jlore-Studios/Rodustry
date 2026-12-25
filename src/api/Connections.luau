--!strict
-- Rodustry: original file (GPL-3.0).
-- The host's end of a server's connections: a NetProvider whose clients are the players the host lets in, each an
-- upstream NetConnection. There is no transport here. What a client would send, the API hands to the server itself
-- (World.join, Intents). What the server sends a player whose client the host serves waits here as bytes until the host
-- takes it. For the others it goes nowhere, but for a kick, which says why.
local Administration = require("../core/net/Administration") :: any
local BlockFlag = require("../core/world/meta/BlockFlag") :: any
local ByteArrayOutputStream = require("../core/java/ByteArrayOutputStream") :: any
local Core = require("../core/arc/Core")
local DataOutputStream = require("../core/java/DataOutputStream") :: any
local EntityIO = require("../core/entities/EntityIO")
local EntityProcess: any = require("../core/entities/EntityProcess")
local Net = require("../core/net/Net")
local NetConnection = require("../core/net/NetConnection")
local EntityDeltas = require("../net/EntityDeltas")
local NetworkIO = require("../core/net/NetworkIO") :: any
local PacketCodec = require("../net/PacketCodec")
local Packets = require("../core/net/Packets")
local Point2 = require("../core/arc/math/geom/Point2") :: any
local Seq = require("../core/arc/struct/Seq")
local Time = require("../core/arc/util/Time")
local Vars: any = require("../core/Vars")
local WorldPack = require("../net/WorldPack")
local Writes: any = require("../core/arc/util/io/Writes")
local Zlib = require("../core/java/Zlib")

local Connection: { [string]: any } = setmetatable({}, { __index = NetConnection }) :: any
Connection.__index = Connection

-- An upstream NetConnection, with the provider it belongs to, the team its player asked for, and why it was kicked.
export type Connection = any

-- A packet for a client, and whether it has to arrive, in order after the others that do.
export type Sent = { data: buffer, reliable: boolean }

-- One in a player's list whose bytes are still to be made (sendWorld). It and what comes after it wait until they are.
type Late = { data: buffer?, reliable: boolean, late: boolean }

-- How long until a client is told again of a teammate's plans that haven't changed, in milliseconds. It may not have known
-- the teammate the first time.
local REPEAT_PLANS = 5000

-- Whether this client has yet to hear of these plans. Upstream's server sends everyone's to each of their team twice a
-- second, whatever they are: a packet may be lost there. In a full place that is 60 a second to each player, for plans that
-- change now and then. So here one goes as a packet that arrives, once the plans are others.
local function newPlans(self: Connection, packet: any): boolean
	local player, group = packet.player, packet.groupId
	local told = self.plans[player.id]
	if told ~= nil and told.group == group then
		-- the rest of what is being told
		return true
	elseif player.receivingNewPlanGroup then
		-- They are on their way, and these are the old ones.
		return false
	end
	local from, now = player.lastPreviewPlanGroup, Time.millis()
	if from == (if told ~= nil then told.from else -1) then
		if packet.plans == nil or now - (if told ~= nil then told.at else now) < REPEAT_PLANS then
			return false
		end
	end
	self.plans[player.id] = { from = from, group = group, at = now }
	return true
end

-- What takes a unit away without its id: a client that is told of the unit by a snapshot afterwards would have it for good. Upstream's
-- hears of both as they happen. Here what may be lost goes out after the rest of its update, and an update can be several ticks.
local GONE: { [string]: boolean } =
	{ unitEnteredPayload = true, pickedUnitPayload = true, unitDespawn = true, unitSafeDeath = true }

-- The snapshots of entities that wait to go out don't: the next one has what is there by then.
local function dropSnapshots(self: Connection)
	if next(self.snapshots) == nil then
		return
	end
	local sent, left = self.sent, 0
	for i = 1, #sent do
		local one = sent[i]
		if not self.snapshots[one] then
			left += 1
			sent[left] = one
		end
	end
	for i = #sent, left + 1, -1 do
		sent[i] = nil
	end
	table.clear(self.snapshots)
end

function Connection.send(self: Connection, packet: any, reliable: boolean)
	if packet.call == "kick" then
		self.refusal = if type(packet.reason) == "string" then packet.reason else packet.reason.name
	end
	if self.sent == nil then
		return
	elseif packet.call == "pingLocation" and self.watching ~= nil and packet.player.team ~= self.player.team then
		-- It goes to everyone, and a client shows its own team's.
		return
	elseif self.deltas ~= nil and packet.call == "entitySnapshot" then
		self.provider:entities(self, packet)
	elseif self.deltas ~= nil and packet.call == "stateSnapshot" then
		self:sendChanges(self.provider:state(packet))
	elseif self.deltas ~= nil and self.provider.whole then
		-- All of the blocks at once: theirs come bit by bit (writeBlocks).
		return
	elseif packet.call == "setRules" and self.watching ~= nil and self.watching.open then
		self.provider:unveiled(function()
			table.insert(self.sent, table.freeze({ data = PacketCodec.write(packet, true), reliable = true }))
		end)
	elseif packet.call == "clientPlanSnapshotReceived" then
		if newPlans(self, packet) then
			table.insert(self.sent, table.freeze({ data = self.provider:encode(packet), reliable = true }))
		end
	else
		-- What this player asked for (Intents) is sent once, and nothing else would tell their client. So it arrives. So does that a unit
		-- came: what may be lost goes out after the rest, and one that is gone again in the same update would come once it went, for good.
		local certain = reliable or packet.call == self.asked or packet.call == "unitSpawn"
		if GONE[packet.call] then
			dropSnapshots(self)
		end
		local one = table.freeze({ data = self.provider:encode(packet), reliable = certain })
		if packet.call == "entitySnapshot" then
			self.snapshots[one] = true
		end
		table.insert(self.sent, one)
	end
end

-- What has changed of a snapshot for this client, which may be lost.
function Connection.sendChanges(self: Connection, source: EntityDeltas.Source)
	local player: any = self.player
	local unit = if player ~= nil and not player:dead() then player.unit else nil
	for _, data in self.deltas:write(source, self :: any, if unit ~= nil then unit.id else nil) do
		local one = table.freeze({ data = data, reliable = false })
		if source.kind == EntityDeltas.PACKET then
			self.snapshots[one] = true
		end
		table.insert(self.sent, one)
	end
end

function Connection.sendStream(self: Connection, kind: any, bytes: buffer)
	if self.sent ~= nil then
		table.insert(self.sent, table.freeze({ data = PacketCodec.writeStream(kind, bytes), reliable = true }))
	end
end

-- What NetworkIO.writeWorld writes of the player it is for: their id, and what they are. It comes just before the content's names.
local function writePlayer(player: any): buffer
	local out = ByteArrayOutputStream.new()
	local stream = DataOutputStream.new(out)
	stream:writeInt(player.id)
	player:write(Writes.new(stream))
	return out:toByteArray()
end

-- The world as NetworkIO.writeWorld writes it for a player, and its marks. Where many are sent one world (Provider.together), it is
-- written for the first of them, and the others get it with themselves in the first one's place. The third is what they share, or nil:
-- one who watches without fog may share a world with others who do, and not with the players, who have fog.
local function worldFor(self: Connection): (buffer, { number }, any)
	local provider = self.provider
	-- With fog, the units are those that the player's team sees.
	local sharing = provider.sharing and not Vars.state.rules.fog
	local first: any = if sharing then provider.shared else nil
	if first == nil then
		local out = ByteArrayOutputStream.new()
		local marks: { number } = {}
		NetworkIO.writeWorld(self.player, out, function()
			table.insert(marks, out:size())
		end)
		local raw = out:toByteArray()
		if sharing then
			first = { raw = raw, marks = marks, from = marks[1] - buffer.len(writePlayer(self.player)) }
			provider.shared = first
		end
		return raw, marks, first
	end
	local own = writePlayer(self.player)
	local from, to = first.from, first.marks[1]
	local more = from + buffer.len(own) - to
	local raw = buffer.create(buffer.len(first.raw) + more)
	buffer.copy(raw, 0, first.raw, 0, from)
	buffer.copy(raw, from, own)
	buffer.copy(raw, to + more, first.raw, to)
	local marks = {}
	for i, mark in first.marks do
		marks[i] = mark + more
	end
	return raw, marks, first
end

-- sendWorld for a host that packs it by and by (World.packLater). What the world is was written in this tick, so the game may go on. The
-- packet has its place among the others now, and those after it wait for it (Provider.take).
local function packLater(self: Connection, raw: buffer, marks: { number }, later: (run: () -> ()) -> ())
	local provider = self.provider
	-- As they are now: another world can have other content.
	local sizes: { [number]: number } = {}
	for _, block in Vars.content:blocks() do
		sizes[block.id] = block.size
	end
	local one: Late = { data = nil, reliable = true, late = true }
	table.insert(self.sent, one)
	self.late = true
	later(function()
		if not provider:has(self) then
			return
		end
		local ok, packed: any = (pcall :: any)(WorldPack.pack, raw, marks, function(id: number): number
			return sizes[id]
		end, self.names, provider.grids)
		-- Nobody waits for ever because of a fault: they get it as upstream sends it.
		one.data = if ok and packed ~= nil
			then packed
			else PacketCodec.writeStream(Packets.WorldStream, Zlib.deflate(raw))
		if not ok then
			error(packed, 0)
		end
	end)
end

-- The world for a client with deltas, in fewer bytes than upstream's stream of it, which its reader makes of them again.
function Connection.sendWorld(self: Connection)
	local raw, marks, common = worldFor(self)
	local later = self.provider.later
	if later ~= nil and common == nil and self.sent ~= nil then
		packLater(self, raw, marks, later)
		return
	end
	local packed = WorldPack.pack(raw, marks, function(id: number): number
		return Vars.content:block(id).size
	end, self.names, self.provider.grids, common)
	if packed == nil then
		self:sendStream(Packets.WorldStream, Zlib.deflate(raw))
	elseif self.sent ~= nil then
		table.insert(self.sent, table.freeze({ data = packed, reliable = true }))
	end
end

function Connection.isConnected(self: Connection): boolean
	return self.provider:has(self)
end

-- Upstream's provider hears of a closed connection from its socket and posts it for the next frame, so a player who is
-- kicked while the players are gone over is still among them until then.
function Connection.close(self: Connection)
	if self.player == nil then
		self.provider:remove(self)
		return
	end
	(Core :: any).app:post(function()
		self:disconnect(self.refusal or "closed")
	end)
end

-- The client is gone, and its player with it.
function Connection.disconnect(self: Connection, reason: string)
	if not self.provider:has(self) then
		return
	end
	self.refusal = self.refusal or reason
	if self.watching ~= nil then
		-- The server never had them.
		self.hasDisconnected = true
		self.provider:remove(self)
		self.watching.left()
		return
	end
	local packet = Packets.Disconnect.new()
	packet.reason = reason
	Vars.net:handleServerReceived(self, packet)
	self.provider:remove(self)
end

-- Over how many milliseconds the server's synced buildings go out to clients with deltas: what upstream has between two
-- block snapshots (NetServer's blockSyncTime).
local ROUND = 6000
local NAN = 0 / 0

local Provider: { [string]: any } = setmetatable({}, { __index = Net.NetProvider }) :: any
Provider.__index = Provider

export type Provider = any

local Connections = {}

-- Whether whoever this is has loaded the world they are in now: a player, or one who watches.
function Connections.isIn(con: Connection): boolean
	return con.player ~= nil and (con.player:isAdded() or (con.watching ~= nil and con.watching.loaded))
end

function Connections.provider(): Provider
	return setmetatable({
		-- in the order they came; a new table whenever one goes, so that a loop over the old one is safe, as in Java
		connections = {} :: { Connection },
		-- how many there have been
		came = 0,
		-- how many packets were sent to all
		sent = 0,
		-- what waits for each player with a client, by their id, also once they are out
		waiting = {} :: { [string]: { Sent } },
		-- the last packet that was sent, and its bytes: one goes to many
		last = nil :: any,
		lastBytes = nil :: buffer?,
		-- how many times the server has written its snapshots
		syncs = 0,
		-- where in the entity snapshot being written each entity begins, and the last that was written, taken apart
		starts = {} :: { number },
		places = {} :: { number },
		apart = nil :: any,
		lastSource = nil :: EntityDeltas.Source?,
		-- while the server writes the packets of one snapshot, and who has got any of them
		gathering = false,
		to = {} :: { Connection },
		-- the last state snapshot, and the same of it
		lastState = nil :: any,
		stateSource = nil :: EntityDeltas.Source?,
		-- the positions of the buildings that have yet to be written in this round, from the last to the first, and when it ends
		blocks = {} :: { number },
		roundEnds = 0,
		-- while the server writes all of its buildings at once, for those without deltas
		whole = false,
		-- the grids of the world that was sent last (WorldPack.pack)
		grids = {} :: WorldPack.Kept,
		-- what runs the packing of a world by and by (World.packLater), or nil: then it is packed as it is sent
		later = nil :: ((run: () -> ()) -> ())?,
		-- whether everyone is being sent one world (together), and that world, once the first of them has been
		sharing = false,
		shared = nil :: { raw: buffer, marks: { number }, from: number, map: any }?,
		-- the connections of those who watch and have loaded their world (Watchers)
		watchers = {} :: { Connection },
	}, Provider)
end

-- Listens to this server as it writes, which is the one time that anyone can tell where an entity's bytes end.
function Provider.watch(self: Provider, server: any)
	local writeState, writeEntity, writeAll = server.writeStateSnapshot, server.writeEntity, server.writeBlockSnapshots
	-- Where there is fog, those who watch get the entities that the team they watch does.
	local writeTeam = server.writeEntitySnapshotsTeam
	server.writeEntitySnapshotsTeam = function(other: any, team: any, players: any)
		for _, con in self.watchers do
			if not con.watching.open and con.player.team == team then
				players:add(con.player)
			end
		end
		writeTeam(other, team, players)
	end
	server.writeStateSnapshot = function(other: any)
		self.syncs += 1
		writeState(other)
		self:writeBlocks(other)
		if #self.watchers > 0 and Vars.state.rules.fog then
			self:writeWatched(other)
		end
	end
	server.writeBlockSnapshots = function(other: any)
		self:beginBlocks()
		for _, con in self.connections do
			if con.sent ~= nil and con.deltas == nil then
				self.whole = true
				writeAll(other)
				self.whole = false
				break
			end
		end
	end
	for _, name in { "writeEntitySnapshotsAll", "writeEntitySnapshotsTeam", "writeCustomEntitySnapshot" } do
		local write = server[name]
		server[name] = function(...: any)
			self:gather(write, ...)
		end
	end
	server.writeEntity = function(other: any, entity: any, dataStream: any)
		local at = other.syncStream:size()
		if at == 0 then
			self.starts, self.places = {}, {}
		end
		table.insert(self.starts, at)
		local places, count = self.places, #self.starts * 3
		if EntityProcess.is(entity, "UnitComp") then
			-- What a unit uncovers on its way stays so, and each client of its team works it out by itself: it needs the whole way.
			local rules = Vars.state.rules
			local uncovers = rules.fog and rules.staticFog and entity.type.fogRadius > 0 and not entity.team:isOnlyAI()
			places[count - 2], places[count - 1] = entity.x, entity.y
			places[count] = if uncovers then math.huge else entity.type.maxRange
		else
			places[count - 2], places[count - 1], places[count] = NAN, NAN, NAN
		end
		writeEntity(other, entity, dataStream)
	end
end

-- Has the buildings that upstream sends in one tick, every six seconds, go out with the snapshots of the next six: in a large base
-- they are some 200 KB, which no client gets at once, and take the server many ticks' time. What is left of the last round
-- goes first.
function Provider.beginBlocks(self: Provider)
	if #self.blocks > 0 then
		return
	end
	local blocks = self.blocks
	for _, team in Vars.state.teams.present do
		for _, build in Vars.indexer:getFlagged(team.team, BlockFlag.synced) do
			table.insert(blocks, build:pos())
		end
	end
	-- By rows, so that the steps from one to the next are short.
	table.sort(blocks, function(a, b)
		local ya, yb = Point2.y(a), Point2.y(b)
		return if ya ~= yb then ya > yb else a > b
	end)
	self.roundEnds = Time.millis() + ROUND
end

-- Writes as many of the buildings as are due, once for all who get them.
function Provider.writeBlocks(self: Provider, server: any)
	local blocks = self.blocks
	if #blocks == 0 then
		return
	end
	local to: { Connection } = {}
	for _, con in self.connections do
		if con.deltas ~= nil and con.hasConnected then
			table.insert(to, con)
		end
	end
	local times = (self.roundEnds - Time.millis()) // Administration.Config.snapshotInterval:num()
	local stream, starts = server.syncStream, {}
	stream:reset()
	for _ = 1, math.ceil(#blocks / math.max(1, times)) do
		local pos = table.remove(blocks) :: number
		local build = if #to > 0 then Vars.world:build(pos) else nil
		if build ~= nil and build:pos() == pos then
			table.insert(starts, stream:size())
			server.dataStream:writeInt(pos)
			server.dataStream:writeShort(build.block.id)
			build:writeSync(server.dataStreamWrites)
		end
	end
	if #starts > 0 then
		local source = EntityDeltas.blocks(self.syncs, stream:toByteArray(), starts)
		for _, con in to do
			con:sendChanges(source)
		end
	end
	stream:reset()
end

local function isIn(player: any): boolean
	return player.con ~= nil and player.con.hasConnected
end

-- Writes the entities for those who watch a team that upstream's server writes none for, since nobody plays in it, and for those who
-- see everything.
function Provider.writeWatched(self: Provider, server: any)
	local all, teams = Seq.new(), {}
	for _, con in self.watchers do
		local team = con.player.team
		if con.watching.open then
			all:add(con.player)
		elseif table.find(teams, team) == nil and not team:data().players:containsBoolf(isIn) then
			table.insert(teams, team)
		end
	end
	for _, team in teams do
		server:writeEntitySnapshotsTeam(team, Seq.new())
	end
	if not all:isEmpty() then
		self:unveiled(function()
			-- To no team is anything hidden now, and this one has no watcher who would be added.
			server:writeEntitySnapshotsTeam(nil, all)
		end)
	end
end

-- Runs what writes for somebody who sees everything: as if the game had no fog.
function Provider.unveiled(_self: Provider, write: () -> ())
	local rules = Vars.state.rules
	local fog = rules.fog
	rules.fog = false
	local ok, err = (pcall :: any)(write)
	rules.fog = fog
	if not ok then
		error(err, 0)
	end
end

-- Runs what makes another world and sends it to everyone who is here. The world stands still from the first of them to the last, so
-- it is written once: a round of 16 began with 16 times the same.
function Provider.together(self: Provider, run: () -> ())
	self.sharing, self.shared = true, nil
	local ok, err = (pcall :: any)(run)
	self.sharing, self.shared = false, nil
	if not ok then
		error(err, 0)
	end
end

function Provider.state(self: Provider, packet: any): EntityDeltas.Source
	if not rawequal(self.lastState, packet) then
		self.lastState, self.stateSource = packet, EntityDeltas.state(self.syncs, PacketCodec.write(packet, true))
	end
	return self.stateSource :: any
end

-- Whether each client that is served has deltas.
function Provider.allDeltas(self: Provider): boolean
	for _, con in self.connections do
		if con.sent ~= nil and con.deltas == nil then
			return false
		end
	end
	return true
end

-- An entity snapshot that has just been written, for one who has deltas: taken apart once for all who get it. Upstream's packets of
-- one snapshot, of 800 bytes each, make one source, which goes out when the last of them has been written (gather).
function Provider.entities(self: Provider, con: Connection, packet: any)
	local fresh = not rawequal(self.apart, packet)
	self.apart = packet
	if not self.gathering then
		if fresh then
			self.lastSource = EntityDeltas.source(self.syncs, packet.data, self.starts, self.places)
		end
		con:sendChanges(self.lastSource)
		return
	end
	if self.lastSource == nil then
		self.lastSource = EntityDeltas.source(self.syncs, packet.data, self.starts, self.places)
	elseif fresh then
		EntityDeltas.add(self.lastSource, packet.data, self.starts, self.places)
	end
	if table.find(self.to, con) == nil then
		table.insert(self.to, con)
	end
end

-- Runs write, in which the server writes one snapshot of entities for the same players.
function Provider.gather(self: Provider, write: (...any) -> (), ...: any)
	self.gathering, self.lastSource, self.to = true, nil, {}
	-- Only for those who have deltas are rounded numbers any shorter. The others get upstream's bytes.
	EntityIO.short = self:allDeltas()
	write(...)
	EntityIO.short = false
	self.gathering = false
	for _, con in self.to do
		con:sendChanges(self.lastSource)
	end
	self.to = {}
end

function Provider.encode(self: Provider, packet: any): buffer
	if not rawequal(self.last, packet) then
		self.last, self.lastBytes = packet, PacketCodec.write(packet, true)
	end
	return self.lastBytes
end

-- From here on, what the server sends this connection is kept for the host. With deltas, its client says what came. names is which
-- names of content it has (WorldPack.id).
function Provider.serve(self: Provider, con: Connection, id: string, deltas: boolean?, names: string?)
	con.sent = {}
	-- Which of those are snapshots of entities.
	con.snapshots = {}
	-- Whether any of those may be a Late.
	con.late = false
	-- what this client was last told of each teammate's plans, by the player's id
	con.plans = {}
	con.deltas = if deltas then EntityDeltas.writer() else nil
	con.names = names
	self.waiting[id] = con.sent
end

-- take() for one who may have a Late: what is before the first that isn't ready. The rest stays.
local function takeReady(self: Provider, con: Connection, id: string): { Sent }
	local ready: { Sent }, left: { any }, snapshots = {}, {}, {}
	for _, one: any in con.sent do
		if #left > 0 or (one.late and one.data == nil) then
			table.insert(left, one)
			snapshots[one] = con.snapshots[one]
		else
			table.insert(ready, if one.late then table.freeze({ data = one.data, reliable = true }) else one)
		end
	end
	con.sent, con.snapshots, con.late = left, snapshots, #left > 0
	self.waiting[id] = left
	return ready
end

-- What the server has sent this player since the last call.
function Provider.take(self: Provider, id: string): { Sent }
	local sent = self.waiting[id]
	if sent == nil then
		return {}
	end
	local con = self:find(id)
	if con ~= nil and rawequal(con.sent, sent) then
		if con.late then
			return takeReady(self, con, id)
		end
		con.sent, con.snapshots = {}, {}
		self.waiting[id] = con.sent
	else
		self.waiting[id] = nil
		-- A world that isn't packed yet is for nobody now. What came after it, such as why they were kicked, still is.
		for i = #sent, 1, -1 do
			if (sent[i] :: any).late then
				local data = sent[i].data
				if data == nil then
					table.remove(sent, i)
				else
					sent[i] = table.freeze({ data = data, reliable = true })
				end
			end
		end
	end
	return sent
end

function Provider.connect(self: Provider, address: string): Connection
	local con = setmetatable({ provider = self }, Connection)
	NetConnection.construct(con, address)
	self.came += 1
	con.number = self.came
	table.insert(self.connections, con)
	return con
end

function Provider.has(self: Provider, con: Connection): boolean
	for _, other in self.connections do
		if rawequal(other, con) then
			return true
		end
	end
	return false
end

function Provider.remove(self: Provider, con: Connection)
	local left = {}
	for _, other in self.connections do
		if not rawequal(other, con) then
			table.insert(left, other)
		end
	end
	self.connections = left
end

-- The connection of the player whom the host calls `id`, or nil.
function Provider.find(self: Provider, id: string): Connection?
	for _, con in self.connections do
		if con.uuid == id and con.player ~= nil then
			return con
		end
	end
	return nil
end

-- The players who joined as the campaign's owners, those who are in.
function Provider.owners(self: Provider): { any }
	local out = {}
	for _, con in self.connections do
		if con.owner and con.player ~= nil and con.player:isAdded() then
			table.insert(out, con.player)
		end
	end
	return out
end

function Provider.sendAllServer(self: Provider, ...: any)
	self.sent += 1
	Net.NetProvider.sendAllServer(self, ...)
end

function Provider.hostServer(_self: Provider, _port: number) end

function Provider.getConnections(self: Provider): { Connection }
	return self.connections
end

function Provider.closeServer(self: Provider)
	self.connections = {}
	self.watchers = {}
	self.waiting = {}
	self.last, self.lastBytes = nil, nil
	self.blocks = {}
	-- The next world may be another host's.
	self.later = nil
end

function Provider.disconnectClient(_self: Provider) end

return Connections
