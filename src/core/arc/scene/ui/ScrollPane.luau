--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/ScrollPane.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a host may move what is in it as a whole.

-- A group that scrolls a child widget using scrollbars and/or mouse or touch dragging.
--
-- The widget is sized to its preferred size. If the widget's preferred width or height is less than the size of this scroll
-- pane, it is set to the size of this scroll pane. Scrollbars appear when the widget is larger than the scroll pane.
--
-- The scroll pane's preferred size is that of the child widget. At this size, the child widget will not need to scroll, so
-- the scroll pane is typically sized by ignoring the preferred size in one or both directions.
-- @author mzechner
-- @author Nathan Sweet
--
-- The translation: a field with a method's name has the suffix Field: scrollXField and scrollYField, whether it scrolls that
-- way, clampField and cancelTouchFocusField.
local Class = require("../../../java/Class")
local Core = require("../../Core")
local Cullable = require("../utils/Cullable")
local Draw = require("../../graphics/g2d/Draw")
local Element = require("../Element")
local ElementGestureListener = require("../event/ElementGestureListener")
local InputEvent = require("../event/InputEvent")
local InputListener = require("../event/InputListener")
local Interp = require("../../math/Interp")
local KeyCode = require("../../input/KeyCode")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Rect = require("../../math/geom/Rect")
local ScissorStack = require("../../graphics/g2d/ScissorStack")
local Slider = require("./Slider")
local Style = require("../style/Style")
local TextField = require("./TextField")
local Vec2 = require("../../math/geom/Vec2")
local WidgetGroup = require("./layout/WidgetGroup")

local f32, max, min, toInt = Num.f32, Num.max, Num.min, Num.toInt
local abs = math.abs
local clamp = Mathf.clamp
local TENTH, NINE_TENTHS = f32(0.1), f32(0.9)

local ScrollPane: any = setmetatable({}, WidgetGroup)
ScrollPane.__index = ScrollPane
ScrollPane.__newindex = Element.__newindex

export type ScrollPane = any

-- The style for a scroll pane, see ScrollPane. Its drawables may all be nil: background, corner, hScroll, hScrollKnob,
-- vScroll and vScrollKnob.
-- @author mzechner
-- @author Nathan Sweet
local ScrollPaneStyle: any = setmetatable({}, Style)
ScrollPaneStyle.__index = ScrollPaneStyle
ScrollPane.ScrollPaneStyle = ScrollPaneStyle

-- new(), and new(style), which copies it, but for its corner: upstream's leaves that out.
function ScrollPaneStyle.new(style: any): any
	local self: any = setmetatable({}, ScrollPaneStyle)
	if style ~= nil then
		self.background = style.background
		self.hScroll = style.hScroll
		self.hScrollKnob = style.hScrollKnob
		self.vScroll = style.vScroll
		self.vScrollKnob = style.vScrollKnob
	end
	return self
end
Class.define(ScrollPaneStyle, {
	name = "arc.scene.ui.ScrollPane$ScrollPaneStyle",
	kind = "class",
	super = "arc.scene.style.Style",
	make = "0",
	opaque = true,
})
table.freeze(ScrollPaneStyle)

local function raise(message: string): never
	error(`IllegalArgumentException: {message}`, 0)
end

-- What drags the bars, and asks for the scroll focus.
local function barListener(self: any): any
	local listener: any = InputListener.new()
	local handlePosition = 0
	local lastPoint = self.lastPoint
	local hScrollBounds, vScrollBounds = self.hScrollBounds, self.vScrollBounds
	local hKnobBounds, vKnobBounds = self.hKnobBounds, self.vKnobBounds

	function listener.enter()
		self:requestScroll()
	end

	function listener.touchDown(_: any, event: any, x: number, y: number, pointer: number, button: any): boolean
		if self.draggingPointer ~= -1 then
			return false
		end
		if pointer == 0 and button ~= KeyCode.mouseLeft then
			return false
		end
		self:requestScroll()

		if not self.flickScroll then
			self:resetFade()
		end

		if self.fadeAlpha == 0 then
			return false
		end

		if self.scrollXField and hScrollBounds:contains(x, y) then
			event:stop()
			self:resetFade()
			if hKnobBounds:contains(x, y) then
				lastPoint:set(x, y)
				handlePosition = hKnobBounds.x
				self.touchScrollH = true
				self.draggingPointer = pointer
				return true
			end
			self:setScrollX(f32(self.amountX + f32(self.areaWidth * (if x < hKnobBounds.x then -1 else 1))))
			return true
		end
		if self.scrollYField and vScrollBounds:contains(x, y) then
			event:stop()
			self:resetFade()
			if vKnobBounds:contains(x, y) then
				lastPoint:set(x, y)
				handlePosition = vKnobBounds.y
				self.touchScrollV = true
				self.draggingPointer = pointer
				return true
			end
			self:setScrollY(f32(self.amountY + f32(self.areaHeight * (if y < vKnobBounds.y then 1 else -1))))
			return true
		end
		return false
	end

	function listener.touchUp(_: any, _event: any, _x: number, _y: number, pointer: number, _button: any)
		if pointer ~= self.draggingPointer then
			return
		end
		self:cancel()
	end

	function listener.touchDragged(_: any, _event: any, x: number, y: number, pointer: number)
		if pointer ~= self.draggingPointer then
			return
		end
		if self.touchScrollH then
			local delta = f32(x - lastPoint.x)
			local scrollH = f32(handlePosition + delta)
			handlePosition = scrollH
			scrollH = max(hScrollBounds.x, scrollH)
			scrollH = min(f32(f32(hScrollBounds.x + hScrollBounds.width) - hKnobBounds.width), scrollH)
			local total = f32(hScrollBounds.width - hKnobBounds.width)
			if total ~= 0 then
				self:setScrollPercentX(f32(f32(scrollH - hScrollBounds.x) / total))
			end
			lastPoint:set(x, y)
		elseif self.touchScrollV then
			local delta = f32(y - lastPoint.y)
			local scrollV = f32(handlePosition + delta)
			handlePosition = scrollV
			scrollV = max(vScrollBounds.y, scrollV)
			scrollV = min(f32(f32(vScrollBounds.y + vScrollBounds.height) - vKnobBounds.height), scrollV)
			local total = f32(vScrollBounds.height - vKnobBounds.height)
			if total ~= 0 then
				self:setScrollPercentY(f32(1 - f32(f32(scrollV - vScrollBounds.y) / total)))
			end
			lastPoint:set(x, y)
		end
	end

	function listener.mouseMoved(): boolean
		if not self.flickScroll then
			self:resetFade()
		end
		self:requestScroll()
		return false
	end
	return listener
