--!strict
-- Rodustry: original file (GPL-3.0).
-- A character of a font, or a text of several, as Roblox's objects, for both backends: a TextLabel, with a stroke for the font's border and a
-- second one behind it for its shadow. A character that is an image (an icon) has only its name here.
local Backend = require("./Backend")
local TextSize = require("../TextSize")

local Letters = {}

-- What is in a font for a character it lacks.
Letters.LACKING = "□"

-- Upstream's font has runes of its own for some of the Canadian syllabics, which its secret texts are in: the name of Serpulo's sector 27
-- and the threat it is. Roblox's fonts have none of these, and show boxes. Here is what of theirs looks most like each rune.
local RUNES: { [number]: string } = {
	[0x142C] = "]",
	[0x142D] = "L·",
	[0x1430] = "[",
	[0x1432] = "L'",
	[0x1434] = "C",
	[0x1436] = "G",
	[0x143E] = "U",
	[0x1440] = "L",
	[0x1448] = "7",
	[0x1453] = "·J",
	[0x145A] = "S",
	[0x145C] = "J",
	[0x146B] = "Z",
	[0x1485] = "||",
	[0x1486] = ":",
}

-- What Roblox is to write for a character. 0 is the one that a font lacks.
function Letters.of(code: number): string
	return if code == 0 then Letters.LACKING else RUNES[code] or utf8.char(code)
end

export type Letter = {
	-- The outermost: the shadow if there is one, or the character.
	object: TextLabel,
	text: TextLabel,
	shadow: TextLabel?,
	border: UIStroke?,
	-- What color last told it.
	color: Color3?,
	alpha: number?,
}

-- The image a character is, for one of upstream's icons.
function Letters.image(look: Backend.Look): string?
	local images = look.font.face.images
	return if images ~= nil and look.text == nil then images(look.code) else nil
end

local function newText(look: Backend.Look): TextLabel
	local label = Instance.new("TextLabel")
	Letters.plain(label)
	label.Text = look.text or Letters.of(look.code or 0)
	label.Font = look.font.face.font
	label.TextWrapped = false
	return label
end

-- An object that shows nothing of its own, hears nothing, and isn't there yet.
function Letters.plain(object: GuiObject)
	object.BackgroundTransparency = 1
	object.BorderSizePixel = 0
	-- The game finds what is under the mouse by itself (HostInput).
	object.Active = false
	object.Visible = false
end

function Letters.new(look: Backend.Look): Letter
	local text = newText(look)
	local letter: Letter = { object = text, text = text, shadow = nil, border = nil, color = nil, alpha = nil }
	local parameter = look.font.parameter
	if parameter.borderWidth > 0 then
		local border = Instance.new("UIStroke")
		border.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		border.Parent = text
		letter.border = border
	end
	if parameter.shadowOffsetY ~= 0 then
		-- A child is always in front of its parent, so the shadow holds the character.
		local shadow = newText(look)
		text.Visible = true
		text.Parent = shadow
		letter.shadow, letter.object = shadow, shadow
	end
	return letter
end

-- Has the letter be another text.
function Letters.say(letter: Letter, text: string)
	letter.text.Text = text
	if letter.shadow ~= nil then
		letter.shadow.Text = text
	end
end

-- How wide a character's border is in a box that is height pixels high.
function Letters.border(look: Backend.Look, height: number): number
	local parameter = look.font.parameter
	return parameter.borderWidth * height / look.font.face.boxHeight(parameter.size)
end

-- How far below a character its font has the shadow, in a box that is height pixels high. 0 without one.
function Letters.down(look: Backend.Look, height: number): number
	local parameter = look.font.parameter
	if parameter.shadowOffsetY == 0 then
		return 0
	end
	return math.max(1, math.round(parameter.shadowOffsetY * height / look.font.face.boxHeight(parameter.size)))
end

-- The size of the letter, and of what is drawn around it, in a box that is height pixels high. Returns how far its shadow
-- is below it: the shadow is what is placed.
function Letters.fit(letter: Letter, look: Backend.Look, height: number): number
	local parameter, face = look.font.parameter, look.font.face
	-- How much larger the box is than the font's own.
	local scale = height / face.boxHeight(parameter.size)
	local size = TextSize.of(parameter.size * face.line * scale)
	letter.text.TextSize = size
	if letter.border ~= nil then
		letter.border.Thickness = Letters.border(look, height)
	end
	if letter.shadow == nil then
		return 0
	end
	letter.shadow.TextSize = size
	local down = Letters.down(look, height)
	letter.text.Size = UDim2.fromScale(1, 1)
	letter.text.Position = UDim2.fromOffset(0, -down)
	return down
end

-- What is drawn around a letter is part of its glyph upstream, so the text's color multiplies it too.
function Letters.tinted(around: any, color: Color3): Color3
	return Color3.new(around.r * color.R, around.g * color.G, around.b * color.B)
end

-- Only what is another is told: a text that fades keeps its color, and one that flashes is as clear as before.
function Letters.color(letter: Letter, look: Backend.Look, color: Color3, alpha: number)
	local text, border, shadow, parameter = letter.text, letter.border, letter.shadow, look.font.parameter
	if color ~= letter.color then
		letter.color = color
		text.TextColor3 = color
		if border ~= nil then
			border.Color = Letters.tinted(parameter.borderColor, color)
		end
		if shadow ~= nil then
			shadow.TextColor3 = Letters.tinted(parameter.shadowColor, color)
		end
	end
	if alpha ~= letter.alpha then
		letter.alpha = alpha
		text.TextTransparency = 1 - alpha
		if border ~= nil then
			border.Transparency = 1 - alpha
		end
		if shadow ~= nil then
			shadow.TextTransparency = 1 - alpha * parameter.shadowColor.a
		end
	end
end

return Letters
