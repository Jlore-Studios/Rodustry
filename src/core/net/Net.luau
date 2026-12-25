--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/Net.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: canHost, and no packet ids or chunks of streams, which are transport.

-- The network module: whether this game is a server, a client or neither, who is sent what, and what becomes of what
-- arrives. How packets travel is its NetProvider's, which a host makes out of Roblox's remotes (docs/PLAN.md, M16).
--
-- A packet is one of Remote.luau's (a call), or an instance of a class of Packets. handleClient and handleServer take
-- that class, a call's name, or a stream's kind (Packets.WorldStream). Java's streams cut big packets into chunks: here a
-- host hands over the whole packet, so those, and the packet ids, are transport and not here.
--
-- send(object, reliable) and send(object, connections, reliable) are one method, as are NetProvider.sendAllServer's.
local Call = require("../gen/Call")
local Core = require("../arc/Core") :: any
local Events = require("../arc/Events")
local EventType = require("../game/EventType")
local Log = require("../arc/util/Log")
local ObjectMap = require("../arc/struct/ObjectMap")
local Packets = require("./Packets")
local Remote = require("../gen/Remote")
local Seq = require("../arc/struct/Seq")
local Strings = require("../arc/util/Strings")
local Throwable = require("../java/Throwable")

-- Packet's priorities.
local PRIORITY_LOW, PRIORITY_NORMAL, PRIORITY_HIGH = 0, 1, 2

local Vars: any
local function vars(): any
	Vars = Vars or (require :: any)("../Vars")
	return Vars
end

-- Networking implementation. A host's is a table whose metatable's __index is this one, and has the abstract methods.
local NetProvider: { [string]: any } = {}
NetProvider.__index = NetProvider

export type NetProvider = any

