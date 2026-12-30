--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's name (arc's KeyCode) for each of Roblox's keys, by its name in Enum.KeyCode. The keypad's digits are the same
-- keys as the row's, as on upstream's desktop. A key that isn't here is "unknown".
--
-- Two keys are the engine's own, whatever a game does: Escape opens Roblox's menu, and F9 its console. So Backspace and Backquote,
-- the key under Escape, which upstream binds to nothing, go back where upstream has Escape, when no text is being written (HostInput).
local Keys: { [string]: string } = {
	Backspace = "backspace",
	Tab = "tab",
	Return = "enter",
	KeypadEnter = "enter",
	Escape = "escape",
	Space = "space",

	Zero = "num0",
	One = "num1",
	Two = "num2",
	Three = "num3",
	Four = "num4",
	Five = "num5",
	Six = "num6",
	Seven = "num7",
	Eight = "num8",
	Nine = "num9",
	KeypadZero = "num0",
	KeypadOne = "num1",
	KeypadTwo = "num2",
	KeypadThree = "num3",
	KeypadFour = "num4",
	KeypadFive = "num5",
	KeypadSix = "num6",
	KeypadSeven = "num7",
	KeypadEight = "num8",
	KeypadNine = "num9",
	KeypadPlus = "plus",
	KeypadMinus = "minus",
	KeypadMultiply = "asterisk",
	KeypadDivide = "slash",
	KeypadPeriod = "period",
	KeypadEquals = "equals",

	Comma = "comma",
	Period = "period",
	Slash = "slash",
	BackSlash = "backslash",
	Semicolon = "semicolon",
	Quote = "apostrophe",
	Equals = "equals",
	Minus = "minus",
	LeftBracket = "leftBracket",
	RightBracket = "rightBracket",
	Backquote = "backtick",
	Colon = "colon",
	At = "at",
	Plus = "plus",
	Asterisk = "asterisk",

	LeftShift = "shiftLeft",
	RightShift = "shiftRight",
	LeftControl = "controlLeft",
	RightControl = "controlRight",
	LeftAlt = "altLeft",
	RightAlt = "altRight",
	LeftMeta = "sym",
	LeftSuper = "sym",
	RightMeta = "sym",
	RightSuper = "sym",
	CapsLock = "capsLock",
	ScrollLock = "scrollLock",
	Print = "printScreen",
	Pause = "pause",
	Insert = "insert",
	Delete = "del",
	Home = "home",
	End = "end",
	PageUp = "pageUp",
	PageDown = "pageDown",
	Right = "right",
	Left = "left",
	Down = "down",
	Up = "up",
	Power = "power",
	Menu = "application",
	Clear = "clear",
}
for letter = string.byte("A"), string.byte("Z") do
	Keys[string.char(letter)] = string.char(letter + 32)
end
for number = 1, 12 do
	Keys[`F{number}`] = `f{number}`
end

return table.freeze(Keys)
