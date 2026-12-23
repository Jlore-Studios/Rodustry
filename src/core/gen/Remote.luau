--!strict
-- Rodustry: original file (GPL-3.0).
-- What upstream's annotation processor generates around every @Remote method: when a call runs the method, who is sent
-- it, and what becomes of it there. CallData says which method does what, read from upstream's generated Call.
--
-- A packet is a table: call, the method's name; overload, its packet's number when it isn't the name's first; and the
-- arguments under their Java names. An argument that is null isn't there, and a long is what the method's port takes
-- for one. How a packet travels is the connection's to say, and what reads one from a client checks its types, as
-- TypeIO does (docs/PLAN.md, M16).
local CallData = require("./CallData")
local Class = require("../java/Class")

local Remote = {}

type Overload = {
	class: string,
	names: { string }, -- the parameters' names
	kinds: { string }, -- their Java types
	packet: number,
	one: boolean?,
	runs: string?,
	lends: boolean?,
	sends: string,
	player: boolean?,
	reliable: boolean,
	priority: number,
	allows: string,
	forward: string?,
}
type Method = { name: string, overloads: { Overload } }
type Run = (...any) -> ...any

local methods: { [string]: Method } = {}
for name, overloads in CallData do
	local out: { Overload } = {}
	for i, data in overloads do
		local names, kinds = {}, {}
		for k, param in data.params do
			local kind, paramName = string.match(param, "^(%S+) (%S+)$")
			names[k], kinds[k] = paramName :: string, kind :: string
		end
		out[i] = {
			class = data.class,
			names = names,
			kinds = kinds,
			packet = data.packet,
			one = data.one,
			runs = data.runs,
			lends = data.lends,
			sends = data.sends,
			player = data.player,
			reliable = data.reliable,
			priority = data.priority,
			allows = data.allows,
			forward = data.forward,
		}
	end
	methods[name] = { name = name, overloads = out }
end

local Vars: any
local function vars(): any
	Vars = Vars or (require :: any)("../Vars")
	return Vars
end

local function isConnection(x: any): boolean
	return type(x) == "table" and x.sendStreamAsync ~= nil
end

-- The functions that port the methods, by name: Call's own, then each it finds in the module of the method's class.
Remote.runs = {} :: { [string]: Run }

local function runner(method: Method): Run
	local run = Remote.runs[method.name]
	if run == nil then
		local class = method.overloads[1].class
		local module = Class.moduleOf(class)
		run = if type(module) == "table" then module[method.name] else nil
		if run == nil then
			error(`Call: not yet ported ({string.match(class, "[^.]+$")}.{method.name})`, 0)
		end
		Remote.runs[method.name] = run
	end
	return run
end

-- Which overload Java's compiler would take. Two that take as many arguments differ in a String.
local function pick(method: Method, count: number, ...: any): Overload
	local toOne = isConnection((...))
	local best: Overload?, bestCount = nil, math.huge
	for _, overload in method.overloads do
		local skipped = if overload.one then 1 else 0
		local takes = #overload.names + skipped
		if (overload.one == true) == toOne and takes >= count and takes <= bestCount then
			local fits = true
			for i, kind in overload.kinds do
				local argument = (select(i + skipped, ...))
				if argument ~= nil and kind ~= "Object" and (kind == "String") ~= (type(argument) == "string") then
					fits = false
				end
			end
			if fits and (takes < bestCount or best == nil) then
				best, bestCount = overload, takes
			end
		end
	end
	return best or error(`Call.{method.name}: no overload takes these {count} arguments`, 3)
end

local function send(method: Method, overload: Overload, server: boolean, to: string, connection: any, ...: any)
	local packet: { [string]: any } = { call = method.name }
	if overload.packet > 1 then
		packet.overload = overload.packet
	end
	for i, name in overload.names do
		if i > 1 or server or not overload.player then
			packet[name] = (select(i, ...))
		end
	end
	if to == "one" then
		connection:send(packet, overload.reliable)
	elseif to == "except" then
		vars().net:sendExcept(connection, packet, overload.reliable)
	else
		vars().net:send(packet, overload.reliable)
	end
end

local function call(method: Method, overload: Overload, connection: any, ...: any)
	local net = vars().net
	local client = net:client()
	local runs = overload.runs
	if runs == "always" or (runs == "server" and not client) or (runs == "client" and not net:server()) then
		local run = runner(method)
		if overload.lends then
			run(Vars.player, ...)
		else
			run(...)
		end
	end
	if client then
		if overload.sends ~= "server" then
			send(method, overload, false, "all", nil, ...)
		end
	elseif overload.sends ~= "client" and net:server() then
		send(method, overload, true, if overload.one then "one" else "all", connection, ...)
	end
end

-- Makes Call's methods: what the table has under a method's name is the method itself, for one that isn't its class's
-- under that name. What it has besides stays.
function Remote.wrap(calls: { [string]: any }): { [string]: any }
	Remote.runs = {}
	for name, method in methods do
		Remote.runs[name] = calls[name]
		local only = if #method.overloads == 1 then method.overloads[1] else nil
		if only ~= nil and not only.one then
			calls[name] = function(...: any)
				call(method, only, nil, ...)
			end
		else
			calls[name] = function(...: any)
				local overload = only or pick(method, select("#", ...), ...)
				if overload.one then
					call(method, overload, ...)
				else
					call(method, overload, nil, ...)
				end
			end
		end
	end
	return calls
end

-- Whether a packet is one of these.
function Remote.is(packet: any): boolean
	return type(packet) == "table" and packet.call ~= nil
end

local function find(packet: any): (Method, Overload)
	local method = methods[packet.call]
	if method ~= nil then
		for _, overload in method.overloads do
			if overload.packet == (packet.overload or 1) then
				return method, overload
			end
		end
	end
	return error(`Unknown packet type: {packet.call} {packet.overload or ""}`, 0)
end

-- Packet.getPriority().
function Remote.priority(packet: any): number
	local _, overload = find(packet)
	return overload.priority
end

-- Packet.allow(server): whether a server, or a client, may be sent it.
function Remote.allow(packet: any, server: boolean): boolean
	local _, overload = find(packet)
	return overload.allows == "both" or overload.allows == (if server then "server" else "client")
end

local function fields(overload: Overload, packet: any): { any }
	local values = table.create(#overload.names)
	for i, name in overload.names do
		values[i] = packet[name]
	end
	return values
end

-- Packet.handleServer(con): the method runs for the player who sent the packet, whoever it says that was.
function Remote.handleServer(packet: any, con: any)
	local method, overload = find(packet)
	if con.player == nil or con.kicked then
		return
	end
	local player, count = con.player, #overload.names
	local values = fields(overload, packet)
	if overload.player then
		values[1] = player
		runner(method)(table.unpack(values, 1, count))
	else
		runner(method)(player, table.unpack(values, 1, count))
	end
	if overload.forward ~= nil then
		send(method, overload, vars().net:server(), overload.forward, con, table.unpack(values, 1, count))
	end
end

-- Packet.handleClient().
function Remote.handleClient(packet: any)
	local method, overload = find(packet)
	runner(method)(table.unpack(fields(overload, packet), 1, #overload.names))
end

return Remote
