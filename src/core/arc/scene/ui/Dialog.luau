--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/Dialog.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, some fields are renamed, and closesOnBack is new.

-- A table that can be dragged and act as a modal window. The top padding is used as the window's title height.
--
-- The preferred size of a window is the preferred size of the title text and the children as laid out by the table. After
-- adding children to the window, it can be convenient to call pack() to size the window to the size of the children.
-- @author Nathan Sweet
--
-- The translation:
-- - The fields isMovable, isModal, isResizable, center and keepWithinStage have the suffix Field, as methods have their
--   names.
-- - show and hide tell their overloads apart by how many arguments they're given, so hide(nil), without an action, isn't
--   hide(), with the default one. A dialog that overrides one of them must do the same: pass on what it's given to
--   Dialog.show(self, ...).
local Actions = require("../actions/Actions")
local Align = require("../../util/Align")
local Class = require("../../../java/Class")
local Color = require("../../graphics/Color")
local Core = require("../../Core")
local Draw = require("../../graphics/g2d/Draw")
local Element = require("../Element")
local FocusListener = require("../event/FocusListener")
local InputListener = require("../event/InputListener")
local Interp = require("../../math/Interp")
local KeyCode = require("../../input/KeyCode")
local Label = require("./Label")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Pools = require("../../util/pooling/Pools")
local ResizeListener = require("../event/ResizeListener")
local SceneResizeEvent = require("../event/SceneResizeEvent")
local ScrollPane = require("./ScrollPane")
local Style = require("../style/Style")
local Table = require("./layout/Table")
local Touchable = require("../event/Touchable")
local Vec2 = require("../../math/geom/Vec2")
local VisibilityEvent = require("../event/VisibilityEvent")
local VisibilityListener = require("../event/VisibilityListener")

local band, bor = bit32.band, bit32.bor
local f32 = Num.f32
local LEFT, RIGHT, TOP, BOTTOM = Align.left, Align.right, Align.top, Align.bottom
local MOVE = 32

local FADE = f32(0.4)

local function defaultShowAction(): any
	return Actions.sequence(Actions.alpha(0), Actions.fadeIn(FADE, Interp.fade))
end
local function defaultHideAction(): any
	return Actions.fadeOut(FADE, Interp.fade)
end

local tmpPosition, tmpSize = Vec2.new(), Vec2.new()

local Dialog: any = setmetatable({}, Table)
Dialog.__index = Dialog
Dialog.__newindex = Element.__newindex

export type Dialog = any

local function raise(message: string): never
	error(`IllegalArgumentException: {message}`, 0)
end

-- (float)Math.round(float).
local function round(x: number): number
	return f32(Num.toInt(math.floor(x + 0.5)))
end

-- It has a titleFont and a titleFontColor. The drawables background and stageBackground may be nil.
local DialogStyle: any = setmetatable({}, Style)
DialogStyle.__index = DialogStyle
Dialog.DialogStyle = DialogStyle

function DialogStyle.new(): any
	return setmetatable({ titleFontColor = Color.new(1, 1, 1, 1) }, DialogStyle)
end
Class.define(DialogStyle, {
	name = "arc.scene.ui.Dialog$DialogStyle",
	kind = "class",
	super = "arc.scene.style.Style",
	make = "0",
	opaque = true,
})
table.freeze(DialogStyle)

