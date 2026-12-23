--!strict
-- Rodustry: derived from Arc arc-core/src/arc/input/InputProcessor.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an interface's default methods, to inherit or copy.

-- An InputProcessor is used to receive input events from the keyboard and the touch screen (mouse on the desktop). For
-- this it has to be registered with Input:addProcessor(). It will be called each frame before the call to
-- ApplicationListener:update(). Each method returns a boolean in case you want to use this with the InputMultiplexer to
-- chain input processors: whether the input was processed.
--
-- Every method has a default that returns false. A processor that extends nothing else is a class whose metatable is this
-- one; one that extends another class copies the methods it doesn't define (CLAUDE.md, rule 3).
-- @author mzechner
local KeyCode = require("./KeyCode")

type KeyCode = KeyCode.KeyCode

local InputProcessor = {}
InputProcessor.__index = InputProcessor

-- Called when a key was pressed.
function InputProcessor.keyDown(_self: any, _keycode: KeyCode): boolean
	return false
end

-- Called when a key was released.
function InputProcessor.keyUp(_self: any, _keycode: KeyCode): boolean
	return false
end

-- Called when a key was typed. The character is a Java char, as a number.
function InputProcessor.keyTyped(_self: any, _character: number): boolean
	return false
end

-- pointer is the pointer for the event. The origin of screenX and screenY is in the upper left corner.
function InputProcessor.touchDown(
	_self: any,
	_screenX: number,
	_screenY: number,
	_pointer: number,
	_button: KeyCode
): boolean
	return false
end

function InputProcessor.touchUp(
	_self: any,
	_screenX: number,
	_screenY: number,
	_pointer: number,
	_button: KeyCode
): boolean
	return false
end

-- Called when a finger or the mouse was dragged.
function InputProcessor.touchDragged(_self: any, _screenX: number, _screenY: number, _pointer: number): boolean
	return false
end

function InputProcessor.mouseMoved(_self: any, _screenX: number, _screenY: number): boolean
	return false
end

-- Called when the mouse wheel was scrolled. Will not be called on iOS. The amounts are negative or positive depending on
-- the direction the wheel was scrolled.
function InputProcessor.scrolled(_self: any, _amountX: number, _amountY: number): boolean
	return false
end

return table.freeze(InputProcessor)
