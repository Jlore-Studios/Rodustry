--!strict
-- Rodustry: original file (GPL-3.0).
-- The server's end of the remotes: takes intents, but only well-formed ones and no more than a player may send, and
-- sends the game's packets and events. What an intent means, and whether it is allowed, is Game's and the world's.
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
local RateLimit = require(shared:WaitForChild("RateLimit")) :: any
local Remotes = require(shared:WaitForChild("Remotes")) :: any

local Link = {}
Link.__index = Link

-- The largest intent, in bytes: a schematic to place is the largest thing a player sends.
Link.MOST_BYTES = 65536
-- What a player may send: a burst of INTENTS, that many again each second, and BYTES the same way.
Link.INTENTS = 120
Link.BYTES = 131072

export type Link = typeof(setmetatable(
	{} :: {
		remotes: any,
		intents: any,
		bytes: any,
	},
	Link
))

-- onIntent hears each intent that got through. clock gives the time in seconds. said is what the place says to its clients
-- (Remotes.Said).
function Link.new(onIntent: (player: Player, intent: buffer) -> (), clock: () -> number, said: any): Link
	local self = setmetatable({
		remotes = Remotes.create(said),
		intents = RateLimit.new(Link.INTENTS, Link.INTENTS),
		bytes = RateLimit.new(Link.BYTES, Link.BYTES),
	}, Link)
	self.remotes.Intents.OnServerEvent:Connect(function(player: Player, intent: unknown)
		if type(intent) ~= "buffer" then
			return
		end
		local size = buffer.len(intent)
		if size > Link.MOST_BYTES then
			return
		end
		local now = clock()
		if self.intents:take(player, 1, now) and self.bytes:take(player, size, now) then
			onIntent(player, intent)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		self.intents:forget(player)
		self.bytes:forget(player)
	end)
	return self
end

-- Sends a player what the world has for them (World.packets), in the session their client asked for. What may be lost
-- goes unreliably where Roblox takes it: an unreliable event has room for few bytes. Returns how many bytes
-- there were of what may be lost, whichever way it went.
function Link.send(self: Link, player: Player, session: number, sent: { { data: buffer, reliable: boolean } }): number
	local must: { buffer }, may: { buffer } = {}, {}
	local loose = 0
	for _, one in sent do
		loose += if one.reliable then 0 else buffer.len(one.data)
		table.insert(if one.reliable or not Frames.fits(one.data) then must else may, one.data)
	end
	for _, chunk in Frames.stream(must) do
		self.remotes.Packets:FireClient(player, session, chunk)
	end
	for _, bundle in Frames.bundle(may) do
		self.remotes.Snapshots:FireClient(player, session, bundle)
	end
	return loose
end

-- Tells every client what the server says of itself, and how many milliseconds are between two of its snapshots. Roblox sends a
-- value only when it is another one.
function Link.about(self: Link, data: buffer, interval: number)
	self.remotes.About.Value = Base64Coder.encode(data)
	self.remotes.About:SetAttribute("Interval", interval)
end

-- Tells every client whether the server is making a world: then nothing else comes from it, however long that takes.
function Link.making(self: Link, making: boolean)
	self.remotes.About:SetAttribute("Making", making)
end

-- Sends a player something that must arrive.
function Link.event(self: Link, player: Player, name: string, data: any)
	self.remotes.Events:FireClient(player, name, data)
end

return Link
