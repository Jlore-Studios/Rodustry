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

-- A place whose x is below zero is that far from the right, and so is a width.
local function place(object: GuiObject, parent: Instance, x: number, y: number, width: number, height: number)
	object.Position = UDim2.new(if x < 0 then 1 else 0, x, 0, y)
	object.Size = UDim2.new(if width <= 0 then 1 else 0, width, 0, height)
	object.BorderSizePixel = 0
	object.Parent = parent
end

-- How high a label is for all the lines of its text: Roblox leaves out those that it has no room for.
local function heightOf(text: string?, width: number): number
	if text == nil or text == "" then
		return 0
	end
	local lines = TextService:GetTextSize(text, TextSize.of(TEXT), FONT, Vector2.new(width, 1e5)).Y
	-- With another Text Size than Medium in Roblox's settings a line is TEXT to a fraction of a pixel.
	return math.ceil(lines / TEXT - 0.2) * LABEL
end

local function write(object: any, text: string)
	object.Text = text
	object.Font = FONT
	object.TextSize = TextSize.of(TEXT)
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
	local insets = Core.graphics:getSafeInsets()
	local wide = math.min(WIDTH, Core.graphics:getWidth() - insets[1] - insets[2]) - 2 * PAD
	local title, message = heightOf(input.title, wide), heightOf(input.message, wide)
	-- What the keyboard leaves no room for above the field is under it, and scrolls.
	local long = math.max(title, message) > 2 * LABEL
	if not long and message > 0 and title + message > 2 * LABEL then
		-- There is no room for both.
		title = 0
	end
	local function tell(parent: Instance, x: number, y: number, width: number)
		for _, one in { { input.title, title }, { input.message, message } } :: { { any } } do
			if one[2] > 0 then
				local label = Instance.new("TextLabel")
				label.BackgroundTransparency = 1
				label.TextWrapped = true
				write(label, one[1])
				place(label, parent, x, y, width, one[2])
				y += one[2]
			end
		end
	end
	local y = PAD
	if not long then
		tell(panel, PAD, y, -2 * PAD)
		y += title + message
	end

	-- The field and its answers are side by side.
	local answers = 2 * (BUTTON + PAD)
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
	place(box, panel, PAD, y, -answers - 2 * PAD, height)

	local cancel, ok = Instance.new("TextButton"), Instance.new("TextButton")
	cancel.BackgroundColor3, ok.BackgroundColor3 = FIELD, FIELD
	write(cancel, Core.bundle:get("cancel"))
	write(ok, Core.bundle:get("ok"))
	place(cancel, panel, -answers, y, BUTTON, LINE)
	place(ok, panel, -BUTTON - PAD, y, BUTTON, LINE)
	y += height + PAD
	if long then
		local pane = Instance.new("ScrollingFrame")
		pane.BackgroundTransparency = 1
		pane.ScrollBarThickness = PAD
		local tall = title + message
		pane.CanvasSize = UDim2.fromOffset(wide, tall)
		place(pane, panel, PAD, y, -PAD, math.min(tall, TALL))
		tell(pane, 0, 0, wide)
		y += math.min(tall, TALL) + PAD
	end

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
