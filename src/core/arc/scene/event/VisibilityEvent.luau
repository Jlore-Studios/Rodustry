--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/VisibilityEvent.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: hide is an optional argument.

local SceneEvent = require("./SceneEvent")

local VisibilityEvent: any = setmetatable({}, SceneEvent)
VisibilityEvent.__index = VisibilityEvent

function VisibilityEvent.new(hide: boolean?): any
	local self: any = setmetatable({}, VisibilityEvent)
	SceneEvent.construct(self)
	self.hide = hide == true
	return self
end

function VisibilityEvent.isHide(self: any): boolean
	return self.hide
end

return table.freeze(VisibilityEvent) :: any
