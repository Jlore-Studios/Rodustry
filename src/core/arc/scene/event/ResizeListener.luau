--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/ResizeListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- A listener that hears of the window's new size. A user of it sets its own resized().
local Obj = require("../../../java/Obj")
local SceneResizeEvent = require("./SceneResizeEvent")

local ResizeListener = {}
ResizeListener.__index = ResizeListener

export type ResizeListener = any

function ResizeListener.new(): ResizeListener
	return setmetatable({}, ResizeListener)
end

function ResizeListener.handle(self: ResizeListener, event: any): boolean
	if Obj.instanceOf(event, SceneResizeEvent) then
		-- always returns false, because resizing is global.
		self:resized()
	end
	return false
end

function ResizeListener.resized(_self: ResizeListener) end

return ResizeListener
