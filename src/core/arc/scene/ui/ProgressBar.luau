--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/ProgressBar.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- A progress bar is a widget that visually displays the progress of some activity or a value within given range. The
-- progress bar has a range (min, max) and a stepping between each value it represents. The percentage of completeness
-- typically starts out as an empty progress bar and gradually becomes filled in as the task or variable value progresses.
--
-- ChangeEvent is fired when the progress bar knob is moved. Cancelling the event will move the knob to where it was
-- previously.
--
-- For a horizontal progress bar, its preferred height is determined by the larger of the knob and background, and the
-- preferred width is 140, a relatively arbitrary size. These parameters are reversed for a vertical progress bar.
-- @author mzechner
-- @author Nathan Sweet
local ChangeListener = require("../event/ChangeListener")
local Class = require("../../../java/Class")
local Core = require("../../Core")
local Draw = require("../../graphics/g2d/Draw")
local Element = require("../Element")
local Interp = require("../../math/Interp")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Pools = require("../../util/pooling/Pools")
local Style = require("../style/Style")

local f32, max, min, toInt = Num.f32, Num.max, Num.min, Num.toInt
local floor = math.floor
local ChangeEvent = ChangeListener.ChangeEvent

local ProgressBar: any = setmetatable({}, Element)
ProgressBar.__index = ProgressBar
ProgressBar.__newindex = Element.__newindex

export type ProgressBar = any

-- The style for a progress bar, see ProgressBar. Its drawables may all be nil:
-- - background: the progress bar background, stretched only in one direction. disabledBackground.
-- - knob and disabledKnob, centered on the background.
-- - knobBefore, knobAfter, disabledKnobBefore, disabledKnobAfter.
-- @author mzechner
-- @author Nathan Sweet
local ProgressBarStyle: any = setmetatable({}, Style)
ProgressBarStyle.__index = ProgressBarStyle
ProgressBar.ProgressBarStyle = ProgressBarStyle

-- (self), (self, background, knob), and (self, style), which copies it.
function ProgressBarStyle.construct(self: any, background: any, knob: any)
	if background ~= nil and Obj.instanceOf(background, ProgressBarStyle) then
		local style = background
		self.background = style.background
		self.disabledBackground = style.disabledBackground
		self.knob = style.knob
		self.disabledKnob = style.disabledKnob
		self.knobBefore = style.knobBefore
		self.knobAfter = style.knobAfter
		self.disabledKnobBefore = style.disabledKnobBefore
		self.disabledKnobAfter = style.disabledKnobAfter
	else
		self.background = background
		self.knob = knob
	end
end

function ProgressBarStyle.new(background: any, knob: any): any
	local self = setmetatable({}, ProgressBarStyle)
	ProgressBarStyle.construct(self, background, knob)
	return self
end
Class.define(ProgressBarStyle, {
	name = "arc.scene.ui.ProgressBar$ProgressBarStyle",
	kind = "class",
	super = "arc.scene.style.Style",
	make = "0",
	opaque = true,
})
table.freeze(ProgressBarStyle)

local function raise(message: string): never
	error(`IllegalArgumentException: {message}`, 0)
end

-- Math.round(float), as an int.
local function roundInt(x: number): number
	return toInt(floor(x + 0.5))
end

-- The same, as the float a drawable takes.
local function round(x: number): number
	return f32(roundInt(x))
end

-- Creates a new progress bar. If horizontal, its width is determined by the prefWidth parameter, and its height is
-- determined by the maximum of the height of either the progress bar NinePatch or progress bar handle TextureRegion. The min
-- and max values determine the range the values of this progress bar can take on, the stepSize parameter specifies the
-- distance between individual values.
--
-- E.g. min could be 4, max could be 10 and stepSize could be 0.2, giving you a total of 30 values, 4.0 4.2, 4.4 and so on.
function ProgressBar.construct(
	self: any,
	minValue: number,
	maxValue: number,
	stepSize: number,
	vertical: boolean,
	style: any
)
	Element.construct(self)
	self.position = 0
	self.disabled = false
	self.animateFromValue = 0
	self.animateDuration = 0
	self.animateTime = 0
	self.animateInterpolation = Interp.linear
	self.visualInterpolation = Interp.linear
	self.round = true

	if minValue > maxValue then
		raise(`max must be > min. min,max: {Num.floatToString(minValue)}, {Num.floatToString(maxValue)}`)
	end
	if stepSize <= 0 then
		raise(`stepSize must be > 0: {Num.floatToString(stepSize)}`)
	end
	self:setStyle(style)
	self.min = minValue
	self.max = maxValue
	self.stepSize = stepSize
	self.vertical = vertical
	self.value = minValue
	self:setSize(self:getPrefWidth(), self:getPrefHeight())
