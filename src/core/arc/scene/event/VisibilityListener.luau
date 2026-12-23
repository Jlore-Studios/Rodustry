--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/VisibilityListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

local Obj = require("../../../java/Obj")
local VisibilityEvent = require("./VisibilityEvent")

local VisibilityListener: any = {}
VisibilityListener.__index = VisibilityListener

function VisibilityListener.new(): any
	return setmetatable({}, VisibilityListener)
end

function VisibilityListener.handle(self: any, event: any): boolean
	if Obj.instanceOf(event, VisibilityEvent) then
		if event:isHide() then
			return self:hidden()
		else
			return self:shown()
		end
	end
	return false
end

function VisibilityListener.shown(_self: any): boolean
	return false
end

function VisibilityListener.hidden(_self: any): boolean
	return false
end

return table.freeze(VisibilityListener) :: any
