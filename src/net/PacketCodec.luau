--!strict
-- Rodustry: original file (GPL-3.0).
-- Packets as bytes and back: what upstream's generated packets do (mindustry.gen.StateSnapshotCallPacket and the other
-- 165), with CallData's parameters and TypeIO, and the packet ids of its Net. The bytes are upstream's own:
-- tests/net/PacketCodec.spec.luau holds them to Java's. What upstream's ArcNetProvider puts around them, a length and a
-- compression, is transport and isn't here.
--
-- A packet is its id, a byte, then:
-- - a call: its parameters in order, each as TypeIO writes its type. A call that either side may send has the player
--   first, but only when a server sends it.
-- - a stream (Packets.WorldStream): all its bytes. Java sends it in chunks after a StreamBegin; here a host's
--   transport takes the whole.
--
-- A call that was read has its bytes until Net handles it. handled() reads the arguments from them, as upstream's
-- packets do: one that waits for the client to load is read again after that, since its units and tiles are there only
-- then.
local ByteArrayInputStream = require("../core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../core/java/ByteArrayOutputStream")
local CallData = require("../core/gen/CallData")
local DataInputStream = require("../core/java/DataInputStream")
local DataOutputStream = require("../core/java/DataOutputStream")
local Long = require("../core/java/Long")
local Packets = require("../core/net/Packets")
local Reads = require("../core/arc/util/io/Reads")
local TypeIO: any = require("../core/io/TypeIO")
local Writes = require("../core/arc/util/io/Writes")

type Write = (write: any, value: any) -> ()
type Read = (read: any) -> any
type Kind = { write: Write, read: Read }
type Field = { name: string, kind: Kind }
type Call = {
	id: number,
	call: string,
	overload: number,
	fields: { Field },
	-- the first field is the player, and only a server writes it
	player: boolean,
	allows: string,
}

local PacketCodec = {}

-- Net's packets come before Call's.
local STREAMS: { [number]: any } = {
	[2] = Packets.WorldStream,
	[4] = Packets.AssetRequirementStream,
	[5] = Packets.AssetStream,
	[6] = Packets.TextureStream,
}
local FIRST_CALL = 7

local function primitive(method: string): Kind
	return {
		write = function(write, value)
			write[method](write, value)
		end,
		read = function(read)
			return read[method](read)
		end,
	}
end

local function typed(name: string): Kind
	return { write = TypeIO["write" .. name], read = TypeIO["read" .. name] }
end

-- A long is its two halves in an array, as CallData's packets have it, but for a date, which is a number.
local LONG: Kind = {
	write = function(write, value)
		write:l(value[1], value[2])
	end,
	read = function(read)
		return { read:l() }
	end,
}
local DATE: Kind = {
	write = function(write, value)
		write:l(Long.fromNumber(value))
	end,
	read = function(read)
		return Long.toNumber(read:l())
	end,
}

local KINDS: { [string]: Kind } = {
	boolean = primitive("bool"),
	byte = primitive("b"),
	double = primitive("d"),
	float = primitive("f"),
	int = primitive("i"),
	long = LONG,
	short = primitive("s"),
	["Administration.TraceInfo"] = typed("TraceInfo"),
	Block = typed("Block"),
	Building = typed("Building"),
	BulletType = typed("BulletType"),
	["byte[]"] = typed("Bytes"),
	Color = typed("Color"),
	Content = typed("Content"),
	Effect = typed("Effect"),
	["int[]"] = typed("Ints"),
	IntSeq = typed("IntSeq"),
	Item = typed("Item"),
	["ItemStack[]"] = typed("ItemStacks"),
	Itemsc = typed("Entity"),
	Liquid = typed("Liquid"),
	["LiquidStack[]"] = typed("LiquidStacks"),
	LMarkerControl = typed("MarkerControl"),
	MapObjectives = typed("Objectives"),
	["MapObjectives.ObjectiveMarker"] = typed("ObjectiveMarker"),
	MenuResult = typed("MenuResult"),
	Object = typed("Object"),
	["Packets.AdminAction"] = typed("Action"),
	["Packets.KickReason"] = typed("Kick"),
	Player = typed("Entity"),
	["Queue<BuildPlan>"] = typed("PlansQueueNet"),
	Rules = typed("Rules"),
	["short[]"] = typed("Shorts"),
	Sound = typed("Sound"),
	String = typed("String"),
	["String[][]"] = typed("StringArray"),
	Team = typed("Team"),
	Tile = typed("Tile"),
	["TypeIO.ClientBuildPlans"] = typed("ClientPlans"),
	["UiBuilder.NodeBuilder<?>"] = typed("UiBuilder"),
	Unit = typed("Unit"),
	UnitCommand = typed("Command"),
	UnitStance = typed("Stance"),
	UnitType = typed("UnitType"),
	["Units.UnitSyncContainer"] = typed("UnitContainer"),
	Vec2 = typed("Vec2"),
	Weather = typed("Weather"),
}

