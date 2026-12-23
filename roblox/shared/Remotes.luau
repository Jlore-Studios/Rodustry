--!strict
-- Rodustry: original file (GPL-3.0).
-- The remote events between the server and its clients, in a folder of ReplicatedStorage the server makes:
--
--   Intents    client to server, a RemoteEvent: what the player wants to do, as a buffer (Plain.luau).
--   Events     server to client, a RemoteEvent: what isn't the game's own. A name, then its data.
--   Packets    server to client, a RemoteEvent: the game's packets that must arrive. The player's session, then a chunk
--              of their stream (Frames.luau).
--   Snapshots  server to client, an UnreliableRemoteEvent: the packets that may be lost, since newer ones follow. The
--              session, then a bundle of them (Frames.luau).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = {}

local FOLDER = "RodustryRemotes"

export type Remotes = {
	Intents: RemoteEvent,
	Events: RemoteEvent,
	Packets: RemoteEvent,
	Snapshots: UnreliableRemoteEvent,
}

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
	local packets = Instance.new("RemoteEvent")
	packets.Name = "Packets"
	packets.Parent = folder
	local snapshots = Instance.new("UnreliableRemoteEvent")
	snapshots.Name = "Snapshots"
	snapshots.Parent = folder
	-- Last, so that a client that finds the folder finds them all.
	folder.Parent = ReplicatedStorage
	return { Intents = intents, Events = events, Packets = packets, Snapshots = snapshots }
end

-- A client's: waits for them.
function Remotes.wait(): Remotes
	local folder = ReplicatedStorage:WaitForChild(FOLDER)
	return {
		Intents = folder:WaitForChild("Intents") :: RemoteEvent,
		Events = folder:WaitForChild("Events") :: RemoteEvent,
		Packets = folder:WaitForChild("Packets") :: RemoteEvent,
		Snapshots = folder:WaitForChild("Snapshots") :: UnreliableRemoteEvent,
	}
end

return Remotes