end

function ProgressBar.new(
	minValue: number,
	maxValue: number,
	stepSize: number,
	vertical: boolean,
	style: any
): ProgressBar
	local self = setmetatable({}, ProgressBar)
	ProgressBar.construct(self, minValue, maxValue, stepSize, vertical, style)
	return self
end

-- Returns the progress bar's style. Modifying the returned style may not have an effect until setStyle() is called.
function ProgressBar.getStyle(self: ProgressBar): any
	return self.style
end

function ProgressBar.setStyle(self: ProgressBar, style: any)
	if style == nil then
		raise("style cannot be null.")
	end
	self.style = style
	self:invalidateHierarchy()
end

function ProgressBar.act(self: ProgressBar, delta: number)
	Element.act(self, delta)
	if self.animateTime > 0 then
		self.animateTime = f32(self.animateTime - delta)
		local stage = self:getScene()
		if stage ~= nil and stage:getActionsRequestRendering() then
			Core.graphics:requestRendering()
		end
	end
end

local function backgroundOf(self: any): any
	local style = self.style
	return if self.disabled and style.disabledBackground ~= nil then style.disabledBackground else style.background
end

function ProgressBar.draw(self: ProgressBar)
	local style = self.style
	local disabled = self.disabled
	local knob = self:getKnobDrawable()
	local bg = backgroundOf(self)
	local knobBefore = if disabled and style.disabledKnobBefore ~= nil
		then style.disabledKnobBefore
		else style.knobBefore
	local knobAfter = if disabled and style.disabledKnobAfter ~= nil then style.disabledKnobAfter else style.knobAfter

	local color = self.color
	local x, y = self.x, self.y
	local width, height = self:getWidth(), self:getHeight()
	local knobHeight = if knob == nil then 0 else knob:getMinHeight()
	local knobWidth = if knob == nil then 0 else knob:getMinWidth()
	local percent = self:getVisualPercent()
	local rounds = self.round

	Draw.color(color.r, color.g, color.b, f32(color.a * self.parentAlpha))

	if self.vertical then
		local positionHeight = height

		local bgTopHeight = 0
		if bg ~= nil then
			local bgWidth = bg:getMinWidth()
			if rounds then
				bg:draw(round(f32(x + f32(f32(width - bgWidth) * 0.5))), y, round(bgWidth), height)
			else
				bg:draw(f32(f32(x + width) - f32(bgWidth * 0.5)), y, bgWidth, height)
			end
			bgTopHeight = bg:getTopHeight()
			positionHeight = f32(positionHeight - f32(bgTopHeight + bg:getBottomHeight()))
		end

		local knobHeightHalf = 0
		local position = self.position
		if self.min ~= self.max then
			if knob == nil then
				knobHeightHalf = if knobBefore == nil then 0 else f32(knobBefore:getMinHeight() * 0.5)
				position = f32(f32(positionHeight - knobHeightHalf) * percent)
				position = min(f32(positionHeight - knobHeightHalf), position)
			else
				knobHeightHalf = f32(knobHeight * 0.5)
				position = f32(f32(positionHeight - knobHeight) * percent)
				position = f32(min(f32(positionHeight - knobHeight), position) + bg:getBottomHeight())
			end
			position = max(0, position)
			self.position = position
		end

		if knobBefore ~= nil then
			local offset = 0
			if bg ~= nil then
				offset = bgTopHeight
			end
			local beforeWidth = knobBefore:getMinWidth()
			local left = f32(x + f32(f32(width - beforeWidth) * 0.5))
			if rounds then
				knobBefore:draw(
					round(left),
					round(f32(y + offset)),
					round(beforeWidth),
					round(f32(position + knobHeightHalf))
				)
			else
				knobBefore:draw(left, f32(y + offset), beforeWidth, f32(position + knobHeightHalf))
			end
		end
		if knobAfter ~= nil then
			local afterWidth = knobAfter:getMinWidth()
			local left = f32(x + f32(f32(width - afterWidth) * 0.5))
			local bottom = f32(f32(y + position) + knobHeightHalf)
			local rest = f32(f32(height - position) - knobHeightHalf)
			if rounds then
				knobAfter:draw(round(left), round(bottom), round(afterWidth), round(rest))
			else
				knobAfter:draw(left, bottom, afterWidth, rest)
			end
		end
		if knob ~= nil then
			local left = f32(x + f32(f32(width - knobWidth) * 0.5))
			if rounds then
				knob:draw(round(left), round(f32(y + position)), round(knobWidth), round(knobHeight))
			else
				knob:draw(left, f32(y + position), knobWidth, knobHeight)
			end
		end
	else
		local positionWidth = width
		local bgLeftWidth = 0

		if bg ~= nil then
			--currently draws background under *everything*, not limited by bg height
			bg:draw(x, y, width, height)
		end

		local knobWidthHalf = 0
		local position = self.position
		if self.min ~= self.max then
			if knob == nil then
				knobWidthHalf = if knobBefore == nil then 0 else f32(knobBefore:getMinWidth() * 0.5)
				position = f32(f32(positionWidth - knobWidthHalf) * percent)
				position = min(f32(positionWidth - knobWidthHalf), position)
			else
				knobWidthHalf = f32(knobWidth * 0.5)
				position = f32(f32(positionWidth - knobWidth) * percent)
				position = f32(min(f32(positionWidth - knobWidth), position) + bgLeftWidth)
			end
			position = max(0, position)
			self.position = position
		end

		if knobBefore ~= nil then
			local offset = 0
			if bg ~= nil then
				offset = bgLeftWidth
			end
			local beforeHeight = knobBefore:getMinHeight()
			local bottom = f32(y + f32(f32(height - beforeHeight) * 0.5))
			if rounds then
				knobBefore:draw(
					round(f32(x + offset)),
					round(bottom),
					round(f32(position + knobWidthHalf)),
					round(beforeHeight)
				)
			else
				knobBefore:draw(f32(x + offset), bottom, f32(position + knobWidthHalf), beforeHeight)
			end
		end
		if knobAfter ~= nil then
			local afterHeight = knobAfter:getMinHeight()
			local left = f32(f32(x + position) + knobWidthHalf)
			local bottom = f32(y + f32(f32(height - afterHeight) * 0.5))
			local rest = f32(f32(width - position) - knobWidthHalf)
			if rounds then
				knobAfter:draw(round(left), round(bottom), round(rest), round(afterHeight))
			else
				knobAfter:draw(left, bottom, rest, afterHeight)
			end
		end
		if knob ~= nil then
			local bottom = f32(y + f32(f32(height - knobHeight) * 0.5))
			if rounds then
				knob:draw(round(f32(x + position)), round(bottom), round(knobWidth), round(knobHeight))
			else
				knob:draw(f32(x + position), bottom, knobWidth, knobHeight)
			end
		end
	end
