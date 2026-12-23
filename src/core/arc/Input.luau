--!strict
-- Rodustry: derived from Arc arc-core/src/arc/Input.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an abstract class, to inherit; overloads by class are one method.

-- Interface to the input facilities. This allows polling the state of the keyboard, the touch screen and the
-- accelerometer. On some backends (desktop) the touch screen is replaced by mouse input. The accelerometer is of course
-- not available on all backends.
-- @author mzechner
--
-- A host makes a class whose metatable is this one, calls Input.construct on its instances, defines the abstract methods,
-- and puts an instance in Core.input. It passes its events to getInputMultiplexer(), and calls getKeyboard():postUpdate()
-- after each frame's update, as upstream's backends do.
--
-- Abstract, as upstream's. pointer is the finger's index, from 0, the first (or the mouse) without one:
--   mouseX(pointer?), mouseY(pointer?)   the pointer's position on screen, in whole pixels from the bottom left corner
--   deltaX(pointer?), deltaY(pointer?)   how far it moved since the last frame
--   isTouched(pointer?)                  whether the screen is touched
--   justTouched()                        whether a new touch down event just occurred
--   getCurrentEventTime()                the time of the event now reported to the InputProcessors, in Time.nanos()
--
-- keyDown, keyTap, keyRelease and axis take a KeyCode or a KeyBind. useKeyboard is useKeyboardField, as useKeyboard() has
-- its name.
local Core = require("./Core")
local InputMultiplexer = require("./input/InputMultiplexer")
local IntSet = require("./struct/IntSet")
local JavaEnum = require("../java/JavaEnum")
local KeyBind = require("./input/KeyBind")
local KeyCode = require("./input/KeyCode")
local KeyboardDevice = require("./input/KeyboardDevice")
local OS = require("./util/OS")
local Vec2 = require("./math/geom/Vec2")
local Vec3 = require("./math/geom/Vec3")

type KeyCode = KeyCode.KeyCode
type KeyBind = KeyBind.KeyBind
type Vec2 = Vec2.Vec2

local Input = {}
Input.__index = Input

export type Input = any

Input.Orientation = table.freeze({
	landscape = JavaEnum.value("landscape", 0),
	portrait = JavaEnum.value("portrait", 1),
})

-- Enumeration of potentially available peripherals. Use with isPeripheralAvailable().
Input.Peripheral = table.freeze({
	hardwareKeyboard = JavaEnum.value("hardwareKeyboard", 0),
	onscreenKeyboard = JavaEnum.value("onscreenKeyboard", 1),
	multitouchScreen = JavaEnum.value("multitouchScreen", 2),
	accelerometer = JavaEnum.value("accelerometer", 3),
	compass = JavaEnum.value("compass", 4),
	vibrator = JavaEnum.value("vibrator", 5),
	gyroscope = JavaEnum.value("gyroscope", 6),
	rotationVector = JavaEnum.value("rotationVector", 7),
	pressure = JavaEnum.value("pressure", 8),
})

-- Parameters for text input.
local TextInput = {}
TextInput.__index = TextInput

function TextInput.new(): any
	return setmetatable({
		multiline = false,
		allowEmpty = true,
		title = "",
		text = "",
		message = "",
		numeric = false,
		accepted = function(_s: string) end,
		canceled = function() end,
		maxLength = -1,
	}, TextInput)
end

Input.TextInput = TextInput

-- Sets the fields of an instance of a subclass.
function Input.construct(self: Input)
	-- The default input device (keyboard)
	self.keyboard = KeyboardDevice.new()
	-- An input multiplexer to handle events.
	self.inputMultiplexer = InputMultiplexer.new({ self.keyboard })
	-- List of caught keys for Android.
	self.caughtKeys = IntSet.new()
	-- Return Vec2 value for various functions.
	self.mouseReturn = Vec2.new()
	-- Whether to use keyboard controls on Android.
	self.useKeyboardField = false
