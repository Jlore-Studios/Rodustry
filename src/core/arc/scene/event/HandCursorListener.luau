--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/HandCursorListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Shows the hand over what can be clicked. HandCursorListener.new() is always enabled, and new(enabled, check) isn't.
local ClickListener = require("./ClickListener")
local Core = require("../../Core")
local Disableable = require("../utils/Disableable")
local Graphics = require("../../Graphics")

local SystemCursor = Graphics.Cursor.SystemCursor

local HandCursorListener = setmetatable({}, ClickListener)
HandCursorListener.__index = HandCursorListener

export type HandCursorListener = any

function HandCursorListener.new(enabled: (() -> boolean)?, check: boolean?): HandCursorListener
	local self: any = setmetatable({}, HandCursorListener)
	ClickListener.construct(self)
	self.enabled = enabled or function()
		return true
	end
	self.checkEnabled = if check == nil then true else check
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
HandCursorListener.isDisabled = isDisabled

function HandCursorListener.enter(
	self: HandCursorListener,
	event: any,
	x: number,
	y: number,
	pointer: number,
	fromActor: any
)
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

function HandCursorListener.exit(
	self: HandCursorListener,
	event: any,
	x: number,
	y: number,
	pointer: number,
	toActor: any
)
	ClickListener.exit(self, event, x, y, pointer, toActor)

	if pointer == -1 then
		Core.graphics:restoreCursor()
	end
end

return HandCursorListener
