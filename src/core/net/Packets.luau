--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/Packets.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no reading, writing or streams, which are transport.

-- The reasons a player is kicked for, what an admin can ask for, and the packets a server's rules answer.
--
-- A packet is a plain object of its class: the host fills one in and hands it over (docs/PLAN.md, M16), so there is
-- nothing to read or write, and no StreamBegin, StreamChunk or stream packets, which cut long data into pieces.
--
-- The translation: a KickReason is a JavaEnum constant (name, ordinal) with quiet, and the enum's methods through its
-- metatable. KickReason.all holds them in order.
local Core = require("../arc/Core")
local JavaEnum = require("../java/JavaEnum")
local Seq = require("../arc/struct/Seq")

local Packets = {}

local Reason = {}
Reason.__index = Reason

export type KickReason = typeof(setmetatable({} :: { name: string, ordinal: number, quiet: boolean }, Reason))

function Reason.toString(self: KickReason): string
	return Core.bundle:get("server.kicked." .. self.name)
end

function Reason.extraText(self: KickReason): string?
	return Core.bundle:getOrNull("server.kicked." .. self.name .. ".text")
end

local reasons: { KickReason } = {}

local function reason(name: string, quiet: boolean?): KickReason
	local value = table.freeze(setmetatable({ name = name, ordinal = #reasons, quiet = quiet == true }, Reason))
	table.insert(reasons, value)
	return value
end

Packets.KickReason = {
	kick = reason("kick"),
	clientOutdated = reason("clientOutdated"),
	serverOutdated = reason("serverOutdated"),
	banned = reason("banned"),
	gameover = reason("gameover", true),
	recentKick = reason("recentKick"),
	nameInUse = reason("nameInUse"),
	idInUse = reason("idInUse"),
	nameEmpty = reason("nameEmpty"),
	customClient = reason("customClient"),
	serverClose = reason("serverClose"),
	vote = reason("vote"),
	typeMismatch = reason("typeMismatch"),
	whitelist = reason("whitelist"),
	playerLimit = reason("playerLimit"),
	serverRestarting = reason("serverRestarting"),
	all = table.freeze(reasons),
}
table.freeze(Packets.KickReason)

Packets.AdminAction = table.freeze({
	kick = JavaEnum.value("kick", 0),
	ban = JavaEnum.value("ban", 1),
	trace = JavaEnum.value("trace", 2),
	wave = JavaEnum.value("wave", 3),
	switchTeam = JavaEnum.value("switchTeam", 4),
})

-- Generic client connection event.
local Connect = {}
Connect.__index = Connect
Packets.Connect = Connect

export type Connect = typeof(setmetatable({} :: { addressTCP: string }, Connect))

function Connect.new(): Connect
	return setmetatable({} :: any, Connect)
end

-- Generic client disconnection event.
local Disconnect = {}
Disconnect.__index = Disconnect
Packets.Disconnect = Disconnect

export type Disconnect = typeof(setmetatable({} :: { reason: string }, Disconnect))

function Disconnect.new(): Disconnect
	return setmetatable({} :: any, Disconnect)
end

-- What a client says of itself as it joins.
local ConnectPacket = {}
ConnectPacket.__index = ConnectPacket
Packets.ConnectPacket = ConnectPacket

export type ConnectPacket = typeof(setmetatable(
	{} :: {
		version: number,
		versionType: string?,
		mods: Seq.Seq,
		name: string,
		locale: string?,
		uuid: string,
		usid: string,
		mobile: boolean,
		color: number,
	},
	ConnectPacket
))

function ConnectPacket.new(): ConnectPacket
	return setmetatable({ version = 0, mobile = false, color = 0 } :: any, ConnectPacket)
end

-- What a connection's sendStream is given with the bytes: which of these they are. Java's are Streamable packets.
Packets.WorldStream = table.freeze({ name = "WorldStream" })
Packets.TextureStream = table.freeze({ name = "TextureStream" })
Packets.AssetRequirementStream = table.freeze({ name = "AssetRequirementStream" })
Packets.AssetStream = table.freeze({ name = "AssetStream" })

return Packets
