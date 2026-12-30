--!strict
-- Rodustry: original file (GPL-3.0).
-- The server of the place that plays the states (tools/states/place.luau), in the demo's stead: a campaign on Serpulo from its first second, the
-- same on every start. No wave comes there until its first objectives are done, and the benchmark does none. Each
-- player is an owner of it, as a player alone in their campaign is. Nothing is kept.
--# selene: allow(undefined_variable)
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local Server = require(ServerScriptService:WaitForChild("RodustryServer")) :: any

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
