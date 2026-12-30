--!strict
-- Rodustry: original file (GPL-3.0).
-- The server of the place that plays the states (tools/states/place.luau), in the demo's stead: a campaign on Serpulo from its first second, the
-- same on every start. No wave comes there until its first objectives are done, and the benchmark does none. Each
-- player is an owner of it, as a player alone in their campaign is. Nothing is kept. Whoever plays the states has the scenes set that
-- they need (Scenes.luau), so this isn't a server for a game.
--# selene: allow(undefined_variable)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = require(ServerScriptService:WaitForChild("RodustryServer")) :: any
local Scenes = require(ServerScriptService:WaitForChild("RodustryScenes")) :: any

Server.start({
	campaign = {
		isOwner = function(): boolean
			return true
		end,
		planets = { "serpulo" },
		seed = 1,
	},
	name = "Rodustry's states",
	most = Players.MaxPlayers,
})

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local scenes = Scenes(function(path: string): any
	local at: any = core
	for _, name in string.split(path, "/") do
		at = at:WaitForChild(name)
	end
	return (require :: any)(at)
end)
local ask = ReplicatedStorage:WaitForChild("RodustryStates"):WaitForChild("Scene") :: RemoteFunction
ask.OnServerInvoke = function(_player: Player, name: any): any
	if name == "base" or name == "fight" or name == "clear" or name == "sector" then
		return scenes[name]()
	end
	return nil
end
