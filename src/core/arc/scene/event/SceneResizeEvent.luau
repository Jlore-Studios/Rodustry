--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/SceneResizeEvent.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

local SceneEvent = require("./SceneEvent")

local SceneResizeEvent: any = setmetatable({}, SceneEvent)
SceneResizeEvent.__index = SceneResizeEvent

function SceneResizeEvent.new(): any
	local self = setmetatable({}, SceneResizeEvent)
	SceneEvent.construct(self)
	return self
end

return table.freeze(SceneResizeEvent) :: any
