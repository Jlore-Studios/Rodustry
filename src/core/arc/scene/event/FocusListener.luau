--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/FocusListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Listener for FocusEvent.
-- @author Nathan Sweet
--
-- An abstract class: FocusListener.new() is one whose methods, both empty, the caller overrides.
local JavaEnum = require("../../../java/JavaEnum")
local Obj = require("../../../java/Obj")
local SceneEvent = require("./SceneEvent")

local FocusListener: any = {}
FocusListener.__index = FocusListener

-- Fired when an element gains or loses keyboard or scroll focus. Can be cancelled to prevent losing or gaining focus.
-- @author Nathan Sweet
local FocusEvent: any = setmetatable({}, SceneEvent)
FocusEvent.__index = FocusEvent
FocusListener.FocusEvent = FocusEvent

FocusEvent.Type = table.freeze({
	keyboard = JavaEnum.value("keyboard", 0),
	scroll = JavaEnum.value("scroll", 1),
})

function FocusEvent.new(): any
	local self: any = setmetatable({}, FocusEvent)
	SceneEvent.construct(self)
	self.focused = false
	self.type = nil
	self.relatedActor = nil
	return self
end

function FocusEvent.reset(self: any)
	SceneEvent.reset(self)
	self.relatedActor = nil
end
table.freeze(FocusEvent)

function FocusListener.new(): any
	return setmetatable({}, FocusListener)
end

function FocusListener.handle(self: any, event: any): boolean
	if not Obj.instanceOf(event, FocusEvent) then
		return false
	end
	if event.type == FocusEvent.Type.keyboard then
		self:keyboardFocusChanged(event, event.targetActor, event.focused)
	elseif event.type == FocusEvent.Type.scroll then
		self:scrollFocusChanged(event, event.targetActor, event.focused)
	end
	return false
end

-- element is the event target, which is the element that emitted the focus event.
function FocusListener.keyboardFocusChanged(_self: any, _event: any, _element: any, _focused: boolean) end

-- element is the event target, which is the element that emitted the focus event.
function FocusListener.scrollFocusChanged(_self: any, _event: any, _element: any, _focused: boolean) end

return table.freeze(FocusListener) :: any
