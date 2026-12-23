--!strict
-- Rodustry: original file (GPL-3.0).
-- Rodustry's public API: the only module code outside this repository may require (docs/API.md). Rodustry-Official,
-- the private game, reaches the port through here and nowhere else. It grows slice by slice (docs/PLAN.md, M15).
--
-- An init.luau's "./" is its folder's parent (src/), so "./core/Upstream" is src/core/Upstream.luau, in Lune and in
-- Roblox alike. "@self/x" is src/api/x.

local Packs = require("@self/Packs")
local PacketCodec = require("./net/PacketCodec")
local Upstream = require("./core/Upstream")
local World = require("@self/World")

export type World = World.World
export type WorldOptions = World.Options
export type WorldEvent = World.Event
export type WorldStatus = World.Status
export type JoinOptions = World.JoinOptions
export type Player = World.Player
export type Intent = World.Intent
export type PackInfo = Packs.Info
export type Pack = Packs.Loaded
export type Sprite = Packs.Sprite
export type Sent = World.Sent

-- What a server's packet is, for the client's Net.handleClientReceived; nil if it is none.
local function readPacket(data: buffer): any
	return PacketCodec.read(data, true)
end

local Api = {
	upstream = Upstream,
	createWorld = World.create,
	readPack = Packs.read,
	readPacket = readPacket,
}

return table.freeze(Api)
