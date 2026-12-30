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
--   About      a StringValue: what the server says of itself to whoever isn't in its world (NetworkIO.writeServerData),
--              as Base64. Roblox brings it to every client. Its attribute "Making" is true while the server makes a world,
--              and "Interval" is how many milliseconds are between two of its snapshots.
--
-- The folder's attributes are what the place says of the way into the world and out of it (Said). They are set before a
-- client can find the folder, and don't change.
-- "Paused" has the names of the entries and the ids of the place's own, and "PausedOwn" what those ids stand for (Entries).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Entries = require("./Entries")

local Remotes = {}

local FOLDER = "RodustryRemotes"

-- The attribute of a Player with the id of their name style.
Remotes.NAME_STYLE = "RodustryNameStyle"
-- And the one with their title.
Remotes.TITLE = "RodustryTitle"
-- And the one with the name that the server's world has them by, while they are in it. No two have the same.
Remotes.NAME = "RodustryName"
-- And one that is true while the server has yet to say whether they may enter: their client waits for as long as that takes.
Remotes.HELD = "RodustryHeld"

export type Remotes = {
	Intents: RemoteEvent,
	Events: RemoteEvent,
	Packets: RemoteEvent,
	Snapshots: UnreliableRemoteEvent,
	About: StringValue,
}

-- straight: into the world at once, without the main menu. leaves: the server hears of who leaves the world, and the place
-- sends them elsewhere. menu, paused: which entries the main menu and the menu in the world have, all if nil, the second with a place's own (Entries). source: where the
-- source code of what the place runs is, for its credits: this repository, if nil. nameStyles: those there are, as
-- src/net/NameStyles writes them. skins: those that clients paint, as src/net/Skins writes them. robloxList: whether Roblox's own list of players takes the place of the game's.
-- bannedBlocks: the blocks that the server has nowhere, by name. views: where the camera may be in a world behind a menu (Views).
-- music: when a world has music, "always" or "sometimes", nil if the place says nothing of it.
-- leastLight: the least light there is at night, from 0 to 1.
export type Said = {
	straight: boolean,
	leaves: boolean,
	menu: { string }?,
	paused: Entries.List?,
	source: string?,
	nameStyles: string?,
	skins: string?,
	robloxList: boolean?,
	bannedBlocks: { string }?,
	views: string?,
	music: string?,
	leastLight: number?,
}

-- The server's: makes them.
function Remotes.create(said: Said?): Remotes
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
	local about = Instance.new("StringValue")
	about.Name = "About"
	about.Parent = folder
	if said ~= nil then
		folder:SetAttribute("Straight", said.straight)
		folder:SetAttribute("Leaves", said.leaves)
		folder:SetAttribute("Menu", if said.menu ~= nil then table.concat(said.menu, ",") else nil)
		if said.paused ~= nil then
			local names, own = Entries.write(said.paused)
			folder:SetAttribute("Paused", names)
			folder:SetAttribute("PausedOwn", own)
		end
		folder:SetAttribute("Source", said.source)
		folder:SetAttribute("NameStyles", said.nameStyles)
		folder:SetAttribute("Skins", said.skins)
		folder:SetAttribute("RobloxList", if said.robloxList == true then true else nil)
		folder:SetAttribute(
			"BannedBlocks",
			if said.bannedBlocks ~= nil then table.concat(said.bannedBlocks, ",") else nil
		)
		folder:SetAttribute("Views", said.views)
		folder:SetAttribute("Music", said.music)
		folder:SetAttribute("LeastLight", said.leastLight)
	end
	-- Last, so that a client that finds the folder finds them all.
	folder.Parent = ReplicatedStorage
	return { Intents = intents, Events = events, Packets = packets, Snapshots = snapshots, About = about }
end

-- A client's: waits for them.
function Remotes.wait(): Remotes
	local folder = ReplicatedStorage:WaitForChild(FOLDER)
	return {
		Intents = folder:WaitForChild("Intents") :: RemoteEvent,
		Events = folder:WaitForChild("Events") :: RemoteEvent,
		Packets = folder:WaitForChild("Packets") :: RemoteEvent,
		Snapshots = folder:WaitForChild("Snapshots") :: UnreliableRemoteEvent,
		About = folder:WaitForChild("About") :: StringValue,
	}
end

-- A client's: what the place says, for which it waits as for the remotes.
function Remotes.said(): Said
	local folder = ReplicatedStorage:WaitForChild(FOLDER)
	local function list(name: string): { string }?
		local text = folder:GetAttribute(name)
		if type(text) ~= "string" then
			return nil
		end
		return if text == "" then {} else string.split(text, ",")
	end
	local paused = folder:GetAttribute("Paused")
	return {
		straight = folder:GetAttribute("Straight") == true,
		leaves = folder:GetAttribute("Leaves") == true,
		menu = list("Menu"),
		paused = if type(paused) == "string"
			then Entries.read(paused, folder:GetAttribute("PausedOwn") :: string?)
			else nil,
		source = folder:GetAttribute("Source") :: string?,
		nameStyles = folder:GetAttribute("NameStyles") :: string?,
		skins = folder:GetAttribute("Skins") :: string?,
		robloxList = folder:GetAttribute("RobloxList") :: boolean?,
		bannedBlocks = list("BannedBlocks"),
		views = folder:GetAttribute("Views") :: string?,
		music = folder:GetAttribute("Music") :: string?,
		leastLight = folder:GetAttribute("LeastLight") :: number?,
	}
end

return Remotes
