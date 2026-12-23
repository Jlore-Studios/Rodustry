--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/ClickListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: times are plain numbers; the static clicked is clickedField.

-- Detects mouse over, mouse or finger touch presses, and clicks on an actor. A touch must go down over the actor and is
-- considered pressed as long as it is over the actor or within the tap square. This behavior makes it easier to press
-- buttons on a touch interface when the initial touch happens near the edge of the actor. Double clicks can be detected
-- using getTapCount(). Any touch (not just the first) will trigger this listener. While pressed, other touch downs are
-- ignored.
-- @author Nathan Sweet
--
-- Milliseconds and nanoseconds are plain numbers on the simulation's clock, as Time gives them.
local Core = require("../../Core")
local InputListener = require("./InputListener")
local KeyCode = require("../../input/KeyCode")
local Num = require("../../../java/Num")
local Time = require("../../util/Time")
local Tmp = require("../../util/Tmp")

local f32 = Num.f32

type KeyCode = KeyCode.KeyCode

local ClickListener = setmetatable({}, InputListener)
ClickListener.__index = ClickListener

export type ClickListener = any

-- Time in seconds isVisualPressed() reports true after a press resulting in a click is released.
ClickListener.visualPressedDuration = f32(0.1)

-- Upstream's static clicked: what every click runs.
ClickListener.clickedField = function() end

-- (long)(seconds * 1000000000L), a float product.
local function nanos(seconds: number): number
	local value = f32(f32(seconds) * 1000000000)
	return if value < 0 then math.ceil(value) else math.floor(value)
end

function ClickListener.construct(self: ClickListener)
	self.tapSquareSize = 14
	self.touchDownX = -1
	self.touchDownY = -1
	self.pressedPointer = -1
	self.pressedButton = nil
	self.button = KeyCode.mouseLeft
	self.pressed = false
	self.over = false
	self.overAny = false
	self.cancelled = false
	self.visualPressedTime = 0
	self.tapCountInterval = nanos(0.4)
	self.tapCount = 0
	self.lastTapTime = 0
	self.stop = false
end

function ClickListener.new(button: KeyCode?): ClickListener
	local self: any = setmetatable({}, ClickListener)
	ClickListener.construct(self)
	if button ~= nil then
		self.button = button
	end
	return self
end

function ClickListener.touchDown(
	self: ClickListener,
	_event: any,
	x: number,
	y: number,
	pointer: number,
	button: KeyCode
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
	self.visualPressedTime = Time.millis() + math.floor(f32(f32(ClickListener.visualPressedDuration) * 1000))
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

function ClickListener.touchUp(self: ClickListener, event: any, x: number, y: number, pointer: number, button: KeyCode)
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

-- isOver(element, x, y): true if the specified position is over the specified actor or within the tap square.
-- isOver(): true if the mouse or touch is over the actor or pressed and within the tap square.
function ClickListener.isOver(self: ClickListener, element: any, x: number?, y: number?): boolean
	if element == nil then
		return self.over or self.pressed
	end
	element:localToStageCoordinates(Tmp.v1:set(x, y))
	local hit = Core.scene:hit(Tmp.v1.x, Tmp.v1.y, true)
	return hit ~= nil and hit:isDescendantOf(element)
end

-- inTapSquare(x, y): whether a point is within the tap square. inTapSquare(): true if a touch is within the tap square.
function ClickListener.inTapSquare(self: ClickListener, x: number?, y: number?): boolean
	if x == nil then
		return self.touchDownX ~= -1
	end
	return (self.touchDownX ~= -1 or self.touchDownY ~= -1)
		and math.abs(f32(x - self.touchDownX)) < self.tapSquareSize
		and math.abs(f32((y :: number) - self.touchDownY)) < self.tapSquareSize
end

-- The tap square will no longer be used for the current touch.
function ClickListener.invalidateTapSquare(self: ClickListener)
	self.touchDownX = -1
	self.touchDownY = -1
end

-- Returns true if a touch is over the actor or within the tap square.
function ClickListener.isPressed(self: ClickListener): boolean
	return self.pressed
end

-- Returns true if a touch is over the actor or within the tap square or has been very recently. This allows the UI to show
-- a press and release that was so fast it occurred within a single frame.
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
	self.tapSquareSize = f32(halfTapSquareSize)
end

-- @param tapCountInterval time in seconds that must pass for two touch down/up sequences to be detected as consecutive
-- taps.
function ClickListener.setTapCountInterval(self: ClickListener, tapCountInterval: number)
	self.tapCountInterval = nanos(tapCountInterval)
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

-- The button that initially pressed this button or -1 if the button is not pressed.
function ClickListener.getPressedButton(self: ClickListener): KeyCode?
	return self.pressedButton
end

-- The pointer that initially pressed this button or -1 if the button is not pressed.
function ClickListener.getPressedPointer(self: ClickListener): number
	return self.pressedPointer
end

-- @see #setButton(int)
function ClickListener.getButton(self: ClickListener): KeyCode?
	return self.button
end

-- Sets the button to listen for, all other buttons are ignored. Default is mouseLeft. Use nil for any button.
function ClickListener.setButton(self: ClickListener, button: KeyCode?)
	self.button = button
end

return ClickListener