-- What moves and resizes the dialog as its edges are dragged, and keeps input from what's behind it.
local function dragListener(self: any): any
	local listener: any = InputListener.new()
	local startX, startY, lastX, lastY = 0, 0, 0, 0

	local function updateEdge(x: number, y: number)
		local border = f32(self.resizeBorder / 2)
		local width, height = self:getWidth(), self:getHeight()
		local padTop, padRight = self:getMarginTop(), self:getMarginRight()
		local left, bottom = self:getMarginLeft(), self:getMarginBottom()
		local right = f32(width - padRight)
		local edge = 0
		local function near()
			if x < f32(left + border) then
				edge = bor(edge, LEFT)
			end
			if x > f32(right - border) then
				edge = bor(edge, RIGHT)
			end
			if y < f32(bottom + border) then
				edge = bor(edge, BOTTOM)
			end
		end
		if
			self.isResizableField
			and x >= f32(left - border)
			and x <= f32(right + border)
			and y >= f32(bottom - border)
		then
			near()
			if edge ~= 0 then
				border = f32(border + 25)
			end
			near()
		end
		if
			self.isMovableField
			and edge == 0
			and y <= height
			and y >= f32(height - padTop)
			and x >= left
			and x <= right
		then
			edge = MOVE
		end
		self.edge = edge
	end

	function listener.touchDown(_: any, _event: any, x: number, y: number, _pointer: number, button: any): boolean
		if button == KeyCode.mouseLeft then
			updateEdge(x, y)
			self.dragging = self.edge ~= 0
			startX = x
			startY = y
			lastX = f32(x - self:getWidth())
			lastY = f32(y - self:getHeight())
		end
		return self.edge ~= 0 or self.isModalField
	end

	function listener.touchUp(_: any, _event: any, _x: number, _y: number, _pointer: number, _button: any)
		self.dragging = false
	end

	function listener.touchDragged(_: any, _event: any, x: number, y: number, _pointer: number)
		if not self.dragging then
			return
		end
		local edge = self.edge
		local width, height = self:getWidth(), self:getHeight()
		local windowX, windowY = self.x, self.y

		local minWidth, minHeight = self:getMinWidth(), self:getMinHeight()
		local stage = self:getScene()
		local clampPosition = self.keepWithinStageField and self.parent == stage.root

		if band(edge, MOVE) ~= 0 then
			windowX = f32(windowX + f32(x - startX))
			windowY = f32(windowY + f32(y - startY))
		end
		if band(edge, LEFT) ~= 0 then
			local amountX = f32(x - startX)
			if f32(width - amountX) < minWidth then
				amountX = -f32(minWidth - width)
			end
			if clampPosition and f32(windowX + amountX) < 0 then
				amountX = -windowX
			end
			width = f32(width - amountX)
			windowX = f32(windowX + amountX)
		end
		if band(edge, BOTTOM) ~= 0 then
			local amountY = f32(y - startY)
			if f32(height - amountY) < minHeight then
				amountY = -f32(minHeight - height)
			end
			if clampPosition and f32(windowY + amountY) < 0 then
				amountY = -windowY
			end
			height = f32(height - amountY)
			windowY = f32(windowY + amountY)
		end
		if band(edge, RIGHT) ~= 0 then
			local amountX = f32(f32(x - lastX) - width)
			if f32(width + amountX) < minWidth then
				amountX = f32(minWidth - width)
			end
			if clampPosition and f32(f32(windowX + width) + amountX) > stage:getWidth() then
				amountX = f32(f32(stage:getWidth() - windowX) - width)
			end
			width = f32(width + amountX)
		end
		if band(edge, TOP) ~= 0 then
			local amountY = f32(f32(y - lastY) - height)
			if f32(height + amountY) < minHeight then
				amountY = f32(minHeight - height)
			end
			if clampPosition and f32(f32(windowY + height) + amountY) > stage:getHeight() then
				amountY = f32(f32(stage:getHeight() - windowY) - height)
			end
			height = f32(height + amountY)
		end
		self:setBounds(round(windowX), round(windowY), round(width), round(height))
	end

	function listener.mouseMoved(_: any, _event: any, x: number, y: number): boolean
		updateEdge(x, y)
		return self.isModalField
	end

	local function modal(): boolean
		return self.isModalField
	end
	listener.scrolled = modal
	listener.keyDown = modal
	listener.keyUp = modal
	listener.keyTyped = modal
	return listener
end

-- What keeps the focus in the dialog while it's modal and at the front.
local function newFocusListener(self: any): any
	local listener: any = FocusListener.new()
	local function focusChanged(_: any, event: any, _actor: any, focused: boolean)
		if focused then
			return
		end
		local stage = self:getScene()
		if not self.isModalField or stage == nil then
			return
		end
		local children = stage.root:getChildren()
		if children.size > 0 and children:peek() == self then -- Dialog is top most actor.
			local actor = event.relatedActor
			if
				actor ~= nil
				and not actor:isDescendantOf(self)
				and actor ~= self.previousKeyboardFocus
				and actor ~= self.previousScrollFocus
			then
				event:cancel()
			end
		end
	end
	listener.keyboardFocusChanged = focusChanged
	listener.scrollFocusChanged = focusChanged
	return listener
