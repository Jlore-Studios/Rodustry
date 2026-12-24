--!strict
-- Rodustry: original file (GPL-3.0).
-- A way out of every screen for a player with fingers. Upstream leaves some to a phone's back key, and Roblox's phones have
-- none.
--
--   WayOut.add()      once Vars.ui has its hud
--   WayOut.give()     before the scene acts, each frame
--
-- A dialog that the back key closes, and that has no button for it, gets a Back button, which does what the key does. The
-- menu's button stays where a map's processors hide the rest of the game's interface, as upstream has it on iOS.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local core = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core")
local arc = core:WaitForChild("arc")
local scene = arc:WaitForChild("scene")
local Button = require(scene:WaitForChild("ui"):WaitForChild("Button")) :: any
local Core = require(arc:WaitForChild("Core")) :: any
local Dialog = require(scene:WaitForChild("ui"):WaitForChild("Dialog")) :: any
local Group = require(scene:WaitForChild("Group")) :: any
local Icon = require(core:WaitForChild("gen"):WaitForChild("Icon")) :: any
local InputEvent = require(scene:WaitForChild("event"):WaitForChild("InputEvent")) :: any
local KeyCode = require(arc:WaitForChild("input"):WaitForChild("KeyCode")) :: any
local Label = require(scene:WaitForChild("ui"):WaitForChild("Label")) :: any
local Obj = require(core:WaitForChild("java"):WaitForChild("Obj")) :: any
local Vars = require(core:WaitForChild("Vars")) :: any

local WayOut = {}

-- What upstream has on the buttons that only close a dialog.
local CLOSING = { "ok", "back", "close", "cancel" }

-- The dialogs that were looked at.
local known: { [any]: boolean } = setmetatable({} :: any, { __mode = "k" })

function WayOut.add()
	if Vars.mobile then
		Core.scene:find("mobile buttons"):visible(function(): boolean
			return true
		end)
	end
end

local function closes(element: any, words: { [string]: boolean }, button: boolean): boolean
	if Obj.instanceOf(element, Label) then
		return button and words[element:getText()] == true
	end
	if not Obj.instanceOf(element, Group) then
		return false
	end
	local within = button or Obj.instanceOf(element, Button)
	for _, child in element:getChildren() do
		if closes(child, words, within) then
			return true
		end
	end
	return false
end

local function back(dialog: any)
	local event = InputEvent.new()
	event.type = InputEvent.InputEventType.keyDown
	event.keyCode = KeyCode.back
	dialog:fire(event)
end

function WayOut.give()
	if not Vars.mobile or Core.scene == nil then
		return
	end
	for _, dialog in Core.scene.root:getChildren() do
		if not Obj.instanceOf(dialog, Dialog) or not dialog.closesOnBack or known[dialog] then
			continue
		end
		known[dialog] = true
		if not dialog.buttons:getChildren():isEmpty() then
			continue
		end
		local words: { [string]: boolean } = {}
		for _, key in CLOSING do
			words[Core.bundle:get(key)] = true
		end
		if not closes(dialog.cont, words, false) then
			dialog.buttons
				:button("@back", Icon.left, function()
					back(dialog)
				end)
				:size(210, 64)
			dialog:pack()
			dialog:centerWindow()
		end
	end
end

return WayOut
