--!strict
-- Rodustry: derived from Arc arc-core/src/arc/input/GestureDetector.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: times come from Core.input and the simulation's clock, a host scales the tap square.

-- An InputProcessor that detects gestures (tap, long press, fling, pan, zoom, pinch) and hands them to a GestureListener.
-- @author mzechner
--
-- A listener is a class whose metatable is GestureDetector.GestureListener, with the methods it cares about. The int and
-- float forms of touchDown, touchDragged and touchUp are one, since a Luau number is both.
--
-- Times are nanoseconds, Java longs: Core.input:getCurrentEventTime() is compared with Time.nanos(), so a host's input
-- gives its events times on that clock. Making a detector needs Core.app, as a Timer task does.
local Core = require("../Core")
local InputProcessor = require("./InputProcessor")
local KeyCode = require("./KeyCode")
local Num = require("../../java/Num")
local Time = require("../util/Time")
local Timer = require("../util/Timer")
local Vec2 = require("../math/geom/Vec2")

local f32 = Num.f32

type KeyCode = KeyCode.KeyCode
type Vec2 = Vec2.Vec2

-- Register an instance of this class with a GestureDetector to receive gestures such as taps, long presses, flings,
-- panning or pinch zooming. Each method returns a boolean indicating if the event should be handed to the next listener
-- (false to hand it to the next listener, true otherwise).
-- @author mzechner
local GestureListener = {}
GestureListener.__index = GestureListener

function GestureListener.touchDown(_self: any, _x: number, _y: number, _pointer: number, _button: KeyCode): boolean
	return false
end

-- Called when a tap occurred. A tap happens if a touch went down on the screen and was lifted again without moving
-- outside of the tap square. The tap square is a rectangular area around the initial touch position as specified on
-- construction time of the GestureDetector. count is the number of taps.
function GestureListener.tap(_self: any, _x: number, _y: number, _count: number, _button: KeyCode): boolean
	return false
end

function GestureListener.longPress(_self: any, _x: number, _y: number): boolean
	return false
end

-- Called when the user dragged a finger over the screen and lifted it. Reports the last known velocity of the finger in
-- pixels per second.
function GestureListener.fling(_self: any, _velocityX: number, _velocityY: number, _button: KeyCode): boolean
	return false
end

-- Called when the user drags a finger over the screen. The deltas are in pixels since the last drag event.
function GestureListener.pan(_self: any, _x: number, _y: number, _deltaX: number, _deltaY: number): boolean
	return false
end

-- Called when no longer panning.
function GestureListener.panStop(_self: any, _x: number, _y: number, _pointer: number, _button: KeyCode): boolean
	return false
end

-- Called when the user performs a pinch zoom gesture. The original distance is the distance in pixels when the gesture
-- started.
function GestureListener.zoom(_self: any, _initialDistance: number, _distance: number): boolean
	return false
end

-- Called when a user performs a pinch zoom gesture. Reports the initial positions of the two involved fingers and their
-- current positions.
function GestureListener.pinch(
	_self: any,
	_initialPointer1: Vec2,
	_initialPointer2: Vec2,
	_pointer1: Vec2,
	_pointer2: Vec2
): boolean
	return false
end

-- Called when no longer pinching.
function GestureListener.pinchStop(_self: any) end

local sampleSize = 10

local VelocityTracker = {}
VelocityTracker.__index = VelocityTracker

function VelocityTracker.new(): any
	return setmetatable({
		lastX = 0,
		lastY = 0,
		deltaX = 0,
		deltaY = 0,
		lastTime = 0,
		numSamples = 0,
		meanX = table.create(sampleSize, 0),
		meanY = table.create(sampleSize, 0),
		meanTime = table.create(sampleSize, 0),
	}, VelocityTracker)
end

function VelocityTracker.start(self: any, x: number, y: number, timeStamp: number)
	self.lastX = x
	self.lastY = y
	self.deltaX = 0
	self.deltaY = 0
	self.numSamples = 0
	for i = 1, sampleSize do
		self.meanX[i] = 0
		self.meanY[i] = 0
		self.meanTime[i] = 0
	end
	self.lastTime = timeStamp
