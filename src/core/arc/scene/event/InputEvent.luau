--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/InputEvent.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: character is a Java char, as a number.

-- Event for actor input: touch, mouse, keyboard, and scroll.
--
-- As upstream's, a pooled event keeps what reset() doesn't clear: a scroll's keyCode is the last event's.
local JavaEnum = require("../../../java/JavaEnum")
local SceneEvent = require("./SceneEvent")

local InputEvent: any = setmetatable({}, SceneEvent)
InputEvent.__index = InputEvent

export type InputEvent = any

-- Types of low-level input events supported by scene2d.
InputEvent.InputEventType = table.freeze({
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

function InputEvent.new(): InputEvent
	local self: any = setmetatable({}, InputEvent)
	SceneEvent.construct(self)
	self.type = nil
	self.stageX = 0
	self.stageY = 0
	self.pointer = 0
	self.scrollAmountX = 0
	self.scrollAmountY = 0
	self.keyCode = nil
	self.character = 0
	self.relatedActor = nil
	return self
end

function InputEvent.reset(self: InputEvent)
	SceneEvent.reset(self)
	self.relatedActor = nil
end

-- Sets actorCoords to this event's coordinates relative to the specified actor.
-- actorCoords: output for resulting coordinates.
function InputEvent.toCoordinates(self: InputEvent, actor: any, actorCoords: any): any
	actorCoords:set(self.stageX, self.stageY)
	actor:stageToLocalCoordinates(actorCoords)
	return actorCoords
end

-- Returns true of this event is a touchUp triggered by Scene:cancelTouchFocus().
function InputEvent.isTouchFocusCancel(self: InputEvent): boolean
	return self.stageX == -2147483648 or self.stageY == -2147483648
end

function InputEvent.toString(self: InputEvent): string
	return self.type.name
end

return table.freeze(InputEvent) :: any
