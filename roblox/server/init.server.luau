--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server entry (demo.project.json): a world on the fixed step, with the place's players in it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local Files = require("@self/Files")
local Game = require("@self/Game")
local Link = require("@self/Link")
local Runner = require("@self/Runner")
local TextFilter = require("@self/TextFilter")
local Texts = require("@self/Texts")
local rounds = require("@self/Rounds")

print(`Rodustry demo server: porting Mindustry {Rodustry.upstream.MINDUSTRY_TAG}`)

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
current = Game.new({ link = link, texts = texts, clock = os.clock, rounds = rounds })
Players.PlayerRemoving:Connect(function(player: Player)
	current:remove(player)
end)
Runner.new(function()
	current:tick()
end):start()
