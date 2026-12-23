--!strict
-- Rodustry: original file (GPL-3.0).
-- Vars.platform on Roblox: what upstream's Platform does where it has no Steam and no file chooser, but for what the
-- place has of its own. HostNet is its network, and Roblox has the player's name for the player.
--
--   Vars.platform = HostPlatform.new(send)     send(intent) takes it to the server (HostNet)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HostNet = require("./HostNet")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local Core = require(arc:WaitForChild("Core")) :: any
local Seq = require(arc:WaitForChild("struct"):WaitForChild("Seq")) :: any
local serialization = arc:WaitForChild("util"):WaitForChild("serialization")
local Base64Coder = require(serialization:WaitForChild("Base64Coder")) :: any

local HostPlatform = {}
HostPlatform.__index = HostPlatform

export type HostPlatform = any

function HostPlatform.new(send: (intent: any) -> ()): HostPlatform
	return setmetatable({ net = HostNet.new(send) }, HostPlatform)
end

-- As many bytes as asked for, that nobody can tell beforehand.
function HostPlatform.randomBytes(count: number): buffer
	local random, bytes = Random.new(), buffer.create(count)
	for i = 0, count - 1 do
		buffer.writeu8(bytes, i, random:NextInteger(0, 255))
	end
	return bytes
end

function HostPlatform.getNet(self: HostPlatform): any
	return self.net
end

function HostPlatform.getUUID(_self: HostPlatform): string
	local uuid = Core.settings:getString("uuid", "")
	if uuid == "" then
		uuid = Base64Coder.encode(HostPlatform.randomBytes(8))
		Core.settings:put("uuid", uuid)
	end
	return uuid
end

function HostPlatform.getWorkshopContent(_self: HostPlatform, _type: any): any
	return Seq.new(0)
end

function HostPlatform.showFileChooser(_self: HostPlatform, _params: any)
	error("IllegalArgumentException: Not implemented on this platform!", 0)
end

-- Upstream's do nothing either, but on Steam, Discord or a phone.
function HostPlatform.updateLobby(_self: HostPlatform) end

function HostPlatform.inviteFriends(_self: HostPlatform) end

function HostPlatform.publish(_self: HostPlatform, _pub: any) end

function HostPlatform.viewListing(_self: HostPlatform, _pub: any) end

function HostPlatform.viewListingID(_self: HostPlatform, _mapid: string) end

function HostPlatform.openWorkshop(_self: HostPlatform) end

function HostPlatform.updateRPC(_self: HostPlatform) end

function HostPlatform.shareFile(_self: HostPlatform, _file: any) end

function HostPlatform.hide(_self: HostPlatform) end

function HostPlatform.beginForceLandscape(_self: HostPlatform) end

function HostPlatform.endForceLandscape(_self: HostPlatform) end

return HostPlatform
