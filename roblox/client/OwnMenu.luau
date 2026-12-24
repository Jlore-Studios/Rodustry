--!strict
-- Rodustry: original file (GPL-3.0).
-- What a player finds in Roblox's own menu, and what the game makes of it.
--
--   OwnMenu.follow()      once Vars has its renderer
--
-- Reset Character is a new unit from the core, as the game's key for that gives: there is no character. And with Reduce Motion the
-- view doesn't shake.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local Core = require(core:WaitForChild("arc"):WaitForChild("Core")) :: any
local Call = require(core:WaitForChild("gen"):WaitForChild("Call")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local OwnMenu = {}

-- How often Roblox's scripts are asked, and how many seconds are between two times: they may start after the game's.
OwnMenu.TRIES, OwnMenu.PAUSE = 10, 1

-- As DesktopInput does for its key.
local function reset()
	if Vars.state:isGame() and not Vars.state:isPaused() and not Vars.player:dead() then
		Call.unitClear(Vars.player)
	end
end

function OwnMenu.follow()
	local renderer = Vars.renderer
	local shake = renderer.shake
	function renderer.shake(self: any, intensity: number, duration: number)
		if not GuiService.ReducedMotionEnabled then
			shake(self, intensity, duration)
		end
	end

	local pressed = Instance.new("BindableEvent")
	pressed.Event:Connect(function()
		-- In the game's own time.
		Core.app:post(reset)
	end)
	task.spawn(function()
		for _ = 1, OwnMenu.TRIES do
			if pcall(StarterGui.SetCore, StarterGui, "ResetButtonCallback", pressed) then
				return
			end
			task.wait(OwnMenu.PAUSE)
		end
	end)
end

return OwnMenu
