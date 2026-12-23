--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/HandCursorListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

local ClickListener = require("./ClickListener")
local Core = require("../../Core")
local Disableable = require("../utils/Disableable")
local Graphics = require("../../Graphics")

local SystemCursor = Graphics.Cursor.SystemCursor

local HandCursorListener: any = setmetatable({}, ClickListener)
HandCursorListener.__index = HandCursorListener

local function always(): boolean
	return true
end

-- new(), and new(enabled, check).
function HandCursorListener.new(enabled: (() -> boolean)?, check: boolean?): any
	local self: any = setmetatable({}, HandCursorListener)
	ClickListener.construct(self)
	self.enabled = enabled or always
	self.checkEnabled = check ~= false
	return self
end

local function isDisabled(element: any): boolean
	return element ~= nil
		and (
			(Disableable.instanceOf(element) and element:isDisabled())
			or not element.visibleField
			or isDisabled(element.parent)
		)
end

function HandCursorListener.enter(self: any, event: any, x: number, y: number, pointer: number, fromActor: any)
	ClickListener.enter(self, event, x, y, pointer, fromActor)
	if
		pointer ~= -1
		or not self.enabled()
		or (self.checkEnabled and (isDisabled(event.targetActor) or isDisabled(fromActor)))
	then
		return
	end
	Core.graphics:cursor(SystemCursor.hand)
end

function HandCursorListener.exit(self: any, event: any, x: number, y: number, pointer: number, toActor: any)
	ClickListener.exit(self, event, x, y, pointer, toActor)
	if pointer == -1 then
		Core.graphics:restoreCursor()
	end
end

return table.freeze(HandCursorListener) :: any
