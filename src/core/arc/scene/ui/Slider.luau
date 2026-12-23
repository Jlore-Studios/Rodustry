--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/Slider.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the two constructors are one.

-- A slider is a horizontal indicator that allows a user to set a value. The slider has a range (min, max) and a stepping
-- between each value the slider represents.
--
-- ChangeEvent is fired when the slider knob is moved. Canceling the event will move the knob to where it was previously.
--
-- For a horizontal progress bar, its preferred height is determined by the larger of the knob and background, and the
-- preferred width is 140, a relatively arbitrary size. These parameters are reversed for a vertical progress bar.
-- @author mzechner
-- @author Nathan Sweet
local ChangeListener = require("../event/ChangeListener")
local Class = require("../../../java/Class")
local Core = require("../../Core")
local Element = require("../Element")
local HandCursorListener = require("../event/HandCursorListener")
local InputListener = require("../event/InputListener")
local Interp = require("../../math/Interp")
local KeyCode = require("../../input/KeyCode")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Pools = require("../../util/pooling/Pools")
local ProgressBar = require("./ProgressBar")

local f32, max, min = Num.f32, Num.max, Num.min
local ChangeEvent = ChangeListener.ChangeEvent

local Slider: any = setmetatable({}, ProgressBar)
Slider.__index = Slider
Slider.__newindex = Element.__newindex

export type Slider = any

-- The style for a slider, see Slider. knobOver and knobDown may be nil too.
-- @author mzechner
-- @author Nathan Sweet
local SliderStyle: any = setmetatable({}, ProgressBar.ProgressBarStyle)
SliderStyle.__index = SliderStyle
Slider.SliderStyle = SliderStyle

function SliderStyle.new(): any
	local self = setmetatable({}, SliderStyle)
	ProgressBar.ProgressBarStyle.construct(self)
	return self
end
Class.define(SliderStyle, {
	name = "arc.scene.ui.Slider$SliderStyle",
	kind = "class",
	super = "arc.scene.ui.ProgressBar$ProgressBarStyle",
	make = "0",
	opaque = true,
})
table.freeze(SliderStyle)

-- Creates a new slider. If horizontal, its width is determined by the prefWidth parameter, its height is determined by the
-- maximum of the height of either the slider NinePatch or slider handle TextureRegion. The min and max values determine the
-- range the values of this slider can take on, the stepSize parameter specifies the distance between individual values.
-- E.g. min could be 4, max could be 10 and stepSize could be 0.2, giving you a total of 30 values, 4.0 4.2, 4.4 and so on.
-- style: the scene's if it's left out.
function Slider.construct(
	self: any,
	minValue: number,
	maxValue: number,
	stepSize: number,
	vertical: boolean,
	style: any
)
	self.mouseOver = false
	-- Java's field is 0 while ProgressBar's constructor runs, so the first preferred size is the dragged knob's.
	self.draggingPointer = 0
	ProgressBar.construct(
		self,
		minValue,
		maxValue,
		stepSize,
		vertical,
		if style == nil then Core.scene:getStyle(SliderStyle) else style
	)
	self.draggingPointer = -1
	self.visualInterpolationInverse = Interp.linear
	self.snapValues = nil
	self.threshold = 0

	self:addListener(HandCursorListener.new())
	local listener = InputListener.new()
	function listener.touchDown(_: any, _event: any, x: number, y: number, pointer: number, _button: any): boolean
		if self.disabled then
			return false
		end
		if self.draggingPointer ~= -1 then
			return false
		end
		self.draggingPointer = pointer
		self:calculatePositionAndValue(x, y)
		return true
	end
	function listener.touchUp(_: any, _event: any, x: number, y: number, pointer: number, _button: any)
		if pointer ~= self.draggingPointer then
			return
		end
		self.draggingPointer = -1
		if not self:calculatePositionAndValue(x, y) then
			-- Fire an event on touchUp even if the value didn't change, so listeners can see when a drag ends via isDragging.
			local changeEvent = Pools.obtain(ChangeEvent, ChangeEvent.new)
			self:fire(changeEvent)
			Pools.free(changeEvent)
		end
	end
	function listener.touchDragged(_: any, _event: any, x: number, y: number, _pointer: number)
		self:calculatePositionAndValue(x, y)
	end
	function listener.enter(_: any, _event: any, _x: number, _y: number, pointer: number, _fromActor: any)
		if pointer == -1 then
			self.mouseOver = true
		end
	end
	function listener.exit(_: any, _event: any, _x: number, _y: number, pointer: number, _toActor: any)
		if pointer == -1 then
			self.mouseOver = false
		end
	end
	self:addListener(listener)
