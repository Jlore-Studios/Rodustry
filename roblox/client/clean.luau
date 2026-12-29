--!strict
-- Rodustry: original file (GPL-3.0).
-- Puts a draw list right after a frame that failed as it drew into it: the frame's draws are gone, and so is whatever it
-- had set for a while and never got to set back.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local graphics = arc:WaitForChild("graphics")
local Blending = require(graphics:WaitForChild("Blending")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Draw = require(graphics:WaitForChild("g2d"):WaitForChild("Draw")) :: any
local DrawList =
	require(ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("view"):WaitForChild("DrawList")) :: any
local Mat = require(arc:WaitForChild("math"):WaitForChild("Mat")) :: any
local ScissorStack = require(graphics:WaitForChild("g2d"):WaitForChild("ScissorStack")) :: any

local function clean(list: any)
	list:abandon()
	local before = Core.batch
	Core.batch = list
	-- It has no size to ask for, and an empty one raises.
	repeat
		local popped = pcall(ScissorStack.pop)
	until not popped
	Draw.zTransform(nil)
	Draw.trans(Mat.new())
	list:setShader(nil)
	list:setBlending(Blending.normal)
	Draw.reset()
	DrawList.who = nil
	DrawList.setPaint(nil)
	Core.batch = before
	list:begin()
end

return clean