end

function ProgressBar.getValue(self: ProgressBar): number
	return self.value
end

-- If animating the progress bar value, this returns the value current displayed.
function ProgressBar.getVisualValue(self: ProgressBar): number
	if self.animateTime > 0 then
		return Interp.apply(
			self.animateInterpolation,
			self.animateFromValue,
			self.value,
			f32(1 - f32(self.animateTime / self.animateDuration))
		)
	end
	return self.value
end

function ProgressBar.getPercent(self: ProgressBar): number
	return f32(f32(self.value - self.min) / f32(self.max - self.min))
end

function ProgressBar.getVisualPercent(self: ProgressBar): number
	return self.visualInterpolation(f32(f32(self:getVisualValue() - self.min) / f32(self.max - self.min)))
end

function ProgressBar.getKnobDrawable(self: ProgressBar): any
	local style = self.style
	return if self.disabled and style.disabledKnob ~= nil then style.disabledKnob else style.knob
end

-- Returns progress bar visual position within the range.
function ProgressBar.getKnobPosition(self: ProgressBar): number
	return self.position
end

-- Sets the progress bar position, rounded to the nearest step size and clamped to the minimum and maximum values. clamp()
-- can be overridden to allow values outside of the progress bar's min/max range.
-- fireChanged: false to skip the changed event.
-- Returns false if the value was not changed because the progress bar already had the value or it was canceled by a
-- listener.
function ProgressBar.setValue(self: ProgressBar, value: number, fireChanged: boolean?): boolean
	local fires = fireChanged ~= false
	value = self:clamp(f32(round(f32(value / self.stepSize)) * self.stepSize))
	local oldValue = self.value
	if value == oldValue then
		return false
	end
	local oldVisualValue = self:getVisualValue()
	self.value = value
	local changeEvent = if fires then Pools.obtain(ChangeEvent, ChangeEvent.new) else nil
	local cancelled = fires and self:fire(changeEvent)
	if cancelled then
		self.value = oldValue
	elseif self.animateDuration > 0 then
		self.animateFromValue = oldVisualValue
		self.animateTime = self.animateDuration
	end
	if fires then
		Pools.free(changeEvent)
	end
	return not cancelled
