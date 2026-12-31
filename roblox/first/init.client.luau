--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player sees from Roblox's own loading screen until the game has one. It runs in ReplicatedFirst, before the rest of the
-- place is there, so it needs nothing of it.
--
-- Who comes from another place of the same experience sees on what that place showed as it sent them (TeleportService:SetTeleportGui, or
-- a teleport's own), and who comes from elsewhere a plain dark screen. The client takes it away (roblox/client/Arriving), which knows
-- it by its attribute. A place without this script has Roblox's loading screen and then an empty world for a moment.
--
-- And it begins the music, the main menu's track, which the client goes on with (roblox/client/audio/First). Which asset that is, the script's
-- attribute RodustryMusic says, or the module RodustrySounds, which is there a little later. It is as loud as the player had it in the place they
-- come from. Who comes from elsewhere hears it at once, and as loud as they want it when their files are there.
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")

local ATTRIBUTE = "RodustryArriving"
-- If the client can't: after how many seconds nothing is to hide what else there is to see.
local PATIENCE = 90
-- The attribute, the Sound and the teleport setting are called this. The others are the Sound's attributes.
local MUSIC, VOLUME, TAKEN = "RodustryMusic", "Volume", "Taken"
-- Seconds that it takes to fade in, as audio/Opening has it.
local FADES = 2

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

-- Which asset it is, or nil if the place has none.
local function track(): string?
	local said: any = script:GetAttribute(MUSIC)
	while said == nil do
		local pack = ReplicatedStorage:FindFirstChild("RodustrySounds")
		if pack ~= nil then
			return string.match(require(pack) :: any, "music/menu (%d+) ")
		elseif game:IsLoaded() then
			return nil
		end
		task.wait()
	end
	return said
end

task.spawn(function()
	local id = track()
	local known, volume: any = pcall(function(): any
		return TeleportService:GetTeleportSetting(MUSIC)
	end)
	if not known or type(volume) ~= "number" then
		volume = 1
	end
	if id == nil or volume <= 0 then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = MUSIC
	sound.SoundId = `rbxassetid://{id}`
	sound.Looped = true
	sound.Volume = 0
	sound:SetAttribute(VOLUME, volume)
	local fade: Tween? = nil
	local function heard()
		if fade ~= nil then
			fade:Cancel()
			fade = nil
		end
		if sound.IsLoaded and sound:GetAttribute(TAKEN) == nil then
			local new = TweenService:Create(
				sound,
				TweenInfo.new(FADES, Enum.EasingStyle.Linear),
				{ Volume = sound:GetAttribute(VOLUME) :: number }
			)
			fade = new
			new:Play()
		end
	end
	sound.Loaded:Connect(heard)
	sound.AttributeChanged:Connect(heard)
	sound.Parent = SoundService
	sound:Play()
	heard()
end)
