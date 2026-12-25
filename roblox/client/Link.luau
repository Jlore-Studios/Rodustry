--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's end of the remotes: asks to be let into the world, sends intents, and hears the world's packets, whole and
-- one at a time, and events by name.
--
--   local link = Link.new(function(packet)
--     provider:receive(PacketCodec.read(packet, true))      provider: host/HostNet
--   end, {})
--   link.onPart = function(have, size) end    a part of a long packet has come: so many of its bytes are there now
--   link:enter({ mobile = true })     from here on packets come: first the world
--   link:send(intent)                 a table (docs/API.md)
--   link:leave()                      out of the world, but still in the place
--   link:said()                       what the place says of the way in and out (Remotes.Said)
--   link:about()                      what the server says of itself now, for NetworkIO.readServerData
--   link:interval()                   how many milliseconds are between two of its snapshots, 0 until it has said it
--   link:making()                     whether the server is making a world, and so says nothing else
--   link:held()                       whether it has yet to say if the player may enter
--
-- Each enter() begins a new session, and what was still on its way in an earlier one is dropped.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("RodustryShared")
local Base64Coder = require(
	ReplicatedStorage:WaitForChild("Rodustry")
		:WaitForChild("core")
		:WaitForChild("arc")
		:WaitForChild("util")
		:WaitForChild("serialization")
		:WaitForChild("Base64Coder")
) :: any
local Frames = require(shared:WaitForChild("Frames")) :: any
local Plain = require(shared:WaitForChild("Plain")) :: any
local Remotes = require(shared:WaitForChild("Remotes")) :: any

local Link = {}
Link.__index = Link

export type Link = typeof(setmetatable(
	{} :: {
		remotes: any,
		handlers: { [string]: (data: any) -> () },
		session: number,
		reader: any,
		onPart: ((have: number, size: number) -> ())?,
	},
	Link
))

-- What a client says of itself as it enters: whether it is a phone, its player's color ("rrggbb"), and which names of content it
-- has (the API's packetReader). The server knows the name and the language from Roblox.
export type Enter = { mobile: boolean?, color: string?, names: string? }

-- onPacket hears each packet of the world. handlers holds a function for each event.
function Link.new(onPacket: (packet: buffer) -> (), handlers: { [string]: (data: any) -> () }): Link
	local self = setmetatable({
		remotes = Remotes.wait(),
		handlers = handlers,
		session = 0,
		reader = Frames.Reader.new(),
		onPart = nil :: ((have: number, size: number) -> ())?,
	}, Link)
	local function all(session: number, packets: { buffer })
		for _, packet in packets do
			-- One of them may have had the client leave.
			if session == self.session then
				onPacket(packet)
			end
		end
	end
	self.remotes.Packets.OnClientEvent:Connect(function(session: number, chunk: buffer)
		if session == self.session then
			all(session, self.reader:read(chunk))
			local reader = self.reader
			if session == self.session and reader.packet ~= nil and self.onPart ~= nil then
				self.onPart(reader.have, buffer.len(reader.packet))
			end
		end
	end)
	self.remotes.Snapshots.OnClientEvent:Connect(function(session: number, bundle: buffer)
		if session == self.session then
			all(session, Frames.open(bundle))
		end
	end)
	self.remotes.Events.OnClientEvent:Connect(function(name: string, data: any)
		local handler = self.handlers[name]
		if handler == nil then
			warn(`Rodustry: no handler for the event {name}`)
		else
			handler(data)
		end
	end)
	return self
end

-- What the server says of itself, in the world or not: the map, the wave, the players. Nil until it has said it.
function Link.about(self: Link): buffer?
	local text = self.remotes.About.Value
	return if text == "" then nil else Base64Coder.decode(text)
end

function Link.interval(self: Link): number
	local interval = self.remotes.About:GetAttribute("Interval")
	return if type(interval) == "number" then interval else 0
end

-- Whether the server is making a world.
function Link.making(self: Link): boolean
	return self.remotes.About:GetAttribute("Making") == true
end

-- Whether the server has yet to say if the player may enter.
function Link.held(_self: Link): boolean
	return Players.LocalPlayer:GetAttribute(Remotes.HELD) == true
end

function Link.said(_self: Link): any
	return Remotes.said()
end

function Link.send(self: Link, intent: { [string]: any })
	self.remotes.Intents:FireServer(Plain.encode(intent))
end

function Link.enter(self: Link, as: Enter)
	self.session += 1
	self.reader = Frames.Reader.new()
	self:send({ type = "enter", session = self.session, mobile = as.mobile, color = as.color, names = as.names })
end

function Link.leave(self: Link)
	self.session += 1
	self:send({ type = "leave" })
end

return Link
