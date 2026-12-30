--!strict
-- Rodustry: original file (GPL-3.0).
-- How often the world is drawn while a dialog is over it. Every dialog lays black over the whole screen, of which a tenth of the
-- world's light comes through, or nothing, and what a player looks at is the dialog. So the world stands still there: it is drawn once
-- when the dialog has faded in, without its weather and its effects (Reach.plain), and then twice a second at most. Nothing glides on
-- between two of those (Stage.between). A world that is paused and has nobody else in it isn't drawn again at all. Once the dialog
-- begins to go, all is there again in the same frame.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local Core = require(arc:WaitForChild("Core")) :: any
local Dialog = require(arc:WaitForChild("scene"):WaitForChild("ui"):WaitForChild("Dialog")) :: any
local Groups = require(core:WaitForChild("gen"):WaitForChild("Groups")) :: any
local Obj = require(core:WaitForChild("java"):WaitForChild("Obj"))
local Styles = require(core:WaitForChild("ui"):WaitForChild("Styles")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local Behind = {}

-- For how many ticks at least the world isn't drawn then.
Behind.WAITS = 30

-- Whether nothing in the world moves, and nobody else is there who could change it.
local function rests(): boolean
	return Vars.state:isPaused() and (not Vars.net:client() or Groups.player:size() <= 1)
end

-- For how many ticks the world waits now: 0 unless a dialog is there, all of it. One that comes or goes has actions.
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
			if over ~= nil and (over == Styles.black9 or over == Styles.black) then
				return if rests() then math.huge else Behind.WAITS
			end
		end
	end
	return 0
end

return Behind
