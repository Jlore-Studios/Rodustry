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
local TextSize = require("../TextSize")

local TextPrompt = {}
TextPrompt.__index = TextPrompt

export type TextPrompt = typeof(setmetatable(
	{} :: { parent: Instance, gui: ScreenGui?, cancel: (() -> ())? },
	TextPrompt
))

-- As wide as the screen, but no wider than this.
local WIDTH = 600
local LINE = 40
local LABEL = 24
-- How wide a character of a label is at most, on average.
local CHARACTER = 10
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

-- A place whose x is below zero is that far from the right, and so is a width.
local function place(object: GuiObject, parent: Instance, x: number, y: number, width: number, height: number)
	object.Position = UDim2.new(if x < 0 then 1 else 0, x, 0, y)
	object.Size = UDim2.new(if width <= 0 then 1 else 0, width, 0, height)
	object.BorderSizePixel = 0
	object.Parent = parent
end

-- How many lines a text takes.
local function linesOf(text: string?): number
	if text == nil or text == "" then
		return 0
	end
	local insets = Core.graphics:getSafeInsets()
	local width = math.min(WIDTH, Core.graphics:getWidth() - insets[1] - insets[2]) - 2 * PAD
	local lines = 0
	for _, line in string.split(text, "\n") do
		lines += math.max(1, math.ceil((utf8.len(line) or #line) * CHARACTER / width))
	end
	return lines
end

local function write(object: any, text: string)
	object.Text = text
	object.Font = Enum.Font.BuilderSansMedium
	object.TextSize = TextSize.of(20)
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
	local title, message = linesOf(input.title), linesOf(input.message)
	if message > 0 and title + message > 2 then
		-- There is no room for both.
		title = 0
	end
	for _, one in { { input.title, title }, { input.message, message } } :: { { any } } do
		if one[2] > 0 then
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			write(label, one[1])
			place(label, panel, PAD, y, -2 * PAD, one[2] * LABEL)
			y += one[2] * LABEL
		end
	end

	-- The field and its answers are side by side.
	local answers = 2 * (BUTTON + PAD)
	local box = Instance.new("TextBox")
	box.BackgroundColor3 = FIELD
	box.ClearTextOnFocus = false
	box.MultiLine = input.multiline
	box.TextXAlignment = Enum.TextXAlignment.Left
	write(box, input.text)
	local height = if input.multiline then 2 * LINE else LINE
	place(box, panel, PAD, y, -answers - 2 * PAD, height)

	local cancel, ok = Instance.new("TextButton"), Instance.new("TextButton")
	cancel.BackgroundColor3, ok.BackgroundColor3 = FIELD, FIELD
	write(cancel, Core.bundle:get("cancel"))
	write(ok, Core.bundle:get("ok"))
	place(cancel, panel, -answers, y, BUTTON, LINE)
	place(ok, panel, -BUTTON - PAD, y, BUTTON, LINE)
	y += height + PAD

	place(panel, gui, 0, 0, 0, y)
	local widest = Instance.new("UISizeConstraint")
	widest.MaxSize = Vector2.new(WIDTH, math.huge)
	widest.Parent = panel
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
