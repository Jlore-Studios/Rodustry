--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/InputEvent.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a char is its number.

-- Event for actor input: touch, mouse, keyboard, and scroll.
-- @see InputListener
--
-- character is a Java char, as a number, as InputProcessor.keyTyped has it.
local JavaEnum = require("../../../java/JavaEnum")
local SceneEvent = require("./SceneEvent")

-- Types of low-level input events supported by scene2d.
local InputEventType = table.freeze({
	-- A new touch for a pointer on the stage was detected
	touchDown = JavaEnum.value("touchDown", 0),
	-- A pointer has stopped touching the stage.
	touchUp = JavaEnum.value("touchUp", 1),
	-- A pointer that is touching the stage has moved.
	touchDragged = JavaEnum.value("touchDragged", 2),
	-- The mouse pointer has moved (without a mouse button being active).
	mouseMoved = JavaEnum.value("mouseMoved", 3),
	-- The mouse pointer or an active touch have entered (i.e., hit) an actor.
	enter = JavaEnum.value("enter", 4),
	-- The mouse pointer or an active touch have exited an actor.
	exit = JavaEnum.value("exit", 5),
	-- The mouse scroll wheel has changed.
	scrolled = JavaEnum.value("scrolled", 6),
	-- A keyboard key has been pressed.
	keyDown = JavaEnum.value("keyDown", 7),
	-- A keyboard key has been released.
	keyUp = JavaEnum.value("keyUp", 8),
	-- A keyboard key has been pressed and released.
	keyTyped = JavaEnum.value("keyTyped", 9),
})

-- Integer.MIN_VALUE.
local MIN_VALUE = -2147483648

local InputEvent = setmetatable({}, SceneEvent)
InputEvent.__index = InputEvent
InputEvent.InputEventType = InputEventType

export type InputEvent = any

function InputEvent.new(): InputEvent
	local self: any = setmetatable({}, InputEvent)
	SceneEvent.construct(self)
	self.type = nil
	-- The stage coordinate where the event occurred. Valid for: touchDown, touchDragged, touchUp, mouseMoved, enter, and
	-- exit.
	self.stageX = 0
	self.stageY = 0
	-- The pointer index for the event. The first touch is index 0, second touch is index 1, etc. Always -1 on desktop.
	-- Valid for: touchDown, touchDragged, touchUp, enter, and exit.
	self.pointer = 0
	-- The amount the mouse was scrolled. Valid for: scrolled.
	self.scrollAmountX = 0
	self.scrollAmountY = 0
	-- The key code of the key that was pressed, or the mouse button. Valid for: keyDown, keyUp, touchDown and touchUp.
	self.keyCode = nil
	-- The character for the key that was typed. Valid for: keyTyped.
	self.character = 0
	-- The actor related to the event. Valid for: enter and exit. For enter, this is the actor being exited, or null. For
	-- exit, this is the actor being entered, or null.
	self.relatedActor = nil
	return self
end

function InputEvent.reset(self: InputEvent)
	SceneEvent.reset(self)
	self.relatedActor = nil
end

-- Sets actorCoords to this event's coordinates relative to the specified actor.
-- @param actorCoords Output for resulting coordinates.
function InputEvent.toCoordinates(self: InputEvent, actor: any, actorCoords: any): any
	actorCoords:set(self.stageX, self.stageY)
	actor:stageToLocalCoordinates(actorCoords)
	return actorCoords
end

-- Returns true of this event is a touchUp triggered by Scene:cancelTouchFocus().
function InputEvent.isTouchFocusCancel(self: InputEvent): boolean
	return self.stageX == MIN_VALUE or self.stageY == MIN_VALUE
end

function InputEvent.toString(self: InputEvent): string
	return self.type.name
end

return InputEvent
