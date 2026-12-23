--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/SceneResizeEvent.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Fired at the scene's elements when the window's size changes.
local SceneEvent = require("./SceneEvent")

local SceneResizeEvent = setmetatable({}, SceneEvent)
SceneResizeEvent.__index = SceneResizeEvent

export type SceneResizeEvent = any

function SceneResizeEvent.new(): SceneResizeEvent
	local self = setmetatable({}, SceneResizeEvent)
	SceneEvent.construct(self)
	return self
end

return SceneResizeEvent
