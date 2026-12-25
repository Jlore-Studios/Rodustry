--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/net/NetConnection.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: streams are the host's to send whole; kick tells its overloads apart.

-- A client's connection to the server, and what the server knows of it. It is abstract: a host's subclass has send,
-- close and sendStream, which move the data (docs/PLAN.md, M16), and calls construct on what it makes.
--
-- The translation:
--   - kick(reason, duration) takes a KickReason or a string, or nothing for KickReason.kick. The private kick(reason,
--     kickType, duration) is kickWith.
--   - Upstream cuts a stream into chunks its sockets can take. Here sendStream(stream, data) is abstract too, and
--     sendStreamAsync calls it, as upstream's does unless overridden.
local Call = require("../gen/Call")
local Log = require("../arc/util/Log")
local Packets = require("./Packets")
local Ratekeeper = require("../arc/util/Ratekeeper")
local Seq = require("../arc/struct/Seq")
local Time = require("../arc/util/Time")
local Vars = require("../Vars")

local KickReason = Packets.KickReason

local NetConnection: { [string]: any } = {}
NetConnection.__index = NetConnection

export type NetConnection = any

function NetConnection.construct(self: NetConnection, address: string)
	self.address = address
	self.uuid = "AAAAAAAA"
	self.usid = self.uuid
	self.mobile = false
	self.modclient = false
	self.player = nil
	self.kicked = false

	-- When this connection was established.
	self.connectTime = Time.millis()
	-- ID of last received client snapshot.
	self.lastReceivedClientSnapshot = -1
	-- Timestamp of last received snapshot.
	self.lastReceivedClientTime = 0
	-- Not upstream's: how many milliseconds the player may still move for, of those that went by before the last snapshot, or nil as in
	-- upstream, where what a snapshot didn't need is lost. After a hitch of a connection several come at once, each with its bit of the
	-- way. The first has all of the time then, and the others none. A host sets it to 0 for a client that is to have it kept.
	self.spareTime = nil
	-- Build requests that have been recently rejected. This is cleared every snapshot.
	self.rejectedRequests = Seq.new()
	-- Handles chat spam rate limits.
	self.chatRate = Ratekeeper.new()
	-- Handles packet spam rate limits.
	self.packetRate = Ratekeeper.new()
	-- Entities that only this player will get synced to them.
	self.localEntities = Seq.new(false)

	self.hasConnected = false
	self.hasBegunConnecting = false
	self.determiningAssets = false
	self.receivingAssets = false
	self.hasDisconnected = false
	self.viewWidth, self.viewHeight, self.viewX, self.viewY = 0, 0, 0, 0
end

-- kick(), kick(reason) or kick(reason, duration): with a KickReason, which the client shows in its language and is
-- better where one fits, or any text. The duration is in milliseconds.
function NetConnection.kick(self: NetConnection, reason: any?, duration: number?)
	if type(reason) == "string" then
		self:kickWith(reason, nil, duration or 30 * 1000)
		return
	end
	local kind = reason or KickReason.kick
	if duration == nil then
		duration = if kind == KickReason.kick
				or kind == KickReason.banned
				or kind == KickReason.vote
			then 30 * 1000
			else 0
	end
	self:kickWith(nil, kind, duration)
end

-- Kick with an arbitrary reason, and a kick duration in milliseconds.
function NetConnection.kickWith(
	self: NetConnection,
	reason: string?,
	kickType: Packets.KickReason?,
	kickDuration: number
)
	if self.kicked then
		return
	end

	Log.info("Kicking connection @ / @; Reason: @", {
		self.address,
		self.uuid,
		if reason == nil then (kickType :: Packets.KickReason).name else (string.gsub(reason, "\n", " ")),
	})

	if kickDuration > 0 then
		Vars.netServer.admins:handleKicked(self.uuid, self.address, kickDuration)
	end

	Call.kick(self, if reason == nil then kickType else reason)

	self:kickDisconnect()

	Vars.netServer.admins:save()
	self.kicked = true
end

function NetConnection.kickDisconnect(self: NetConnection)
	self:close()
end

function NetConnection.isConnected(_self: NetConnection): boolean
	return true
end

function NetConnection.sendStreamAsync(self: NetConnection, stream: any, data: any)
	-- default implementation assumes async stream sending is allowed
	self:sendStream(stream, data)
end

local function abstract(name: string): (...any) -> ...any
	return function()
		error(`NetConnection.{name} is abstract: a host's connection has it`, 2)
	end
end

NetConnection.sendStream = abstract("sendStream")

function NetConnection.blacklist(self: NetConnection)
	Vars.netServer.admins:blacklistDos(self.address)
end

-- send(object, reliable)
NetConnection.send = abstract("send")

NetConnection.close = abstract("close")

return NetConnection
