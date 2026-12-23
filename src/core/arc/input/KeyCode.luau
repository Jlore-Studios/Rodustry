--!strict
-- Rodustry: derived from Arc arc-core/src/arc/input/KeyCode.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: cached names are kept beside the constants.

-- Enum for storing input codes of mouse, keyboard and controllers. A JavaEnum whose constants also have type, value (the
-- display name; name is the constant's own), axis and Java's methods, through their metatable. all is values(), in
-- ordinal order: iterate that. The constant end is KeyCode["end"], since end is a Luau keyword.
--
-- The constants are frozen, so the names getName() caches are in a table of their own.
local Core = require("../Core")
local JavaEnum = require("../../java/JavaEnum")

local KeyType = table.freeze({
	key = JavaEnum.value("key", 0),
	mouse = JavaEnum.value("mouse", 1),
	controller = JavaEnum.value("controller", 2),
	scroll = JavaEnum.value("scroll", 3),
})

export type KeyCode = any

local KeyCode: { [string]: any } = {}

local Methods = {}
Methods.__index = Methods

local cachedNames: { [KeyCode]: string } = {}

local function value(name: string, ordinal: number, type_: JavaEnum.Value, display: string, axis: boolean?): KeyCode
	return table.freeze(
		setmetatable({ name = name, ordinal = ordinal, type = type_, value = display, axis = axis == true }, Methods)
	)
end

--controller general
KeyCode.controllerA = value("controllerA", 0, KeyType.controller, "A")
KeyCode.controllerB = value("controllerB", 1, KeyType.controller, "B")
KeyCode.controllerX = value("controllerX", 2, KeyType.controller, "X")
KeyCode.controllerY = value("controllerY", 3, KeyType.controller, "Y")
KeyCode.controllerGuide = value("controllerGuide", 4, KeyType.controller, "Guide")
KeyCode.controllerLBumper = value("controllerLBumper", 5, KeyType.controller, "L Bumper")
KeyCode.controllerRBumper = value("controllerRBumper", 6, KeyType.controller, "R Bumper")
KeyCode.controllerBack = value("controllerBack", 7, KeyType.controller, "Back")
KeyCode.controllerStart = value("controllerStart", 8, KeyType.controller, "Start")
KeyCode.controllerLStick = value("controllerLStick", 9, KeyType.controller, "L Stick")
KeyCode.controllerRStick = value("controllerRStick", 10, KeyType.controller, "R Stick")
--pov
KeyCode.controllerdPadUp = value("controllerdPadUp", 11, KeyType.controller, "D-Pad Up")
KeyCode.controllerdPadDown = value("controllerdPadDown", 12, KeyType.controller, "D-Pad Down")
KeyCode.controllerdPadLeft = value("controllerdPadLeft", 13, KeyType.controller, "D-Pad Left")
KeyCode.controllerdPadRight = value("controllerdPadRight", 14, KeyType.controller, "D-Pad Right")
--controller axes
KeyCode.controllerLTrigger = value("controllerLTrigger", 15, KeyType.controller, "L Trigger", true)
KeyCode.controllerRTrigger = value("controllerRTrigger", 16, KeyType.controller, "R Trigger", true)
KeyCode.controllerLStickYAxis = value("controllerLStickYAxis", 17, KeyType.controller, "L Stick Y Axis", true)
KeyCode.controllerLStickXAxis = value("controllerLStickXAxis", 18, KeyType.controller, "L Stick X Axis", true)
KeyCode.controllerRStickYAxis = value("controllerRStickYAxis", 19, KeyType.controller, "R Stick Y Axis", true)
KeyCode.controllerRStickXAxis = value("controllerRStickXAxis", 20, KeyType.controller, "R Stick X Axis", true)
--mouse
KeyCode.mouseLeft = value("mouseLeft", 21, KeyType.mouse, "Mouse Left")
KeyCode.mouseRight = value("mouseRight", 22, KeyType.mouse, "Mouse Right")
KeyCode.mouseMiddle = value("mouseMiddle", 23, KeyType.mouse, "Mouse Middle")
KeyCode.mouseBack = value("mouseBack", 24, KeyType.mouse, "Mouse Back")
KeyCode.mouseForward = value("mouseForward", 25, KeyType.mouse, "Mouse Forward")
--scroll
KeyCode.scroll = value("scroll", 26, KeyType.scroll, "Scrollwheel", true)
--keyboard
KeyCode.anyKey = value("anyKey", 27, KeyType.key, "Any Key")
KeyCode.num0 = value("num0", 28, KeyType.key, "0")
KeyCode.num1 = value("num1", 29, KeyType.key, "1")
KeyCode.num2 = value("num2", 30, KeyType.key, "2")
KeyCode.num3 = value("num3", 31, KeyType.key, "3")
KeyCode.num4 = value("num4", 32, KeyType.key, "4")
KeyCode.num5 = value("num5", 33, KeyType.key, "5")
KeyCode.num6 = value("num6", 34, KeyType.key, "6")
KeyCode.num7 = value("num7", 35, KeyType.key, "7")
KeyCode.num8 = value("num8", 36, KeyType.key, "8")
KeyCode.num9 = value("num9", 37, KeyType.key, "9")
KeyCode.a = value("a", 38, KeyType.key, "A")
KeyCode.altLeft = value("altLeft", 39, KeyType.key, "L-Alt")
KeyCode.altRight = value("altRight", 40, KeyType.key, "R-Alt")
KeyCode.apostrophe = value("apostrophe", 41, KeyType.key, "'")
KeyCode.at = value("at", 42, KeyType.key, "@")
KeyCode.b = value("b", 43, KeyType.key, "B")
KeyCode.back = value("back", 44, KeyType.key, "Back")
KeyCode.backslash = value("backslash", 45, KeyType.key, "\\")
KeyCode.c = value("c", 46, KeyType.key, "C")
KeyCode.call = value("call", 47, KeyType.key, "Call")
KeyCode.camera = value("camera", 48, KeyType.key, "Camera")
KeyCode.clear = value("clear", 49, KeyType.key, "Clear")
KeyCode.comma = value("comma", 50, KeyType.key, ",")
KeyCode.d = value("d", 51, KeyType.key, "D")
KeyCode.del = value("del", 52, KeyType.key, "Delete")
KeyCode.backspace = value("backspace", 53, KeyType.key, "Delete")
KeyCode.forwardDel = value("forwardDel", 54, KeyType.key, "Forward Delete")
KeyCode.dpadCenter = value("dpadCenter", 55, KeyType.key, "Center")
KeyCode.dpadDown = value("dpadDown", 56, KeyType.key, "Down")
KeyCode.dpadLeft = value("dpadLeft", 57, KeyType.key, "Left")
KeyCode.dpadRight = value("dpadRight", 58, KeyType.key, "Right")
KeyCode.dpadUp = value("dpadUp", 59, KeyType.key, "Up")
KeyCode.center = value("center", 60, KeyType.key, "Center")
KeyCode.down = value("down", 61, KeyType.key, "Down")
KeyCode.left = value("left", 62, KeyType.key, "Left")
KeyCode.right = value("right", 63, KeyType.key, "Right")
KeyCode.up = value("up", 64, KeyType.key, "Up")
KeyCode.e = value("e", 65, KeyType.key, "E")
KeyCode.endcall = value("endcall", 66, KeyType.key, "End Call")
KeyCode.enter = value("enter", 67, KeyType.key, "Enter")
KeyCode.envelope = value("envelope", 68, KeyType.key, "Envelope")
KeyCode.equals = value("equals", 69, KeyType.key, "=")
KeyCode.explorer = value("explorer", 70, KeyType.key, "Explorer")
KeyCode.f = value("f", 71, KeyType.key, "F")
KeyCode.focus = value("focus", 72, KeyType.key, "Focus")
KeyCode.g = value("g", 73, KeyType.key, "G")
KeyCode.backtick = value("backtick", 74, KeyType.key, "`")
KeyCode.h = value("h", 75, KeyType.key, "H")
KeyCode.headsetHook = value("headsetHook", 76, KeyType.key, "Headset Hook")
KeyCode.home = value("home", 77, KeyType.key, "Home")
KeyCode.i = value("i", 78, KeyType.key, "I")
KeyCode.j = value("j", 79, KeyType.key, "J")
KeyCode.k = value("k", 80, KeyType.key, "K")
KeyCode.l = value("l", 81, KeyType.key, "L")
KeyCode.leftBracket = value("leftBracket", 82, KeyType.key, "[")
KeyCode.m = value("m", 83, KeyType.key, "M")
KeyCode.mediaFastForward = value("mediaFastForward", 84, KeyType.key, "Fast Forward")
KeyCode.mediaNext = value("mediaNext", 85, KeyType.key, "Next Media")
KeyCode.mediaPlayPause = value("mediaPlayPause", 86, KeyType.key, "Play/Pause")
KeyCode.mediaPrevious = value("mediaPrevious", 87, KeyType.key, "Prev Media")
KeyCode.mediaRewind = value("mediaRewind", 88, KeyType.key, "Rewind")
KeyCode.mediaStop = value("mediaStop", 89, KeyType.key, "Stop Media")
KeyCode.menu = value("menu", 90, KeyType.key, "Menu")
KeyCode.minus = value("minus", 91, KeyType.key, "-")
KeyCode.mute = value("mute", 92, KeyType.key, "Mute")
KeyCode.n = value("n", 93, KeyType.key, "N")
KeyCode.notification = value("notification", 94, KeyType.key, "Notification")
KeyCode.num = value("num", 95, KeyType.key, "Num")
KeyCode.o = value("o", 96, KeyType.key, "O")
KeyCode.p = value("p", 97, KeyType.key, "P")
KeyCode.period = value("period", 98, KeyType.key, ".")
KeyCode.plus = value("plus", 99, KeyType.key, "Plus")
KeyCode.pound = value("pound", 100, KeyType.key, "#")
KeyCode.power = value("power", 101, KeyType.key, "Power")
KeyCode.q = value("q", 102, KeyType.key, "Q")
KeyCode.r = value("r", 103, KeyType.key, "R")
KeyCode.rightBracket = value("rightBracket", 104, KeyType.key, "]")
KeyCode.s = value("s", 105, KeyType.key, "S")
KeyCode.search = value("search", 106, KeyType.key, "Search")
KeyCode.semicolon = value("semicolon", 107, KeyType.key, ";")
KeyCode.shiftLeft = value("shiftLeft", 108, KeyType.key, "L-Shift")
KeyCode.shiftRight = value("shiftRight", 109, KeyType.key, "R-Shift")
KeyCode.slash = value("slash", 110, KeyType.key, "/")
KeyCode.softLeft = value("softLeft", 111, KeyType.key, "Soft Left")
KeyCode.softRight = value("softRight", 112, KeyType.key, "Soft Right")
KeyCode.space = value("space", 113, KeyType.key, "Space")
KeyCode.star = value("star", 114, KeyType.key, "*")
KeyCode.sym = value("sym", 115, KeyType.key, "SYM")
KeyCode.t = value("t", 116, KeyType.key, "T")
KeyCode.tab = value("tab", 117, KeyType.key, "Tab")
KeyCode.u = value("u", 118, KeyType.key, "U")
KeyCode.unknown = value("unknown", 119, KeyType.key, "Unknown")
KeyCode.v = value("v", 120, KeyType.key, "V")
KeyCode.volumeDown = value("volumeDown", 121, KeyType.key, "Volume Down")
KeyCode.volumeUp = value("volumeUp", 122, KeyType.key, "Volume Up")
KeyCode.w = value("w", 123, KeyType.key, "W")
KeyCode.x = value("x", 124, KeyType.key, "X")
KeyCode.y = value("y", 125, KeyType.key, "Y")
KeyCode.z = value("z", 126, KeyType.key, "Z")
KeyCode.metaAltLeftOn = value("metaAltLeftOn", 127, KeyType.key, "9")
KeyCode.metaAltOn = value("metaAltOn", 128, KeyType.key, "Soft Right")
KeyCode.metaAltRightOn = value("metaAltRightOn", 129, KeyType.key, "D")
KeyCode.metaShiftLeftOn = value("metaShiftLeftOn", 130, KeyType.key, "Explorer")
KeyCode.metaShiftOn = value("metaShiftOn", 131, KeyType.key, "Soft Left")
KeyCode.metaShiftRightOn = value("metaShiftRightOn", 132, KeyType.key, "null")
KeyCode.metaSymOn = value("metaSymOn", 133, KeyType.key, "Back")
KeyCode.controlLeft = value("controlLeft", 134, KeyType.key, "L-Ctrl")
KeyCode.controlRight = value("controlRight", 135, KeyType.key, "R-Ctrl")
KeyCode.escape = value("escape", 136, KeyType.key, "Escape")
KeyCode["end"] = value("end", 137, KeyType.key, "End")
KeyCode.insert = value("insert", 138, KeyType.key, "Insert")
KeyCode.pageUp = value("pageUp", 139, KeyType.key, "Page Up")
KeyCode.pageDown = value("pageDown", 140, KeyType.key, "Page Down")
KeyCode.pictSymbols = value("pictSymbols", 141, KeyType.key, "PICTSYMBOLS")
KeyCode.switchCharset = value("switchCharset", 142, KeyType.key, "switchCharset")
KeyCode.buttonCircle = value("buttonCircle", 143, KeyType.key, "F12")
KeyCode.buttonA = value("buttonA", 144, KeyType.key, "A Button")
KeyCode.buttonB = value("buttonB", 145, KeyType.key, "B Button")
KeyCode.buttonC = value("buttonC", 146, KeyType.key, "C Button")
KeyCode.buttonX = value("buttonX", 147, KeyType.key, "X Button")
KeyCode.buttonY = value("buttonY", 148, KeyType.key, "Y Button")
KeyCode.buttonZ = value("buttonZ", 149, KeyType.key, "Z Button")
KeyCode.buttonL1 = value("buttonL1", 150, KeyType.key, "L1 Button")
KeyCode.buttonR1 = value("buttonR1", 151, KeyType.key, "R1 Button")
KeyCode.buttonL2 = value("buttonL2", 152, KeyType.key, "L2 Button")
KeyCode.buttonR2 = value("buttonR2", 153, KeyType.key, "R2 Button")
KeyCode.buttonThumbL = value("buttonThumbL", 154, KeyType.key, "Left Thumb")
KeyCode.buttonThumbR = value("buttonThumbR", 155, KeyType.key, "Right Thumb")
KeyCode.buttonStart = value("buttonStart", 156, KeyType.key, "Start")
KeyCode.buttonSelect = value("buttonSelect", 157, KeyType.key, "Select")
KeyCode.buttonMode = value("buttonMode", 158, KeyType.key, "Button Mode")
KeyCode.numpad0 = value("numpad0", 159, KeyType.key, "Numpad 0")
KeyCode.numpad1 = value("numpad1", 160, KeyType.key, "Numpad 1")
KeyCode.numpad2 = value("numpad2", 161, KeyType.key, "Numpad 2")
KeyCode.numpad3 = value("numpad3", 162, KeyType.key, "Numpad 3")
KeyCode.numpad4 = value("numpad4", 163, KeyType.key, "Numpad 4")
KeyCode.numpad5 = value("numpad5", 164, KeyType.key, "Numpad 5")
KeyCode.numpad6 = value("numpad6", 165, KeyType.key, "Numpad 6")
KeyCode.numpad7 = value("numpad7", 166, KeyType.key, "Numpad 7")
KeyCode.numpad8 = value("numpad8", 167, KeyType.key, "Numpad 8")
KeyCode.numpad9 = value("numpad9", 168, KeyType.key, "Numpad 9")
KeyCode.colon = value("colon", 169, KeyType.key, ":")
KeyCode.f1 = value("f1", 170, KeyType.key, "F1")
KeyCode.f2 = value("f2", 171, KeyType.key, "F2")
KeyCode.f3 = value("f3", 172, KeyType.key, "F3")
KeyCode.f4 = value("f4", 173, KeyType.key, "F4")
KeyCode.f5 = value("f5", 174, KeyType.key, "F5")
KeyCode.f6 = value("f6", 175, KeyType.key, "F6")
KeyCode.f7 = value("f7", 176, KeyType.key, "F7")
KeyCode.f8 = value("f8", 177, KeyType.key, "F8")
KeyCode.f9 = value("f9", 178, KeyType.key, "F9")
KeyCode.f10 = value("f10", 179, KeyType.key, "F10")
KeyCode.f11 = value("f11", 180, KeyType.key, "F11")
KeyCode.f12 = value("f12", 181, KeyType.key, "F12")
KeyCode.unset = value("unset", 182, KeyType.key, "Unset")
KeyCode.application = value("application", 183, KeyType.key, "Application")
KeyCode.asterisk = value("asterisk", 184, KeyType.key, "*")
KeyCode.capsLock = value("capsLock", 185, KeyType.key, "Caps Lock")
KeyCode.pause = value("pause", 186, KeyType.key, "Pause")
KeyCode.printScreen = value("printScreen", 187, KeyType.key, "Print Screen")
KeyCode.scrollLock = value("scrollLock", 188, KeyType.key, "Scroll Lock")

-- values(): computed before the other fields join the table, which JavaEnum.values would trip on.
KeyCode.all = table.freeze(JavaEnum.values(KeyCode :: any))
KeyCode.numbers = table.freeze({
	KeyCode.num0,
	KeyCode.num1,
	KeyCode.num2,
	KeyCode.num3,
	KeyCode.num4,
	KeyCode.num5,
	KeyCode.num6,
	KeyCode.num7,
	KeyCode.num8,
	KeyCode.num9,
})
KeyCode.KeyType = KeyType

function KeyCode.byOrdinal(id: number): KeyCode
	if id < 0 or id >= #KeyCode.all then
		error(`ArrayIndexOutOfBoundsException: Invalid key code: {id}`, 0)
	end
	return KeyCode.all[id + 1]
end

function KeyCode.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == Methods
end

-- A human-friendly name based on keyboard layout.
function Methods.getName(self: KeyCode): string
	local cached = cachedNames[self]
	if cached == nil then
		cached = if Core.input == nil then self.value else Core.input:getKeyName(self)
		if cached == nil or cached == "" then
			cached = self.value
		end
		cachedNames[self] = cached
	end
	return cached
end

function Methods.toString(self: KeyCode): string
	return self:getName()
end

Methods.__tostring = Methods.toString

return table.freeze(KeyCode)
