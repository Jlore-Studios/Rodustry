--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player sees before the server has begun. Its first world takes seconds, and there may never be one: the place's script
-- can have failed. Until then there is nothing to show the game by, not even its font, so this is Roblox's own.
--
--   Waiting.forServer(playerGui)     returns once the server is there
--   Waiting.quietly()                the same, with nothing to see: behind a place's own menu
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KeptFiles = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("KeptFiles")) :: any
local Marks = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("Marks")) :: any

local Arriving = require("./Arriving")
local Breaks = require("./Breaks")

local Waiting = {}

-- After how many seconds the player is told what they wait for, and after how many that it may be for nothing.
Waiting.SOON, Waiting.LATE = 1, 40

Waiting.STARTING = "The server is starting."
Waiting.FAILED = "The server still hasn't started, and may never. You can wait, or leave and try another one."
Waiting.LEAVE = "Leave"
-- What Roblox shows whoever leaves, with a button of its own.
Waiting.LEFT = "The server hadn't started."

-- What the server makes last (Server.start).
local LAST = KeptFiles.GET

local function show(playerGui: Instance): (ScreenGui, TextLabel)
	local gui = Instance.new("ScreenGui")
	gui.Name = "RodustryWaiting"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.new(0, 0, 0)
	back.BorderSizePixel = 0
	back.Parent = gui
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.AnchorPoint = Vector2.new(0.5, 1)
	text.Position = UDim2.fromScale(0.5, 0.5)
	text.Size = UDim2.new(0.8, 0, 0, 160)
	text.BackgroundTransparency = 1
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextSize = 20
	text.TextWrapped = true
	text.TextYAlignment = Enum.TextYAlignment.Bottom
	text.Text = Waiting.STARTING
	text.Parent = gui
	gui.Parent = playerGui
	Arriving.done(playerGui)
	return gui, text
end

local function offer(gui: ScreenGui)
	local leave = Instance.new("TextButton")
	leave.Name = "Leave"
	leave.AnchorPoint = Vector2.new(0.5, 0)
	leave.Position = UDim2.new(0.5, 0, 0.5, 20)
	leave.Size = UDim2.fromOffset(200, 50)
	leave.BackgroundColor3 = Color3.fromRGB(69, 69, 69)
	leave.BorderSizePixel = 0
	leave.TextColor3 = Color3.new(1, 1, 1)
	leave.TextSize = 20
	leave.Text = Waiting.LEAVE
	leave.Activated:Connect(function()
		Players.LocalPlayer:Kick(Waiting.LEFT)
	end)
	leave.Parent = gui
end

function Waiting.forServer(playerGui: Instance)
	local began = os.clock()
	local gui: ScreenGui?, text: TextLabel? = nil, nil
	local late = false
	while ReplicatedStorage:FindFirstChild(LAST) == nil do
		local waited = os.clock() - began
		if gui == nil and waited >= Waiting.SOON then
			gui, text = show(playerGui)
		elseif gui ~= nil and not late and waited >= Waiting.LATE then
			late = true
			(text :: TextLabel).Text = Waiting.FAILED
			offer(gui)
		end
		Marks.away("server")
		task.wait()
		Marks.back()
		Breaks.begin()
	end
	if gui ~= nil then
		gui:Destroy()
	end
end

function Waiting.quietly()
	while ReplicatedStorage:FindFirstChild(LAST) == nil do
		Marks.away("server")
		task.wait()
		Marks.back()
		Breaks.begin()
	end
end

return Waiting
