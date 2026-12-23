--!strict
-- Rodustry: original file (GPL-3.0).
-- The server's end of the remotes: takes intents, but only well-formed ones and no more than a player may send, and
-- sends snapshots and events. What an intent means, and whether it is allowed, is the pure layer's (src/net).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("RodustryShared")
local Pieces = require(shared:WaitForChild("Pieces")) :: any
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
		-- The number of the last snapshot sent to each player.
		sent: { [Player]: number },
	},
	Link
))

-- onIntent hears each intent that got through. clock gives the time in seconds.
function Link.new(onIntent: (player: Player, intent: buffer) -> (), clock: () -> number): Link
	local self = setmetatable({
		remotes = Remotes.create(),
		intents = RateLimit.new(Link.INTENTS, Link.INTENTS),
		bytes = RateLimit.new(Link.BYTES, Link.BYTES),
		sent = {},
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
		self.sent[player] = nil
	end)
	return self
end

-- Sends a player the state. It may not arrive.
function Link.snapshot(self: Link, player: Player, snapshot: buffer)
	local number = (self.sent[player] or 0) + 1
	self.sent[player] = number
	for _, piece in Pieces.cut(number, snapshot) do
		self.remotes.Snapshots:FireClient(player, piece)
	end
end

-- Sends a player something that must arrive.
function Link.event(self: Link, player: Player, name: string, data: any)
	self.remotes.Events:FireClient(player, name, data)
end

return Link
