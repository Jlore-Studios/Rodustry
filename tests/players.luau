--!strict
-- Rodustry: original file (GPL-3.0).
-- A server's side of its players for specs: connections that write down what they are sent, stand-ins with the parts of
-- Player that NetServer calls, and real players. A stand-in isn't among the entities a server syncs, so NetServer.spec
-- can say exactly which it sends.
local Administration = require("../src/core/net/Administration")
local Call = require("../src/core/gen/Call")
local CallData = require("../src/core/gen/CallData")
local Color = require("../src/core/arc/graphics/Color")
local Groups = require("../src/core/gen/Groups") :: any
local NetConnection = require("../src/core/net/NetConnection")
local RealPlayer = require("../src/core/entities/Player") :: any
local Seq = require("../src/core/arc/struct/Seq")
local Strings = require("../src/core/arc/util/Strings")
local Team = require("../src/core/game/Team")
local Time = require("../src/core/arc/util/Time") :: any
local Vars = require("../src/core/Vars") :: any

local players = {}

local Connection: { [string]: any } = setmetatable({}, { __index = NetConnection }) :: any
Connection.__index = Connection

-- A connection that adds what happens to it to `happened`: "<uuid> gets <Call> field=value ..." for a packet, its fields
-- in the order CallData gives, as tools/extract/VectorsNet.java writes one, "<uuid> gets a WorldStream" for
-- a stream, whose bytes are in its `streams`, and "<uuid> closes", which sets `closed`.
function players.connection(address: string, happened: { string }): any
	local self = setmetatable({ happened = happened }, Connection)
	NetConnection.construct(self, address)
	self.streams = {}
	return self
end

-- A value in a packet, as tools/extract/VectorsNet.java writes one: a constant, a content or a player by its name.
local function show(value: any): string
	if type(value) == "table" then
		if getmetatable(value) == Administration.TraceInfo then
			local parts = { value.ip, value.uuid, value.locale, tostring(value.modded), tostring(value.mobile) }
			table.insert(parts, `{value.timesJoined}, {value.timesKicked}`)
			table.insert(parts, table.concat(value.ips, " "))
			table.insert(parts, table.concat(value.names, " "))
			return `({table.concat(parts, ", ")})`
		end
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

function Connection.sendStream(self: any, kind: any, bytes: buffer)
	table.insert(self.happened, `{self.uuid} gets a {kind.name}`)
	table.insert(self.streams, bytes)
end

function Connection.close(self: any)
	table.insert(self.happened, `{self.uuid} closes`)
	self.closed = true
end

local Player = {}
Player.__index = Player

-- A stand-in for a Player, whose methods do what PlayerComp's do. The local player is Vars.player.
function players.player(id: number, name: string, con: any?): any
	return setmetatable({
		id = id,
		name = name,
		con = con,
		admin = false,
		added = false,
		team = Team.sharded,
		color = Color.new(),
		locale = "en",
		lastText = "",
		textFadeTime = 0,
		deathTimer = 0,
		lastPreviewPlanGroupServer = -1,
		previewPlans = Seq.new(),
	}, Player)
end

-- A real one, with its id given.
function players.real(id: number, name: string, con: any): any
	local player = RealPlayer.create()
	player.id, player.name, player.con = id, name, con
	return player
end

-- What NetServer makes of its Player: the next id it gives.
players.nextId = 0
players.Player = Player

function Player.create(): any
	local player = players.player(players.nextId, "frog")
	players.nextId += 1
	return player
end

function Player.toString(self: any): string
	return `Player#{self.id}`
end

function Player.add(self: any)
	if not self.added then
		self.added = true
		Groups.player:add(self)
	end
end

function Player.remove(self: any)
	if self.added then
		self.added = false
		Groups.player:remove(self)
	end
end

function Player.isAdded(self: any): boolean
	return self.added
end

function Player.update(self: any)
	self.updated = (self.updated or 0) + 1
	self.textFadeTime -= Time.delta / (60 * 5)
end

function Player.setTeam(self: any, team: any)
	self.team = team
end

function Player.write(self: any, write: any)
	write:i(self.id)
end

function Player.getPreviewPlans(self: any): any
	return self.previewPlans
end

function Player.coloredName(self: any): string
	return `[#{string.upper(self.color:toString())}]{self.name}`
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
