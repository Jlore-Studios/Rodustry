--!strict
-- Rodustry: original file (GPL-3.0).
-- Net's states, who it sends to, and which packets it handles, queues and drops, by Net.java.
local assert = require("../../assert")
local keep = require("../../keep")
local players = require("../../players")
local Core = require("../../../src/core/arc/Core") :: any
local Events = require("../../../src/core/arc/Events")
local EventType = require("../../../src/core/game/EventType")
local Log = require("../../../src/core/arc/util/Log") :: any
local Net = require("../../../src/core/net/Net")
local Packets = require("../../../src/core/net/Packets")
local Remote = require("../../../src/core/gen/Remote")
local Throwable = require("../../../src/core/java/Throwable")
local ValidateException = require("../../../src/core/net/ValidateException")
local Vars = require("../../../src/core/Vars") :: any

local happened: { string } = {}
local connections: { any } = {}

local provider: any = setmetatable({}, Net.NetProvider)

function provider.getConnections(): { any }
	return connections
end

function provider.sendClient(_: any, packet: any, reliable: boolean)
	table.insert(happened, `to the server: {players.packet(packet)} {reliable}`)
end

function provider.connectClient(_: any, ip: string, port: number, success: () -> ())
	if ip == "" then
		error(Throwable.new("java.net.ConnectException", "Connection refused"), 0)
	elseif ip == "bad" then
		error(Throwable.new("java.lang.IllegalArgumentException", "port out of range"), 0)
	end
	table.insert(happened, `connect {ip} {port}`)
	success()
end

function provider.hostServer(_: any, port: number)
	if port == 1 then
		error(Throwable.new("java.net.BindException", "in use"), 0)
	end
	table.insert(happened, `host {port}`)
end

function provider.closeServer()
	table.insert(happened, "close")
end

function provider.disconnectClient()
	table.insert(happened, "disconnect")
end

-- A net with two clients, a and b, whose calls' methods only write down that they ran.
local function launch(): Net.Net
	table.clear(happened)
	table.clear(connections)
	for _, name in { "a", "b" } do
		local con = players.connection("1.1.1.1", happened)
		con.uuid = name
		table.insert(connections, con)
	end
	local net = Net.new(provider)
	Vars.net, Vars.headless = net, true
	Log.level, Log.useColors = Log.LogLevel.debug, false
	Log.logger = function(_: any, text: string)
		table.insert(happened, text)
	end
	Remote.runs = {}
	for _, name in { "sendChatMessage", "connectConfirm", "setPosition", "stateSnapshot", "kick" } do
		Remote.runs[name] = function(...: any)
			local first = ...
			table.insert(happened, `{name} {first}`)
		end
	end
	return net
end

local function took(): string
	local text = table.concat(happened, "\n")
	table.clear(happened)
	return text
end

local function states(net: Net.Net): { boolean }
	return { net:active(), net:server(), net:client() }
end

local tests: { [string]: () -> () } = {}

tests["a server is hosted and closed"] = function()
	local net = launch()
	assert.equal(states(net), { false, false, false })
	assert.errors(function()
		net:host(1)
	end, "in use")
	assert.equal(states(net), { false, false, false }, "a port that is taken")
	net:host(6567)
	assert.equal(states(net), { true, true, false })
	net:closeServer()
	assert.equal(states(net), { false, false, false })
	assert.equal(took(), "host 6567\na gets Kick reason=serverClose\nb gets Kick reason=serverClose\nclose")
end

tests["a client connects and disconnects"] = function()
	local net = launch()
	local drop = Events.collect(function()
		Events.on(EventType.ClientServerConnectEvent, function(e)
			table.insert(happened, `event {e.ip} {e.port}`)
		end)
	end)
	net:connect("host", 6567, function()
		table.insert(happened, "success")
	end)
	assert.equal(states(net), { true, false, true })
	assert.equal(took(), "event host 6567\nconnect host 6567\nsuccess")
	net:connect("host", 6567, function() end)
	assert.truthy(string.find(took(), "alreadyconnected"))
	net:disconnect()
	drop()
	assert.equal(took(), "Disconnecting.\ndisconnect")
	assert.equal(states(net), { false, false, false })
	net:connect("", 1, function() end)
	assert.truthy(string.find(took(), "Connection refused"))
	assert.equal(states(net), { false, false, false })
	-- Java's connect catches an IOException, and no other.
	assert.errors(function()
		net:connect("bad", 1, function() end)
	end, "port out of range")
	assert.equal(took(), "")
	assert.equal(states(net), { false, false, false })
	net:setClientConnected()
	assert.equal(states(net), { true, false, true })
	net:dispose()
	assert.equal(took(), "disconnect\nclose")
	assert.equal(states(net), { false, false, false })
end