end

function VelocityTracker.update(self: any, x: number, y: number, currTime: number)
	self.deltaX = f32(x - self.lastX)
	self.deltaY = f32(y - self.lastY)
	self.lastX = x
	self.lastY = y
	local deltaTime = currTime - self.lastTime
	self.lastTime = currTime
	local index = self.numSamples % sampleSize
	self.meanX[index + 1] = self.deltaX
	self.meanY[index + 1] = self.deltaY
	self.meanTime[index + 1] = deltaTime
	self.numSamples += 1
end

-- getAverage(float[], int)
local function getAverage(values: { number }, numSamples: number): number
	numSamples = math.min(sampleSize, numSamples)
	local sum = 0
	for i = 1, numSamples do
		sum = f32(sum + values[i])
	end
	return f32(sum / numSamples)
end

-- getAverage(long[], int)
local function getAverageLong(values: { number }, numSamples: number): number
	numSamples = math.min(sampleSize, numSamples)
	local sum = 0
	for i = 1, numSamples do
		sum += values[i]
	end
	if numSamples == 0 then
		return 0
	end
	return Num.idiv(sum, numSamples)
end

local function getVelocity(self: any, mean: { number }): number
	local average = getAverage(mean, self.numSamples)
	local meanTime = f32(f32(getAverageLong(self.meanTime, self.numSamples)) / 1000000000)
	if meanTime == 0 then
		return 0
	end
	return f32(average / meanTime)
end

function VelocityTracker.getVelocityX(self: any): number
	return getVelocity(self, self.meanX)
end

function VelocityTracker.getVelocityY(self: any): number
	return getVelocity(self, self.meanY)
end

local GestureDetector = setmetatable({}, InputProcessor :: any)
GestureDetector.__index = GestureDetector

export type GestureDetector = any

GestureDetector.GestureListener = table.freeze(GestureListener)
GestureDetector.VelocityTracker = table.freeze(VelocityTracker)

-- Not upstream's: how many of the host's pixels one of a tap square's is. A host whose pixels are larger than a phone's own
-- sets it before the first detector is made.
GestureDetector.tapScale = 1

-- (long)(seconds * 1000000000L)
local function toNanos(seconds: number): number
	return (math.modf(f32(seconds * 1000000000)))
end

-- GestureDetector.new(listener), with halfTapSquareSize=20, tapCountInterval=0.4f, longPressDuration=1.1f and
-- maxFlingDelay=0.15f; GestureDetector.new(halfTapSquareSize, tapCountInterval, longPressDuration, maxFlingDelay,
-- listener); or, with halfTapRectangleWidth and halfTapRectangleHeight in place of the square's size, six arguments.
--
-- halfTapSquareSize: half width in pixels of the square around an initial touch event.
-- tapCountInterval: time in seconds that must pass for two touch down/up sequences to be detected as consecutive taps.
-- longPressDuration: time in seconds that must pass for the detector to fire a longPress event.
-- maxFlingDelay: time in seconds the finger must have been dragged for a fling event to be fired.
-- listener: may be nil if the listener will be set later, upstream says; it never is, and most events need it.
function GestureDetector.new(...: any): GestureDetector
	local count = select("#", ...)
	local width: number, height: number, tapInterval: number, longPress: number, flingDelay: number, listener: any
	if count <= 1 then
		width, height, tapInterval, longPress, flingDelay, listener = 20, 20, 0.4, 1.1, 0.15, (...)
	elseif count == 5 then
		width, tapInterval, longPress, flingDelay, listener = ...
		height = width
	else
		width, height, tapInterval, longPress, flingDelay, listener = ...
	end
	local self: any = setmetatable({
		listener = listener,
		tracker = VelocityTracker.new(),
		pointer2 = Vec2.new(),
		initialPointer1 = Vec2.new(),
		initialPointer2 = Vec2.new(),
		longPressFired = false,
		pointer1 = Vec2.new(),
		tapRectangleWidth = f32(width * GestureDetector.tapScale),
		tapRectangleHeight = f32(height * GestureDetector.tapScale),
		tapCountInterval = toNanos(f32(tapInterval)),
		longPressSeconds = f32(longPress),
		maxFlingDelay = toNanos(f32(flingDelay)),
		inTapRectangle = false,
		tapCount = 0,
		lastTapTime = 0,
		lastTapX = 0,
		lastTapY = 0,
		lastTapPointer = 0,
		lastTapButton = nil,
		pinching = false,
		panning = false,
		tapRectangleCenterX = 0,
		tapRectangleCenterY = 0,
		gestureStartTime = 0,
	}, GestureDetector)
	self.longPressTask = Timer.Task.new(function()
		if not self.longPressFired then
			self.longPressFired = self.listener:longPress(self.pointer1.x, self.pointer1.y)
		end
	end)
	return self
