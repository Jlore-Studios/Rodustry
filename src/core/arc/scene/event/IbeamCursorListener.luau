--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/IbeamCursorListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Shows the text cursor over what can be typed in.
local ClickListener = require("./ClickListener")
local Core = require("../../Core")
local Graphics = require("../../Graphics")

local SystemCursor = Graphics.Cursor.SystemCursor

local IbeamCursorListener = setmetatable({}, ClickListener)
IbeamCursorListener.__index = IbeamCursorListener

export type IbeamCursorListener = any

function IbeamCursorListener.new(): IbeamCursorListener
	local self = setmetatable({}, IbeamCursorListener)
	ClickListener.construct(self)
	return self
end

function IbeamCursorListener.enter(
	self: IbeamCursorListener,
	event: any,
	x: number,
	y: number,
	pointer: number,
	fromActor: any
)
	ClickListener.enter(self, event, x, y, pointer, fromActor)
	if pointer == -1 and event.targetActor.visibleField then
		Core.graphics:cursor(SystemCursor.ibeam)
	end
end

function IbeamCursorListener.exit(
	self: IbeamCursorListener,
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

return IbeamCursorListener
