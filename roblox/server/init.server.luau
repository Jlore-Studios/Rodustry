--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server entry (demo.project.json): a world on the fixed step, with the place's players in it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local Version = require(
	ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("core"):WaitForChild("Version")
) :: any
local Files = require("@self/Files")
local Game = require("@self/Game")
local Kept = require("@self/Kept")
local Link = require("@self/Link")
local Packs = require("@self/Packs")
local Runner = require("@self/Runner")
local Store = require("@self/Store")
local TextFilter = require("@self/TextFilter")
local Texts = require("@self/Texts")
local rounds = require("@self/Rounds")

-- How often what players changed is looked at. Kept says how often it is saved.
local KEEP_SECONDS = 5

print(`Rodustry demo server: porting Mindustry {Rodustry.upstream.MINDUSTRY_TAG}`)

-- As the client's launcher does: both ends name the same version, and so do the saves.
Version.init(Version.RODUSTRY)
-- Players are units of the simulation, not Roblox characters.
Players.CharacterAutoLoads = false
Files.serve(os.clock)

local current: Game.Game
local texts = Texts.new(TextFilter.new(), os.clock, function(player: Player, why: Texts.Refusal, intent: any)
	current:refuse(player, why, intent)
end)
texts:serve()
-- This script doesn't yield before the world is there, so no intent comes too early.
local link = Link.new(function(player: Player, intent: buffer)
	current:take(player, intent)
end, os.clock)
current = Game.new({
	link = link,
	texts = texts,
	clock = os.clock,
	rounds = rounds,
	name = "Rodustry",
	most = Players.MaxPlayers,
})
Packs.new(Packs.read(ServerStorage:FindFirstChild("RodustryPacks")), function(_player: Player): { string }?
	return current:planets()
end, os.clock):serve()
local kept = Kept.new({
	store = Store.new(game.JobId, task.wait) :: any,
	clock = os.clock,
	wait = task.wait,
	spawn = task.spawn,
	refused = function(player: Player, name: string?)
		link:event(player, "notKept", name)
	end,
})
kept:serve()
Players.PlayerRemoving:Connect(function(player: Player)
	current:remove(player)
	kept:remove(player)
end)
game:BindToClose(function()
	kept:close()
end)
Runner.new(function()
	current:tick()
end):start()
task.spawn(function()
	while true do
		task.wait(KEEP_SECONDS)
		kept:update()
	end
end)