end

-- What pans and flings the pane.
local function flickListener(self: any): any
	local listener: any = ElementGestureListener.new()

	function listener.pan(_: any, _event: any, _x: number, _y: number, deltaX: number, deltaY: number)
		self:resetFade()
		self.amountX = f32(self.amountX - deltaX)
		self.amountY = f32(self.amountY + deltaY)
		self:clamp()
		if
			self.cancelTouchFocusField
			and ((self.scrollXField and deltaX ~= 0) or (self.scrollYField and deltaY ~= 0))
		then
			self:cancelTouchFocus()
		end
	end

	function listener.fling(_: any, _event: any, x: number, y: number, _button: any)
		if abs(x) > 150 and self.scrollXField then
			self.flingTimer = self.flingTime
			self.velocityX = x
			if self.cancelTouchFocusField then
				self:cancelTouchFocus()
			end
		end
		if abs(y) > 150 and self.scrollYField then
			self.flingTimer = self.flingTime
			self.velocityY = -y
			if self.cancelTouchFocusField then
				self:cancelTouchFocus()
			end
		end
	end

	function listener.handle(own: any, event: any): boolean
		if ElementGestureListener.handle(own, event) then
			if event.type == InputEvent.InputEventType.touchDown then
				self.flingTimer = 0
			end
			return true
		end
		return false
	end
	return listener
end

local function wheelListener(self: any): any
	local listener: any = InputListener.new()
	function listener.scrolled(_: any, _event: any, _x: number, _y: number, sx: number, sy: number): boolean
		self:resetFade()
		if self.scrollYField then
			self:setScrollY(f32(self.amountY + f32(self:getMouseWheelY() * sy)))
		end
		if self.scrollXField then
			self:setScrollX(f32(self.amountX + f32(self:getMouseWheelX() * sx)))
		end
		return self.scrollXField or self.scrollYField
	end
	return listener
end

-- What keeps the pane from moving while a slider or a text field in it is dragged.
local function holdListener(self: any): any
	local listener: any = InputListener.new()
	local on = false
	function listener.touchDown(_: any, _event: any, x: number, y: number, _pointer: number, _button: any): boolean
		local actor = self:hit(x, y, true)
		on = self.flickScroll
		if on and actor ~= nil and (Obj.instanceOf(actor, Slider) or Obj.instanceOf(actor, TextField)) then
			self:setFlickScroll(false)
			return true
		end
		return false
	end
	function listener.touchUp()
		if on then
			self:setFlickScroll(true)
		end
	end
	return listener
end

-- widget: may be nil. style: the scene's if it's left out.
function ScrollPane.construct(self: any, widget: any, style: any)
	WidgetGroup.construct(self)
	self.hScrollBounds = Rect.new()
	self.vScrollBounds = Rect.new()
	self.hKnobBounds = Rect.new()
	self.vKnobBounds = Rect.new()
	self.lastPoint = Vec2.new()
	self.widgetAreaBounds = Rect.new()
	self.widgetCullingArea = Rect.new()
	self.scissorBounds = Rect.new()
	self.disableX, self.disableY = false, false
	self.scrollXField, self.scrollYField = false, false
	self.vScrollOnRight = true
	self.hScrollOnBottom = true
	self.amountX, self.amountY = 0, 0
	self.visualAmountX, self.visualAmountY = 0, 0
	self.maxX, self.maxY = 0, 0
	self.touchScrollH, self.touchScrollV = false, false
	self.areaWidth, self.areaHeight = 0, 0
	self.fadeAlpha, self.fadeAlphaSeconds, self.fadeDelay, self.fadeDelaySeconds = 1, 1, 0, 1
	self.cancelTouchFocusField = true
	self.flickScroll = true
	self.velocityX, self.velocityY = 0, 0
	self.flingTimer = 0
	self.flingTime = 1
	self.draggingPointer = -1
	self.widget = nil
	self.fadeScrollBars, self.smoothScrolling = false, true
	self.overscrollX, self.overscrollY = true, true
	self.overscrollDistance, self.overscrollSpeedMin, self.overscrollSpeedMax = 50, 30, 200
	self.forceScrollX, self.forceScrollY = false, false
	self.clampField = true
	self.scrollbarsOnTop = false
	self.variableSizeKnobs = true
	self.clip = true

	if style == nil then
		style = Core.scene:getStyle(ScrollPaneStyle)
	end
	if style == nil then
		raise("style cannot be null.")
	end
	self.style = style
	self:setWidget(widget)
	self:setSize(150, 150)
	self:setTransform(true)

	self:addCaptureListener(barListener(self))
	self.flickScrollListener = flickListener(self)
	self:addListener(self.flickScrollListener)
	self:addListener(wheelListener(self))
	self:addCaptureListener(holdListener(self))
end

function ScrollPane.new(widget: any, style: any): ScrollPane
	local self = setmetatable({}, ScrollPane)
	ScrollPane.construct(self, widget, style)
	return self
end

function ScrollPane.resetFade(self: ScrollPane)
	self.fadeAlpha = self.fadeAlphaSeconds
	self.fadeDelay = self.fadeDelaySeconds
end

-- Cancels the stage's touch focus for all listeners except this scroll pane's flick scroll listener. This causes any
-- widgets inside the scrollpane that have received touchDown to receive touchUp.
function ScrollPane.cancelTouchFocus(self: ScrollPane)
	local stage = self:getScene()
	if stage ~= nil then
		stage:cancelTouchFocusExcept(self.flickScrollListener, self)
	end