-- Call.registerPackets' order: by the method's name, and its packets in theirs. Two overloads that differ by a
-- connection alone share a packet.
local byId: { [number]: Call } = {}
local byName: { [string]: { Call } } = {}
do
	local names: { string } = {}
	for name in CallData do
		table.insert(names, name)
	end
	table.sort(names)
	local id = FIRST_CALL
	for _, name in names do
		local calls: { Call } = {}
		for _, data in CallData[name] do
			if calls[data.packet] ~= nil then
				continue
			end
			local fields: { Field } = {}
			for i, param in data.params do
				local type_, paramName = string.match(param, "^(%S+) (%S+)$")
				fields[i] = {
					name = paramName :: string,
					kind = if type_ == "long" and paramName == "time" then DATE else KINDS[type_ :: string],
				}
			end
			calls[data.packet] = {
				id = 0,
				call = name,
				overload = data.packet,
				fields = fields,
				player = data.player == true,
				allows = data.allows,
			}
		end
		for _, call in calls do
			call.id = id
			byId[id] = call
			id += 1
		end
		byName[name] = calls
	end
end

-- The names of the packets by id, from 0, as upstream's classes: "StateSnapshotCallPacket". For the spec.
function PacketCodec.names(): { string }
	local out = { "StreamBegin", "StreamChunk", "WorldStream", "ConnectPacket" }
	table.move({ "AssetRequirementStream", "AssetStream", "TextureStream" }, 1, 3, 5, out)
	for id = FIRST_CALL, #byId do
		local call = byId[id]
		local name = string.upper(string.sub(call.call, 1, 1)) .. string.sub(call.call, 2)
		out[id + 1] = `{name}CallPacket{if call.overload > 1 then tostring(call.overload) else ""}`
	end
	return out
end

-- A call that was read. Until handled(), only which call it is.
local Read = {}
Read.__index = Read

-- Packet.handled(): takes the arguments from the bytes.
function Read.handled(self: any)
	local call = byName[self.call][self.overload]
	local read = Reads.new(DataInputStream.new(ByteArrayInputStream.new(self.data, 1, buffer.len(self.data) - 1)))
	for i, field in call.fields do
		if i > 1 or not call.player or self.fromServer then
			self[field.name] = field.kind.read(read)
		end
	end
end

-- The bytes of a call, as `server` or a client sends it.
function PacketCodec.write(packet: any, server: boolean): buffer
	local calls = byName[packet.call]
	local call = if calls == nil then nil else calls[packet.overload or 1]
	if call == nil then
		error(`PacketCodec: no packet is {packet.call} {packet.overload or ""}`, 2)
	end
	local out = ByteArrayOutputStream.new()
	local stream = DataOutputStream.new(out)
	stream:writeByte(call.id)
	local write = Writes.new(stream)
	for i, field in call.fields do
		if i > 1 or not call.player or server then
			field.kind.write(write, packet[field.name])
		end
	end
	return out:toByteArray()
end

-- The bytes of a stream of one of Packets' kinds.
function PacketCodec.writeStream(kind: any, bytes: buffer): buffer
	for id, stream in STREAMS do
		if rawequal(stream, kind) then
			local out = buffer.create(1 + buffer.len(bytes))
			buffer.writeu8(out, 0, id)
			buffer.copy(out, 1, bytes)
			return out
		end
	end
	return error(`PacketCodec: no packet is the stream {kind.name}`, 2)
end

-- The packet that `data` is, for Net.handleClientReceived if a server sent it (fromServer), or handleServerReceived.
-- nil if it is none that the receiver may be sent. Its arguments aren't read yet, so handling it can still fail.
function PacketCodec.read(data: buffer, fromServer: boolean): any
	if buffer.len(data) == 0 then
		return nil
	end
	local id = buffer.readu8(data, 0)
	if STREAMS[id] ~= nil then
		if not fromServer then
			return nil
		end
		local bytes = buffer.create(buffer.len(data) - 1)
		buffer.copy(bytes, 0, data, 1)
		return Packets.Streamable.new(STREAMS[id], bytes)
	end
	local call = byId[id]
	if call == nil or (call.allows ~= "both" and call.allows ~= (if fromServer then "client" else "server")) then
		return nil
	end
	return setmetatable({ call = call.call, overload = call.overload, data = data, fromServer = fromServer }, Read)
end

return PacketCodec
