--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/Touchpad.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the two constructors are one.

-- An on-screen joystick. The movement area of the joystick is circular, centered on the touchpad, and its size determined by
-- the smaller touchpad dimension.
--
-- The preferred size of the touchpad is determined by the background.
--
-- ChangeEvent is fired when the touchpad knob is moved. Cancelling the event will move the knob to where it was previously.
-- @author Josh Street
local ChangeListener = require("../event/ChangeListener")
local Circle = require("../../math/geom/Circle")
local Class = require("../../../java/Class")
local Core = require("../../Core")
local Draw = require("../../graphics/g2d/Draw")
local Element = require("../Element")
local InputListener = require("../event/InputListener")
local Num = require("../../../java/Num")
local Pools = require("../../util/pooling/Pools")
local Vec2 = require("../../math/geom/Vec2")

local f32, max, min = Num.f32, Num.max, Num.min
local ChangeEvent = ChangeListener.ChangeEvent

local Touchpad: any = setmetatable({}, Element)
Touchpad.__index = Touchpad
Touchpad.__newindex = Element.__newindex

export type Touchpad = any

-- The style for a Touchpad: its background, stretched in both directions, and its knob, drawables which may be nil.
-- @author Josh Street
local TouchpadStyle: any = {}
TouchpadStyle.__index = TouchpadStyle
Touchpad.TouchpadStyle = TouchpadStyle

-- new(), new(background, knob), and new(style), which copies it.
function TouchpadStyle.new(background: any, knob: any): any
	local self: any = setmetatable({}, TouchpadStyle)
	if background ~= nil and getmetatable(background) == TouchpadStyle then
		self.background = background.background
		self.knob = background.knob
	else
		self.background = background
		self.knob = knob
	end
	return self
end
Class.define(TouchpadStyle, {
	name = "arc.scene.ui.Touchpad$TouchpadStyle",
	kind = "class",
	make = "0",
	opaque = true,
})
table.freeze(TouchpadStyle)

local function raise(message: string): never
	error(`IllegalArgumentException: {message}`, 0)
end

-- deadzoneRadius: the distance in pixels from the center of the touchpad required for the knob to be moved. style: the
-- scene's if it's left out.
function Touchpad.construct(self: any, deadzoneRadius: number, style: any)
	Element.construct(self)
	self.knobBounds = Circle.new(0, 0, 0)
	self.touchBounds = Circle.new(0, 0, 0)
	self.deadzoneBounds = Circle.new(0, 0, 0)
	self.knobPosition = Vec2.new()
	self.knobPercent = Vec2.new()
	self.touched = false
	self.resetOnTouchUp = true

	if style == nil then
		style = Core.scene:getStyle(TouchpadStyle)
	end
	if deadzoneRadius < 0 then
		raise("deadzoneRadius must be > 0")
	end
	self.deadzoneRadius = deadzoneRadius

	self.knobPosition:set(f32(self:getWidth() / 2), f32(self:getHeight() / 2))

	self:setStyle(style)
	self:setSize(self:getPrefWidth(), self:getPrefHeight())

	local listener = InputListener.new()
	function listener.touchDown(_: any, _event: any, x: number, y: number, _pointer: number, _button: any): boolean
		if self.touched then
			return false
		end
		self.touched = true
		self:calculatePositionAndValue(x, y, false)
		return true
	end
	function listener.touchDragged(_: any, _event: any, x: number, y: number, _pointer: number)
		self:calculatePositionAndValue(x, y, false)
	end
	function listener.touchUp(_: any, _event: any, x: number, y: number, _pointer: number, _button: any)
		self.touched = false
		self:calculatePositionAndValue(x, y, self.resetOnTouchUp)
	end
	self:addListener(listener)
end

function Touchpad.new(deadzoneRadius: number, style: any): Touchpad
	local self = setmetatable({}, Touchpad)
	Touchpad.construct(self, deadzoneRadius, style)
	return self
end

function Touchpad.calculatePositionAndValue(self: Touchpad, x: number, y: number, isTouchUp: boolean)
	local knobPosition, knobPercent, knobBounds = self.knobPosition, self.knobPercent, self.knobBounds
	local oldPositionX, oldPositionY = knobPosition.x, knobPosition.y
	local oldPercentX, oldPercentY = knobPercent.x, knobPercent.y
	local centerX, centerY = knobBounds.x, knobBounds.y
	knobPosition:set(centerX, centerY)
	knobPercent:set(0, 0)
	if not isTouchUp then
		if not self.deadzoneBounds:contains(x, y) then
			knobPercent:set(f32(f32(x - centerX) / knobBounds.radius), f32(f32(y - centerY) / knobBounds.radius))
			local length = knobPercent:len()
			if length > 1 then
				knobPercent:scl(f32(1 / length))
			end
			if knobBounds:contains(x, y) then
				knobPosition:set(x, y)
			else
				knobPosition:set(knobPercent):nor():scl(knobBounds.radius):add(knobBounds.x, knobBounds.y)
			end
		end
	end
	if oldPercentX ~= knobPercent.x or oldPercentY ~= knobPercent.y then
		local changeEvent = Pools.obtain(ChangeEvent, ChangeEvent.new)
		if self:fire(changeEvent) then
			knobPercent:set(oldPercentX, oldPercentY)
			knobPosition:set(oldPositionX, oldPositionY)
		end
		Pools.free(changeEvent)
	end
