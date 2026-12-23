--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/ElementGestureListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Detects tap, long press, fling, pan, zoom, and pinch gestures on an actor. If there is only a need to detect tap, use
-- ClickListener.
-- @see GestureDetector
-- @author Nathan Sweet
--
-- ElementGestureListener.new() has upstream's defaults: a tap square half of 20, tapCountInterval of 0.4 seconds,
-- longPressDuration of 1.1 seconds and maxFlingDelay of 0.15 seconds. As a GestureDetector does, making one needs
-- Core.app.
local GestureDetector = require("../../input/GestureDetector")
local InputEvent = require("./InputEvent")
local KeyCode = require("../../input/KeyCode")
local Obj = require("../../../java/Obj")
local Vec2 = require("../../math/geom/Vec2")

local InputEventType = InputEvent.InputEventType

type KeyCode = KeyCode.KeyCode

local ElementGestureListener = {}
ElementGestureListener.__index = ElementGestureListener

export type ElementGestureListener = any

local tmpCoords = Vec2.new()
local tmpCoords2 = Vec2.new()

-- The detector's listener, in stage coordinates. outer is the ElementGestureListener.
local Gestures: any = setmetatable({}, GestureDetector.GestureListener)
Gestures.__index = Gestures

function Gestures.tap(self: any, stageX: number, stageY: number, count: number, button: KeyCode): boolean
	local outer = self.outer
	outer.actor:stageToLocalCoordinates(tmpCoords:set(stageX, stageY))
	outer:tap(outer.event, tmpCoords.x, tmpCoords.y, count, button)
	return true
end

function Gestures.longPress(self: any, stageX: number, stageY: number): boolean
	local outer = self.outer
	outer.actor:stageToLocalCoordinates(tmpCoords:set(stageX, stageY))
	return outer:longPress(outer.actor, tmpCoords.x, tmpCoords.y)
end

local function stageToLocalAmount(actor: any, amount: any)
	actor:stageToLocalCoordinates(amount)
	amount:sub(actor:stageToLocalCoordinates(tmpCoords2:set(0, 0)))
end

function Gestures.fling(self: any, velocityX: number, velocityY: number, button: KeyCode): boolean
	local outer = self.outer
	stageToLocalAmount(outer.actor, tmpCoords:set(velocityX, velocityY))
	outer:fling(outer.event, tmpCoords.x, tmpCoords.y, button)
	return true
end

function Gestures.pan(self: any, stageX: number, stageY: number, deltaX: number, deltaY: number): boolean
	local outer = self.outer
	stageToLocalAmount(outer.actor, tmpCoords:set(deltaX, deltaY))
	local dx, dy = tmpCoords.x, tmpCoords.y
	outer.actor:stageToLocalCoordinates(tmpCoords:set(stageX, stageY))
	outer:pan(outer.event, tmpCoords.x, tmpCoords.y, dx, dy)
	return true
end

function Gestures.zoom(self: any, initialDistance: number, distance: number): boolean
	local outer = self.outer
	outer:zoom(outer.event, initialDistance, distance)
	return true
end

function Gestures.pinch(
	self: any,
	stageInitialPointer1: any,
	stageInitialPointer2: any,
	stagePointer1: any,
	stagePointer2: any
): boolean
	local outer = self.outer
	local actor = outer.actor
	actor:stageToLocalCoordinates(self.initialPointer1:set(stageInitialPointer1))
	actor:stageToLocalCoordinates(self.initialPointer2:set(stageInitialPointer2))
	actor:stageToLocalCoordinates(self.pointer1:set(stagePointer1))
	actor:stageToLocalCoordinates(self.pointer2:set(stagePointer2))
	outer:pinch(outer.event, self.initialPointer1, self.initialPointer2, self.pointer1, self.pointer2)
	return true
end

-- @see GestureDetector.new
function ElementGestureListener.new(
	halfTapSquareSize: number?,
	tapCountInterval: number?,
	longPressDuration: number?,
	maxFlingDelay: number?
): ElementGestureListener
	local self: any = setmetatable({}, ElementGestureListener)
	self.event = nil
	self.actor = nil
	self.touchDownTarget = nil
	self.detector = GestureDetector.new(
		halfTapSquareSize or 20,
		tapCountInterval or 0.4,
		longPressDuration or 1.1,
		maxFlingDelay or 0.15,
		setmetatable({
			outer = self,
			initialPointer1 = Vec2.new(),
			initialPointer2 = Vec2.new(),
			pointer1 = Vec2.new(),
			pointer2 = Vec2.new(),
		}, Gestures)
	)
	return self
end

function ElementGestureListener.handle(self: ElementGestureListener, event: any): boolean
	if not Obj.instanceOf(event, InputEvent) then
		return false
	end

	if event.type == InputEventType.touchDown then
		self.actor = event.listenerActor
		self.touchDownTarget = event.targetActor
		self.detector:touchDown(event.stageX, event.stageY, event.pointer, event.keyCode)
		self.actor:stageToLocalCoordinates(tmpCoords:set(event.stageX, event.stageY))
		self:touchDown(event, tmpCoords.x, tmpCoords.y, event.pointer, event.keyCode)
		return true
	elseif event.type == InputEventType.touchUp then
		if event:isTouchFocusCancel() then
			return false
		end
		self.event = event
		self.actor = event.listenerActor
		self.detector:touchUp(event.stageX, event.stageY, event.pointer, event.keyCode)
		self.actor:stageToLocalCoordinates(tmpCoords:set(event.stageX, event.stageY))
		self:touchUp(event, tmpCoords.x, tmpCoords.y, event.pointer, event.keyCode)
		return true
	elseif event.type == InputEventType.touchDragged then
		self.event = event
		self.actor = event.listenerActor
		self.detector:touchDragged(event.stageX, event.stageY, event.pointer)
		return true
	end
	return false
end

function ElementGestureListener.touchDown(
	_self: ElementGestureListener,
	_event: any,
	_x: number,
	_y: number,
	_pointer: number,
	_button: KeyCode
)
end

function ElementGestureListener.touchUp(
	_self: ElementGestureListener,
	_event: any,
	_x: number,
	_y: number,
	_pointer: number,
	_button: KeyCode
)
end

function ElementGestureListener.tap(
	_self: ElementGestureListener,
	_event: any,
	_x: number,
	_y: number,
	_count: number,
	_button: KeyCode
)
end

-- If true is returned, additional gestures will not be triggered. No event is provided because this event is triggered by
-- time passing, not by an InputEvent.
function ElementGestureListener.longPress(_self: ElementGestureListener, _actor: any, _x: number, _y: number): boolean
	return false
end

function ElementGestureListener.fling(
	_self: ElementGestureListener,
	_event: any,
	_velocityX: number,
	_velocityY: number,
	_button: KeyCode
)
end

-- The delta is the difference in stage coordinates since the last pan.
function ElementGestureListener.pan(
	_self: ElementGestureListener,
	_event: any,
	_x: number,
	_y: number,
	_deltaX: number,
	_deltaY: number
)
end

function ElementGestureListener.zoom(
	_self: ElementGestureListener,
	_event: any,
	_initialDistance: number,
	_distance: number
)
end

function ElementGestureListener.pinch(
	_self: ElementGestureListener,
	_event: any,
	_initialPointer1: any,
	_initialPointer2: any,
	_pointer1: any,
	_pointer2: any
)
end

function ElementGestureListener.getGestureDetector(self: ElementGestureListener): any
	return self.detector
end

function ElementGestureListener.getTouchDownTarget(self: ElementGestureListener): any
	return self.touchDownTarget
end

return ElementGestureListener
