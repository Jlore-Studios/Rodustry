--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's client entry (demo.project.json): the game, from its loading screen to its main menu, on Roblox's
-- camera, screen, keyboard and mouse. There is no world to join yet, so nothing goes to the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local Assets = require("@self/render/Assets")
local Files = require("@self/Files")
local HostApplication = require("@self/host/HostApplication")
local HostFiles = require("@self/host/HostFiles")
local Interface = require("@self/Interface")
local Launcher = require("@self/Launcher")
local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local Screen = require("@self/Screen")
local SoundPack = require("@self/audio/SoundPack")
local Stage = require("@self/Stage")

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
-- The sprites' images, if tools/upload has put them on Roblox. Whether they are there is only known once all is.
if not game:IsLoaded() then
	game.Loaded:Wait()
end
local images = ReplicatedStorage:FindFirstChild("RodustryImages")
if images ~= nil then
	stage.assets:add(Assets.parse(require(images) :: any))
end
local files = Files.new()
-- Whoever owns the place gives it the sounds they uploaded. Without any, the game is silent.
local sounds = SoundPack.new()
local app = HostApplication.new(playerGui, camera, stage.assets, HostFiles.new(nil, sounds:files(files.resource)))
-- What is drawn into buffers is there to read, as for a schematic's preview.
app.graphics.images = stage.images
local screen = Screen.new(stage.assets, playerGui, stage.images)
Interface.prepare()
files.close()
app:addListener(Launcher.new(stage, screen, function(intent: any)
	error(`There is no world to send "{intent.type}" to yet`, 0)
end))
app:init()
RunService.RenderStepped:Connect(function(seconds: number)
	app:frame(seconds)
end)