end

-- Returns the touchpad's style. Modifying the returned style may not have an effect until setStyle() is called.
function Touchpad.getStyle(self: Touchpad): any
	return self.style
end

function Touchpad.setStyle(self: Touchpad, style: any)
	if style == nil then
		raise("style cannot be null")
	end
	self.style = style
	self:invalidateHierarchy()
end

function Touchpad.hit(self: Touchpad, x: number, y: number, _touchable: boolean): any
	return if self.touchBounds:contains(x, y) then self else nil
end

function Touchpad.layout(self: Touchpad)
	local knob = self.style.knob
	-- Recalc margin and deadzone bounds
	local halfWidth = f32(self:getWidth() / 2)
	local halfHeight = f32(self:getHeight() / 2)
	local radius = min(halfWidth, halfHeight)
	self.touchBounds:set(halfWidth, halfHeight, radius)
	if knob ~= nil then
		radius = f32(radius - f32(max(knob:getMinWidth(), knob:getMinHeight()) / 2))
	end
	self.knobBounds:set(halfWidth, halfHeight, radius)
	self.deadzoneBounds:set(halfWidth, halfHeight, self.deadzoneRadius)
	-- Recalc margin values and knob position
	self.knobPosition:set(halfWidth, halfHeight)
	self.knobPercent:set(0, 0)
end

function Touchpad.draw(self: Touchpad)
	self:validate()

	local c = self.color
	Draw.color(c.r, c.g, c.b, f32(c.a * self.parentAlpha))

	local x, y = self.x, self.y
	local w, h = self:getWidth(), self:getHeight()

	local bg = self.style.background
	if bg ~= nil then
		bg:draw(x, y, w, h)
	end

	local knob = self.style.knob
	if knob ~= nil then
		x = f32(x + f32(self.knobPosition.x - f32(knob:getMinWidth() / 2)))
		y = f32(y + f32(self.knobPosition.y - f32(knob:getMinHeight() / 2)))
		knob:draw(x, y, knob:getMinWidth(), knob:getMinHeight())
	end
end

function Touchpad.getPrefWidth(self: Touchpad): number
	local background = self.style.background
	return if background ~= nil then background:getMinWidth() else 0
end

function Touchpad.getPrefHeight(self: Touchpad): number
	local background = self.style.background
	return if background ~= nil then background:getMinHeight() else 0
end

function Touchpad.isTouched(self: Touchpad): boolean
	return self.touched
end

function Touchpad.getResetOnTouchUp(self: Touchpad): boolean
	return self.resetOnTouchUp
end

-- reset: whether to reset the knob to the center on touch up.
function Touchpad.setResetOnTouchUp(self: Touchpad, reset: boolean)
	self.resetOnTouchUp = reset
end

-- deadzoneRadius: the distance in pixels from the center of the touchpad required for the knob to be moved.
function Touchpad.setDeadzone(self: Touchpad, deadzoneRadius: number)
	if deadzoneRadius < 0 then
		raise("deadzoneRadius must be > 0")
	end
	self.deadzoneRadius = deadzoneRadius
	self:invalidate()
end

-- Returns the x-position of the knob relative to the center of the widget. The positive direction is right.
function Touchpad.getKnobX(self: Touchpad): number
	return self.knobPosition.x
end

-- Returns the y-position of the knob relative to the center of the widget. The positive direction is up.
function Touchpad.getKnobY(self: Touchpad): number
	return self.knobPosition.y
end

-- Returns the x-position of the knob as a percentage from the center of the touchpad to the edge of the circular movement
-- area. The positive direction is right.
function Touchpad.getKnobPercentX(self: Touchpad): number
	return self.knobPercent.x
end

-- Returns the y-position of the knob as a percentage from the center of the touchpad to the edge of the circular movement
-- area. The positive direction is up.
function Touchpad.getKnobPercentY(self: Touchpad): number
	return self.knobPercent.y
end

Class.define(Touchpad, {
	name = "arc.scene.ui.Touchpad",
	kind = "class",
	super = "arc.scene.Element",
	opaque = true,
})
return table.freeze(Touchpad) :: any
