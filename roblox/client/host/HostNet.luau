--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's end of a game on Roblox's server: Vars.net's provider, in place of upstream's sockets (ArcNetProvider). A
-- place has one server, which a player is on from the start, so an address means nothing here.
--
--   local provider = HostNet.new(send)     send(intent) takes it to the server
--   Vars.net = Net.new(provider)
--   Vars.net:connect("", 0, function() end)
--   provider:receive(packet)               what the server sent, as a packet of the game's
--   provider:lost("closed")                the server is gone
--
-- As upstream's, it hands what comes to the game between two frames.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Outbox = require("./Outbox")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local net = core:WaitForChild("net")
local Net = require(net:WaitForChild("Net")) :: any
local Packets = require(net:WaitForChild("Packets")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local HostNet = setmetatable({}, Net.NetProvider)
HostNet.__index = HostNet

export type HostNet = any

function HostNet.new(send: (intent: Outbox.Intent) -> ()): HostNet
	return setmetatable({
		outbox = Outbox.new(send),
		-- Which connection this is: what an earlier one still had to hand over is not for this one.
		number = 0,
		connected = false,
	}, HostNet)
end

local function post(self: HostNet, packet: any)
	local number = self.number
	Core.app:post(function()
		if self.number == number then
			Vars.net:handleClientReceived(packet)
		end
	end)
end

function HostNet.connectClient(self: HostNet, ip: string, _port: number, success: () -> ())
	self.number += 1
	self.connected = true
	local packet = Packets.Connect.new()
	packet.addressTCP = ip
	success()
	post(self, packet)
end

function HostNet.sendClient(self: HostNet, object: any, _reliable: boolean)
	if not self.connected then
		return
	elseif object.call == "ping" then
		-- Roblox knows how long the way there and back takes. The game's own ping would wait for the next frame too.
		Vars.netClient.pingField = math.round(Players.LocalPlayer:GetNetworkPing() * 1000)
	else
		self.outbox:put(object)
	end
end

function HostNet.receive(self: HostNet, packet: any)
	if self.connected then
		post(self, packet)
	end
end

function HostNet.lost(self: HostNet, reason: string)
	if not self.connected then
		return
	end
	self.connected = false
	local packet = Packets.Disconnect.new()
	packet.reason = reason
	post(self, packet)
end

function HostNet.disconnectClient(self: HostNet)
	self:lost("closed")
end

-- A player's game hosts nobody.
function HostNet.getConnections(_self: HostNet): { any }
	return {}
end

function HostNet.closeServer(_self: HostNet) end

return HostNet
