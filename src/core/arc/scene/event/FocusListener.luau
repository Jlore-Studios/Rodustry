--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/FocusListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Listener for FocusEvent.
-- @author Nathan Sweet
local JavaEnum = require("../../../java/JavaEnum")
local Obj = require("../../../java/Obj")
local SceneEvent = require("./SceneEvent")

-- Fired when an actor gains or loses keyboard or scroll focus. Can be cancelled to prevent losing or gaining focus.
-- @author Nathan Sweet
local FocusEvent = setmetatable({}, SceneEvent)
FocusEvent.__index = FocusEvent

-- @author Nathan Sweet
local Type = table.freeze({
	keyboard = JavaEnum.value("keyboard", 0),
	scroll = JavaEnum.value("scroll", 1),
})
FocusEvent.Type = Type

function FocusEvent.new(): any
	local self: any = setmetatable({}, FocusEvent)
	SceneEvent.construct(self)
	self.focused = false
	self.type = nil
	-- The actor related to the event. When focus is lost, this is the new actor being focused, or null. When focus is
	-- gained, this is the previous actor that was focused, or null.
	self.relatedActor = nil
	return self
end

function FocusEvent.reset(self: any)
	SceneEvent.reset(self)
	self.relatedActor = nil
end

local FocusListener = {}
FocusListener.__index = FocusListener
FocusListener.FocusEvent = FocusEvent

export type FocusListener = any
export type FocusEvent = any

function FocusListener.new(): FocusListener
	return setmetatable({}, FocusListener)
end

function FocusListener.handle(self: FocusListener, event: any): boolean
	if not Obj.instanceOf(event, FocusEvent) then
		return false
	end
	if event.type == Type.keyboard then
		self:keyboardFocusChanged(event, event.targetActor, event.focused)
	elseif event.type == Type.scroll then
		self:scrollFocusChanged(event, event.targetActor, event.focused)
	end
	return false
end

-- element is the event target, which is the actor that emitted the focus event.
function FocusListener.keyboardFocusChanged(_self: FocusListener, _event: any, _element: any, _focused: boolean) end

-- element is the event target, which is the actor that emitted the focus event.
function FocusListener.scrollFocusChanged(_self: FocusListener, _event: any, _element: any, _focused: boolean) end

return FocusListener