end

-- (self), (self, title), in the scene's style, and (self, title, style).
function Dialog.construct(self: any, title: string?, style: any)
	if style == nil then
		if title == nil then
			title = ""
		end
		style = Core.scene:getStyle(DialogStyle)
	end
	Table.construct(self)

	local ignoreTouchDown: any = InputListener.new()
	function ignoreTouchDown.touchDown(
		_: any,
		event: any,
		_x: number,
		_y: number,
		_pointer: number,
		_button: any
	): boolean
		event:cancel()
		return false
	end
	self.ignoreTouchDown = ignoreTouchDown
	self.edge = 0
	self.dragging = false
	self.isMovableField, self.isModalField, self.isResizableField, self.centerField = false, true, false, true
	self.resizeBorder = 8
	self.keepWithinStageField = true
	self.style = nil
	self.lastWidth, self.lastHeight = -1, -1
	self.previousKeyboardFocus, self.previousScrollFocus = nil, nil
	self.focusListener = nil

	if title == nil then
		raise("title cannot be null.")
	end
	self.touchableField = Touchable.enabled
	self:setClip(true)

	self.title = Label.new(title, Label.LabelStyle.new(style.titleFont, style.titleFontColor))
	self.title:setEllipsisBool(true)

	self.titleTable = Table.new()
	self.titleTable:add(self.title):expandX():fillX():minWidth(0)
	self:add(self.titleTable):growX():row()

	self:setStyle(style)
	self:setWidth(150)
	self:setHeight(150)

	local front: any = InputListener.new()
	function front.touchDown(_: any, _event: any, _x: number, _y: number, _pointer: number, _button: any): boolean
		self:toFront()
		return false
	end
	self:addCaptureListener(front)
	self:addListener(dragListener(self))

	self:setOrigin(Align.center)

	self:defaults():pad(3)
	self.cont = Table.new()
	self:add(self.cont):expand():fill()
	self:row()
	self.buttons = Table.new()
	self:add(self.buttons):fillX()

	self.cont:defaults():pad(3)
	self.buttons:defaults():pad(3)

	self.focusListener = newFocusListener(self)

	self:shown(function()
		self:updateScrollFocus()
	end)
end

function Dialog.new(title: string?, style: any): Dialog
	local self = setmetatable({}, Dialog)
	Dialog.construct(self, title, style)
	return self
end

-- Returns the window's style. Modifying the returned style may not have an effect until setStyle(DialogStyle) is called.
function Dialog.getStyle(self: Dialog): any
	return self.style
end

function Dialog.setStyle(self: Dialog, style: any)
	if style == nil then
		raise("style cannot be null.")
	end
	self.style = style
	self:setBackground(style.background)
	self:invalidateHierarchy()
end

function Dialog.keepWithinStage(self: Dialog)
	if not self.keepWithinStageField then
		return
	end
	self:keepInStage()
end

function Dialog.act(self: Dialog, delta: number)
	Table.act(self, delta)

	if self:getScene() ~= nil then
		self:keepWithinStage()
		if self.centerField and not self.isMovableField and self:getActions().size == 0 then
			self:centerWindow()
		end

		-- fire resize events.
		local root = Core.scene.root
		if self.lastWidth >= 0 and self.lastHeight >= 0 then
			if
				not Mathf.equal(self.lastWidth, root:getWidth()) or not Mathf.equal(self.lastHeight, root:getHeight())
			then
				local e = Pools.obtain(SceneResizeEvent, SceneResizeEvent.new)
				self:fire(e)
				Pools.free(e)
			end
		end

		self.lastWidth = root:getWidth()
		self.lastHeight = root:getHeight()
	end
end

function Dialog.draw(self: Dialog)
	local stage = self:getScene()

	if stage:getKeyboardFocus() == nil then
		-- get top dialog in the scene and focus keyboard on that
		local highest = self
		local children = Core.scene.root:getChildren()
		for i = children.size - 1, 0, -1 do
			if Obj.instanceOf(children:get(i), Dialog) then
				highest = children:get(i)
				break
			end
		end
		stage:setKeyboardFocus(highest)
	end

	if self.style.stageBackground ~= nil then
		self:stageToLocalCoordinates(tmpPosition:set(self.translation.x, self.translation.y))
		self:stageToLocalCoordinates(tmpSize:set(stage:getWidth(), stage:getHeight()))
		self:drawStageBackground(
			f32(self.x + tmpPosition.x),
			f32(self.y + tmpPosition.y),
			f32(self.x + tmpSize.x),
			f32(self.y + tmpSize.y)
		)
	end

	Table.draw(self)
