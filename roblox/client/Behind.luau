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

-- For how many ticks at least the world isn't drawn then, and while a dialog fades in, which takes some six.
Behind.WAITS, Behind.OPENS = 30, 15

-- Whether nothing in the world moves, and nobody else is there who could change it.
local function rests(): boolean
	return Vars.state:isPaused() and (not Vars.net:client() or Groups.player:size() <= 1)
end

-- Whether a dialog hides all that is behind it but for a tenth of its light, or more, once it is there.
local function covers(dialog: any): boolean
	local over = dialog.style.stageBackground
	return dialog.visibleField and over ~= nil and (over == Styles.black9 or over == Styles.black)
end

-- The dialog in front of the others, or nil. One that goes doesn't count.
local function front(): any
	local scene = Core.scene
	if scene == nil then
		return nil
	end
	local children = scene.root.children
	for i = children.size, 1, -1 do
		local dialog = children.items[i]
		if
			Obj.instanceOf(dialog, Dialog)
			and covers(dialog)
			-- What Dialog.hide has it take no more presses by.
			and not dialog.captureListeners:contains(dialog.ignoreTouchDown, true)
		then
			return dialog
		end
	end
	return nil
end

-- The dialog that all else is behind, if it is there, all of it: one that comes has actions.
function Behind.cover(): any
	local dialog = front()
	return if dialog ~= nil and dialog.color.a >= 1 and dialog.actionsField.size == 0 then dialog else nil
end

-- For how many ticks the world waits now behind a dialog that is there: 0 without one.
function Behind.waits(): number
	return if Behind.cover() == nil then 0 elseif rests() then math.huge else Behind.WAITS
end

-- And while one comes. What moves glides on meanwhile, and the frames are the dialog's, which is made in them.
function Behind.opens(): number
	local dialog = front()
	return if dialog ~= nil and dialog.actionsField.size > 0 then Behind.OPENS else 0
end

return Behind