-- Whether hostServer can work here. (Rodustry's own: a player's computer can't be a server on Roblox.)
NetProvider.canHost = true

local function to(connections: any, except: any, object: any, reliable: boolean)
	for _, con in connections do
		if not rawequal(con, except) then
			con:send(object, reliable)
		end
	end
end

-- Sends a packet to all connected clients, or with (object, connections, reliable) to these.
function NetProvider.sendAllServer(self: NetProvider, object: any, a: any, b: boolean?)
	if b == nil then
		to(self:getConnections(), nil, object, a)
	else
		to(a, nil, object, b)
	end
end

-- Sends a packet to all connected clients, except the specified one.
function NetProvider.sendExceptServer(self: NetProvider, except: any, object: any, reliable: boolean)
	to(self:getConnections(), except, object, reliable)
end

-- connectClient(ip, port, success), sendClient(object, reliable), disconnectClient(), hostServer(port),
-- getConnections(), closeServer(), and what finds servers:
-- - discoverServers(callback, done) gives callback each server nearby, a Host, and runs done after, whether any servers
--   are found or not.
-- - pingHost(address, port, valid, failed) asks the server there what it says of itself, for valid to take, a Host. If an
--   error occurred, it calls failed with the exception.
-- They can answer before they return or later, but on the main thread: what they call changes the interface.
-- stylua: ignore
local ABSTRACT = {
	"connectClient", "sendClient", "disconnectClient", "hostServer", "getConnections", "closeServer", "discoverServers",
	"pingHost",
}
for _, name in ABSTRACT do
	NetProvider[name] = function()
		error(`NetProvider.{name} is abstract: a host's provider has it`, 2)
	end
end

-- Close all connections.
function NetProvider.dispose(self: NetProvider)
	self:disconnectClient()
	self:closeServer()
end

-- Sets a connection filter by IP address. If the filter returns false, the connection will be closed.
function NetProvider.setConnectFilter(_self: NetProvider, _connectFilter: ((string) -> boolean)?) end

function NetProvider.getConnectFilter(_self: NetProvider): ((string) -> boolean)?
	return nil
end

-- Where no host gave one: nobody can connect.
local nobody = setmetatable({
	getConnections = function(): { any }
		return {}
	end,
	closeServer = function() end,
	disconnectClient = function() end,
	sendClient = function() end,
	discoverServers = function(_self: any, _callback: any, done: () -> ())
		done()
	end,
	pingHost = function(_self: any, address: string, _port: number, _valid: any, failed: (any) -> ())
		failed(Throwable.new("java.net.UnknownHostException", address))
	end,
}, NetProvider)

local Net = {}
Net.__index = Net
Net.NetProvider = NetProvider

export type Net = typeof(setmetatable(
	{} :: {
		serverField: boolean,
		activeField: boolean,
		clientLoaded: boolean,
		packetQueue: Seq.Seq,
		clientListeners: ObjectMap.ObjectMap,
		serverListeners: ObjectMap.ObjectMap,
		provider: NetProvider,
	},
	Net
))

function Net.new(provider: NetProvider?): Net
	return setmetatable({
		serverField = false,
		activeField = false,
		clientLoaded = false,
		packetQueue = Seq.new(),
		clientListeners = ObjectMap.new(),
		serverListeners = ObjectMap.new(),
		provider = provider or nobody,
	}, Net)
end

local function kind(packet: any): any
	if Remote.is(packet) then
		return packet.call
	end
	local class = getmetatable(packet)
	return if class == Packets.Streamable then packet.kind else class
end

-- Whether only a client may be sent it.
local function toClient(packet: any): boolean
	local class = getmetatable(packet)
	return class == Packets.Streamable or class == Packets.StreamBegin
end

-- Packet.handled(): one that came as bytes (src/net/PacketCodec.luau) takes its arguments from them now.
local function handled(packet: any)
	if packet.handled ~= nil then
		packet:handled()
	end
end

local function priority(packet: any): number
	if Remote.is(packet) then
		return Remote.priority(packet)
	end
	local class = getmetatable(packet)
	return if class == Packets.Connect
			or class == Packets.Disconnect
			or class == Packets.ConnectPacket
			or class == Packets.Streamable
		then PRIORITY_HIGH
		else PRIORITY_NORMAL
end

local function netClient(): any
	return vars().netClient or error("Net: a client's host makes Vars.netClient", 3)
end

-- Java's ClosedChannelException, and the classes that extend it.
local CLOSED = {
	["java.nio.channels.ClosedChannelException"] = true,
	["java.nio.channels.AsynchronousCloseException"] = true,
	["java.nio.channels.ClosedByInterruptException"] = true,
}

-- Whether an exception is Java's IndexOutOfBoundsException, or one of the classes that extend it.
local OUT_OF_BOUNDS = {
	["java.lang.IndexOutOfBoundsException"] = true,
	["java.lang.ArrayIndexOutOfBoundsException"] = true,
	["java.lang.StringIndexOutOfBoundsException"] = true,
}

-- What a provider calls when a connection fails: shows the error on the application's next turn.
function Net.handleException(self: Net, e: Throwable.Throwable)
	local shown = e
	if e.className == "arc.net.ArcNetException" then
		shown = Throwable.new("java.io.IOException", "mismatch", e)
	elseif CLOSED[e.className] then
		shown = Throwable.new("java.io.IOException", "alreadyconnected", e)
	end
	Core.app:post(function()
		self:showError(shown)
	end)
end

-- Display a network error.
function Net.showError(self: Net, e: Throwable.Throwable)
	if not vars().headless then
		local ui, bundle = Vars.ui, Core.bundle
		local cause = e:getCause()
		local frame: any = e.stackTrace[1]
		local type_ = "class " .. string.lower(Strings.getFinalCause(e).className)
		local err = string.lower(Strings.getFinalMessage(e) or "")
		local isError = false

		local function has(text: string): boolean
			return string.find(err, text, 1, true) ~= nil
		end

		if
			e.className == "java.nio.BufferUnderflowException"
			or e.className == "java.nio.BufferOverflowException"
			or (cause ~= nil and cause.className == "java.io.EOFException")
		then
			err = bundle:get("error.io")
		elseif
			err == "mismatch"
			or e.className == "net.jpountz.lz4.LZ4Exception"
			or (
				OUT_OF_BOUNDS[e.className]
				and frame ~= nil
				and string.find(frame:getClassName(), "java.nio", 1, true) ~= nil
			)
		then
			err = bundle:get("error.mismatch")
		elseif
			has("port out of range")
			or has("invalid argument")
			or (has("invalid") and has("address"))
			or string.find(Strings.neatError(e), "address associated", 1, true) ~= nil
		then
			err = bundle:get("error.invalidaddress")
		elseif
			has("connection refused")
			or has("route to host")
			or string.find(type_, "unknownhost", 1, true) ~= nil
		then
			err = bundle:get("error.unreachable")
		elseif string.find(type_, "timeout", 1, true) ~= nil then
			err = bundle:get("error.timedout")
		elseif err == "alreadyconnected" or has("connection is closed") then
			err = bundle:get("error.alreadyconnected")
		elseif err ~= "" then
			err = bundle:get("error.any")
			isError = true
		end

		if isError then
			ui:showException("@error.any", e)
		else
			ui:showText("", bundle:format("connectfail", { err }))
		end
		ui.loadfrag:hide()

		if self:client() then
			netClient():disconnectQuietly()
		end
	end

	Log.errThrowable(e)
end

-- Sets the client loaded status, or whether it will receive normal packets from the server.
function Net.setClientLoaded(self: Net, loaded: boolean)
	self.clientLoaded = loaded

	if loaded then
		-- handle all packets that were skipped while loading
		local i = 0
		while i < self.packetQueue.size do
			self:handleClientReceived(self.packetQueue:get(i))
			i += 1
		end
	end
	-- clear inbound packet queue
	self.packetQueue:clear()
end

function Net.setClientConnected(self: Net)
	self.activeField = true
	self.serverField = false
end

-- Connect to an address.
function Net.connect(self: Net, ip: string, port: number, success: () -> ())
	local ok, thrown: any = pcall(function()
		if self.activeField then
			error(Throwable.new("java.io.IOException", "alreadyconnected"), 0)
		end
		Events.fire(EventType.ClientServerConnectEvent.new(ip, port))
		self.provider:connectClient(ip, port, success)
		self.activeField = true
		self.serverField = false
	end)
	if not ok then
		if type(thrown) == "table" and Throwable.isIOException(thrown) then
			self:showError(thrown)
		else
			error(thrown, 0)
		end
	end
end

function Net.canHost(self: Net): boolean
	return self.provider.canHost
end

-- Host a server at an address.
function Net.host(self: Net, port: number)
	self.provider:hostServer(port)
	self.activeField = true
	self.serverField = true
end

-- Closes the server.
function Net.closeServer(self: Net)
	for _, con in self:getConnections() do
		Call.kick(con, Packets.KickReason.serverClose)
	end

	self.provider:closeServer()
	self.serverField = false
	self.activeField = false
end

function Net.reset(self: Net)
	self:closeServer()
	netClient():disconnectNoReset()
end

function Net.disconnect(self: Net)
	if self.activeField and not self.serverField then
		Log.info("Disconnecting.")
	end
	self.provider:disconnectClient()
	self.serverField = false
	self.activeField = false
end

-- Starts discovering servers. cons gets each, a Host, and done runs once there are no more.
function Net.discoverServers(self: Net, cons: (any) -> (), done: () -> ())
	self.provider:discoverServers(cons, done)
end

-- Returns a list of all connections.
function Net.getConnections(self: Net): any
	return self.provider:getConnections()
end

-- Send an object to all connected clients, or to the server if this is a client. With (object, connections, reliable),
-- a server sends it to these clients.
function Net.send(self: Net, object: any, a: any, b: boolean?)
	if b ~= nil then
		self.provider:sendAllServer(object, a, b)
	elseif self.serverField then
		self.provider:sendAllServer(object, a)
	else
		self.provider:sendClient(object, a)
	end
end

-- Send an object to everyone EXCEPT a certain client. Server-side only.
function Net.sendExcept(self: Net, except: any, object: any, reliable: boolean)
	self.provider:sendExceptServer(except, object, reliable)
end

-- Registers a client listener for when an object is received.
function Net.handleClient(self: Net, type_: any, listener: (any) -> ())
	self.clientListeners:put(type_, listener)
end

-- Registers a server listener for when an object is received.
function Net.handleServer(self: Net, type_: any, listener: (any, any) -> ())
	self.serverListeners:put(type_, listener)
end

-- Call to handle a packet being received for the client.
function Net.handleClientReceived(self: Net, object: any)
	if Remote.is(object) and not Remote.allow(object, false) then
		return
	end

	handled(object)

	if getmetatable(object) == Packets.StreamBegin then
		-- whatever is loaded
		local listener = self.clientListeners:get(Packets.StreamBegin)
		if listener ~= nil then
			listener(object)
		end
		return
	elseif getmetatable(object) == Packets.Streamable then
		-- as each part of it does in Java
		netClient():resetTimeout()
	end

	local p = priority(object)

	if self.clientLoaded or p == PRIORITY_HIGH then
		local listener = self.clientListeners:get(kind(object))
		if listener ~= nil then
			listener(object)
		elseif Remote.is(object) then
			Remote.handleClient(object)
		end
	elseif p ~= PRIORITY_LOW then
		self.packetQueue:add(object)
	end
end

-- Call to handle a packet being received for the server.
function Net.handleServerReceived(self: Net, connection: any, object: any)
	if toClient(object) or (Remote.is(object) and not Remote.allow(object, true)) then
		return
	end

	if not connection.hasConnected and priority(object) ~= PRIORITY_HIGH then
		return
	end

	local ok, thrown: any = pcall(function()
		handled(object)

		-- handle object normally
		local listener = self.serverListeners:get(kind(object))
		if listener ~= nil then
			listener(connection, object)
		elseif Remote.is(object) then
			Remote.handleServer(object, connection)
		end
	end)
	if not ok then
		-- ignore invalid actions, and indirect ValidateException-s
		local e = thrown
		if type(e) == "table" and e.className ~= "mindustry.net.ValidateException" and e.getCause ~= nil then
			e = e:getCause()
		end
		if type(e) ~= "table" or e.className ~= "mindustry.net.ValidateException" then
			error(thrown, 0)
		end
		Log.debug("Validation failed for '@': @", { e.player, e:getMessage() })
	end
end

-- Sets a connection filter by IP address. If the filter returns false, the connection will be closed. Server only.
function Net.setConnectFilter(self: Net, filter: ((string) -> boolean)?)
	self.provider:setConnectFilter(filter)
end

function Net.getConnectFilter(self: Net): ((string) -> boolean)?
	return self.provider:getConnectFilter()
end

-- Pings a host. If an error occurred, failed() is called with the exception.
function Net.pingHost(self: Net, address: string, port: number, valid: (any) -> (), failed: (any) -> ())
	self.provider:pingHost(address, port, valid, failed)
end

-- Whether the net is active, e.g. whether this is a multiplayer game.
function Net.active(self: Net): boolean
	return self.activeField
end

-- Whether this is a server or not.
function Net.server(self: Net): boolean
	return self.serverField and self.activeField
end

-- Whether this is a client or not.
@native
function Net.client(self: Net): boolean
	return not self.serverField and self.activeField
end

function Net.dispose(self: Net)
	self.provider:dispose()
	self.serverField = false
	self.activeField = false
end

return Net