tests["a provider's exception is shown on the application's next turn, some as an IOException"] = function()
	local net = launch()
	local posted: { () -> () } = {}
	Core.app = {
		post = function(_: any, run: () -> ())
			table.insert(posted, run)
		end,
	}
	local shown: { any } = {}
	net.showError = function(_: any, e: any)
		table.insert(shown, e)
	end :: any
	local cases = {
		{ "arc.net.ArcNetException", "java.io.IOException: mismatch" },
		{ "java.nio.channels.ClosedChannelException", "java.io.IOException: alreadyconnected" },
		{ "java.nio.channels.ClosedByInterruptException", "java.io.IOException: alreadyconnected" },
		{ "java.net.SocketTimeoutException", "java.net.SocketTimeoutException: why" },
		{ "java.lang.IllegalStateException", "java.lang.IllegalStateException: why" },
	}
	for i, case in cases do
		local e = Throwable.new(case[1], "why")
		net:handleException(e)
		assert.equal(#shown, i - 1, "nothing is shown yet")
		posted[i]()
		assert.equal(shown[i]:toString(), case[2])
		assert.truthy(shown[i] == e or shown[i]:getCause() == e, "the exception, or its cause")
	end
end

tests["a server sends to all, to some or to all but one, and a client to the server"] = function()
	local net = launch()
	local packet = { call = "connectConfirm" }
	net:host(1000)
	took()
	net:send(packet, true)
	assert.equal(took(), "a gets ConnectConfirm\nb gets ConnectConfirm")
	net:send(packet, { connections[2] }, false)
	assert.equal(took(), "b may get ConnectConfirm")
	net:sendExcept(connections[1], packet, true)
	assert.equal(took(), "b gets ConnectConfirm")
	net:disconnect()
	net:setClientConnected()
	took()
	net:send(packet, false)
	assert.equal(took(), "to the server: ConnectConfirm false")
end

tests["a client handles, queues or drops what comes before its world is loaded"] = function()
	local net = launch()
	net:setClientConnected()
	net:handleClientReceived({ call = "setPosition", x = 1, y = 2 })
	net:handleClientReceived({ call = "stateSnapshot", waveTime = 3 })
	net:handleClientReceived({ call = "connectConfirm" })
	assert.equal(took(), "")
	net:handleClientReceived({ call = "kick", overload = 2, reason = "now" })
	assert.equal(took(), "kick now", "high priority")
	net:handleClientReceived({ call = "setPosition", x = 5, y = 2 })
	net:setClientLoaded(true)
	assert.equal(took(), "setPosition 1\nsetPosition 5", "the normal ones, in order")
	net:handleClientReceived({ call = "stateSnapshot", waveTime = 3 })
	assert.equal(took(), "stateSnapshot 3")
	net:setClientLoaded(false)
	net:handleClientReceived({ call = "setPosition", x = 6, y = 2 })
	net:setClientLoaded(false)
	net:setClientLoaded(true)
	assert.equal(took(), "", "a queue cleared")
	net:handleClient("setPosition", function(packet)
		table.insert(happened, `listener {packet.x}`)
	end)
	net:handleClientReceived({ call = "setPosition", x = 7, y = 2 })
	assert.equal(took(), "listener 7")
end

tests["a server handles what a client may send, once it has connected"] = function()
	local net = launch()
	net:host(1000)
	took()
	local con = connections[1]
	con.player = "Ann"
	net:handleServerReceived(con, { call = "sendChatMessage", message = "hi" })
	assert.equal(took(), "", "not connected yet")
	net:handleServerReceived(con, { call = "connectConfirm" })
	assert.equal(took(), "connectConfirm Ann", "high priority")
	con.hasConnected = true
	net:handleServerReceived(con, { call = "sendChatMessage", message = "hi" })
	assert.equal(took(), "sendChatMessage Ann")
	net:handleServerReceived(con, { call = "kick", reason = "you" })
	assert.equal(took(), "", "a server's own packet")

	local joined: any
	con.hasConnected = false
	net:handleServer(Packets.ConnectPacket, function(from, packet)
		joined = { from, packet }
	end)
	local packet = Packets.ConnectPacket.new()
	net:handleServerReceived(con, packet)
	assert.truthy(joined[1] == con and joined[2] == packet)
	net:handleServerReceived(con, Packets.Disconnect.new())
end

tests["servers are looked for through the provider, and without one there are none"] = function()
	local net = launch()
	local got: { any } = {}
	local function cons(host: any)
		table.insert(got, host)
	end
	local function done()
		table.insert(got, "done")
	end
	local searched = Net.new(setmetatable({
		discoverServers = function(_self: any, callback: any, after: () -> ())
			callback("near")
			after()
		end,
		pingHost = function(_self: any, address: string, port: number, valid: any, failed: any)
			valid(`{address} {port}`)
			failed("late")
		end,
	}, { __index = (net :: any).provider }) :: any)
	searched:discoverServers(cons, done)
	searched:pingHost("a.b", 7000, cons, cons)
	assert.equal(got, { "near", "done", "a.b 7000", "late" })

	table.clear(got)
	local nobody = Net.new(nil)
	nobody:discoverServers(cons, done)
	assert.equal(got, { "done" })
	nobody:pingHost("a.b", 7000, cons, function(thrown: any)
		table.insert(got, thrown:toString())
	end)
	assert.equal(got[2], "java.net.UnknownHostException: a.b")
end

tests["an invalid action is only logged, and another error isn't caught"] = function()
	local net = launch()
	net:host(1000)
	took()
	local con = connections[1]
	con.player, con.hasConnected = "Ann", true
	local thrown: any
	Remote.runs.sendChatMessage = function()
		error(thrown, 0)
	end
	local function receive()
		net:handleServerReceived(con, { call = "sendChatMessage", message = "hi" })
	end
	thrown = ValidateException.new("Ann", "too far")
	receive()
	assert.equal(took(), "Validation failed for 'Ann': too far")
	thrown = Throwable.new("java.lang.RuntimeException", "outer", ValidateException.new("Bob", "inner"))
	receive()
	assert.equal(took(), "Validation failed for 'Bob': inner")
	thrown = Throwable.new("java.lang.RuntimeException", "outer", Throwable.new("java.lang.Exception", "inner"))
	assert.errors(receive, "outer")
	thrown = "a bug"
	assert.errors(receive, "a bug")
end

tests["without a host's provider nobody can connect"] = function()
	local net = Net.new()
	assert.errors(function()
		net:host(1)
	end, "NetProvider.hostServer is abstract")
	for _ in net:getConnections() do
		error("a connection")
	end
	net:closeServer()
	assert.equal(net:getConnectFilter(), nil)
end

return keep({ Vars, Log, Remote, Core }, tests)
