--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/InputListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- EventListener for low-level input events. Unpacks InputEvents and calls the appropriate method. By default the methods
-- here do nothing with the event. Users are expected to override the methods they are interested in, like this:
--
--   local listener = InputListener.new()
--   function listener.touchDown(self, event, x, y, pointer, button) ... return false end
--   actor:addListener(listener)
local InputEvent = require("./InputEvent")
local KeyCode = require("../../input/KeyCode")
local Obj = require("../../../java/Obj")
local Vec2 = require("../../math/geom/Vec2")

local InputEventType = InputEvent.InputEventType

type KeyCode = KeyCode.KeyCode

local InputListener = {}
InputListener.__index = InputListener

export type InputListener = any

local tmpCoords = Vec2.new()

function InputListener.new(): InputListener
	return setmetatable({}, InputListener)
end

function InputListener.handle(self: InputListener, event: any): boolean
	if not Obj.instanceOf(event, InputEvent) then
		return false
	end
	local kind = event.type

	if kind == InputEventType.keyDown then
		return self:keyDown(event, event.keyCode)
	elseif kind == InputEventType.keyUp then
		return self:keyUp(event, event.keyCode)
	elseif kind == InputEventType.keyTyped then
		return self:keyTyped(event, event.character)
	end

	event:toCoordinates(event.listenerActor, tmpCoords)
	local x, y = tmpCoords.x, tmpCoords.y

	if kind == InputEventType.touchDown then
		return self:touchDown(event, x, y, event.pointer, event.keyCode)
	elseif kind == InputEventType.touchUp then
		self:touchUp(event, x, y, event.pointer, event.keyCode)
		return true
	elseif kind == InputEventType.touchDragged then
		self:touchDragged(event, x, y, event.pointer)
		return true
	elseif kind == InputEventType.mouseMoved then
		return self:mouseMoved(event, x, y)
	elseif kind == InputEventType.scrolled then
		return self:scrolled(event, x, y, event.scrollAmountX, event.scrollAmountY)
	elseif kind == InputEventType.enter then
		self:enter(event, x, y, event.pointer, event.relatedActor)
		return false
	elseif kind == InputEventType.exit then
		self:exit(event, x, y, event.pointer, event.relatedActor)
		return false
	end
	return false
end

-- Called when a mouse button or a finger touch goes down on the actor. If true is returned, this listener will have touch
-- focus, so it will receive all touchDragged and touchUp events, even those not over this actor, until touchUp is
-- received. Also when true is returned, the event is handled.
function InputListener.touchDown(
	_self: InputListener,
	_event: any,
	_x: number,
	_y: number,
	_pointer: number,
	_button: KeyCode
): boolean
	return false
end

-- Called when a mouse button or a finger touch goes up anywhere, but only if touchDown previously returned true for the
-- mouse button or touch. The touchUp event is always handled.
function InputListener.touchUp(
	_self: InputListener,
	_event: any,
	_x: number,
	_y: number,
	_pointer: number,
	_button: KeyCode
)
end

-- Called when a mouse button or a finger touch is moved anywhere, but only if touchDown previously returned true for the
-- mouse button or touch. The touchDragged event is always handled.
function InputListener.touchDragged(_self: InputListener, _event: any, _x: number, _y: number, _pointer: number) end

-- Called any time the mouse is moved when a button is not down. This event only occurs on the desktop. When true is
-- returned, the event is handled.
function InputListener.mouseMoved(_self: InputListener, _event: any, _x: number, _y: number): boolean
	return false
end

-- Called any time the mouse cursor or a finger touch is moved over an actor. On the desktop, this event occurs even when
-- no mouse buttons are pressed (pointer will be -1).
-- @param fromActor May be null.
function InputListener.enter(
	_self: InputListener,
	_event: any,
	_x: number,
	_y: number,
	_pointer: number,
	_fromActor: any
)
end

-- Called any time the mouse cursor or a finger touch is moved out of an actor. On the desktop, this event occurs even
-- when no mouse buttons are pressed (pointer will be -1).
-- @param toActor May be null.
function InputListener.exit(
	_self: InputListener,
	_event: any,
	_x: number,
	_y: number,
	_pointer: number,
	_toActor: any
)
end

-- Called when the mouse wheel has been scrolled. When true is returned, the event is handled.
function InputListener.scrolled(
	_self: InputListener,
	_event: any,
	_x: number,
	_y: number,
	_amountX: number,
	_amountY: number
): boolean
	return false
end

-- Called when a key goes down. When true is returned, the event is handled.
function InputListener.keyDown(_self: InputListener, _event: any, _keycode: KeyCode): boolean
	return false
end

-- Called when a key goes up. When true is returned, the event is handled.
function InputListener.keyUp(_self: InputListener, _event: any, _keycode: KeyCode): boolean
	return false
end

-- Called when a key is typed. When true is returned, the event is handled.
-- @param character May be 0 for key typed events that don't map to a character (ctrl, shift, etc).
function InputListener.keyTyped(_self: InputListener, _event: any, _character: number): boolean
	return false
end

return InputListener
