--!strict
-- Rodustry: original file (GPL-3.0).
-- Asks for a text on a phone, as Android's dialog does for upstream (AndroidInput.getTextInput): the game's fields can't
-- be typed into there, with the keyboard over more than half of the screen. input is arc's Input.TextInput.
--
-- It is at the top, and low: of a small phone held sideways, some 110 pixels are free between Roblox's top bar and the
-- keyboard, and the buttons must be among them.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local arc = ReplicatedStorage:WaitForChild("Rodustry"):WaitForChild("core"):WaitForChild("arc")
local Core = require(arc:WaitForChild("Core")) :: any

local TextPrompt = {}
TextPrompt.__index = TextPrompt

export type TextPrompt = typeof(setmetatable(
	{} :: { parent: Instance, gui: ScreenGui?, cancel: (() -> ())? },
	TextPrompt
))

local WIDTH = 600
local LINE = 40
local LABEL = 24
local BUTTON = 90
local PAD = 8
local BACK = Color3.fromRGB(37, 37, 48)
local FIELD = Color3.fromRGB(20, 20, 26)
local WHITE = Color3.new(1, 1, 1)
-- In front of the game's own interface.
local ORDER = 100

-- parent: the player's PlayerGui.
function TextPrompt.new(parent: Instance): TextPrompt
	return setmetatable({ parent = parent, gui = nil :: ScreenGui?, cancel = nil :: (() -> ())? }, TextPrompt)
end

function TextPrompt.isOpen(self: TextPrompt): boolean
	return self.gui ~= nil
end

function TextPrompt.close(self: TextPrompt)
	local gui = self.gui
	self.gui = nil
	if gui ~= nil then
		gui:Destroy()
	end
end

-- What of a text the asker takes: digits, for a number, and so many characters at most.
local function allowed(input: any, text: string): string
	if input.numeric then
		text = string.gsub(text, "%D", "")
	end
	if utf8.len(text) == nil then
		return ""
	end
	local over = if input.maxLength >= 0 then utf8.offset(text, input.maxLength + 1) else nil
	return if over ~= nil then string.sub(text, 1, over - 1) else text
end

local function place(object: GuiObject, parent: Instance, x: number, y: number, width: number, height: number)
	object.Position = UDim2.fromOffset(x, y)
	object.Size = UDim2.fromOffset(width, height)
	object.BorderSizePixel = 0
	object.Parent = parent
end

local function write(object: any, text: string)
	object.Text = text
	object.Font = Enum.Font.BuilderSansMedium
	object.TextSize = 20
	object.TextColor3 = WHITE
	object.TextWrapped = true
end

function TextPrompt.ask(self: TextPrompt, input: any)
	-- There is room for one. Who asked before must hear that no answer comes: the chat stays open until then.
	if self.gui ~= nil and self.cancel ~= nil then
		self.cancel()
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "RodustryPrompt"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = ORDER
	self.gui = gui

	local panel = Instance.new("Frame")
	panel.BackgroundColor3 = BACK
	local y = PAD
	for _, text in { input.title, input.message } do
		if text ~= nil and text ~= "" then
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			write(label, text)
			place(label, panel, PAD, y, WIDTH - 2 * PAD, LABEL)
			y += LABEL
		end
	end

	-- The field and its answers are side by side.
	local field = WIDTH - 2 * (BUTTON + PAD) - 2 * PAD
	local box = Instance.new("TextBox")
	box.BackgroundColor3 = FIELD
	box.ClearTextOnFocus = false
	box.MultiLine = input.multiline
	box.TextXAlignment = Enum.TextXAlignment.Left
	write(box, input.text)
	local height = if input.multiline then 2 * LINE else LINE
	place(box, panel, PAD, y, field, height)

	local cancel, ok = Instance.new("TextButton"), Instance.new("TextButton")
	cancel.BackgroundColor3, ok.BackgroundColor3 = FIELD, FIELD
	write(cancel, Core.bundle:get("cancel"))
	write(ok, Core.bundle:get("ok"))
	place(cancel, panel, field + 2 * PAD, y, BUTTON, LINE)
	place(ok, panel, field + 3 * PAD + BUTTON, y, BUTTON, LINE)
	y += height + PAD

	place(panel, gui, 0, 0, WIDTH, y)
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.fromScale(0.5, 0)

	-- An answer is given once, in the game's own time.
	local function answer(run: () -> ())
		if self.gui == gui then
			self:close()
			Core.app:post(run)
		end
	end
	local function accept()
		local text = allowed(input, box.Text)
		if input.allowEmpty or string.find(text, "%S") ~= nil then
			answer(function()
				input.accepted(text)
			end)
		end
	end
	ok.Activated:Connect(accept)
	local function giveUp()
		answer(function()
			input.canceled()
		end)
	end
	self.cancel = giveUp
	cancel.Activated:Connect(giveUp)
	box.FocusLost:Connect(function(enter: boolean)
		if enter then
			accept()
		end
	end)
	gui.Parent = self.parent
	box:CaptureFocus()
end

return TextPrompt
