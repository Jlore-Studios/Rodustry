--!strict
-- Rodustry: original file (GPL-3.0).
--
-- How wide a dialog's list may be. Upstream counts a list's columns by the whole window, though a dialog lies within the
-- scene's margins. Beside a phone's notch the list then has a column more than it has room for, and since such a list
-- doesn't move sideways, its cards are cut off at both of its ends. Without margins this is the window's width.

local Core = require("../arc/Core")
local Num = require("../java/Num")

local f32 = Num.f32

local Room = {}

function Room.width(): number
	local scene = Core.scene
	return f32(f32(Core.graphics:getWidth() - scene.marginLeft) - scene.marginRight)
end

return Room