end

-- If currently scrolling by tracking a touch down, stop scrolling.
function ScrollPane.cancel(self: ScrollPane)
	self.draggingPointer = -1
	self.touchScrollH = false
	self.touchScrollV = false
	self.flickScrollListener:getGestureDetector():cancel()
end

function ScrollPane.clamp(self: ScrollPane)
	if not self.clampField then
		return
	end
	local distance = self.overscrollDistance
	self:scrollX(
		if self.overscrollX
			then clamp(self.amountX, -distance, f32(self.maxX + distance))
			else clamp(self.amountX, 0, self.maxX)
	)
	self:scrollY(
		if self.overscrollY
			then clamp(self.amountY, -distance, f32(self.maxY + distance))
			else clamp(self.amountY, 0, self.maxY)
	)
end

-- Returns the scroll pane's style. Modifying the returned style may not have an effect until setStyle() is called.
function ScrollPane.getStyle(self: ScrollPane): any
	return self.style
end

function ScrollPane.setStyle(self: ScrollPane, style: any)
	if style == nil then
		raise("style cannot be null.")
	end
	self.style = style
	self:invalidateHierarchy()
end

-- Where a visual amount goes in delta seconds, on its way to amount.
local function eased(visual: number, amount: number, delta: number): number
	local least = f32(200 * delta)
	if visual < amount then
		return min(amount, f32(visual + max(least, f32(f32(f32(amount - visual) * 7) * delta))))
	end
	return max(amount, f32(visual - max(least, f32(f32(f32(visual - amount) * 7) * delta))))
end

-- How far an amount comes back in delta seconds, when it's past the end by `past`.
local function comesBack(self: any, past: number, delta: number): number
	local slowest = self.overscrollSpeedMin
	local spread = f32(self.overscrollSpeedMax - slowest)
	return f32(f32(slowest + f32(f32(spread * past) / self.overscrollDistance)) * delta)
end

function ScrollPane.act(self: ScrollPane, delta: number)
	WidgetGroup.act(self, delta)

	local panning = self.flickScrollListener:getGestureDetector():isPanning()
	local animating = false

	if
		self.fadeAlpha > 0
		and self.fadeScrollBars
		and not panning
		and not self.touchScrollH
		and not self.touchScrollV
	then
		self.fadeDelay = f32(self.fadeDelay - delta)
		if self.fadeDelay <= 0 then
			self.fadeAlpha = max(0, f32(self.fadeAlpha - delta))
		end
		animating = true
	end

	if self.flingTimer > 0 then
		self:resetFade()

		local alpha = f32(self.flingTimer / self.flingTime)
		self.amountX = f32(self.amountX - f32(f32(self.velocityX * alpha) * delta))
		self.amountY = f32(self.amountY - f32(f32(self.velocityY * alpha) * delta))
		self:clamp()

		-- Stop fling if hit overscroll distance.
		local distance = self.overscrollDistance
		if self.amountX == -distance then
			self.velocityX = 0
		end
		if self.amountX >= f32(self.maxX + distance) then
			self.velocityX = 0
		end
		if self.amountY == -distance then
			self.velocityY = 0
		end
		if self.amountY >= f32(self.maxY + distance) then
			self.velocityY = 0
		end

		self.flingTimer = f32(self.flingTimer - delta)
		if self.flingTimer <= 0 then
			self.velocityX = 0
			self.velocityY = 0
		end

		animating = true
	end

	if
		self.smoothScrolling
		and self.flingTimer <= 0
		and not panning
		-- Scroll smoothly when grabbing the scrollbar if one pixel of scrollbar movement is > 10% of the scroll area.
		and (not self.touchScrollH or (self.scrollXField and f32(
			self.maxX / f32(self.hScrollBounds.width - self.hKnobBounds.width)
		) > f32(self.areaWidth * TENTH)))
		and (
			not self.touchScrollV
			or (
				self.scrollYField
				and f32(self.maxY / f32(self.vScrollBounds.height - self.vKnobBounds.height))
					> f32(self.areaHeight * TENTH)
			)
		)
	then
		if self.visualAmountX ~= self.amountX then
			self:visualScrollX(eased(self.visualAmountX, self.amountX, delta))
			animating = true
		end
		if self.visualAmountY ~= self.amountY then
			self:visualScrollY(eased(self.visualAmountY, self.amountY, delta))
			animating = true
		end
	else
		if self.visualAmountX ~= self.amountX then
			self:visualScrollX(self.amountX)
		end
		if self.visualAmountY ~= self.amountY then
			self:visualScrollY(self.amountY)
		end
	end

	if not panning then
		if self.overscrollX and self.scrollXField then
			if self.amountX < 0 then
				self:resetFade()
				self.amountX = f32(self.amountX + comesBack(self, -self.amountX, delta))
				if self.amountX > 0 then
					self:scrollX(0)
				end
				animating = true
			elseif self.amountX > self.maxX then
				self:resetFade()
				self.amountX = f32(self.amountX - comesBack(self, -f32(self.maxX - self.amountX), delta))
				if self.amountX < self.maxX then
					self:scrollX(self.maxX)
				end
				animating = true
			end
		end
		if self.overscrollY and self.scrollYField then
			if self.amountY < 0 then
				self:resetFade()
				self.amountY = f32(self.amountY + comesBack(self, -self.amountY, delta))
				if self.amountY > 0 then
					self:scrollY(0)
				end
				animating = true
			elseif self.amountY > self.maxY then
				self:resetFade()
				self.amountY = f32(self.amountY - comesBack(self, -f32(self.maxY - self.amountY), delta))
				if self.amountY < self.maxY then
					self:scrollY(self.maxY)
				end
				animating = true
			end
		end
	end

	if animating then
		local stage = self:getScene()
		if stage ~= nil and stage:getActionsRequestRendering() then
			Core.graphics:requestRendering()
		end
	end
end