end

-- Protected.
function Dialog.drawStageBackground(self: Dialog, x: number, y: number, width: number, height: number)
	local color = self.color
	Draw.color(color.r, color.g, color.b, f32(color.a * self.parentAlpha))
	self.style.stageBackground:draw(x, y, width, height)
end

function Dialog.hit(self: Dialog, x: number, y: number, touchable: boolean): any
	local hit = Table.hit(self, x, y, touchable)
	if hit == nil and self.isModalField and (not touchable or self.touchableField == Touchable.enabled) then
		return self
	end
	return hit
end

-- Centers the dialog in the scene.
function Dialog.centerWindow(self: Dialog)
	local scene = Core.scene
	local width = f32(f32(scene:getWidth() - scene.marginLeft) - scene.marginRight)
	local height = f32(f32(scene:getHeight() - scene.marginTop) - scene.marginBottom)
	self:setPosition(round(f32(f32(width - self:getWidth()) / 2)), round(f32(f32(height - self:getHeight()) / 2)))
end

function Dialog.isMovable(self: Dialog): boolean
	return self.isMovableField
end

function Dialog.setMovable(self: Dialog, isMovable: boolean)
	self.isMovableField = isMovable
end

function Dialog.isModal(self: Dialog): boolean
	return self.isModalField
end

function Dialog.setModal(self: Dialog, isModal: boolean)
	self.isModalField = isModal
end

function Dialog.setKeepWithinStage(self: Dialog, keepWithinStage: boolean)
	self.keepWithinStageField = keepWithinStage
end

function Dialog.isCentered(self: Dialog): boolean
	return self.centerField
end

function Dialog.setCentered(self: Dialog, center: boolean)
	self.centerField = center
end

function Dialog.isResizable(self: Dialog): boolean
	return self.isResizableField
end

function Dialog.setResizable(self: Dialog, isResizable: boolean)
	self.isResizableField = isResizable
end

function Dialog.setResizeBorder(self: Dialog, resizeBorder: number)
	self.resizeBorder = resizeBorder
end

function Dialog.isDragging(self: Dialog): boolean
	return self.dragging
end

function Dialog.updateScrollFocus(self: Dialog)
	local done = false

	Core.app:post(function()
		self:forEach(function(child: any)
			if done then
				return
			end

			if Obj.instanceOf(child, ScrollPane) then
				Core.scene:setScrollFocus(child)
				done = true
			end
		end)
	end)
end

local showAction, hideAction = defaultShowAction, defaultHideAction

-- nil is the one it had as it loaded. The same goes for setShowAction.
function Dialog.setHideAction(prov: (() -> any)?)
	hideAction = prov or defaultHideAction
end

function Dialog.setShowAction(prov: (() -> any)?)
	showAction = prov or defaultShowAction
end

-- Protected.
function Dialog.setScene(self: Dialog, stage: any)
	if stage == nil then
		self:addListener(self.focusListener)
	else
		self:removeListener(self.focusListener)
	end
	Table.setScene(self, stage)
end

-- Adds a show() listener.
function Dialog.shown(self: Dialog, run: () -> ())
	local listener: any = VisibilityListener.new()
	function listener.shown(_: any): boolean
		run()
		return false
	end
	self:addListener(listener)
end

-- Adds a hide() listener.
function Dialog.hidden(self: Dialog, run: () -> ())
	local listener: any = VisibilityListener.new()
	function listener.hidden(_: any): boolean
		run()
		return false
	end
	self:addListener(listener)
end

-- Runs the callback when this dialog is resized or hidden.
function Dialog.resizedShown(self: Dialog, run: () -> ())
	self:resized(run)
	self:shown(run)
end

-- resized(run): adds a scene resize listener. resized(invoke, run): optionally invoking it immediately.
function Dialog.resized(self: Dialog, a: any, b: (() -> ())?)
	local run: () -> () = b or a
	if b ~= nil and a then
		run()
	end
	local listener: any = ResizeListener.new()
	function listener.resized(_: any)
		run()
		-- refocus scrollpanes automatically after a rebuild
		self:updateScrollFocus()
	end
	self:addListener(listener)
