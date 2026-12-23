--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/ClickListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the static clicked is clickedField, and times are the simulation's.

-- Detects mouse over, mouse or finger touch presses, and clicks on an element. A touch must go down over the element and is
-- considered pressed as long as it is over the element or within the tap square. This behavior makes it easier to press
-- buttons on a touch interface when the initial touch happens near the edge of the element. Double clicks can be detected
-- using getTapCount(). Any touch (not just the first) will trigger this listener. While pressed, other touch downs are
-- ignored.
-- @author Nathan Sweet
--
-- The class itself isn't frozen, since upstream's statics visualPressedDuration and clicked, here clickedField, are the
-- game's to set.
local Core = require("../../Core")
local InputListener = require("./InputListener")
local KeyCode = require("../../input/KeyCode")
local Num = require("../../../java/Num")
local Time = require("../../util/Time")
local Tmp = require("../../util/Tmp")

local f32 = Num.f32

local ClickListener: any = setmetatable({}, InputListener)
ClickListener.__index = ClickListener

export type ClickListener = any

-- Time in seconds isVisualPressed() reports true after a press resulting in a click is released.
ClickListener.visualPressedDuration = f32(0.1)
-- What runs at every click, before the listener's own clicked.
ClickListener.clickedField = function() end

function ClickListener.construct(self: any, ...: any)
	self.tapSquareSize = 14
	self.touchDownX = -1
	self.touchDownY = -1
	self.pressedPointer = -1
	self.pressedButton = nil
	self.button = if select("#", ...) == 0 then KeyCode.mouseLeft else (...)
	self.pressed = false
	self.over = false
	self.overAny = false
	self.cancelled = false
	self.visualPressedTime = 0
	self.tapCountInterval = 400000000
	self.tapCount = 0
	self.lastTapTime = 0
	self.stop = false
end

-- new(): a listener where clicked is only called for left clicks. new(button): for that button's, or, for nil, any's.
function ClickListener.new(...: any): ClickListener
	local self = setmetatable({}, ClickListener)
	ClickListener.construct(self, ...)
	return self
end

function ClickListener.touchDown(
	self: ClickListener,
	_event: any,
	x: number,
	y: number,
	pointer: number,
	button: any
): boolean
	if self.pressed then
		return false
	end
	if pointer == 0 and self.button ~= nil and button ~= self.button then
		return false
	end
	self.pressed = true
	self.pressedPointer = pointer
	self.pressedButton = button
	self.touchDownX = x
	self.touchDownY = y
	self.visualPressedTime = Time.millis() + (math.modf(f32(ClickListener.visualPressedDuration * 1000)))
	return true
end

function ClickListener.touchDragged(self: ClickListener, event: any, x: number, y: number, pointer: number)
	if pointer ~= self.pressedPointer or self.cancelled then
		return
	end
	self.pressed = self:isOver(event.listenerActor, x, y)
	if self.pressed and pointer == 0 and self.button ~= nil and not Core.input:keyDown(self.button) then
		self.pressed = false
	end
	if not self.pressed then
		-- Once outside the tap square, don't use the tap square anymore.
		self:invalidateTapSquare()
	end
end

function ClickListener.touchUp(self: ClickListener, event: any, x: number, y: number, pointer: number, button: any)
	if pointer == self.pressedPointer then
		if not self.cancelled then
			local touchUpOver = self:isOver(event.listenerActor, x, y)
			-- Ignore touch up if the wrong mouse button.
			if touchUpOver and pointer == 0 and self.button ~= nil and button ~= self.button then
				touchUpOver = false
			end
			if touchUpOver then
				local now = Time.nanos()
				if now - self.lastTapTime > self.tapCountInterval then
					self.tapCount = 0
				end
				self.tapCount += 1
				self.lastTapTime = now
				ClickListener.clickedField()
				self:clicked(event, x, y)
			end
		end
		self.pressed = false
		self.pressedPointer = -1
		self.pressedButton = nil
		self.cancelled = false
	end
end

function ClickListener.enter(self: ClickListener, _event: any, _x: number, _y: number, pointer: number, _fromActor: any)
	if pointer == -1 and not self.cancelled then
		self.over = true
	end
	if not self.cancelled then
		self.overAny = true
	end
