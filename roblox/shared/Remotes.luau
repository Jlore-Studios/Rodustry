--!strict
-- Rodustry: original file (GPL-3.0).
-- The remote events between the server and its clients, in a folder of ReplicatedStorage the server makes:
--
--   Intents    client to server, a RemoteEvent: what the player wants to do, as a buffer.
--   Events     server to client, a RemoteEvent: what must arrive (the world to load, chat, a round's end). A name, then
--              its data.
--   Snapshots  server to client, an UnreliableRemoteEvent: the state, over and over, as pieces (Pieces.luau).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = {}

local FOLDER = "RodustryRemotes"

export type Remotes = { Intents: RemoteEvent, Events: RemoteEvent, Snapshots: UnreliableRemoteEvent }

-- The server's: makes them.
function Remotes.create(): Remotes
	local folder = Instance.new("Folder")
	folder.Name = FOLDER
	local intents = Instance.new("RemoteEvent")
	intents.Name = "Intents"
	intents.Parent = folder
	local events = Instance.new("RemoteEvent")
	events.Name = "Events"
	events.Parent = folder
	local snapshots = Instance.new("UnreliableRemoteEvent")
	snapshots.Name = "Snapshots"
	snapshots.Parent = folder
	-- Last, so that a client that finds the folder finds them all.
	folder.Parent = ReplicatedStorage
	return { Intents = intents, Events = events, Snapshots = snapshots }
end

-- A client's: waits for them.
function Remotes.wait(): Remotes
	local folder = ReplicatedStorage:WaitForChild(FOLDER)
	return {
		Intents = folder:WaitForChild("Intents") :: RemoteEvent,
		Events = folder:WaitForChild("Events") :: RemoteEvent,
		Snapshots = folder:WaitForChild("Snapshots") :: UnreliableRemoteEvent,
	}
end

return Remotes