end

-- No default implementation; should be implemented by subclasses.
function Dialog.addCloseButton(_self: Dialog) end

-- Adds a listener for back/escape keys to hide this dialog, and to run the callback, if there is one. closesOnBack says so
-- to a host whose player has neither key.
function Dialog.closeOnBack(self: Dialog, callback: (() -> ())?)
	self.closesOnBack = true
	self:keyDown(function(key: any)
		if key == KeyCode.escape or key == KeyCode.back then
			Core.app:post(function()
				self:hide()
			end)
			if callback ~= nil then
				callback()
			end
		end
	end)
end

function Dialog.isShown(self: Dialog): boolean
	return self:getScene() ~= nil
end

local function showWith(self: any, stage: any, action: any)
	self:setOrigin(Align.center)
	self:setClip(false)
	self:setTransform(true)

	self:fire(VisibilityEvent.new(false))

	self:clearActions()
	self:removeCaptureListener(self.ignoreTouchDown)

	self.previousKeyboardFocus = nil
	local actor = stage:getKeyboardFocus()
	if actor ~= nil and not actor:isDescendantOf(self) then
		self.previousKeyboardFocus = actor
	end

	self.previousScrollFocus = nil
	actor = stage:getScrollFocus()
	if actor ~= nil and not actor:isDescendantOf(self) then
		self.previousScrollFocus = actor
	end

	self:pack()
	stage:add(self)
	stage:setKeyboardFocus(self)
	stage:setScrollFocus(self)

	if action ~= nil then
		self:addAction(action)
	end
	self:pack()
end

-- show(): in Core.scene. show(stage): packs the dialog and adds it to the stage, centered with default fadeIn action.
-- show(stage, action): packs the dialog and adds it to the stage with custom action which can be nil for instant show.
function Dialog.show(self: Dialog, ...: any): any
	local stage, action = ...
	local count = select("#", ...)
	if count > 1 then
		showWith(self, stage, action)
		return self
	end
	if count == 0 then
		stage = Core.scene
	end
	showWith(self, stage, showAction())
	self:centerWindow()
	return self
end

-- Shows this dialog if it was hidden, and vice versa.
function Dialog.toggle(self: Dialog)
	if self:isShown() then
		self:hide()
	else
		self:show()
	end
end

-- A focus the dialog took, or nil if it can't have it back.
local function stillThere(focus: any): any
	return if focus ~= nil and focus:getScene() ~= nil and focus.visibleField then focus else nil
end

local function hideWith(self: any, action: any)
	self:fire(VisibilityEvent.new(true))

	local stage = self:getScene()
	if stage ~= nil then
		self:removeListener(self.focusListener)
		self.previousKeyboardFocus = stillThere(self.previousKeyboardFocus)
		local actor = stage:getKeyboardFocus()
		if actor == nil or actor:isDescendantOf(self) then
			stage:setKeyboardFocus(self.previousKeyboardFocus)
		end

		self.previousScrollFocus = stillThere(self.previousScrollFocus)
		actor = stage:getScrollFocus()
		if actor == nil or actor:isDescendantOf(self) then
			stage:setScrollFocus(self.previousScrollFocus)
		end
	end
	if action ~= nil then
		local ignoreTouchDown = self.ignoreTouchDown
		self:addCaptureListener(ignoreTouchDown)
		self:addAction(
			Actions.sequence(action, Actions.removeListener(ignoreTouchDown, true, nil), Actions.remove(nil))
		)
	else
		self:remove()
	end
end

-- hide(): hides the dialog, if it's shown, with the default action, which fades it out over 400 milliseconds. Called
-- automatically when a button is clicked. hide(action): hides the dialog with the given action, which may be nil, and then
-- removes it from the stage.
function Dialog.hide(self: Dialog, ...: any)
	if select("#", ...) > 0 then
		hideWith(self, (...))
		return
	end
	if not self:isShown() then
		return
	end
	self:setOrigin(Align.center)
	self:setClip(false)
	self:setTransform(true)

	hideWith(self, hideAction())
end

return table.freeze(Dialog) :: any