end

-- Returns the unprojected position (screen -> world) of (x, y), or of the mouse without them.
function Input.mouseWorld(self: Input, x: number?, y: number?): Vec2
	if x == nil then
		return Core.camera:unproject(self:mouse())
	end
	return Core.camera:unproject(self.mouseReturn:set(x, y))
end

-- Returns the projected mouse position (world -> screen).
function Input.mouseScreen(self: Input, x: number, y: number): Vec2
	return Core.camera:project(self.mouseReturn:set(x, y))
end

-- The unprojected mouse position in the world.
function Input.mouseWorldX(self: Input): number
	return Core.camera:unproject(self:mouse()).x
end

-- The unprojected mouse position in the world.
function Input.mouseWorldY(self: Input): number
	return Core.camera:unproject(self:mouse()).y
end

-- Returns the mouse position as a Vec2.
function Input.mouse(self: Input): Vec2
	return self.mouseReturn:set(self:mouseX(), self:mouseY())
end

function Input.setUseKeyboard(self: Input, useKeyboard: boolean)
	self.useKeyboardField = useKeyboard
end

-- Whether the keyboard should be preferred for mobile devices - used in text fields.
function Input.useKeyboard(self: Input): boolean
	return self.useKeyboardField
end

function Input.getTouches(self: Input): number
	local sum = 0
	for i = 0, 9 do
		if self:isTouched(i) then
			sum += 1
		end
	end
	return sum
end

-- Returns the pressure of the given pointer, the first without one, where 0 is untouched. If not supported, returns 1.0
-- when touched. Check availability with isPeripheralAvailable().
function Input.getPressure(self: Input, pointer: number?): number
	return if self:isTouched(pointer or 0) then 1 else 0
end

-- Returns whether one of the two shift keys is currently pressed.
function Input.shift(self: Input): boolean
	return self:keyDown(KeyCode.shiftLeft) or self:keyDown(KeyCode.shiftRight)
end

-- Returns whether one of the two control keys is currently pressed - or, on Macs, the cmd key.
function Input.ctrl(self: Input): boolean
	if OS.isMac then
		return self:keyDown(KeyCode.sym)
	end
	return self:keyDown(KeyCode.controlLeft) or self:keyDown(KeyCode.controlRight)
end

-- Returns whether one of the two alt keys is pressed.
function Input.alt(self: Input): boolean
	return self:keyDown(KeyCode.altLeft) or self:keyDown(KeyCode.altRight)
end

-- The KeyCode itself, or the one a KeyBind has now: nil if it's an axis of two.
local function codeOf(key: KeyCode | KeyBind): KeyCode?
	if KeyBind.instanceOf(key) then
		return key.value.key
	end
	return key
end

-- Returns whether the key or keybind is pressed.
function Input.keyDown(self: Input, key: KeyCode | KeyBind): boolean
	local code = codeOf(key)
	return code ~= nil and self.keyboard:isPressed(code)
end

-- Returns whether the key has just been pressed.
function Input.keyTap(self: Input, key: KeyCode | KeyBind): boolean
	local code = codeOf(key)
	return code ~= nil and self.keyboard:isTapped(code)
end

-- Returns whether the key has just been released.
function Input.keyRelease(self: Input, key: KeyCode | KeyBind): boolean
	local code = codeOf(key)
	return code ~= nil and self.keyboard:isReleased(code)
end

-- Returns the [-1, 1] axis value of a key.
function Input.axis(self: Input, key: KeyCode | KeyBind): number
	local keyboard = self.keyboard
	local code = codeOf(key)
	if code ~= nil then
		return keyboard:getAxis(code)
	end
	local axis = key.value
	local min, max = keyboard:isPressed(axis.min), keyboard:isPressed(axis.max)
	return if min and max then 0 elseif min then -1 elseif max then 1 else 0
end