end

-- Clamps the value to the progress bar's min/max range. This can be overridden to allow a range different from the
-- progress bar knob's range.
function ProgressBar.clamp(self: ProgressBar, value: number): number
	return Mathf.clamp(value, self.min, self.max)
end

-- Sets the range of this progress bar. The progress bar's current value is clamped to the range.
function ProgressBar.setRange(self: ProgressBar, minValue: number, maxValue: number)
	if minValue > maxValue then
		raise("min must be <= max")
	end
	self.min = minValue
	self.max = maxValue
	if self.value < minValue then
		self:setValue(minValue)
	elseif self.value > maxValue then
		self:setValue(maxValue)
	end
end

function ProgressBar.getPrefWidth(self: ProgressBar): number
	if self.vertical then
		local knob = self:getKnobDrawable()
		return max(if knob == nil then 0 else knob:getMinWidth(), backgroundOf(self):getMinWidth())
	end
	return 140
end

function ProgressBar.getPrefHeight(self: ProgressBar): number
	if self.vertical then
		return 140
	end
	local knob = self:getKnobDrawable()
	local bg = backgroundOf(self)
	return max(if knob == nil then 0 else knob:getMinHeight(), if bg == nil then 0 else bg:getMinHeight())
end

function ProgressBar.getMinValue(self: ProgressBar): number
	return self.min
end

function ProgressBar.getMaxValue(self: ProgressBar): number
	return self.max
end

function ProgressBar.getStepSize(self: ProgressBar): number
	return self.stepSize
end

function ProgressBar.setStepSize(self: ProgressBar, stepSize: number)
	if stepSize <= 0 then
		raise(`steps must be > 0: {Num.floatToString(stepSize)}`)
	end
	self.stepSize = stepSize
end

-- If > 0, changes to the progress bar value via setValue() will happen over this duration in seconds.
function ProgressBar.setAnimateDuration(self: ProgressBar, duration: number)
	self.animateDuration = duration
end

-- Sets the interpolation to use for setAnimateDuration().
function ProgressBar.setAnimateInterpolation(self: ProgressBar, animateInterpolation: any)
	if animateInterpolation == nil then
		raise("animateInterpolation cannot be null.")
	end
	self.animateInterpolation = animateInterpolation
end

-- Sets the interpolation to use for display.
function ProgressBar.setVisualInterpolation(self: ProgressBar, interpolation: any)
	self.visualInterpolation = interpolation
end

-- If true (the default), inner Drawable positions and sizes are rounded to integers.
function ProgressBar.setRound(self: ProgressBar, rounds: boolean)
	self.round = rounds
end

function ProgressBar.isDisabled(self: ProgressBar): boolean
	return self.disabled
end

function ProgressBar.setDisabled(self: ProgressBar, disabled: boolean)
	self.disabled = disabled
end

-- True if the progress bar is vertical, false if it is horizontal.
function ProgressBar.isVertical(self: ProgressBar): boolean
	return self.vertical
end

Class.define(ProgressBar, {
	name = "arc.scene.ui.ProgressBar",
	kind = "class",
	super = "arc.scene.Element",
	interfaces = { "arc.scene.utils.Disableable" },
	opaque = true,
})
return table.freeze(ProgressBar) :: any
