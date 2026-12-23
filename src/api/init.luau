--!strict
-- Rodustry: original file (GPL-3.0).
-- Rodustry's public API: the only module code outside this repository may require (docs/API.md). Rodustry-Official,
-- the private game, reaches the port through here and nowhere else. It grows slice by slice (docs/PLAN.md, M15).
--
-- An init.luau's "./" is its folder's parent (src/), so "./core/Upstream" is src/core/Upstream.luau, in Lune and in
-- Roblox alike. "@self/x" is src/api/x.

local Packs = require("@self/Packs")
local PacketCodec = require("./net/PacketCodec")
local SchematicText = require("@self/SchematicText")
local settle = require("@self/settle")
local Upstream = require("./core/Upstream")
local Vars: any = require("./core/Vars")
local World = require("@self/World")

export type World = World.World
export type WorldOptions = World.Options
export type WorldEvent = World.Event
export type WorldStatus = World.Status
export type LoadOptions = World.LoadOptions
export type MapInfo = World.MapInfo
export type JoinOptions = World.JoinOptions
export type Player = World.Player
export type Intent = World.Intent
export type PackInfo = Packs.Info
export type Pack = Packs.Loaded
export type Sprite = Packs.Sprite
export type Sent = World.Sent
export type Hex = World.Hex
export type RoundStatus = World.RoundStatus
export type Schematic = SchematicText.Text
export type SchematicBlock = SchematicText.Block
export type Plan = SchematicText.Plan

-- What a server's packet is, for the client's Net.handleClientReceived; nil if it is none.
local function readPacket(data: buffer): any
	return PacketCodec.read(data, true)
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
	createWorld = World.create,
	loadWorld = World.load,
	readMap = World.readMap,
	useFiles = World.useFiles,
	readPack = Packs.read,
	readPacket = readPacket,
	readSchematic = World.inGame(SchematicText.read),
	settleClasses = settleClasses,
	writeSchematic = World.inGame(SchematicText.write),
}

return table.freeze(Api)
