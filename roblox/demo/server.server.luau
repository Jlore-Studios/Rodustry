--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server entry (demo.project.json): starts the game's server (roblox/server) with what the place's
-- attributes and folders say.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local Server = require(ServerScriptService:WaitForChild("RodustryServer")) :: any

print(`Rodustry demo server: porting Mindustry {Rodustry.upstream.MINDUSTRY_TAG}`)

Server.start({
	rounds = Server.playlist({
		mode = ServerStorage:GetAttribute("RodustryMode"),
		maps = ServerStorage:GetAttribute("RodustryMaps"),
		-- Another one for each server, so that no two play the same rounds.
		seed = Random.new():NextInteger(0, 2 ^ 31 - 1),
	}),
	name = "Rodustry",
	most = Players.MaxPlayers,
	isAdmin = Server.admins(ServerStorage:GetAttribute("RodustryAdmins")),
	packs = Server.packsIn(ServerStorage:FindFirstChild("RodustryPacks")),
	store = Server.dataStore(),
})
