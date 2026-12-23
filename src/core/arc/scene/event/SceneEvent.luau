--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/SceneEvent.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- The base class for all events.
--
-- By default an event will "bubble" up through an element's parent's handlers. An element's capture listeners can stop()
-- an event to prevent child elements from seeing it.
--
-- An event may be marked as "handled" which will end its propagation outside of the Scene (see handle()). The default
-- Element:fire() will mark events handled if a listener returns true.
--
-- A cancelled event will be stopped and handled. Additionally, many elements will undo the side-effects of a canceled
-- event. (See cancel().)
--
-- A subclass's metatable is this one, and its new() calls SceneEvent.construct(self).
local Pool = require("../../util/pooling/Pool")

local SceneEvent: any = {}
SceneEvent.__index = SceneEvent
SceneEvent[Pool.Poolable] = true

export type SceneEvent = any

function SceneEvent.construct(self: any)
	self.targetActor = nil
	self.listenerActor = nil
	self.capture = false -- true means event occurred during the capture phase
	self.bubbles = true -- true means propagate to target's parents
	self.handled = false -- true means the event was handled (the stage will eat the input)
	self.stopped = false -- true means event propagation was stopped
	-- true means propagation was stopped and any action that this event would cause should not happen
	self.cancelled = false
end

function SceneEvent.new(): SceneEvent
	local self = setmetatable({}, SceneEvent)
	SceneEvent.construct(self)
	return self
end

-- Marks this event as handled. This does not affect event propagation inside scene2d, but causes the Scene event methods
-- to return true, which will eat the event so it is not passed on to the application under the stage.
function SceneEvent.handle(self: SceneEvent)
	self.handled = true
end

-- Marks this event cancelled. This handles the event and stops the event propagation. It also cancels any default action
-- that would have been taken by the code that fired the event. Eg, if the event is for a checkbox being checked,
-- cancelling the event could uncheck the checkbox.
function SceneEvent.cancel(self: SceneEvent)
	self.cancelled = true
	self.stopped = true
	self.handled = true
end

-- Marks this event has being stopped. This halts event propagation.
function SceneEvent.stop(self: SceneEvent)
	self.stopped = true
end

function SceneEvent.reset(self: SceneEvent)
	self.targetActor = nil
	self.listenerActor = nil
	self.capture = false
	self.bubbles = true
	self.handled = false
	self.stopped = false
	self.cancelled = false
end

return table.freeze(SceneEvent) :: any
