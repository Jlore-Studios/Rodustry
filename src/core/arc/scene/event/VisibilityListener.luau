--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/VisibilityListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Hears of something shown or hidden. A user of it sets its own shown() and hidden().
local Obj = require("../../../java/Obj")
local VisibilityEvent = require("./VisibilityEvent")

local VisibilityListener = {}
VisibilityListener.__index = VisibilityListener

export type VisibilityListener = any

function VisibilityListener.new(): VisibilityListener
	return setmetatable({}, VisibilityListener)
end

function VisibilityListener.handle(self: VisibilityListener, event: any): boolean
	if Obj.instanceOf(event, VisibilityEvent) then
		if event:isHide() then
			return self:hidden()
		else
			return self:shown()
		end
	end
	return false
end

function VisibilityListener.shown(_self: VisibilityListener): boolean
	return false
end

function VisibilityListener.hidden(_self: VisibilityListener): boolean
	return false
end

return VisibilityListener