function ScrollPane.setClip(self: ScrollPane, clip: boolean)
	self.clip = clip
end

-- How high a horizontal bar is.
local function hBarHeight(style: any): number
	local height = 0
	if style.hScrollKnob ~= nil then
		height = style.hScrollKnob:getMinHeight()
	end
	if style.hScroll ~= nil then
		height = max(height, style.hScroll:getMinHeight())
	end
	return height
end

-- How wide a vertical bar is.
local function vBarWidth(style: any): number
	local width = 0
	if style.vScrollKnob ~= nil then
		width = style.vScrollKnob:getMinWidth()
	end
	if style.vScroll ~= nil then
		width = max(width, style.vScroll:getMinWidth())
	end
	return width
end

function ScrollPane.layout(self: ScrollPane)
	local style = self.style
	local bg = style.background
	local hScrollKnob = style.hScrollKnob
	local vScrollKnob = style.vScrollKnob
	local widgetAreaBounds = self.widgetAreaBounds

	local bgLeftWidth, bgRightWidth, bgTopHeight, bgBottomHeight = 0, 0, 0, 0
	if bg ~= nil then
		bgLeftWidth = bg:getLeftWidth()
		bgRightWidth = bg:getRightWidth()
		bgTopHeight = bg:getTopHeight()
		bgBottomHeight = bg:getBottomHeight()
	end

	local width = self:getWidth()
	local height = self:getHeight()

	local scrollbarHeight = hBarHeight(style)
	local scrollbarWidth = vBarWidth(style)

	-- Get available space size by subtracting background's padded area.
	self.areaWidth = f32(f32(width - bgLeftWidth) - bgRightWidth)
	self.areaHeight = f32(f32(height - bgTopHeight) - bgBottomHeight)

	local widget = self.widget
	if widget == nil then
		return
	end

	-- Get widget's desired width.
	local widgetWidth = widget:getPrefWidth()
	local widgetHeight = widget:getPrefHeight()

	-- Determine if horizontal/vertical scrollbars are needed.
	self.scrollXField = self.forceScrollX or (widgetWidth > self.areaWidth and not self.disableX)
	self.scrollYField = self.forceScrollY or (widgetHeight > self.areaHeight and not self.disableY)

	local fade = self.fadeScrollBars
	if not fade then
		-- Check again, now taking into account the area that's taken up by any enabled scrollbars.
		if self.scrollYField then
			self.areaWidth = f32(self.areaWidth - scrollbarWidth)
			if not self.scrollXField and widgetWidth > self.areaWidth and not self.disableX then
				self.scrollXField = true
			end
		end
		if self.scrollXField then
			self.areaHeight = f32(self.areaHeight - scrollbarHeight)
			if not self.scrollYField and widgetHeight > self.areaHeight and not self.disableY then
				self.scrollYField = true
				self.areaWidth = f32(self.areaWidth - scrollbarWidth)
			end
		end
	end

	-- The bounds of the scrollable area for the widget.
	widgetAreaBounds:set(bgLeftWidth, bgBottomHeight, self.areaWidth, self.areaHeight)

	local scrollX, scrollY = self.scrollXField, self.scrollYField
	if fade then
		-- Make sure widget is drawn under fading scrollbars.
		if scrollX and scrollY then
			self.areaHeight = f32(self.areaHeight - scrollbarHeight)
			self.areaWidth = f32(self.areaWidth - scrollbarWidth)
		end
	else
		if self.scrollbarsOnTop then
			-- Make sure widget is drawn under non-fading scrollbars.
			if scrollX then
				widgetAreaBounds.height = f32(widgetAreaBounds.height + scrollbarHeight)
			end
			if scrollY then
				widgetAreaBounds.width = f32(widgetAreaBounds.width + scrollbarWidth)
			end
		else
			-- Offset widget area y for horizontal scrollbar at bottom.
			if scrollX and self.hScrollOnBottom then
				widgetAreaBounds.y = f32(widgetAreaBounds.y + scrollbarHeight)
			end
			-- Offset widget area x for vertical scrollbar at left.
			if scrollY and not self.vScrollOnRight then
				widgetAreaBounds.x = f32(widgetAreaBounds.x + scrollbarWidth)
			end
		end
	end

	-- If the widget is smaller than the available space, make it take up the available space.
	local areaWidth, areaHeight = self.areaWidth, self.areaHeight
	widgetWidth = if self.disableX then areaWidth else max(areaWidth, widgetWidth)
	widgetHeight = if self.disableY then areaHeight else max(areaHeight, widgetHeight)

	self.maxX = f32(widgetWidth - areaWidth)
	self.maxY = f32(widgetHeight - areaHeight)
	if fade then
		-- Make sure widget is drawn under fading scrollbars.
		if scrollX and scrollY then
			self.maxY = f32(self.maxY - scrollbarHeight)
			self.maxX = f32(self.maxX - scrollbarWidth)
		end
	end
	self:scrollX(clamp(self.amountX, 0, self.maxX))
	--scrollY(Mathf.clamp(amountY, 0, maxY));

	-- Set the bounds and scroll knob sizes if scrollbars are needed.
	if scrollX then
		local hScrollBounds, hKnobBounds = self.hScrollBounds, self.hKnobBounds
		if hScrollKnob ~= nil then
			local hScrollHeight = hScrollKnob:getMinHeight()
			-- The corner gap where the two scroll bars intersect might have to flip from right to left.
			local boundsX = if self.vScrollOnRight then bgLeftWidth else f32(bgLeftWidth + scrollbarWidth)
			-- Scrollbar on the top or bottom.
			local boundsY = if self.hScrollOnBottom
				then bgBottomHeight
				else f32(f32(height - bgTopHeight) - hScrollHeight)
			hScrollBounds:set(boundsX, boundsY, areaWidth, hScrollHeight)
			if self.variableSizeKnobs then
				hKnobBounds.width =
					max(hScrollKnob:getMinWidth(), f32(toInt(f32(f32(hScrollBounds.width * areaWidth) / widgetWidth))))
			else
				hKnobBounds.width = hScrollKnob:getMinWidth()
			end

			hKnobBounds.height = hScrollKnob:getMinHeight()

			hKnobBounds.x = f32(
				hScrollBounds.x
					+ f32(toInt(f32(f32(hScrollBounds.width - hKnobBounds.width) * self:getScrollPercentX())))
			)
			hKnobBounds.y = hScrollBounds.y
		else
			hScrollBounds:set(0, 0, 0, 0)
			hKnobBounds:set(0, 0, 0, 0)
		end
	end
	if scrollY then
		local vScrollBounds, vKnobBounds = self.vScrollBounds, self.vKnobBounds
		if vScrollKnob ~= nil then
			local vScrollWidth = vScrollKnob:getMinWidth()
			-- the small gap where the two scroll bars intersect might have to flip from bottom to top
			local boundsY = if self.hScrollOnBottom then f32(f32(height - bgTopHeight) - areaHeight) else bgBottomHeight
			-- bar on the left or right
			local boundsX = if self.vScrollOnRight then f32(f32(width - bgRightWidth) - vScrollWidth) else bgLeftWidth
			vScrollBounds:set(boundsX, boundsY, vScrollWidth, areaHeight)
			vKnobBounds.width = vScrollKnob:getMinWidth()
			if self.variableSizeKnobs then
				vKnobBounds.height = max(
					vScrollKnob:getMinHeight(),
					f32(toInt(f32(f32(vScrollBounds.height * areaHeight) / widgetHeight)))
				)
			else
				vKnobBounds.height = vScrollKnob:getMinHeight()
			end

			if self.vScrollOnRight then
				vKnobBounds.x = f32(f32(width - bgRightWidth) - vScrollKnob:getMinWidth())
			else
				vKnobBounds.x = bgLeftWidth
			end
			vKnobBounds.y = f32(
				vScrollBounds.y
					+ f32(
						toInt(f32(f32(vScrollBounds.height - vKnobBounds.height) * f32(1 - self:getScrollPercentY())))
					)
			)
		else
			vScrollBounds:set(0, 0, 0, 0)
			vKnobBounds:set(0, 0, 0, 0)
		end
	end

	widget:setSize(widgetWidth, widgetHeight)
	widget:validate()
