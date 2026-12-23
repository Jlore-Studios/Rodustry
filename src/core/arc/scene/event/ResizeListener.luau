--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/ResizeListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

local Obj = require("../../../java/Obj")
local SceneResizeEvent = require("./SceneResizeEvent")

local ResizeListener: any = {}
ResizeListener.__index = ResizeListener

function ResizeListener.new(): any
	return setmetatable({}, ResizeListener)
end

function ResizeListener.handle(self: any, event: any): boolean
	if Obj.instanceOf(event, SceneResizeEvent) then
		-- always returns false, because resizing is global.
		self:resized()
	end
	return false
end

function ResizeListener.resized(_self: any) end

return table.freeze(ResizeListener) :: any
