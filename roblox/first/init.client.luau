--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player sees from Roblox's own loading screen until the game has one. It runs in ReplicatedFirst, before the rest of the
-- place is there, so it needs nothing of it.
--
-- Who comes from another place of the same experience sees on what that place showed as it sent them (TeleportService:SetTeleportGui, or
-- a teleport's own), and who comes from elsewhere a plain dark screen. The client takes it away (roblox/client/Arriving), which knows
-- it by its attribute. A place without this script has Roblox's loading screen and then an empty world for a moment.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TeleportService = game:GetService("TeleportService")

local ATTRIBUTE = "RodustryArriving"
-- If the client can't: after how many seconds nothing is to hide what else there is to see.
local PATIENCE = 90

local function plain(): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = ATTRIBUTE
	-- Over the edges that a phone's camera is in, too.
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = 100
	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.new(0, 0, 0)
	back.BorderSizePixel = 0
	back.Parent = gui
	return gui
end

local ok, arrived = pcall(function(): Instance?
	return TeleportService:GetArrivingTeleportGui()
end)
local gui = if ok and typeof(arrived) == "Instance" and arrived:IsA("ScreenGui") then arrived else plain()
gui.ResetOnSpawn = false
gui:SetAttribute(ATTRIBUTE, true)
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()
task.delay(PATIENCE, function()
	gui:Destroy()
end)
