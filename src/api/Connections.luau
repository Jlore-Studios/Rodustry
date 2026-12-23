--!strict
-- Rodustry: original file (GPL-3.0).
-- The host's end of a server's connections: a NetProvider whose clients are the players the host lets in, each an
-- upstream NetConnection. There is no transport here. What a client would send, the API hands to the server itself
-- (World.join, Intents), and what the server sends a client goes nowhere yet but for a kick, which says why.
local Core = require("../core/arc/Core")
local Net = require("../core/net/Net")
local NetConnection = require("../core/net/NetConnection")
local Packets = require("../core/net/Packets")
local Vars: any = require("../core/Vars")

local Connection: { [string]: any } = setmetatable({}, { __index = NetConnection }) :: any
Connection.__index = Connection

-- An upstream NetConnection, with the provider it belongs to, the team its player asked for, and why it was kicked.
export type Connection = any

function Connection.send(self: Connection, packet: any, _reliable: boolean)
	if packet.call == "kick" then
		self.refusal = if type(packet.reason) == "string" then packet.reason else packet.reason.name
	end
end

function Connection.sendStream(_self: Connection, _kind: any, _bytes: buffer) end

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
	}, Provider)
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
end

function Provider.disconnectClient(_self: Provider) end

return Connections
