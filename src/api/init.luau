--!strict
-- Rodustry: original file (GPL-3.0).
-- Rodustry's public API: the only module code outside this repository may require (docs/API.md). Rodustry-Official,
-- the private game, reaches the port through here and nowhere else. It grows slice by slice (docs/PLAN.md, M15).
--
-- An init.luau's "./" is its folder's parent (src/), so "./core/Upstream" is src/core/Upstream.luau, in Lune and in
-- Roblox alike. "@self/x" is src/api/x.

local Packs = require("@self/Packs")
local EntityDeltas = require("./net/EntityDeltas")
local PacketCodec = require("./net/PacketCodec")
local Packets = require("./core/net/Packets")
local SchematicText = require("@self/SchematicText")
local settle = require("@self/settle")
local Threads = require("./core/arc/util/Threads")
local Upstream = require("./core/Upstream")
local Vars: any = require("./core/Vars")
local World = require("@self/World")
local WorldPack = require("./net/WorldPack")

export type World = World.World
export type WorldOptions = World.Options
export type WorldEvent = World.Event
export type WorldStatus = World.Status
export type CampaignOptions = World.CampaignOptions
export type CampaignStatus = World.CampaignStatus
export type CampaignRules = World.CampaignRules
export type SectorStatus = World.SectorStatus
export type LoadOptions = World.LoadOptions
export type MapInfo = World.MapInfo
export type JoinOptions = World.JoinOptions
export type Player = World.Player
export type Watches = World.Watches
export type Watcher = World.Watcher
export type Intent = World.Intent
export type PackInfo = Packs.Info
export type Pack = Packs.Loaded
export type Sprite = Packs.Sprite
export type Sent = World.Sent
export type Look = World.Look
export type Target = World.Target
export type Hex = World.Hex
export type RoundStatus = World.RoundStatus
export type Schematic = SchematicText.Text
export type SchematicBlock = SchematicText.Block
export type Plan = SchematicText.Plan

-- What a server's packet is, for the client's Net.handleClientReceived; nil if it is none.
local function readPacket(data: buffer): any
	return PacketCodec.read(data, true)
end

-- Reads what a server sends one client, deltas too. It remembers what came, so a client has one for each time it joins.
export type PacketReader = {
	-- Which names of content this client has, for the option `names` of World.join: nil before it has any content.
	names: string?,
	-- As readPacket, but nil too for a snapshot that came too late to be of use. With `fresh`, one that is read after a newer one
	-- has only the units that the newer hasn't.
	read: (self: PacketReader, data: buffer, fresh: boolean?) -> any,
	-- The intent that tells the server what has come since the last call, or nil if there is nothing to tell.
	received: (self: PacketReader) -> { type: "packetsReceived", ranges: { number } }?,
}

local function packetReader(): PacketReader
	local entities = EntityDeltas.reader()
	local names = if Vars.content ~= nil then WorldPack.names() else nil
	return table.freeze({
		names = if names ~= nil then WorldPack.id(names) else nil,
		read = function(_self: PacketReader, data: buffer, fresh: boolean?): any
			if WorldPack.is(data) then
				return Packets.Streamable.new(Packets.WorldStream, WorldPack.unpack(data, names), buffer.len(data))
			elseif not EntityDeltas.is(data) then
				return PacketCodec.read(data, true)
			end
			local bytes, amount, spacing = entities:read(data, fresh)
			if bytes == nil then
				return nil
			elseif buffer.readu8(data, 0) == EntityDeltas.STATE then
				return PacketCodec.read(bytes, true)
			end
			local call = if buffer.readu8(data, 0) == EntityDeltas.BLOCKS then "blockSnapshot" else "entitySnapshot"
			return { call = call, amount = amount, data = bytes, spacing = spacing }
		end,
		received = function(_self: PacketReader): any
			local ranges = entities:received()
			return if #ranges == 0 then nil else { type = "packetsReceived", ranges = ranges }
		end,
	})
end

-- Makes the calls of blocks and buildings faster, for good: a server calls this once, after its first createWorld.
local function settleClasses()
	if Vars.content == nil then
		error("settleClasses: there is no world yet, and so no content", 2)
	end
	settle.content(Vars.content)
end

local Api = {
	upstream = Upstream,
	banBlocks = World.banBlocks,
	createWorld = World.create,
	loadWorld = World.load,
	mapSuits = World.mapSuits,
	readMap = World.readMap,
	useFiles = World.useFiles,
	packetReader = packetReader,
	readPack = Packs.read,
	readPacket = readPacket,
	readSchematic = World.inGame(SchematicText.read),
	setRest = Threads.setRest,
	settleClasses = settleClasses,
	writeSchematic = World.inGame(SchematicText.write),
}

return table.freeze(Api)
