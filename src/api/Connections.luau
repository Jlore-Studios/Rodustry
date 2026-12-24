--!strict
-- Rodustry: original file (GPL-3.0).
-- The host's end of a server's connections: a NetProvider whose clients are the players the host lets in, each an
-- upstream NetConnection. There is no transport here. What a client would send, the API hands to the server itself
-- (World.join, Intents). What the server sends a player whose client the host serves waits here as bytes until the host
-- takes it. For the others it goes nowhere, but for a kick, which says why.
local Core = require("../core/arc/Core")
local Net = require("../core/net/Net")
local NetConnection = require("../core/net/NetConnection")
local EntityDeltas = require("../net/EntityDeltas")
local PacketCodec = require("../net/PacketCodec")
local Packets = require("../core/net/Packets")
local Time = require("../core/arc/util/Time")
local Vars: any = require("../core/Vars")

local Connection: { [string]: any } = setmetatable({}, { __index = NetConnection }) :: any
Connection.__index = Connection

-- An upstream NetConnection, with the provider it belongs to, the team its player asked for, and why it was kicked.
export type Connection = any

-- A packet for a client, and whether it has to arrive, in order after the others that do.
export type Sent = { data: buffer, reliable: boolean }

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

function Connection.send(self: Connection, packet: any, reliable: boolean)
	if packet.call == "kick" then
		self.refusal = if type(packet.reason) == "string" then packet.reason else packet.reason.name
	end
	if self.sent == nil then
		return
	elseif self.deltas ~= nil and packet.call == "entitySnapshot" then
		for _, data in self.deltas:write(self.provider:source(packet)) do
			table.insert(self.sent, table.freeze({ data = data, reliable = reliable }))
		end
	elseif packet.call == "clientPlanSnapshotReceived" then
		if newPlans(self, packet) then
			table.insert(self.sent, table.freeze({ data = self.provider:encode(packet), reliable = true }))
		end
	else
		-- What this player asked for (Intents) is sent once, and nothing else would tell their client. So it arrives.
		local certain = reliable or packet.call == self.asked
		table.insert(self.sent, table.freeze({ data = self.provider:encode(packet), reliable = certain }))
	end
end

function Connection.sendStream(self: Connection, kind: any, bytes: buffer)
	if self.sent ~= nil then
		table.insert(self.sent, table.freeze({ data = PacketCodec.writeStream(kind, bytes), reliable = true }))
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
	local packet = Packets.Disconnect.new()
	packet.reason = reason
	Vars.net:handleServerReceived(self, packet)
	self.provider:remove(self)
end

local Provider: { [string]: any } = setmetatable({}, { __index = Net.NetProvider }) :: any
Provider.__index = Provider

export type Provider = any

local Connections = {}

function Connections.provider(): Provider
	return setmetatable({
		-- in the order they came; a new table whenever one goes, so that a loop over the old one is safe, as in Java
		connections = {} :: { Connection },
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
		apart = nil :: any,
		lastSource = nil :: EntityDeltas.Source?,
	}, Provider)
end

-- Listens to this server as it writes, which is the one time that anyone can tell where an entity's bytes end.
function Provider.watch(self: Provider, server: any)
	local writeState, writeEntity = server.writeStateSnapshot, server.writeEntity
	server.writeStateSnapshot = function(...: any)
		self.syncs += 1
		writeState(...)
	end
	server.writeEntity = function(other: any, entity: any, dataStream: any)
		local at = other.syncStream:size()
		if at == 0 then
			self.starts = {}
		end
		table.insert(self.starts, at)
		writeEntity(other, entity, dataStream)
	end
end

-- An entity snapshot that has just been written, taken apart: once for all who get it.
function Provider.source(self: Provider, packet: any): EntityDeltas.Source
	if not rawequal(self.apart, packet) then
		self.apart, self.lastSource = packet, EntityDeltas.source(self.syncs, packet.data, self.starts)
	end
	return self.lastSource :: any
end

function Provider.encode(self: Provider, packet: any): buffer
	if not rawequal(self.last, packet) then
		self.last, self.lastBytes = packet, PacketCodec.write(packet, true)
	end
	return self.lastBytes
end

-- From here on, what the server sends this connection is kept for the host. With deltas, its client says what came.
function Provider.serve(self: Provider, con: Connection, id: string, deltas: boolean?)
	con.sent = {}
	-- what this client was last told of each teammate's plans, by the player's id
	con.plans = {}
	con.deltas = if deltas then EntityDeltas.writer() else nil
	self.waiting[id] = con.sent
end

-- What the server has sent this player since the last call.
function Provider.take(self: Provider, id: string): { Sent }
	local sent = self.waiting[id]
	if sent == nil then
		return {}
	end
	local con = self:find(id)
	if con ~= nil and rawequal(con.sent, sent) then
		con.sent = {}
		self.waiting[id] = con.sent
	else
		self.waiting[id] = nil
	end
	return sent
end

function Provider.connect(self: Provider, address: string): Connection
	local con = setmetatable({ provider = self }, Connection)
	NetConnection.construct(con, address)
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
	self.waiting = {}
	self.last, self.lastBytes = nil, nil
end

function Provider.disconnectClient(_self: Provider) end

return Connections