end

function GestureDetector.getListener(self: GestureDetector): any
	return self.listener
end

function GestureDetector.touchDown(
	self: GestureDetector,
	x: number,
	y: number,
	pointer: number,
	button: KeyCode
): boolean
	if pointer > 1 then
		return false
	end

	if pointer == 0 then
		self.pointer1:set(x, y)
		self.gestureStartTime = Core.input:getCurrentEventTime()
		self.tracker:start(x, y, self.gestureStartTime)
		if Core.input:isTouched(1) then
			-- Start pinch.
			self.inTapRectangle = false
			self.pinching = true
			self.initialPointer1:set(self.pointer1)
			self.initialPointer2:set(self.pointer2)
			self.longPressTask:cancel()
		else
			-- Normal touch down.
			self.inTapRectangle = true
			self.pinching = false
			self.longPressFired = false
			self.tapRectangleCenterX = x
			self.tapRectangleCenterY = y
			if not self.longPressTask:isScheduled() then
				Timer.schedule(self.longPressTask, self.longPressSeconds)
			end
		end
	else
		-- Start pinch.
		self.pointer2:set(x, y)
		self.inTapRectangle = false
		self.pinching = true
		self.initialPointer1:set(self.pointer1)
		self.initialPointer2:set(self.pointer2)
		self.longPressTask:cancel()
	end
	return self.listener:touchDown(x, y, pointer, button)
end

function GestureDetector.touchDragged(self: GestureDetector, x: number, y: number, pointer: number): boolean
	if pointer > 1 then
		return false
	end
	if self.longPressFired then
		return false
	end

	if pointer == 0 then
		self.pointer1:set(x, y)
	else
		self.pointer2:set(x, y)
	end

	-- handle pinch zoom
	if self.pinching then
		local listener = self.listener
		if listener ~= nil then
			local result = listener:pinch(self.initialPointer1, self.initialPointer2, self.pointer1, self.pointer2)
			return listener:zoom(self.initialPointer1:dst(self.initialPointer2), self.pointer1:dst(self.pointer2))
				or result
		end
		return false
	end

	-- update tracker
	self.tracker:update(x, y, Core.input:getCurrentEventTime())

	-- check if we are still tapping.
	if
		self.inTapRectangle
		and not self:isWithinTapRectangle(x, y, self.tapRectangleCenterX, self.tapRectangleCenterY)
	then
		self.longPressTask:cancel()
		self.inTapRectangle = false
	end

	-- if we have left the tap square, we are panning
	if not self.inTapRectangle then
		self.panning = true
		return self.listener:pan(x, y, self.tracker.deltaX, self.tracker.deltaY)
	end

	return false
end

