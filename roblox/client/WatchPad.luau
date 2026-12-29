--!strict
-- Rodustry: original file (GPL-3.0).
-- A gamepad in the hands of a player who only watches (src/view/Watching.luau). The game itself is played with a mouse and
-- keys or with fingers, as upstream's, but to watch it a gamepad is enough:
--
--   either stick         flies the camera
--   L1 and R1, or left and right of the pad     the player before, and the one after
--   up and down of the pad                      nearer, and further away
--   B                    back to whom they watch
--   Y                    what the line's last button says: play, or leave
--
--   WatchPad.listen()    once
--
-- It hears nothing but while its player watches, nor while Roblox has something of another window selected. In a menu the
-- gamepad is the pointer's (host/Gamepad).
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local rodustry = ReplicatedStorage:WaitForChild("Rodustry")
local Core = require(rodustry:WaitForChild("core"):WaitForChild("arc"):WaitForChild("Core")) :: any
local Vars = require(rodustry:WaitForChild("core"):WaitForChild("Vars")) :: any
local Watching = require(rodustry:WaitForChild("view"):WaitForChild("Watching")) :: any

local WatchPad = {}

-- A stick that nobody holds isn't quite in its middle.
local REST = 0.2

local connections: { RBXScriptConnection } = {}
-- Where each stick is.
local sticks: { [string]: Vector3 } = {}

-- By the names of the buttons.
local DOES: { [string]: () -> () } = {
	ButtonL1 = function()
		Watching.step(-1)
	end,
	ButtonR1 = function()
		Watching.step(1)
	end,
	DPadLeft = function()
		Watching.step(-1)
	end,
	DPadRight = function()
		Watching.step(1)
	end,
	DPadUp = function()
		Vars.renderer:scaleCamera(1)
	end,
	DPadDown = function()
		Vars.renderer:scaleCamera(-1)
	end,
	ButtonB = Watching.back,
	ButtonY = Watching.playOrLeave,
}

local function fly()
	local x, y = 0, 0
	local menu = Core.scene:hasDialog()
	for _, at in sticks do
		if not menu and at.Magnitude > REST then
			x += at.X
			y += at.Y
		end
	end
	Watching.fly(math.clamp(x, -1, 1), math.clamp(y, -1, 1))
end

-- What is written on a button of the gamepad that is there.
local function called(key: Enum.KeyCode): string
	return (string.gsub(UserInputService:GetStringForKeyCode(key), "^Button", ""))
end

local function name()
	Watching.showKeys(if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		then {
			before = called(Enum.KeyCode.ButtonL1),
			after = called(Enum.KeyCode.ButtonR1),
			last = called(Enum.KeyCode.ButtonY),
		}
		else nil)
end

local function moved(input: InputObject)
	local key = input.KeyCode.Name
	if key == "Thumbstick1" or key == "Thumbstick2" then
		if GuiService.SelectedObject == nil then
			sticks[key] = input.Position
		else
			sticks[key] = nil
		end
		fly()
	end
end

local function began()
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			local does = DOES[input.KeyCode.Name]
			if does ~= nil and not processed and GuiService.SelectedObject == nil and not Core.scene:hasDialog() then
				does()
			end
		end)
	)
	table.insert(connections, UserInputService.InputChanged:Connect(moved))
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if input.KeyCode.Name == "Thumbstick1" or input.KeyCode.Name == "Thumbstick2" then
				sticks[input.KeyCode.Name] = nil
				fly()
			end
		end)
	)
	-- One that is unplugged as its stick is held says no more.
	table.insert(
		connections,
		UserInputService.GamepadDisconnected:Connect(function()
			table.clear(sticks)
			fly()
		end)
	)
	table.insert(connections, UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(name))
	name()
end

local function ended()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	table.clear(sticks)
end

function WatchPad.listen()
	Watching.began, Watching.ended = began, ended
end

return WatchPad