-- Returns the [-1, 1] axis value of a key. In the case of keyboard-based axes, this will only return a value if one of the
-- axes was just pressed.
function Input.axisTap(self: Input, key: KeyBind): number
	local keyboard = self.keyboard
	local axis = key.value
	if axis.key ~= nil then
		return keyboard:getAxis(axis.key)
	end
	return if keyboard:isTapped(axis.min) then -1 elseif keyboard:isTapped(axis.max) then 1 else 0
end

-- System dependent method to input a string of text. A dialog box will be created with the given title and the given text
-- as a message for the user. Once the dialog has been closed the consumer be called on the rendering thread.
function Input.getTextInput(_self: Input, _input: any) end

-- On mobile, whether text input is currently being fetched. Not implemented on other platforms.
function Input.isShowingTextInput(_self: Input): boolean
	return false
end

-- Sets the on-screen keyboard visible if available. Only applicable on mobile.
function Input.setOnscreenKeyboardVisible(_self: Input, _visible: boolean) end

-- vibrate(milliseconds): vibrates for the given amount of time. vibrate(pattern, repeat): vibrate with a given pattern,
-- an array of the times at which to turn the vibrator on or off, with the index at which to repeat, or -1.
function Input.vibrate(_self: Input, _a: any, _b: number?) end

-- Stops the vibrator
function Input.cancelVibrate(_self: Input) end

-- The acceleration force in m/s^2 applied to the device, including the force of gravity
function Input.getAccelerometer(_self: Input): any
	return Vec3.Zero
end

-- The rate of rotation in rad/s.
function Input.getGyroscope(_self: Input): any
	return Vec3.Zero
end

-- The device's orientation in degrees in the format (pitch, roll, azimuth) corresponding to x,y,z.
function Input.getOrientation(_self: Input): any
	return Vec3.Zero
end

-- Writes the rotation matrix describing the devices rotation into matrix. Does not manipulate the matrix if the platform
-- does not have an accelerometer.
function Input.getRotationMatrix(_self: Input, _matrix: { number }) end

-- Sets whether the specified button on Android should be caught. This will prevent the app from processing the key. Will
-- have no effect on the desktop.
function Input.setCatch(self: Input, code: KeyCode, c: boolean)
	if c then
		self.caughtKeys:add(code.ordinal)
	else
		self.caughtKeys:remove(code.ordinal)
	end
end

-- Whether the back button is currently being caught
function Input.isCatch(self: Input, code: KeyCode): boolean
	return self.caughtKeys:contains(code.ordinal)
end

-- Adds a InputProcessor that will receive all touch and key input events. It will be called before the
-- ApplicationListener:update() method each frame.
function Input.addProcessor(self: Input, processor: any)
	self.inputMultiplexer:addProcessor(processor)
end

-- Removes a InputProcessor from the chain.
function Input.removeProcessor(self: Input, processor: any)
	self.inputMultiplexer:removeProcessor(processor)
end

function Input.getInputProcessors(self: Input): any
	return self.inputMultiplexer:getProcessors()
end

function Input.getInputMultiplexer(self: Input): any
	return self.inputMultiplexer
end

-- Returns the default input device (keyboard).
function Input.getKeyboard(self: Input): any
	return self.keyboard
end

-- Queries whether a Peripheral is currently available. In case of Android and the hardwareKeyboard this returns the
-- whether the keyboard is currently slid out or not.
function Input.isPeripheralAvailable(_self: Input, peripheral: any): boolean
	return peripheral == Input.Peripheral.hardwareKeyboard
end

-- The rotation of the device with respect to its native orientation.
function Input.getRotation(_self: Input): number
	return 0
end

-- The native orientation of the device.
function Input.getNativeOrientation(_self: Input): any
	return Input.Orientation.landscape
end

-- Internal method for looking up a key's name based on keyboard layout. Internal use only - use KeyCode's getName()
-- instead.
function Input.getKeyName(_self: Input, code: KeyCode): string?
	return code.value
end

return Input