end

function ClickListener.exit(self: ClickListener, _event: any, _x: number, _y: number, pointer: number, _toActor: any)
	if pointer == -1 and not self.cancelled then
		self.over = false
	end
	if not self.cancelled then
		self.overAny = false
	end
end

-- If a touch down is being monitored, the drag and touch up events are ignored until the next touch up.
function ClickListener.cancel(self: ClickListener)
	if self.pressedPointer == -1 then
		return
	end
	self.cancelled = true
	self.pressed = false
end

function ClickListener.clicked(_self: ClickListener, _event: any, _x: number, _y: number) end

-- isOver(): whether the mouse or touch is over the element or pressed and within the tap square. isOver(element, x, y):
-- whether the specified position is over the specified element.
function ClickListener.isOver(self: ClickListener, element: any?, x: number?, y: number?): boolean
	if x == nil then
		return self.over or self.pressed
	elseif element == nil then
		error("NullPointerException: the element is null", 0)
	end
	local v1 = Tmp.v1
	element:localToStageCoordinates(v1:set(x :: number, y))
	local hit = Core.scene:hit(v1.x, v1.y, true)
	return hit ~= nil and hit:isDescendantOf(element)
end

-- inTapSquare(): whether a touch is within the tap square. inTapSquare(x, y): whether that position is.
function ClickListener.inTapSquare(self: ClickListener, x: number?, y: number?): boolean
	local downX, downY = self.touchDownX, self.touchDownY
	if x == nil then
		return downX ~= -1
	end
	return (downX ~= -1 or downY ~= -1)
		and math.abs(f32(x - downX)) < self.tapSquareSize
		and math.abs(f32(y :: number - downY)) < self.tapSquareSize
end

-- The tap square will not longer be used for the current touch.
function ClickListener.invalidateTapSquare(self: ClickListener)
	self.touchDownX = -1
	self.touchDownY = -1
end

-- Returns true if a touch is over the element or within the tap square.
function ClickListener.isPressed(self: ClickListener): boolean
	return self.pressed
end

-- Returns true if a touch is over the element or within the tap square or has been very recently. This allows the UI to
-- show a press and release that was so fast it occurred within a single frame.
function ClickListener.isVisualPressed(self: ClickListener): boolean
	if self.pressed then
		return true
	end
	if self.visualPressedTime <= 0 then
		return false
	end
	if self.visualPressedTime > Time.millis() then
		return true
	end
	self.visualPressedTime = 0
	return false
end

function ClickListener.getTapSquareSize(self: ClickListener): number
	return self.tapSquareSize
end

function ClickListener.setTapSquareSize(self: ClickListener, halfTapSquareSize: number)
	self.tapSquareSize = halfTapSquareSize
end

-- tapCountInterval: time in seconds that must pass for two touch down/up sequences to be detected as consecutive taps.
function ClickListener.setTapCountInterval(self: ClickListener, tapCountInterval: number)
	self.tapCountInterval = (math.modf(f32(tapCountInterval * 1000000000)))
end

-- Returns the number of taps within the tap count interval for the most recent click event.
function ClickListener.getTapCount(self: ClickListener): number
	return self.tapCount
end

function ClickListener.setTapCount(self: ClickListener, tapCount: number)
	self.tapCount = tapCount
end

function ClickListener.getTouchDownX(self: ClickListener): number
	return self.touchDownX
end

function ClickListener.getTouchDownY(self: ClickListener): number
	return self.touchDownY
end

-- The button that initially pressed this button or nil if the button is not pressed.
function ClickListener.getPressedButton(self: ClickListener): any
	return self.pressedButton
end

-- The pointer that initially pressed this button or -1 if the button is not pressed.
function ClickListener.getPressedPointer(self: ClickListener): number
	return self.pressedPointer
end

function ClickListener.getButton(self: ClickListener): any
	return self.button
end

-- Sets the button to listen for, all other buttons are ignored. Use nil for any button.
function ClickListener.setButton(self: ClickListener, button: any?)
	self.button = button
end

return ClickListener
