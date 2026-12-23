--!strict
-- Rodustry: original file (GPL-3.0).
-- Whose turn a frame is. Drawing the world and drawing the interface are each a large part of a frame, and neither has to
-- be done in every one: Stage has the world glide in every other frame, and Screen has the interface stand. Each has its
-- turn while the other rests, so that all frames take about as long.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local Core = require(arc:WaitForChild("Core")) :: any

local Turns = {}

-- The longest that either rests, in seconds: with fewer than 14 frames a second both have each.
Turns.LONGEST = 1 / 7

-- Whether a key, a button or a finger went down or up, or a wheel turned, in this frame. Then nothing waits.
function Turns.pressed(): boolean
	local keyboard = Core.input:getKeyboard()
	return keyboard.justPressed.size > 0 or keyboard.justReleased.size > 0 or keyboard.axes.size > 0
end

return Turns
