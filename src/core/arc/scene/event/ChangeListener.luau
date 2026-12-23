--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/ChangeListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: changed is what a listener is given, or sets.

-- Listener for ChangeEvent. ChangeListener.new(changed) is upstream's anonymous class with that changed(self, event,
-- actor).
-- @author Nathan Sweet
local Obj = require("../../../java/Obj")
local SceneEvent = require("./SceneEvent")

-- Fired when something in an actor has changed. This is a generic event, exactly what changed in an actor will vary.
-- @author Nathan Sweet
local ChangeEvent = setmetatable({}, SceneEvent)
ChangeEvent.__index = ChangeEvent

function ChangeEvent.new(): any
	local self = setmetatable({}, ChangeEvent)
	SceneEvent.construct(self)
	return self
end

local ChangeListener = {}
ChangeListener.__index = ChangeListener
ChangeListener.ChangeEvent = ChangeEvent

export type ChangeListener = any
export type ChangeEvent = any

function ChangeListener.new(changed: ((self: any, event: any, actor: any) -> ())?): ChangeListener
	return setmetatable({ changed = changed }, ChangeListener)
end

function ChangeListener.handle(self: ChangeListener, event: any): boolean
	if not Obj.instanceOf(event, ChangeEvent) then
		return false
	end
	self:changed(event, event.targetActor)
	return false
end

-- changed(event, actor), which is abstract: actor is the event target, which is the actor that emitted the change event.

return ChangeListener
