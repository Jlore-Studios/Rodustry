--!strict
-- Rodustry: original file (GPL-3.0).
-- Every remote call against what upstream's annotation processor generated for it (net-calls.json): when it runs its
-- method and with what, who sends which packet to whom, and what a server and a client do with that packet.
local assert = require("../../assert")
local fs = require("@lune/fs")
local HudFragment = require("../../../src/core/ui/fragments/HudFragment") :: any
local json = require("../../../tools/json")
local keep = require("../../keep")
local lib = require("../../../tools/calls/lib")
local Net = require("../../../src/core/net/Net")
local NetConnection = require("../../../src/core/net/NetConnection")
local Remote = require("../../../src/core/gen/Remote")
local Vars = require("../../../src/core/Vars") :: any

local rows = json.decode(fs.readFile(lib.SOURCE))

-- What happens is written down as text: "run a b", "all name(field=a) true".
local happened: { string } = {}

local function show(packet: any): string
	local parts = {}
	for key, value in packet do
		if key ~= "call" then
			table.insert(parts, `{key}={tostring(value)}`)
		end
	end
	table.sort(parts)
	return `{packet.call}({table.concat(parts, " ")})`
end

local Connection: { [string]: any } = setmetatable({}, { __index = NetConnection }) :: any
Connection.__index = Connection

function Connection.send(self: any, packet: any, reliable: boolean)
	table.insert(happened, `{self.name} {show(packet)} {reliable}`)
end

local function connection(name: string): any
	return setmetatable({ name = name }, Connection)
end

local provider: any = setmetatable({}, Net.NetProvider)

function provider.sendAllServer(_: any, packet: any, reliable: boolean)
	table.insert(happened, `all {show(packet)} {reliable}`)
end

function provider.sendExceptServer(_: any, except: any, packet: any, reliable: boolean)
	table.insert(happened, `all but {except.name} {show(packet)} {reliable}`)
end

function provider.sendClient(_: any, packet: any, reliable: boolean)
	table.insert(happened, `server {show(packet)} {reliable}`)
end

-- Call's methods, each only writing down its arguments.
local calls: { [string]: any } = {}

local function launch()
	Vars.net = Net.new(provider)
	Vars.player = "me"
	for _, row in rows do
		calls[row[1]] = function(...: any)
			local out = {}
			for i = 1, select("#", ...) do
				out[i] = tostring((select(i, ...)))
			end
			table.insert(happened, `run {table.concat(out, " ")}`)
		end
	end
	Remote.wrap(calls)
end

local function set(where: string)
	Vars.net.activeField = where ~= "offline"
	Vars.net.serverField = where == "server"
end

local SAMPLE = { ["String"] = "text", ["boolean"] = true, ["Object"] = "anything" } :: { [string]: any }

-- A row's arguments, each telling where it goes, the connection apart.
local function arguments(row: any, con: any): ({ any }, { [string]: any })
	local values, byName = {}, {}
	for i, param in row[2] do
		local value = if param[1] == "NetConnection" then con else SAMPLE[param[1]] or i
		values[i], byName[param[2]] = value, value
	end
	return values, byName
end

-- What the generated packet holds, as its table.
local function packetOf(row: any, byName: any, server: boolean): any
	local packet: any = { call = row[1], overload = tonumber(string.match(row[7], "CallPacket(%d+)$")) }
	for _, field in row[8] do
		local name, conditional = string.match(field, "^(%w+)(%??)$")
		if server or conditional == "" then
			packet[name :: string] = byName[name :: string]
		end
	end
	return packet
end

local function list(names: any, byName: any): string
	local out = {}
	for i, name in names do
		out[i] = tostring(byName[(string.gsub(name, "?", ""))])
	end
	return `run {table.concat(out, " ")}`
end

local tests: { [string]: () -> () } = {}

tests["CallData is what tools/calls writes"] = function()
	assert.truthy(
		fs.readFile(lib.TARGET) == lib.module(fs.readFile(lib.SOURCE)),
		"stale: run lune run tools/calls generate"
	)
end

