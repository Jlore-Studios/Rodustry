--!strict
-- Rodustry: derived from Arc arc-core/src/arc/input/KeyboardDevice.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a class whose metatable is InputProcessor.

-- The keys and mouse buttons that are down, and what changed since the last frame, from the events it's given.
local InputProcessor = require("./InputProcessor")
local IntFloatMap = require("../struct/IntFloatMap")
local IntSet = require("../struct/IntSet")
local KeyCode = require("./KeyCode")

type KeyCode = KeyCode.KeyCode

local KeyboardDevice = setmetatable({}, InputProcessor :: any)
KeyboardDevice.__index = KeyboardDevice

export type KeyboardDevice = any

function KeyboardDevice.new(): KeyboardDevice
	return setmetatable({
		pressed = IntSet.new(),
		justReleased = IntSet.new(),
		lastFramePressed = IntSet.new(),
		justPressed = IntSet.new(),
		axes = IntFloatMap.new(),
	}, KeyboardDevice)
end

function KeyboardDevice.postUpdate(self: KeyboardDevice)
	self.lastFramePressed:clear()
	self.lastFramePressed:addAll(self.pressed)
	self.justPressed:clear()
	self.justReleased:clear()
	self.axes:clear()
end

function KeyboardDevice.isPressed(self: KeyboardDevice, key: KeyCode): boolean
	if key == KeyCode.anyKey then
		return self.pressed.size > 0
	end

	return self.pressed:contains(key.ordinal)
end

function KeyboardDevice.isTapped(self: KeyboardDevice, key: KeyCode): boolean
	return self.justPressed:contains(key.ordinal)
end

function KeyboardDevice.isReleased(self: KeyboardDevice, key: KeyCode): boolean
	return self.justReleased:contains(key.ordinal)
end

function KeyboardDevice.getAxis(self: KeyboardDevice, keyCode: KeyCode): number
	return self.axes:get(keyCode.ordinal, 0)
end

function KeyboardDevice.keyDown(self: KeyboardDevice, key: KeyCode): boolean
	self.pressed:add(key.ordinal)
	self.justPressed:add(key.ordinal)
	return false
end

function KeyboardDevice.keyUp(self: KeyboardDevice, key: KeyCode): boolean
	self.pressed:remove(key.ordinal)
	self.justReleased:add(key.ordinal)
	return false
end

function KeyboardDevice.touchDown(
	self: KeyboardDevice,
	_screenX: number,
	_screenY: number,
	_pointer: number,
	button: KeyCode
): boolean
	self:keyDown(button)
	return false
end

function KeyboardDevice.touchUp(
	self: KeyboardDevice,
	_screenX: number,
	_screenY: number,
	pointer: number,
	button: KeyCode
): boolean
	if pointer == 0 then
		self:keyUp(button)
	end
	return false
end

function KeyboardDevice.scrolled(self: KeyboardDevice, _amountX: number, amountY: number): boolean
	self.axes:put(KeyCode.scroll.ordinal, -amountY)
	return false
end

return KeyboardDevice