end

local function drawAt(drawable: any, bounds: any)
	if drawable ~= nil then
		drawable:draw(bounds.x, bounds.y, bounds.width, bounds.height)
	end
end

-- The port's: a host's list may take what is in it as one thing, which the host shows in one frame and moves (src/view/Slide). It is drawn as if it
-- weren't scrolled then. Where its elements are, for the pointer and all else, stays as it is.
local function slid(self: ScrollPane): boolean
	local batch: any, widget = Core.batch, self.widget
	if
		batch.slide == nil
		or not (self.scrollXField or self.scrollYField)
		or not ScissorStack.isEmpty()
		or not Cullable.instanceOf(widget)
	then
		return false
	end
	local bounds, area, cull = self.scissorBounds, self.widgetAreaBounds, self.widgetCullingArea
	-- Whole pixels, and nothing if none is seen.
	if not ScissorStack.push(bounds) then
		return true
	end
	ScissorStack.pop()
	local x, y, alpha = widget.x, widget.y, self.parentAlpha
	local startX = if self.scrollXField then f32(x + f32(toInt(self.visualAmountX))) else x
	local startY = if self.scrollYField
		then f32(y + f32(f32(toInt(f32(self.maxY - self.visualAmountY))) - f32(toInt(self.maxY))))
		else y
	local window = { x = bounds.x, y = bounds.y, width = bounds.width, height = bounds.height }
	local took = batch:slide(
		self,
		x - startX,
		y - startY,
		function(left: number, bottom: number, right: number, top: number)
			widget.x, widget.y = startX, startY
			cull.x, cull.y = f32(left - startX), f32(bottom - startY)
			cull.width, cull.height = f32(right - left), f32(top - bottom)
			self:drawChildren()
			self.parentAlpha = alpha
			widget.x, widget.y = x, y
		end,
		window
	)
	cull.x, cull.y = f32(-x + area.x), f32(-y + area.y)
	cull.width, cull.height = area.width, area.height
	return took
end

