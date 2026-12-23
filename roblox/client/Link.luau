--!strict
-- Rodustry: original file (GPL-3.0).
-- The client's end of the remotes: sends intents, and hears snapshots, put together again, and events by name.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("RodustryShared")
local Pieces = require(shared:WaitForChild("Pieces")) :: any
local Remotes = require(shared:WaitForChild("Remotes")) :: any

local Link = {}
Link.__index = Link

export type Link = typeof(setmetatable(
	{} :: { remotes: any, joiner: any, handlers: { [string]: (data: any) -> () } },
	Link
))

-- onSnapshot hears each snapshot that arrives whole and newer than the last. handlers holds a function for each event.
function Link.new(onSnapshot: (snapshot: buffer) -> (), handlers: { [string]: (data: any) -> () }): Link
	local self = setmetatable({
		remotes = Remotes.wait(),
		joiner = Pieces.Joiner.new(),
		handlers = handlers,
	}, Link)
	self.remotes.Snapshots.OnClientEvent:Connect(function(piece: buffer)
		local snapshot = self.joiner:add(piece)
		if snapshot ~= nil then
			onSnapshot(snapshot)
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

function Link.send(self: Link, intent: buffer)
	self.remotes.Intents:FireServer(intent)
end

return Link
