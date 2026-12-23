--!strict
-- Rodustry: original file (GPL-3.0).
-- What the player types, as characters. Roblox tells a game which keys go down, but not what they write: that depends on
-- the keyboard's layout, and on input methods. Only a TextBox knows. So while the game has a text field that takes keys, a
-- box that isn't seen has Roblox's focus, and what appears in it is what was typed.
--
-- The box always holds one character, MARK. Text beside it was typed or pasted, and when it is gone, it was a backspace.
local Typing = {}
Typing.__index = Typing

-- A space that doesn't break: nobody types it.
local MARK = utf8.char(0xA0)
local BACKSPACE = 8

export type Typing = typeof(setmetatable({} :: { box: TextBox, typed: (character: number) -> () }, Typing))

-- typed hears each character, by its code: a Java char, so one past U+FFFF comes as its two halves.
function Typing.new(parent: Instance, typed: (character: number) -> ()): Typing
	local gui = Instance.new("ScreenGui")
	gui.Name = "RodustryTyping"
	gui.ResetOnSpawn = false
	gui.Parent = parent
	local box = Instance.new("TextBox")
	box.BackgroundTransparency = 1
	box.TextTransparency = 1
	box.Size = UDim2.fromOffset(1, 1)
	box.ClearTextOnFocus = false
	-- Otherwise Enter would end it.
	box.MultiLine = true
	box.Text = MARK
	box.Parent = gui
	local self = setmetatable({ box = box, typed = typed }, Typing)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		self:changed()
	end)
	return self
end

function Typing.changed(self: Typing)
	local text = self.box.Text
	if text == MARK then
		return
	end
	local at = string.find(text, MARK, 1, true)
	local added = if at == nil then text else string.sub(text, 1, at - 1) .. string.sub(text, at + #MARK)
	-- This comes back here, with nothing to say.
	self:reset()
	if added == "" then
		self.typed(BACKSPACE)
	elseif added == "\n" or added == "\r" or added == "\t" then
		-- Keys that HostInput hears by themselves.
		return
	elseif utf8.len(added) ~= nil then
		for _, character in utf8.codes(added) do
			if character > 0xFFFF then
				self.typed(0xD800 + (character - 0x10000) // 0x400)
				self.typed(0xDC00 + (character - 0x10000) % 0x400)
			else
				self.typed(character)
			end
		end
	end
end

function Typing.reset(self: Typing)
	self.box.Text = MARK
	self.box.CursorPosition = #MARK + 1
end

function Typing.isOpen(self: Typing): boolean
	return self.box:IsFocused()
end

-- Takes or gives up Roblox's focus.
function Typing.setOpen(self: Typing, open: boolean)
	if open == self.box:IsFocused() then
		return
	elseif open then
		self:reset()
		self.box:CaptureFocus()
	else
		self.box:ReleaseFocus()
	end
end

return Typing