function ScrollPane.draw(self: ScrollPane)
	local widget = self.widget
	if widget == nil then
		return
	end

	self:validate()

	-- Setup transform for this group.
	self:applyTransform(self:computeTransform())

	local style = self.style
	local scrollX, scrollY = self.scrollXField, self.scrollYField
	local hScrollBounds, hKnobBounds = self.hScrollBounds, self.hKnobBounds
	local vScrollBounds, vKnobBounds = self.vScrollBounds, self.vKnobBounds
	local widgetAreaBounds = self.widgetAreaBounds

	if scrollX then
		hKnobBounds.x = f32(
			hScrollBounds.x
				+ f32(toInt(f32(f32(hScrollBounds.width - hKnobBounds.width) * self:getVisualScrollPercentX())))
		)
	end
	if scrollY then
		vKnobBounds.y = f32(
			vScrollBounds.y
				+ f32(
					toInt(f32(f32(vScrollBounds.height - vKnobBounds.height) * f32(1 - self:getVisualScrollPercentY())))
				)
		)
	end

	-- Calculate the widget's position depending on the scroll state and available widget area.
	local y = widgetAreaBounds.y
	if not scrollY then
		y = f32(y - f32(toInt(self.maxY)))
	else
		y = f32(y - f32(toInt(f32(self.maxY - self.visualAmountY))))
	end

	local x = widgetAreaBounds.x
	if scrollX then
		x = f32(x - f32(toInt(self.visualAmountX)))
	end

	if not self.fadeScrollBars and self.scrollbarsOnTop then
		if scrollX and self.hScrollOnBottom then
			y = f32(y + hBarHeight(style))
		end
		if scrollY and not self.vScrollOnRight then
			-- Upstream's takes the horizontal bar's width.
			local scrollbarWidth = 0
			if style.hScrollKnob ~= nil then
				scrollbarWidth = style.hScrollKnob:getMinWidth()
			end
			if style.hScroll ~= nil then
				scrollbarWidth = max(scrollbarWidth, style.hScroll:getMinWidth())
			end
			x = f32(x + scrollbarWidth)
		end
	end

	widget:setPosition(x, y)

	if Cullable.instanceOf(widget) then
		local widgetCullingArea = self.widgetCullingArea
		widgetCullingArea.x = f32(-widget.x + widgetAreaBounds.x)
		widgetCullingArea.y = f32(-widget.y + widgetAreaBounds.y)
		widgetCullingArea.width = widgetAreaBounds.width
		widgetCullingArea.height = widgetAreaBounds.height
		widget:setCullingArea(widgetCullingArea)
	end

	-- Draw the background ninepatch.
	if style.background ~= nil then
		style.background:draw(0, 0, self:getWidth(), self:getHeight())
	end

	-- Caculate the scissor bounds based on the batch transform, the available widget area and the camera transform. We need
	-- to project those to screen coordinates for OpenGL ES to consume.
	Core.scene:calculateScissors(widgetAreaBounds, self.scissorBounds)

	if self.clip then
		-- Enable scissors for widget area and draw the widget.
		if not slid(self) and ScissorStack.push(self.scissorBounds) then
			self:drawChildren()
			ScissorStack.pop()
		end
	else
		self:drawChildren()
	end

	-- Render scrollbars and knobs on top.
	local color = self.color
	Draw.color(
		color.r,
		color.g,
		color.b,
		f32(f32(color.a * self.parentAlpha) * Interp.fade(f32(self.fadeAlpha / self.fadeAlphaSeconds)))
	)
	if scrollX and scrollY then
		if style.corner ~= nil then
			style.corner:draw(
				f32(hScrollBounds.x + hScrollBounds.width),
				hScrollBounds.y,
				vScrollBounds.width,
				vScrollBounds.y
			)
		end
	end
	if scrollX then
		drawAt(style.hScroll, hScrollBounds)
		drawAt(style.hScrollKnob, hKnobBounds)
	end
	if scrollY then
		drawAt(style.vScroll, vScrollBounds)
		drawAt(style.vScrollKnob, vKnobBounds)
	end

	self:resetTransform()
end

-- Generate fling gesture.
-- flingTime: time in seconds for which you want to fling last. velocityX and velocityY: for each direction.
function ScrollPane.fling(self: ScrollPane, flingTime: number, velocityX: number, velocityY: number)
	self.flingTimer = flingTime
	self.velocityX = velocityX
	self.velocityY = velocityY
end

function ScrollPane.getPrefWidth(self: ScrollPane): number
	local width = 0
	if self.widget ~= nil then
		self:validate()
		width = self.widget:getPrefWidth()
	end
	local style = self.style
	if style.background ~= nil then
		width = f32(width + f32(style.background:getLeftWidth() + style.background:getRightWidth()))
	end
	if self.scrollYField then
		width = f32(width + vBarWidth(style))
	end
	return width
end

function ScrollPane.getPrefHeight(self: ScrollPane): number
	local height = 0
	if self.widget ~= nil then
		self:validate()
		height = self.widget:getPrefHeight()
	end
	local style = self.style
	if style.background ~= nil then
		height = f32(height + f32(style.background:getTopHeight() + style.background:getBottomHeight()))
	end
	if self.scrollXField then
		height = f32(height + hBarHeight(style))
	end
	return height
end

function ScrollPane.getMinWidth(_self: ScrollPane): number
	return 0
end

function ScrollPane.getMinHeight(_self: ScrollPane): number
	return 0
end

-- Returns the actor embedded in this scroll pane, or nil.
function ScrollPane.getWidget(self: ScrollPane): any
	return self.widget
end

-- Sets the Element embedded in this scroll pane.
-- widget: may be nil to remove any current actor.
function ScrollPane.setWidget(self: ScrollPane, widget: any)
	if widget == self then
		raise("widget cannot be the ScrollPane.")
	end
	if self.widget ~= nil then
		self:removeChild(self.widget, true)
	end
	self.widget = widget
	if widget ~= nil then
		self:addChild(widget)
	end
end

-- removeChild(actor), and removeChild(actor, unfocus).
function ScrollPane.removeChild(self: ScrollPane, actor: any, unfocus: boolean?): boolean
	if actor == nil then
		raise("actor cannot be null.")
	end
	if actor ~= self.widget then
		return false
	end
	if unfocus == nil then
		self:setWidget(nil)
		return true
	end
	self.widget = nil
	return WidgetGroup.removeChild(self, actor, unfocus)
end

function ScrollPane.hit(self: ScrollPane, x: number, y: number, touchable: boolean): any
	if x < 0 or x >= self:getWidth() or y < 0 or y >= self:getHeight() then
		return nil
	end
	if self.scrollXField and self.hScrollBounds:contains(x, y) then
		return self
	end
	if self.scrollYField and self.vScrollBounds:contains(x, y) then
		return self
	end
	return WidgetGroup.hit(self, x, y, touchable)
end

-- Called whenever the x scroll amount is changed.
function ScrollPane.scrollX(self: ScrollPane, pixelsX: number)
	self.amountX = pixelsX
end

-- Called whenever the y scroll amount is changed.
function ScrollPane.scrollY(self: ScrollPane, pixelsY: number)
	self.amountY = pixelsY
end

-- Called whenever the visual x scroll amount is changed.
function ScrollPane.visualScrollX(self: ScrollPane, pixelsX: number)
	self.visualAmountX = pixelsX
end

-- Called whenever the visual y scroll amount is changed.
function ScrollPane.visualScrollY(self: ScrollPane, pixelsY: number)
	self.visualAmountY = pixelsY
end

-- Returns the amount to scroll horizontally when the mouse wheel is scrolled.
function ScrollPane.getMouseWheelX(self: ScrollPane): number
	return min(self.areaWidth, f32(f32(self.areaWidth * NINE_TENTHS) / 4))
end

