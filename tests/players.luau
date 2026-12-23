--!strict
-- Rodustry: original file (GPL-3.0).
-- A server's side of its players for specs, until Player is ported (the entities lane's PlayerComp): connections that
-- write down what they are sent, and stand-ins with the parts of Player that net/ calls.
local Call = require("../src/core/gen/Call")
local CallData = require("../src/core/gen/CallData")
local NetConnection = require("../src/core/net/NetConnection")
local Strings = require("../src/core/arc/util/Strings")
local Vars = require("../src/core/Vars") :: any

local players = {}

local Connection: { [string]: any } = setmetatable({}, { __index = NetConnection }) :: any
Connection.__index = Connection

-- A connection that adds what happens to it to `happened`: "<uuid> gets <Call> field=value ..." for a packet, its fields
-- in the order of `fields`, as tools/extract/VectorsNet.java writes one, and "<uuid> closes".
function players.connection(address: string, happened: { string }): any
	local self = setmetatable({ happened = happened }, Connection)
	NetConnection.construct(self, address)
	return self
end

-- A value in a packet, as tools/extract/VectorsNet.java writes one: a constant, a content or a player by its name.
local function show(value: any): string
	if type(value) == "table" then
		return if value.name ~= nil then value.name elseif value.toString ~= nil then value:toString() else "{}"
	end
	return tostring(value)
end

-- "SendMessage message=...": a packet's fields in Java's order.
function players.packet(packet: any): string
	local text = string.upper(string.sub(packet.call, 1, 1)) .. string.sub(packet.call, 2)
	local known = if packet.overload ~= nil then 2 else 1
	for _, overload in CallData[packet.call] do
		if overload.packet == (packet.overload or 1) then
			for _, param in overload.params do
				local field = string.match(param, "%S+$") :: string
				if packet[field] ~= nil then
					known += 1
					text ..= ` {field}={show(packet[field])}`
				end
			end
			break
		end
	end
	local count = 0
	for _ in packet do
		count += 1
	end
	assert(count == known, `{text}: a field its overload doesn't have`)
	return text
end

function Connection.send(self: any, packet: any, reliable: boolean)
	table.insert(self.happened, `{self.uuid} {if reliable then "gets" else "may get"} {players.packet(packet)}`)
end

function Connection.close(self: any)
	table.insert(self.happened, `{self.uuid} closes`)
end

local Player = {}
Player.__index = Player

-- A stand-in for a Player, whose methods do what PlayerComp's do. The local player is Vars.player.
function players.player(id: number, name: string, con: any?): any
	return setmetatable({ id = id, name = name, con = con, admin = false }, Player)
end

function Player.isLocal(self: any): boolean
	return rawequal(self, Vars.player)
end

function Player.uuid(self: any): string
	return if self.con == nil then "[LOCAL]" else self.con.uuid
end

function Player.usid(self: any): string
	return if self.con == nil then "[LOCAL]" else self.con.usid
end

function Player.plainName(self: any): string
	return Strings.stripColors(self.name)
end

function Player.kick(self: any, reason: any, duration: number?)
	self.con:kick(reason, duration)
end

function Player.sendMessage(self: any, text: string, from: any?, unformatted: string?)
	if not self:isLocal() then
		Call.sendMessage(self.con, text, unformatted, from)
	end
end

function Player.getInfo(self: any): any
	assert(not self:isLocal(), "Local players cannot be traced and do not have info.")
	return Vars.netServer.admins:getInfo(self:uuid())
end

return players