function GestureDetector.touchUp(self: GestureDetector, x: number, y: number, pointer: number, button: KeyCode): boolean
	if pointer > 1 then
		return false
	end

	-- check if we are still tapping.
	if
		self.inTapRectangle
		and not self:isWithinTapRectangle(x, y, self.tapRectangleCenterX, self.tapRectangleCenterY)
	then
		self.inTapRectangle = false
	end

	local wasPanning = self.panning
	self.panning = false

	self.longPressTask:cancel()
	if self.longPressFired then
		return false
	end

	if self.inTapRectangle then
		-- handle taps
		if
			self.lastTapButton ~= button
			or self.lastTapPointer ~= pointer
			or Time.nanos() - self.lastTapTime > self.tapCountInterval
			or not self:isWithinTapRectangle(x, y, self.lastTapX, self.lastTapY)
		then
			self.tapCount = 0
		end
		self.tapCount += 1
		self.lastTapTime = Time.nanos()
		self.lastTapX = x
		self.lastTapY = y
		self.lastTapButton = button
		self.lastTapPointer = pointer
		self.gestureStartTime = 0
		return self.listener:tap(x, y, self.tapCount, button)
	end

	if self.pinching then
		-- handle pinch end
		self.pinching = false
		self.listener:pinchStop()
		self.panning = true
		-- we are in pan mode again, reset velocity tracker
		if pointer == 0 then
			-- first pointer has lifted off, set up panning to use the second pointer...
			self.tracker:start(self.pointer2.x, self.pointer2.y, Core.input:getCurrentEventTime())
		else
			-- second pointer has lifted off, set up panning to use the first pointer...
			self.tracker:start(self.pointer1.x, self.pointer1.y, Core.input:getCurrentEventTime())
		end
		return false
	end

	-- handle no longer panning
	local handled = false
	if wasPanning and not self.panning then
		handled = self.listener:panStop(x, y, pointer, button)
	end

	-- handle fling
	self.gestureStartTime = 0
	local now = Core.input:getCurrentEventTime()
	if now - self.tracker.lastTime < self.maxFlingDelay then
		self.tracker:update(x, y, now)
		handled = self.listener:fling(self.tracker:getVelocityX(), self.tracker:getVelocityY(), button) or handled
	end
	return handled
end

-- No further gesture events will be triggered for the current touch, if any.
function GestureDetector.cancel(self: GestureDetector)
	self.longPressTask:cancel()
	self.longPressFired = true
end

-- Whether the user touched the screen long enough to trigger a long press event, or for as many seconds as given.
function GestureDetector.isLongPressed(self: GestureDetector, duration: number?): boolean
	if self.gestureStartTime == 0 then
		return false
	end
	return Time.nanos() - self.gestureStartTime > toNanos(f32(duration or self.longPressSeconds))
end

function GestureDetector.isPanning(self: GestureDetector): boolean
	return self.panning
end

function GestureDetector.reset(self: GestureDetector)
	self.gestureStartTime = 0
	self.panning = false
	self.inTapRectangle = false
	self.tracker.lastTime = 0
end

function GestureDetector.isWithinTapRectangle(
	self: GestureDetector,
	x: number,
	y: number,
	centerX: number,
	centerY: number
): boolean
	return math.abs(f32(x - centerX)) < self.tapRectangleWidth and math.abs(f32(y - centerY)) < self.tapRectangleHeight
end

-- The tap square will not longer be used for the current touch.
function GestureDetector.invalidateTapSquare(self: GestureDetector)
	self.inTapRectangle = false
end

function GestureDetector.setTapSquareSize(self: GestureDetector, halfTapSquareSize: number)
	self:setTapRectangleSize(halfTapSquareSize, halfTapSquareSize)
end

function GestureDetector.setTapRectangleSize(
	self: GestureDetector,
	halfTapRectangleWidth: number,
	halfTapRectangleHeight: number
)
	self.tapRectangleWidth = f32(halfTapRectangleWidth * GestureDetector.tapScale)
	self.tapRectangleHeight = f32(halfTapRectangleHeight * GestureDetector.tapScale)
end

-- tapCountInterval: time in seconds that must pass for two touch down/up sequences to be detected as consecutive taps.
function GestureDetector.setTapCountInterval(self: GestureDetector, tapCountInterval: number)
	self.tapCountInterval = toNanos(f32(tapCountInterval))
end

function GestureDetector.setLongPressSeconds(self: GestureDetector, longPressSeconds: number)
	self.longPressSeconds = f32(longPressSeconds)
end

-- maxFlingDelay is in nanoseconds here, unlike the constructor's.
function GestureDetector.setMaxFlingDelay(self: GestureDetector, maxFlingDelay: number)
	self.maxFlingDelay = maxFlingDelay
end

return GestureDetector
