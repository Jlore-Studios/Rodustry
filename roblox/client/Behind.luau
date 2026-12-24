--!strict
-- Rodustry: original file (GPL-3.0).
-- How often the world is drawn while a dialog is over it. Every dialog lays black over the whole screen, of which a tenth of the
-- world's light comes through, or nothing. So the world can wait there for longer than for the interface's turn (Turns): what
-- stands in it moves on in each frame all the same (Stage), and what changes otherwise, as a shot, does so a few times a second.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local Core = require(arc:WaitForChild("Core")) :: any
local Dialog = require(arc:WaitForChild("scene"):WaitForChild("ui"):WaitForChild("Dialog")) :: any
local Obj = require(core:WaitForChild("java"):WaitForChild("Obj"))
local Styles = require(core:WaitForChild("ui"):WaitForChild("Styles")) :: any

local Behind = {}

-- For how many ticks at most the world isn't drawn: where some of it is seen, and where nothing is.
Behind.DIM, Behind.DARK = 8, 30

-- For how many ticks the world may wait now: 0 unless a dialog is there, all of it. One that comes or goes has actions.
function Behind.waits(): number
	local scene = Core.scene
	if scene == nil then
		return 0
	end
	local children = scene.root.children
	for i = children.size, 1, -1 do
		local dialog = children.items[i]
		if
			Obj.instanceOf(dialog, Dialog)
			and dialog.visibleField
			and dialog.color.a >= 1
			and dialog.actionsField.size == 0
		then
			local over = dialog.style.stageBackground
			if over ~= nil and over == Styles.black9 then
				return Behind.DIM
			elseif over ~= nil and over == Styles.black then
				return Behind.DARK
			end
		end
	end
	return 0
end

return Behind
