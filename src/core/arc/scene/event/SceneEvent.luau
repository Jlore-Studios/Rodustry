--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/SceneEvent.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- The base class for all events.
--
-- By default an event will "bubble" up through an actor's parent's handlers (see bubbles).
--
-- An actor's capture listeners can stop() an event to prevent child actors from seeing it.
--
-- An event may be marked as "handled" which will end its propagation outside of the scene (see Scene). The default
-- Element:fire(event) will mark events handled if an EventListener returns true.
--
-- A cancelled event will be stopped and handled. Additionally, many actors will undo the side-effects of a canceled
-- event.
-- @author Nathan Sweet
local Pool = require("../../util/pooling/Pool")

local SceneEvent = {}
SceneEvent.__index = SceneEvent
SceneEvent[Pool.Poolable] = true

export type SceneEvent = any

-- What a subclass's new runs on the instance it makes.
function SceneEvent.construct(self: SceneEvent)
	self.targetActor = nil
	self.listenerActor = nil
	-- true means event occurred during the capture phase
	self.capture = false
	-- true means propagate to target's parents
	self.bubbles = true
	-- true means the event was handled (the stage will eat the input)
	self.handled = false
	-- true means event propagation was stopped
	self.stopped = false
	-- true means propagation was stopped and any action that this event would cause should not happen
	self.cancelled = false
end

function SceneEvent.new(): SceneEvent
	local self = setmetatable({}, SceneEvent)
	SceneEvent.construct(self)
	return self
end

-- Marks this event as handled. This does not affect event propagation inside the scene, but causes the Scene's
-- InputProcessor methods to return true, which will eat the event so it is not passed on to the application under the
-- scene.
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

-- Marks this event has being stopped. This halts event propagation. Any other listeners on the listener actor are
-- notified, but after that no other listeners are notified.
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

return SceneEvent
