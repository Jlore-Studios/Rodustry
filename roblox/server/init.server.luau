--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's server entry (demo.project.json): the runner. Its tick counts until the port has a world to update
-- here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local Files = require("@self/Files")
local Runner = require("@self/Runner")

print(`Rodustry demo server: porting Mindustry {Rodustry.upstream.MINDUSTRY_TAG}`)

-- Players are units of the simulation, not Roblox characters.
Players.CharacterAutoLoads = false
Files.serve(os.clock)

local ticks = 0
Runner.new(function()
	ticks += 1
	workspace:SetAttribute("RodustryTicks", ticks)
end):start()
