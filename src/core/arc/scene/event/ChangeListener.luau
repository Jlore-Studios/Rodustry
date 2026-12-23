--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/ChangeListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: new takes changed.

-- Listener for ChangeEvent.
-- @author Nathan Sweet
--
-- An abstract class: ChangeListener.new(changed) is one with that method, changed(self, event, actor), where actor is the
-- event target, the actor that emitted the change event.
local Obj = require("../../../java/Obj")
local SceneEvent = require("./SceneEvent")

local ChangeListener: any = {}
ChangeListener.__index = ChangeListener

-- Fired when something in an actor has changed. This is a generic event, exactly what changed in an actor will vary.
-- @author Nathan Sweet
local ChangeEvent: any = setmetatable({}, SceneEvent)
ChangeEvent.__index = ChangeEvent
ChangeListener.ChangeEvent = ChangeEvent

function ChangeEvent.new(): any
	local self = setmetatable({}, ChangeEvent)
	SceneEvent.construct(self)
	return self
end
table.freeze(ChangeEvent)

function ChangeListener.new(changed: (self: any, event: any, actor: any) -> ()): any
	return setmetatable({ changed = changed }, ChangeListener)
end

function ChangeListener.handle(self: any, event: any): boolean
	if not Obj.instanceOf(event, ChangeEvent) then
		return false
	end
	self:changed(event, event.targetActor)
	return false
end

return table.freeze(ChangeListener) :: any