-- Returns the amount to scroll vertically when the mouse wheel is scrolled.
function ScrollPane.getMouseWheelY(self: ScrollPane): number
	return min(self.areaHeight, f32(f32(self.areaHeight * NINE_TENTHS) / 4))
end

function ScrollPane.setScrollXForce(self: ScrollPane, pixels: number)
	self.visualAmountX = pixels
	self.amountX = pixels
end

-- Returns the x scroll position in pixels, where 0 is the left of the scroll pane.
function ScrollPane.getScrollX(self: ScrollPane): number
	return self.amountX
end

function ScrollPane.setScrollYForce(self: ScrollPane, pixels: number)
	self.visualAmountY = pixels
	self.amountY = pixels
end

-- Returns the y scroll position in pixels, where 0 is the top of the scroll pane.
function ScrollPane.getScrollY(self: ScrollPane): number
	return self.amountY
end

-- Sets the visual scroll amount equal to the scroll amount. This can be used when setting the scroll amount without
-- animating.
function ScrollPane.updateVisualScroll(self: ScrollPane)
	self.visualAmountX = self.amountX
	self.visualAmountY = self.amountY
end

function ScrollPane.getVisualScrollX(self: ScrollPane): number
	return if not self.scrollXField then 0 else self.visualAmountX
end

function ScrollPane.getVisualScrollY(self: ScrollPane): number
	return if not self.scrollYField then 0 else self.visualAmountY
end

function ScrollPane.getVisualScrollPercentX(self: ScrollPane): number
	return clamp(f32(self.visualAmountX / self.maxX), 0, 1)
end

function ScrollPane.getVisualScrollPercentY(self: ScrollPane): number
	return clamp(f32(self.visualAmountY / self.maxY), 0, 1)
end

local function percent(amount: number, most: number): number
	local part = f32(amount / most)
	if part ~= part then
		return 1
	end
	return clamp(part, 0, 1)
end

function ScrollPane.getScrollPercentX(self: ScrollPane): number
	return percent(self.amountX, self.maxX)
end

function ScrollPane.setScrollPercentX(self: ScrollPane, percentX: number)
	self:scrollX(f32(self.maxX * clamp(percentX, 0, 1)))
end

function ScrollPane.getScrollPercentY(self: ScrollPane): number
	return percent(self.amountY, self.maxY)
end

function ScrollPane.setScrollPercentY(self: ScrollPane, percentY: number)
	self:scrollY(f32(self.maxY * clamp(percentY, 0, 1)))
end

function ScrollPane.setFlickScroll(self: ScrollPane, flickScroll: boolean)
	if self.flickScroll == flickScroll then
		return
	end
	self.flickScroll = flickScroll
	if flickScroll then
		self:addListener(self.flickScrollListener)
	else
		self:removeListener(self.flickScrollListener)
	end
	self:invalidate()
end

function ScrollPane.setFlickScrollTapSquareSize(self: ScrollPane, halfTapSquareSize: number)
	self.flickScrollListener:getGestureDetector():setTapSquareSize(halfTapSquareSize)
end

-- Sets the scroll offset so the specified rectangle is fully in view, and optionally centered vertically and/or
-- horizontally, if possible. Coordinates are in the scroll pane widget's coordinate system.
function ScrollPane.scrollTo(
	self: ScrollPane,
	x: number,
	y: number,
	width: number,
	height: number,
	centerHorizontal: boolean?,
	centerVertical: boolean?
)
	local areaWidth, areaHeight = self.areaWidth, self.areaHeight
	local amountX = self.amountX
	if centerHorizontal then
		amountX = f32(f32(x - f32(areaWidth / 2)) + f32(width / 2))
	else
		if f32(x + width) > f32(amountX + areaWidth) then
			amountX = f32(f32(x + width) - areaWidth)
		end
		if x < amountX then
			amountX = x
		end
	end
	self:scrollX(clamp(amountX, 0, self.maxX))

	local amountY = self.amountY
	local maxY = self.maxY
	if centerVertical then
		amountY = f32(f32(f32(maxY - y) + f32(areaHeight / 2)) - f32(height / 2))
	else
		local top = f32(f32(f32(maxY - y) - height) + areaHeight)
		if amountY > top then
			amountY = top
		end
		if amountY < f32(maxY - y) then
			amountY = f32(maxY - y)
		end
	end
	self:scrollY(clamp(amountY, 0, maxY))
end

-- Returns the maximum scroll value in the x direction.
function ScrollPane.getMaxX(self: ScrollPane): number
	return self.maxX
end

-- Returns the maximum scroll value in the y direction.
function ScrollPane.getMaxY(self: ScrollPane): number
	return self.maxY
end

function ScrollPane.getScrollBarHeight(self: ScrollPane): number
	return if not self.scrollXField then 0 else hBarHeight(self.style)
end

function ScrollPane.getScrollBarWidth(self: ScrollPane): number
	return if not self.scrollYField then 0 else vBarWidth(self.style)
end

-- Returns the width of the scrolled viewport.
function ScrollPane.getScrollWidth(self: ScrollPane): number
	return self.areaWidth
end

-- Returns the height of the scrolled viewport.
function ScrollPane.getScrollHeight(self: ScrollPane): number
	return self.areaHeight
end

-- Returns true if the widget is larger than the scroll pane horizontally.
function ScrollPane.isScrollX(self: ScrollPane): boolean
	return self.scrollXField
end

function ScrollPane.setScrollX(self: ScrollPane, pixels: number)
	self:scrollX(clamp(pixels, 0, self.maxX))
end

-- Returns true if the widget is larger than the scroll pane vertically.
function ScrollPane.isScrollY(self: ScrollPane): boolean
	return self.scrollYField
end

function ScrollPane.setScrollY(self: ScrollPane, pixels: number)
	self:scrollY(clamp(pixels, 0, self.maxY))
end

-- Disables scrolling in a direction. The widget will be sized to the FlickScrollPane in the disabled direction.
function ScrollPane.setScrollingDisabled(self: ScrollPane, x: boolean, y: boolean)
	self.disableX = x
	self.disableY = y