tests["a call runs its method and sends its packet where Java's does"] = function()
	launch()
	local con = connection("con")
	for _, row in rows do
		for _, where in { "offline", "server", "client" } do
			set(where)
			table.clear(happened)
			local values, byName = arguments(row, con)
			calls[row[1]](table.unpack(values, 1, #row[2]))
			local expected = {}
			local runs, sends = row[4], row[6]
			if runs == "always" or (runs and (where == "offline" or where == runs)) then
				byName.player = byName.player or "me"
				table.insert(expected, list(row[5], byName))
			end
			if where ~= "offline" and (sends == "both" or sends == where) then
				local to = if row[9] == "one" then "con" elseif where == "server" then "all" else "server"
				table.insert(expected, `{to} {show(packetOf(row, byName, where == "server"))} {row[10]}`)
			end
			assert.equal(table.concat(happened, "\n"), table.concat(expected, "\n"), `{row[1]} {where} {row[7]}`)
		end
	end
end

tests["a packet runs its method where Java's does, for the player who sent it, and is sent on"] = function()
	launch()
	for _, row in rows do
		local con = connection("con")
		local _, byName = arguments(row, con)
		local packet = packetOf(row, byName, false)
		local both = row[12] == "both"
		assert.equal(Remote.priority(packet), row[11], row[1])
		assert.equal(Remote.allow(packet, true), both or row[12] == "server", row[1])
		assert.equal(Remote.allow(packet, false), both or row[12] == "client", row[1])
		if Remote.allow(packet, true) then
			set("server")
			table.clear(happened)
			Remote.handleServer(packet, con)
			assert.equal(#happened, 0, "a connection without a player")
			con.player, con.kicked = "them", true
			Remote.handleServer(packet, con)
			assert.equal(#happened, 0, "a kicked connection")
			con.kicked = false
			-- Whoever the packet says it is from.
			packet.player = if row[8][1] == "player?" then "someone else" else nil
			Remote.handleServer(packet, con)
			byName.player = "them"
			local names = if row[8][1] == "player?" then row[8] else { "player", table.unpack(row[8]) }
			local expected = { list(names, byName) }
			if row[13] then
				local to = if row[13] == "except" then "all but con" else "all"
				table.insert(expected, `{to} {show(packetOf(row, byName, true))} {row[10]}`)
			end
			assert.equal(table.concat(happened, "\n"), table.concat(expected, "\n"), `{row[1]} on a server`)
		end
		if Remote.allow(packet, false) then
			set("client")
			table.clear(happened)
			_, byName = arguments(row, con)
			Remote.handleClient(packetOf(row, byName, true))
			assert.equal(table.concat(happened, "\n"), list(row[8], byName), `{row[1]} on a client`)
		end
	end
end

tests["an overload is told by its arguments, and arguments may be left out"] = function()
	launch()
	set("server")
	local con = connection("con")
	local function sent(name: string, ...: any): string
		table.clear(happened)
		calls[name](...)
		return happened[#happened]
	end
	assert.equal(sent("sendMessage", "hi"), "all sendMessage(message=hi) true")
	assert.equal(sent("sendMessage", "hi", "raw", nil), "all sendMessage(message=hi overload=2 unformatted=raw) true")
	assert.equal(sent("sendMessage", con, "hi"), "con sendMessage(message=hi overload=2) true")
	assert.equal(sent("kick", con, "why"), "con kick(reason=why) true")
	assert.equal(sent("kick", con, 5), "con kick(overload=2 reason=5) true")
	assert.errors(function()
		calls.sendMessage("a", "b", 3, 4, 5)
	end, "no overload takes these 5 arguments")
end

tests["a call whose method isn't ported says so, and a packet nobody knows errors"] = function()
	launch()
	local bare = Remote.wrap({})
	set("offline")
	bare.announce("nothing runs offline")
	-- every method is ported: one goes missing for this
	local run, found = HudFragment.setPlayerTeamEditor, Remote.runs.setPlayerTeamEditor
	HudFragment.setPlayerTeamEditor, Remote.runs.setPlayerTeamEditor = nil, nil
	local ok, e = pcall(assert.errors, function()
		bare.setPlayerTeamEditor("me", "a team")
	end, "not yet ported (HudFragment.setPlayerTeamEditor)")
	HudFragment.setPlayerTeamEditor, Remote.runs.setPlayerTeamEditor = run, found
	if not ok then
		error(e, 0)
	end
	assert.errors(function()
		Remote.priority({ call = "nothing" })
	end, "Unknown packet type: nothing")
	assert.errors(function()
		Remote.allow({ call = "kick", overload = 3 }, true)
	end, "Unknown packet type: kick 3")
end

return keep({ Vars, Remote }, tests)
