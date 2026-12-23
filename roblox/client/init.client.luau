--!strict
-- Rodustry: original file (GPL-3.0).
-- The demo place's client entry (demo.project.json): the camera and the renderer, on a scene of shapes until the port
-- draws a world of its own.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DemoScene = require("@self/DemoScene")
local Rodustry = require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("api")) :: any
local Stage = require("@self/Stage")

local TICKS_PER_SECOND = 60

print(`Rodustry demo client: porting Mindustry {Rodustry.upstream.MINDUSTRY_TAG}`)

local camera = workspace.CurrentCamera or workspace:WaitForChild("Camera") :: Camera
local stage = Stage.new(camera, workspace)
local ticks = 0
RunService.RenderStepped:Connect(function(seconds: number)
	ticks += seconds * TICKS_PER_SECOND
	stage:frame(0, 0, function()
		DemoScene.draw(ticks)
	end)
end)