end

function ScrollPane.setScrollingDisabledX(self: ScrollPane, x: boolean)
	self.disableX = x
end

function ScrollPane.setScrollingDisabledY(self: ScrollPane, y: boolean)
	self.disableY = y
end

function ScrollPane.isScrollingDisabledX(self: ScrollPane): boolean
	return self.disableX
end

function ScrollPane.isScrollingDisabledY(self: ScrollPane): boolean
	return self.disableY
end

function ScrollPane.isLeftEdge(self: ScrollPane): boolean
	return not self.scrollXField or self.amountX <= 0
end

function ScrollPane.isRightEdge(self: ScrollPane): boolean
	return not self.scrollXField or self.amountX >= self.maxX
end

function ScrollPane.isTopEdge(self: ScrollPane): boolean
	return not self.scrollYField or self.amountY <= 0
end

function ScrollPane.isBottomEdge(self: ScrollPane): boolean
	return not self.scrollYField or self.amountY >= self.maxY
end

function ScrollPane.isDragging(self: ScrollPane): boolean
	return self.draggingPointer ~= -1
end

function ScrollPane.isPanning(self: ScrollPane): boolean
	return self.flickScrollListener:getGestureDetector():isPanning()
end

function ScrollPane.isFlinging(self: ScrollPane): boolean
	return self.flingTimer > 0
end

-- Gets the flick scroll x velocity.
function ScrollPane.getVelocityX(self: ScrollPane): number
	return self.velocityX
end

function ScrollPane.setVelocityX(self: ScrollPane, velocityX: number)
	self.velocityX = velocityX
end

-- Gets the flick scroll y velocity.
function ScrollPane.getVelocityY(self: ScrollPane): number
	return self.velocityY
end

function ScrollPane.setVelocityY(self: ScrollPane, velocityY: number)
	self.velocityY = velocityY
end

-- For flick scroll, if true the widget can be scrolled slightly past its bounds and will animate back to its bounds when
-- scrolling is stopped. Default is true.
function ScrollPane.setOverscroll(self: ScrollPane, overscrollX: boolean, overscrollY: boolean)
	self.overscrollX = overscrollX
	self.overscrollY = overscrollY
end

-- For flick scroll, sets the overscroll distance in pixels and the speed it returns to the widget's bounds in seconds.
-- Default is 50, 30, 200.
function ScrollPane.setupOverscroll(self: ScrollPane, distance: number, speedMin: number, speedMax: number)
	self.overscrollDistance = distance
	self.overscrollSpeedMin = speedMin
	self.overscrollSpeedMax = speedMax
end

-- Forces enabling scrollbars (for non-flick scroll) and overscrolling (for flick scroll) in a direction, even if the
-- contents do not exceed the bounds in that direction.
function ScrollPane.setForceScroll(self: ScrollPane, x: boolean, y: boolean)
	self.forceScrollX = x
	self.forceScrollY = y
end

function ScrollPane.isForceScrollX(self: ScrollPane): boolean
	return self.forceScrollX
end

function ScrollPane.isForceScrollY(self: ScrollPane): boolean
	return self.forceScrollY
end

-- For flick scroll, sets the amount of time in seconds that a fling will continue to scroll. Default is 1.
function ScrollPane.setFlingTime(self: ScrollPane, flingTime: number)
	self.flingTime = flingTime
end

-- For flick scroll, prevents scrolling out of the widget's bounds. Default is true.
function ScrollPane.setClamp(self: ScrollPane, clamps: boolean)
	self.clampField = clamps
end

-- Set the position of the vertical and horizontal scroll bars.
function ScrollPane.setScrollBarPositions(self: ScrollPane, bottom: boolean, right: boolean)
	self.hScrollOnBottom = bottom
	self.vScrollOnRight = right
end

-- When true the scrollbars don't reduce the scrollable size and fade out after some time of not being used.
function ScrollPane.setFadeScrollBars(self: ScrollPane, fadeScrollBars: boolean)
	if self.fadeScrollBars == fadeScrollBars then
		return
	end
	self.fadeScrollBars = fadeScrollBars
	if not fadeScrollBars then
		self.fadeAlpha = self.fadeAlphaSeconds
	end
	self:invalidate()
end

function ScrollPane.setupFadeScrollBars(self: ScrollPane, fadeAlphaSeconds: number, fadeDelaySeconds: number)
	self.fadeAlphaSeconds = fadeAlphaSeconds
	self.fadeDelaySeconds = fadeDelaySeconds
end

function ScrollPane.setSmoothScrolling(self: ScrollPane, smoothScrolling: boolean)
	self.smoothScrolling = smoothScrolling
end

-- When false (the default), the widget is clipped so it is not drawn under the scrollbars. When true, the widget is clipped
-- to the entire scroll pane bounds and the scrollbars are drawn on top of the widget. If setFadeScrollBars() is true, the
-- scroll bars are always drawn on top.
function ScrollPane.setScrollbarsOnTop(self: ScrollPane, scrollbarsOnTop: boolean)
	self.scrollbarsOnTop = scrollbarsOnTop
	self:invalidate()
end

function ScrollPane.getVariableSizeKnobs(self: ScrollPane): boolean
	return self.variableSizeKnobs
end

-- If true, the scroll knobs are sized based on getMaxX() or getMaxY(). If false, the scroll knobs are sized based on
-- Drawable's getMinWidth() or getMinHeight(). Default is true.
function ScrollPane.setVariableSizeKnobs(self: ScrollPane, variableSizeKnobs: boolean)
	self.variableSizeKnobs = variableSizeKnobs
end

-- When true (default) and flick scrolling begins, cancelTouchFocus() is called. This causes any widgets inside the
-- scrollpane that have received touchDown to receive touchUp when flick scrolling begins.
function ScrollPane.setCancelTouchFocus(self: ScrollPane, cancelTouchFocus: boolean)
	self.cancelTouchFocusField = cancelTouchFocus
end

return table.freeze(ScrollPane) :: any
