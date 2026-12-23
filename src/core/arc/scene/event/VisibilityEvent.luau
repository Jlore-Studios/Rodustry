--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/VisibilityEvent.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Fired when something is shown or hidden, a dialog for one. hide is false unless it is given.
local SceneEvent = require("./SceneEvent")

local VisibilityEvent = setmetatable({}, SceneEvent)
VisibilityEvent.__index = VisibilityEvent

export type VisibilityEvent = any

function VisibilityEvent.new(hide: boolean?): VisibilityEvent
	local self: any = setmetatable({}, VisibilityEvent)
	SceneEvent.construct(self)
	self.hide = hide or false
	return self
end

function VisibilityEvent.isHide(self: VisibilityEvent): boolean
	return self.hide
end

return VisibilityEvent