end

function Slider.new(minValue: number, maxValue: number, stepSize: number, vertical: boolean, style: any): Slider
	local self = setmetatable({}, Slider)
	Slider.construct(self, minValue, maxValue, stepSize, vertical, style)
	return self
end

function Slider.setStyle(self: Slider, style: any)
	if style == nil then
		error("NullPointerException: style cannot be null", 0)
	end
	if not Obj.instanceOf(style, SliderStyle) then
		error("IllegalArgumentException: style must be a SliderStyle.", 0)
	end
	ProgressBar.setStyle(self, style)
end

function Slider.getKnobDrawable(self: Slider): any
	local style = self:getStyle()
	if self.disabled and style.disabledKnob ~= nil then
		return style.disabledKnob
	elseif self:isDragging() and style.knobDown ~= nil then
		return style.knobDown
	elseif self.mouseOver and style.knobOver ~= nil then
		return style.knobOver
	end
	return style.knob
end

function Slider.calculatePositionAndValue(self: Slider, x: number, y: number): boolean
	local style = self:getStyle()
	local knob = self:getKnobDrawable()
	local bg = if self.disabled and style.disabledBackground ~= nil then style.disabledBackground else style.background

	local value
	local oldPosition = self.position

	local minValue = self:getMinValue()
	local maxValue = self:getMaxValue()

	local along, length, knobLength
	if self.vertical then
		length = f32(f32(self:getHeight() - bg:getTopHeight()) - bg:getBottomHeight())
		knobLength = if knob == nil then 0 else knob:getMinHeight()
		along = f32(f32(y - bg:getBottomHeight()) - f32(knobLength * 0.5))
	else
		length = f32(f32(self:getWidth() - bg:getLeftWidth()) - bg:getRightWidth())
		knobLength = if knob == nil then 0 else knob:getMinWidth()
		along = f32(f32(x - bg:getLeftWidth()) - f32(knobLength * 0.5))
	end
	local free = f32(length - knobLength)
	value = f32(minValue + f32(f32(maxValue - minValue) * self.visualInterpolationInverse(f32(along / free))))
	self.position = min(free, max(0, along))

	local oldValue = value
	if not Core.input:keyDown(KeyCode.shiftLeft) and not Core.input:keyDown(KeyCode.shiftRight) then
		value = self:snap(value)
	end
	local valueSet = self:setValue(value)
	if value == oldValue then
		self.position = oldPosition
	end
	return valueSet
end

function Slider.moved(self: Slider, listener: (number) -> ())
	self:changed(function()
		listener(self:getValue())
	end)
end

-- Returns a snapped value.
function Slider.snap(self: Slider, value: number): number
	local snapValues = self.snapValues
	if snapValues == nil then
		return value
	end
	for _, snapValue in snapValues do
		if math.abs(f32(value - snapValue)) <= self.threshold then
			return snapValue
		end
	end
	return value
end

-- Will make this progress bar snap to the specified values, if the knob is within the threshold.
-- values: an array, or nil.
function Slider.setSnapToValues(self: Slider, values: { number }?, threshold: number)
	self.snapValues = values
	self.threshold = threshold
end

-- Returns true if the slider is being dragged.
function Slider.isDragging(self: Slider): boolean
	return self.draggingPointer ~= -1
end

-- Sets the inverse interpolation to use for display. This should perform the inverse of the visual interpolation.
function Slider.setVisualInterpolationInverse(self: Slider, interpolation: any)
	self.visualInterpolationInverse = interpolation
end

Class.define(Slider, {
	name = "arc.scene.ui.Slider",
	kind = "class",
	super = "arc.scene.ui.ProgressBar",
	opaque = true,
})
return table.freeze(Slider) :: any
