--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/InputListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- EventListener for low-level input events. Unpacks InputEvents and calls the appropriate method. By default the methods
-- here do nothing with the event. Users are expected to override the methods they are interested in, on the instance as
-- Java's anonymous classes do, or in a class whose metatable is this one:
--
--   local listener = InputListener.new()
--   function listener.touchDown(self, event, x, y, pointer, button)
--       return true
--   end
--   actor:addListener(listener)
local InputEvent = require("./InputEvent")
local Obj = require("../../../java/Obj")
local Vec2 = require("../../math/geom/Vec2")

local Type = InputEvent.InputEventType

local InputListener: any = {}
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
	if kind == Type.keyDown then
		return self:keyDown(event, event.keyCode)
	elseif kind == Type.keyUp then
		return self:keyUp(event, event.keyCode)
	elseif kind == Type.keyTyped then
		return self:keyTyped(event, event.character)
	end

	event:toCoordinates(event.listenerActor, tmpCoords)
	local x, y = tmpCoords.x, tmpCoords.y

	if kind == Type.touchDown then
		return self:touchDown(event, x, y, event.pointer, event.keyCode)
	elseif kind == Type.touchUp then
		self:touchUp(event, x, y, event.pointer, event.keyCode)
		return true
	elseif kind == Type.touchDragged then
		self:touchDragged(event, x, y, event.pointer)
		return true
	elseif kind == Type.mouseMoved then
		return self:mouseMoved(event, x, y)
	elseif kind == Type.scrolled then
		return self:scrolled(event, x, y, event.scrollAmountX, event.scrollAmountY)
	elseif kind == Type.enter then
		self:enter(event, x, y, event.pointer, event.relatedActor)
		return false
	elseif kind == Type.exit then
		self:exit(event, x, y, event.pointer, event.relatedActor)
		return false
	end
	return false
end

-- Called when a mouse button or a finger touch goes down on the element. If true is returned, this listener will receive
-- all touchDragged and touchUp events, even those not over this element, until touchUp is received. Also when true is
-- returned, the event is handled.
function InputListener.touchDown(
	_self: InputListener,
	_event: any,
	_x: number,
	_y: number,
	_pointer: number,
	_button: any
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
	_button: any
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

-- Called any time the mouse cursor or a finger touch is moved over an element. On the desktop, this event occurs even when
-- no mouse buttons are pressed (pointer will be -1).
-- fromActor may be nil.
function InputListener.enter(
	_self: InputListener,
	_event: any,
	_x: number,
	_y: number,
	_pointer: number,
	_fromActor: any
)
end

-- Called any time the mouse cursor or a finger touch is moved out of an element. On the desktop, this event occurs even
-- when no mouse buttons are pressed (pointer will be -1).
-- toActor may be nil.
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
function InputListener.keyDown(_self: InputListener, _event: any, _keycode: any): boolean
	return false
end

-- Called when a key goes up. When true is returned, the event is handled.
function InputListener.keyUp(_self: InputListener, _event: any, _keycode: any): boolean
	return false
end

-- Called when a key is typed. When true is returned, the event is handled. The character is a Java char, as a number.
function InputListener.keyTyped(_self: InputListener, _event: any, _character: number): boolean
	return false
end

return table.freeze(InputListener) :: any
