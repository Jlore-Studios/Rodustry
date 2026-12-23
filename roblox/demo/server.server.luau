--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server entry (demo.project.json): starts the game's server (roblox/server) with what the place's
-- attributes and folders say. Attributes of ServerStorage make it a campaign (docs/API.md, "A campaign's server"):
--
--   RodustryMode       "campaign"
--   RodustryMaps       its planets, "serpulo,erekir", both if empty
--   RodustryOwners     the user ids of those whose it is, with commas between them
--   RodustryCampaign   what it is kept as from one server to the next, any text; it isn't kept, if empty. One server at a
--                      time can play it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local Server = require(ServerScriptService:WaitForChild("RodustryServer")) :: any

print(`Rodustry demo server: porting Mindustry {Rodustry.upstream.MINDUSTRY_TAG}`)

local function said(name: string): any
	local value = ServerStorage:GetAttribute(name)
	return if value == "" then nil else value
end

-- The names in a list with commas.
local function splitNames(text: string): { string }
	local out = {}
	for name in string.gmatch(text, "[%w_%-]+") do
		table.insert(out, name)
	end
	return out
end

local mode, maps, kept = said("RodustryMode"), said("RodustryMaps"), said("RodustryCampaign")
-- Another one for each server, so that no two play the same rounds.
local seed = Random.new():NextInteger(0, 2 ^ 31 - 1)

Server.start({
	rounds = if mode == "campaign" then nil else Server.playlist({ mode = mode, maps = maps, seed = seed }),
	campaign = if mode == "campaign"
		then {
			isOwner = Server.admins(said("RodustryOwners")),
			planets = if maps == nil then nil else splitNames(maps),
			store = if kept == nil then nil else Server.campaignStore(kept),
			seed = seed,
		}
		else nil,
	name = "Rodustry",
	most = Players.MaxPlayers,
	isAdmin = Server.admins(ServerStorage:GetAttribute("RodustryAdmins")),
	packs = Server.packsIn(ServerStorage:FindFirstChild("RodustryPacks")),
	store = Server.dataStore(),
})
