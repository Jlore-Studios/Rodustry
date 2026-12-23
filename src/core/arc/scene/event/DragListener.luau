--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/DragListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: touchDown and touchUp with an int button are touchDownInt and touchUpInt.

-- Detects mouse or finger touch drags on an element. A touch must go down over the element and a drag won't start until it
-- is moved outside the tap square. Any touch (not just the first) will trigger this listener. While pressed, other touch
-- downs are ignored.
-- @author Nathan Sweet
--
-- Upstream's touchDown and touchUp take the button as an int, which InputListener's no longer do, so they override
-- nothing: InputListener:handle() never calls them, and a DragListener added to an element never starts a drag. So it is
-- here, where they have names of their own. A caller that wants drags passes touches on to them.
local InputListener = require("./InputListener")
local Num = require("../../../java/Num")

local f32 = Num.f32

local DragListener: any = setmetatable({}, InputListener)
DragListener.__index = DragListener

export type DragListener = any

function DragListener.construct(self: any)
	self.tapSquareSize = 14
	self.touchDownX = -1
	self.touchDownY = -1
	self.stageTouchDownX = -1
	self.stageTouchDownY = -1
	self.pressedPointer = -1
	self.button = 0
	self.dragging = false
	self.deltaX = 0
	self.deltaY = 0
end

function DragListener.new(): DragListener
	local self = setmetatable({}, DragListener)
	DragListener.construct(self)
	return self
end

function DragListener.touchDownInt(
	self: DragListener,
	event: any,
	x: number,
	y: number,
	pointer: number,
	button: number
): boolean
	if self.pressedPointer ~= -1 then
		return false
	end
	if pointer == 0 and self.button ~= -1 and button ~= self.button then
		return false
	end
	self.pressedPointer = pointer
	self.touchDownX = x
	self.touchDownY = y
	self.stageTouchDownX = event.stageX
	self.stageTouchDownY = event.stageY
	return true
end

function DragListener.touchDragged(self: DragListener, event: any, x: number, y: number, pointer: number)
	if pointer ~= self.pressedPointer then
		return
	end
	if
		not self.dragging
		and (
			math.abs(f32(self.touchDownX - x)) > self.tapSquareSize
			or math.abs(f32(self.touchDownY - y)) > self.tapSquareSize
		)
	then
		self.dragging = true
		self:dragStart(event, x, y, pointer)
		self.deltaX = x
		self.deltaY = y
	end
	if self.dragging then
		self.deltaX = f32(self.deltaX - x)
		self.deltaY = f32(self.deltaY - y)
		self:drag(event, x, y, pointer)
		self.deltaX = x
		self.deltaY = y
	end
end

function DragListener.touchUpInt(self: DragListener, event: any, x: number, y: number, pointer: number, _button: number)
	if pointer == self.pressedPointer then
		if self.dragging then
			self:dragStop(event, x, y, pointer)
		end
		self:cancel()
	end
end

function DragListener.dragStart(_self: DragListener, _event: any, _x: number, _y: number, _pointer: number) end

function DragListener.drag(_self: DragListener, _event: any, _x: number, _y: number, _pointer: number) end

function DragListener.dragStop(_self: DragListener, _event: any, _x: number, _y: number, _pointer: number) end

-- If a drag is in progress, no further drag methods will be called until a new drag is started.
function DragListener.cancel(self: DragListener)
	self.dragging = false
	self.pressedPointer = -1
end

-- Returns true if a touch has been dragged outside the tap square.
function DragListener.isDragging(self: DragListener): boolean
	return self.dragging
end

function DragListener.getTapSquareSize(self: DragListener): number
	return self.tapSquareSize
end

function DragListener.setTapSquareSize(self: DragListener, halfTapSquareSize: number)
	self.tapSquareSize = halfTapSquareSize
end

function DragListener.getTouchDownX(self: DragListener): number
	return self.touchDownX
end

function DragListener.getTouchDownY(self: DragListener): number
	return self.touchDownY
end

function DragListener.getStageTouchDownX(self: DragListener): number
	return self.stageTouchDownX
end

function DragListener.getStageTouchDownY(self: DragListener): number
	return self.stageTouchDownY
end

-- Returns the amount on the x axis that the touch has been dragged since the last drag event.
function DragListener.getDeltaX(self: DragListener): number
	return self.deltaX
end

-- Returns the amount on the y axis that the touch has been dragged since the last drag event.
function DragListener.getDeltaY(self: DragListener): number
	return self.deltaY
end

function DragListener.getButton(self: DragListener): number
	return self.button
end

-- Sets the button to listen for, all other buttons are ignored. Default is 0, the left one. Use -1 for any button.
function DragListener.setButton(self: DragListener, button: number)
	self.button = button
end

return table.freeze(DragListener) :: any
