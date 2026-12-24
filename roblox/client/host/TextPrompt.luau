--!strict
-- Rodustry: original file (GPL-3.0).
-- Asks for a text on a phone, as Android's dialog does for upstream (AndroidInput.getTextInput): the game's fields can't
-- be typed into there, with the keyboard over more than half of the screen. input is arc's Input.TextInput.
--
-- It is at the top, and low: of a small phone held sideways, some 110 pixels are free between Roblox's top bar and the
-- keyboard, and the buttons must be among them. So a text of more than two lines, as a server's can be, is under the
-- field, and the keyboard stays away until the player touches the field: it would lie over the text.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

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
local TEXT = 20
local FONT = Enum.Font.BuilderSansMedium
-- The most of a long text that is shown at once. The rest scrolls.
local TALL = 160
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
	object.Font = FONT
	object.TextSize = TEXT
	object.TextColor3 = WHITE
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
	-- Of a text that is wrapped, Roblox leaves out the lines that its label has no room for.
	local wide = WIDTH - 2 * PAD
	local texts: { { text: string, height: number } } = {}
	local tall = 0
	for _, text in { input.title, input.message } do
		if text ~= nil and text ~= "" then
			local lines = TextService:GetTextSize(text, TEXT, FONT, Vector2.new(wide, 1e5)).Y
			local height = math.max(LABEL, math.ceil(lines) + LABEL - TEXT)
			table.insert(texts, { text = text, height = height })
			tall += height
		end
	end
	local function tell(parent: Instance, x: number, y: number)
		for _, one in texts do
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.TextWrapped = true
			write(label, one.text)
			place(label, parent, x, y, wide, one.height)
			y += one.height
		end
	end
	local long = tall > 2 * LABEL
	local y = PAD
	if not long then
		tell(panel, PAD, y)
		y += tall
	end

	-- The field and its answers are side by side.
	local field = WIDTH - 2 * (BUTTON + PAD) - 2 * PAD
	local box = Instance.new("TextBox")
	box.BackgroundColor3 = FIELD
	box.ClearTextOnFocus = false
	-- Unwrapped, a text that is too long for the field moves along with the cursor.
	box.TextWrapped = false
	box.ClipsDescendants = true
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
	if long then
		local pane = Instance.new("ScrollingFrame")
		pane.BackgroundTransparency = 1
		pane.ScrollBarThickness = PAD
		pane.CanvasSize = UDim2.fromOffset(wide, tall)
		place(pane, panel, PAD, y, wide + PAD, math.min(tall, TALL))
		tell(pane, 0, 0)
		y += math.min(tall, TALL) + PAD
	end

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
	-- What isn't taken can't be written, and OK is only there for what is, as in Android's.
	local function check()
		local text = allowed(input, box.Text)
		if text ~= box.Text then
			box.Text = text
		end
		ok.TextTransparency = if input.allowEmpty or string.find(text, "%S") ~= nil then 0 else 0.6
	end
	box:GetPropertyChangedSignal("Text"):Connect(check)
	check()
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
	if not long then
		box:CaptureFocus()
	end
end

return TextPrompt
