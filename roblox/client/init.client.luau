--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's client entry (demo.project.json): the camera and the renderer, on a scene of shapes until the port
-- draws a world of its own, and the interface over it, with a dialog of its elements until the game's own menus run.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local DemoScene = require("@self/DemoScene")
local DemoScreen = require("@self/DemoScreen")
local Files = require("@self/Files")
local HostApplication = require("@self/host/HostApplication")
local HostFiles = require("@self/host/HostFiles")
local Interface = require("@self/Interface")
local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local Screen = require("@self/Screen")
local SoundPack = require("@self/audio/SoundPack")
local Stage = require("@self/Stage")

local TICKS_PER_SECOND = 60

print(`Rodustry demo client: porting Mindustry {Rodustry.upstream.MINDUSTRY_TAG}`)

-- The game has its own list of players (Tab), and no characters, tools or emotes.
for _, part in
	{
		Enum.CoreGuiType.PlayerList,
		Enum.CoreGuiType.Backpack,
		Enum.CoreGuiType.EmotesMenu,
		Enum.CoreGuiType.Health,
	}
do
	StarterGui:SetCoreGuiEnabled(part, false)
end

local camera = workspace.CurrentCamera or workspace:WaitForChild("Camera") :: Camera
local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local stage = Stage.new(camera, workspace)
local files = Files.new()
-- Whoever owns the place gives it the sounds they uploaded. Without any, the game is silent.
local sounds = SoundPack.new()
local app = HostApplication.new(playerGui, camera, stage.assets, HostFiles.new(nil, sounds:files(files.resource)))
local screen = Screen.new(stage.assets, playerGui, stage.images)
local ticks = 0
Interface.load()
files.close()
app:addListener({
	init = DemoScreen.show,
	update = function()
		stage:frame(0, 0, function()
			DemoScene.draw(ticks)
		end)
		screen:frame(Interface.update)
	end,
	resize = function(_self: any, width: number, height: number)
		Interface.resize(width, height)
	end,
	pause = function() end,
	resume = function() end,
})
app:init()
RunService.RenderStepped:Connect(function(seconds: number)
	ticks += seconds * TICKS_PER_SECOND
	app:frame(seconds)
end)
