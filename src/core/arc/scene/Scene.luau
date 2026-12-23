--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/Scene.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but table(), and nothing is a TextField or a Dialog yet.

-- The root of a tree of elements, and what gives them input: it hands each touch, move, scroll and key to the elements it
-- concerns.
--
-- The translation:
--   - A class that styles are kept by, getStyle(LabelStyle), is its class table. registerStyles(styles) takes a class
--     table or an object, and registers each field whose name starts with "default" by its class: Java's two forms are
--     one.
--   - find(Boolf) is findBoolf.
--   - screenX and screenY of InputProcessor's methods are pixels from the bottom left here, as upstream's Input gives
--     them.
--   - Partial: table(...) is not yet ported, for want of Table, and there are no TextField and no Dialog, so hasField()
--     and hasDialog() are false and getDialog() is nil.
local Core = require("../Core")
local Draw = require("../graphics/g2d/Draw")
local Element = require("./Element")
local FocusListener = require("./event/FocusListener")
local Group = require("./Group")
local InputEvent = require("./event/InputEvent")
local InputProcessor = require("../input/InputProcessor")
local KeyCode = require("../input/KeyCode")
local Num = require("../../java/Num")
local ObjectMap = require("../struct/ObjectMap")
local Pool = require("../util/pooling/Pool")
local Pools = require("../util/pooling/Pools")
local ScreenViewport = require("../util/viewport/ScreenViewport")
local SnapshotSeq = require("../struct/SnapshotSeq")
local Touchable = require("./event/Touchable")
local Vec2 = require("../math/geom/Vec2")

local f32 = Num.f32
local InputEventType = InputEvent.InputEventType
local FocusEvent = FocusListener.FocusEvent

type KeyCode = KeyCode.KeyCode
type Element = Element.Element

-- Integer.MIN_VALUE, where a cancelled touch is.
local MIN_VALUE = -2147483648

-- How many pointers there are.
local POINTERS = 20

-- Internal class for managing touch focus.
-- @author Nathan Sweet
local TouchFocus = {}
TouchFocus.__index = TouchFocus
TouchFocus[Pool.Poolable] = true

function TouchFocus.new(): any
	return setmetatable({
		listener = nil,
		listenerActor = nil,
		target = nil,
		pointer = 0,
		button = nil,
	}, TouchFocus)
end

function TouchFocus.reset(self: any)
	self.listenerActor = nil
	self.listener = nil
	self.target = nil
end

local Scene: any = setmetatable({}, InputProcessor :: any)
Scene.__index = Scene

export type Scene = any

-- With a viewport, the scene has that one. Upstream updates only the ScreenViewport it makes otherwise.
function Scene.new(viewport: any?): Scene
	local self: any = setmetatable({}, Scene)
	-- Margins for fill layouts.
	self.marginLeft = 0
	self.marginRight = 0
	self.marginTop = 0
	self.marginBottom = 0

	self.styleDefaults = ObjectMap.new()
	self.tempCoords = Vec2.new()
	self.pointerOverActors = {}
	self.pointerTouched = table.create(POINTERS, false)
	self.pointerScreenX = table.create(POINTERS, 0)
	self.pointerScreenY = table.create(POINTERS, 0)
	self.touchFocuses = SnapshotSeq.new(true, 4)
	self.mouseScreenX = 0
	self.mouseScreenY = 0
	self.mouseOverElement = nil
	self.keyboardFocus = nil
	self.scrollFocus = nil
	self.actionsRequestRendering = true

	self.viewport = ScreenViewport.new()

	local root = Group.new()
	function root.getHeight(_: any): number
		return f32(f32(self:getHeight() - self.marginTop) - self.marginBottom)
	end
	function root.getWidth(_: any): number
		return f32(f32(self:getWidth() - self.marginLeft) - self.marginRight)
	end
	self.root = root
	root.touchableField = Touchable.childrenOnly
	root:setScene(self)

	self.viewport:update(Core.graphics:getWidth(), Core.graphics:getHeight(), true)
	if viewport ~= nil then
		self.viewport = viewport
	end
	return self
end

function Scene.getStyle(self: Scene, type_: any): any
	return self.styleDefaults:getThrow(type_, function(): any
		return `IllegalArgumentException: No default style for type: {type_.className}`
	end)
end

function Scene.hasStyle(self: Scene, type_: any): boolean
	return self.styleDefaults:containsKey(type_)
end

function Scene.addStyle(self: Scene, type_: any, style: any)
	self.styleDefaults:put(type_, style)
end

function Scene.registerStyles(self: Scene, styles: any)
	local names = {}
	for name in styles do
		if type(name) == "string" and string.sub(name, 1, 7) == "default" then
			table.insert(names, name)
		end
	end
	table.sort(names)
	for _, name in names do
		self:addStyle(getmetatable(styles[name]), styles[name])
	end
end

-- The element the mouse is over, if any.
function Scene.getHoverElement(self: Scene): Element?
	return self.mouseOverElement
end

function Scene.hasField(_self: Scene): boolean
	return false
end

-- hasMouse(): whether the mouse is over an element. hasMouse(x, y): whether one is at that place.
function Scene.hasMouse(self: Scene, mousex: number?, mousey: number?): boolean
	if mousex == nil then
		return self:getHoverElement() ~= nil
	end
	return self:hit(mousex, mousey, true) ~= nil
end

function Scene.hasDialog(_self: Scene): boolean
	return false
end

function Scene.hasKeyboard(self: Scene): boolean
	return self:getKeyboardFocus() ~= nil
end

function Scene.hasScroll(self: Scene): boolean
	return self:getScrollFocus() ~= nil
end

function Scene.getDialog(_self: Scene): any
	return nil
end

function Scene.draw(self: Scene)
	local camera = self.viewport:getCamera()
	camera:update()

	if not self.root.visibleField then
		return
	end

	Draw.proj(camera)

	self.root:draw()
	Draw.flush()
end

-- An InputEvent from the pool.
local function obtainEvent(kind: any, x: number, y: number): any
	local event = Pools.obtain(InputEvent, InputEvent.new)
	event.type = kind
	event.stageX = x
	event.stageY = y
	return event
end

-- Fires the event at the target and frees it, returning whether it was handled.
local function send(target: Element, event: any): boolean
	target:fire(event)
	local handled = event.handled
	Pools.free(event)
	return handled
end

local function fireEnterAndExit(self: Scene, overLast: any, screenX: number, screenY: number, pointer: number): any
	local tempCoords = self.tempCoords
	-- Find the actor under the point.
	self:screenToStageCoordinates(tempCoords:set(screenX, screenY))
	local over = self:hit(tempCoords.x, tempCoords.y, true)
	if over == overLast then
		return overLast
	end

	-- Exit overLast.
	if overLast ~= nil then
		local event = obtainEvent(InputEventType.exit, tempCoords.x, tempCoords.y)
		event.pointer = pointer
		event.relatedActor = over
		send(overLast, event)
	end
	-- Enter over.
	if over ~= nil then
		local event = obtainEvent(InputEventType.enter, tempCoords.x, tempCoords.y)
		event.pointer = pointer
		event.relatedActor = overLast
		send(over, event)
	end
	return over
end

-- Calls Element:act(delta) on each actor in the stage. Typically called each frame. This method also fires enter and exit
-- events.
-- @param delta Time in seconds since the last frame. Graphics:getDeltaTime() unless it is given.
function Scene.act(self: Scene, delta: number?)
	local step: number = if delta == nil then Core.graphics:getDeltaTime() else f32(delta)
	local root = self.root
	root.y = self.marginBottom
	root.x = self.marginLeft
	root.height = f32(f32(self:getHeight() - self.marginBottom) - self.marginTop)
	root.width = f32(f32(self:getWidth() - self.marginLeft) - self.marginRight)

	-- Update over actors. Done in act() because actors may change position, which can fire enter/exit without an input
	-- event.
	local tempCoords = self.tempCoords
	for pointer = 0, POINTERS - 1 do
		local overLast = self.pointerOverActors[pointer + 1]
		-- Check if pointer is gone.
		if not self.pointerTouched[pointer + 1] then
			if overLast ~= nil then
				self.pointerOverActors[pointer + 1] = nil
				self:screenToStageCoordinates(
					tempCoords:set(self.pointerScreenX[pointer + 1], self.pointerScreenY[pointer + 1])
				)
				-- Exit over last.
				local event = obtainEvent(InputEventType.exit, tempCoords.x, tempCoords.y)
				event.relatedActor = overLast
				event.pointer = pointer
				send(overLast, event)
			end
			continue
		end
		-- Update over actor for the pointer.
		self.pointerOverActors[pointer + 1] = fireEnterAndExit(
			self,
			overLast,
			self.pointerScreenX[pointer + 1],
			self.pointerScreenY[pointer + 1],
			pointer
		)
	end
	-- Update over element for the mouse on the desktop.
	if Core.app:isDesktop() or Core.app:isWeb() then
		self.mouseOverElement = fireEnterAndExit(self, self.mouseOverElement, self.mouseScreenX, self.mouseScreenY, -1)
	else
		self.mouseOverElement = self:hit(self.mouseScreenX, self.mouseScreenY, true)
	end

	local scrollFocus = self.scrollFocus
	if scrollFocus ~= nil and (not scrollFocus.visibleField or scrollFocus:getScene() == nil) then
		self.scrollFocus = nil
	end
	local keyboardFocus = self.keyboardFocus
	if keyboardFocus ~= nil and (not keyboardFocus.visibleField or keyboardFocus:getScene() == nil) then
		self.keyboardFocus = nil
	end

	if self.scrollFocus ~= nil then
		local curr = self.scrollFocus
		while curr.parent ~= nil do
			if not curr.visibleField then
				self.scrollFocus = nil
				break
			end
			curr = curr.parent
		end
	end

	root:act(step)
end

function Scene.find(self: Scene, name: string): Element?
	return self.root:find(name)
end

function Scene.findVisible(self: Scene, name: string): Element?
	return self.root:findVisible(name)
end

function Scene.findBoolf(self: Scene, pred: (Element) -> boolean): Element?
	return self.root:findBoolf(pred)
end

-- table(), table(cons) and table(style, cons): adds and returns a table. This table will fill the whole scene.
function Scene.table(_self: Scene, _a: any?, _cons: any?): any
	error("Scene: not yet ported (table, which needs Table)", 2)
end

-- Applies a touch down event to the stage and returns true if an actor in the scene handled the event.
function Scene.touchDown(self: Scene, screenX: number, screenY: number, pointer: number, button: KeyCode): boolean
	if not self:isInsideViewport(screenX, screenY) then
		return false
	end

	self.pointerTouched[pointer + 1] = true
	self.pointerScreenX[pointer + 1] = screenX
	self.pointerScreenY[pointer + 1] = screenY

	local tempCoords = self.tempCoords
	self:screenToStageCoordinates(tempCoords:set(screenX, screenY))

	local event = obtainEvent(InputEventType.touchDown, tempCoords.x, tempCoords.y)
	event.pointer = pointer
	event.keyCode = button

	local target = self:hit(tempCoords.x, tempCoords.y, true)
	if target == nil then
		if self.root.touchableField == Touchable.enabled then
			self.root:fire(event)
		end
	else
		target:fire(event)
	end

	local handled = event.handled
	Pools.free(event)
	return handled
end

-- Applies a touch moved event to the stage and returns true if an actor in the scene handled the event. Only listeners
-- that returned true for touchDown will receive this event.
function Scene.touchDragged(self: Scene, screenX: number, screenY: number, pointer: number): boolean
	self.pointerScreenX[pointer + 1] = screenX
	self.pointerScreenY[pointer + 1] = screenY
	self.mouseScreenX = screenX
	self.mouseScreenY = screenY

	local touchFocuses = self.touchFocuses
	if touchFocuses.size == 0 then
		return false
	end

	local tempCoords = self.tempCoords
	self:screenToStageCoordinates(tempCoords:set(screenX, screenY))

	local event = obtainEvent(InputEventType.touchDragged, tempCoords.x, tempCoords.y)
	event.pointer = pointer

	local focuses = touchFocuses:begin()
	for i = 1, touchFocuses.size do
		local focus = focuses[i]
		if focus.pointer ~= pointer then
			continue
		end
		if not touchFocuses:contains(focus, true) then
			continue -- Touch focus already gone.
		end
		event.targetActor = focus.target
		event.listenerActor = focus.listenerActor
		if focus.listener:handle(event) then
			event:handle()
		end
	end
	touchFocuses:end_()

	local handled = event.handled
	Pools.free(event)
	return handled
end

-- Applies a touch up event to the stage and returns true if an actor in the scene handled the event. Only listeners that
-- returned true for touchDown will receive this event.
function Scene.touchUp(self: Scene, screenX: number, screenY: number, pointer: number, button: KeyCode): boolean
	self.pointerTouched[pointer + 1] = false
	self.pointerScreenX[pointer + 1] = screenX
	self.pointerScreenY[pointer + 1] = screenY

	local touchFocuses = self.touchFocuses
	if touchFocuses.size == 0 then
		return false
	end

	local tempCoords = self.tempCoords
	self:screenToStageCoordinates(tempCoords:set(screenX, screenY))

	local event = obtainEvent(InputEventType.touchUp, tempCoords.x, tempCoords.y)
	event.pointer = pointer
	event.keyCode = button

	local focuses = touchFocuses:begin()
	for i = 1, touchFocuses.size do
		local focus = focuses[i]
		if focus.pointer ~= pointer or focus.button ~= button then
			continue
		end
		if not touchFocuses:remove(focus, true) then
			continue -- Touch focus already gone.
		end
		event.targetActor = focus.target
		event.listenerActor = focus.listenerActor
		if focus.listener:handle(event) then
			event:handle()
		end
		Pools.free(focus)
	end
	touchFocuses:end_()

	local handled = event.handled
	Pools.free(event)
	return handled
end

-- Applies a mouse moved event to the stage and returns true if an actor in the scene handled the event. This event only
-- occurs on the desktop.
function Scene.mouseMoved(self: Scene, screenX: number, screenY: number): boolean
	if not self:isInsideViewport(screenX, screenY) then
		return false
	end

	self.mouseScreenX = screenX
	self.mouseScreenY = screenY

	local tempCoords = self.tempCoords
	self:screenToStageCoordinates(tempCoords:set(screenX, screenY))

	local event = obtainEvent(InputEventType.mouseMoved, tempCoords.x, tempCoords.y)

	local target = self:hit(tempCoords.x, tempCoords.y, true)
	if target == nil then
		target = self.root
	end

	return send(target, event)
end

-- Applies a mouse scroll event to the stage and returns true if an actor in the scene handled the event. This event only
-- occurs on the desktop.
function Scene.scrolled(self: Scene, amountX: number, amountY: number): boolean
	local target = if self.scrollFocus == nil then self.root else self.scrollFocus

	local tempCoords = self.tempCoords
	self:screenToStageCoordinates(tempCoords:set(self.mouseScreenX, self.mouseScreenY))

	local event = obtainEvent(InputEventType.scrolled, tempCoords.x, tempCoords.y)
	event.scrollAmountX = f32(amountX)
	event.scrollAmountY = f32(amountY)
	return send(target, event)
end

-- A key event for the actor that has keyboard focus, or the root.
local function sendKey(self: Scene, kind: any, field: string, value: any): boolean
	local target = if self.keyboardFocus == nil then self.root else self.keyboardFocus
	local event = Pools.obtain(InputEvent, InputEvent.new)
	event.type = kind
	event[field] = value
	return send(target, event)
end

-- Applies a key down event to the actor that has keyboard focus, if any, and returns true if the event was handled.
function Scene.keyDown(self: Scene, keyCode: KeyCode): boolean
	return sendKey(self, InputEventType.keyDown, "keyCode", keyCode)
end

-- Applies a key up event to the actor that has keyboard focus, if any, and returns true if the event was handled.
function Scene.keyUp(self: Scene, keyCode: KeyCode): boolean
	return sendKey(self, InputEventType.keyUp, "keyCode", keyCode)
end

-- Applies a key typed event to the actor that has keyboard focus, if any, and returns true if the event was handled.
function Scene.keyTyped(self: Scene, character: number): boolean
	return sendKey(self, InputEventType.keyTyped, "character", character)
end

-- Adds the listener to be notified for all touchDragged and touchUp events for the specified pointer and button.
function Scene.addTouchFocus(
	self: Scene,
	listener: any,
	listenerActor: Element,
	target: Element,
	pointer: number,
	button: KeyCode
)
	local focus = Pools.obtain(TouchFocus, TouchFocus.new)
	focus.listenerActor = listenerActor
	focus.target = target
	focus.listener = listener
	focus.pointer = pointer
	focus.button = button
	self.touchFocuses:add(focus)
end

-- Removes the listener from being notified for all touchDragged and touchUp events for the specified pointer and button.
-- Note the listener may never receive a touchUp event if this method is used.
function Scene.removeTouchFocus(
	self: Scene,
	listener: any,
	listenerActor: Element,
	target: Element,
	pointer: number,
	button: KeyCode
)
	local touchFocuses = self.touchFocuses
	for i = touchFocuses.size - 1, 0, -1 do
		local focus = touchFocuses:get(i)
		if
			focus.listener == listener
			and focus.listenerActor == listenerActor
			and focus.target == target
			and focus.pointer == pointer
			and focus.button == button
		then
			touchFocuses:removeInt(i)
			Pools.free(focus)
		end
	end
end

-- Cancels the touch focuses that spared(focus) doesn't spare, allowing for concurrent modification, and never cancels the
-- same focus twice.
local function cancelFocuses(self: Scene, spared: (any) -> boolean)
	local event = obtainEvent(InputEventType.touchUp, MIN_VALUE, MIN_VALUE)

	local touchFocuses = self.touchFocuses
	local items = touchFocuses:begin()
	for i = 1, touchFocuses.size do
		local focus = items[i]
		if spared(focus) then
			continue
		end
		if not touchFocuses:remove(focus, true) then
			continue -- Touch focus already gone.
		end
		event.targetActor = focus.target
		event.listenerActor = focus.listenerActor
		event.pointer = focus.pointer
		event.keyCode = focus.button
		focus.listener:handle(event)
		-- Cannot return TouchFocus to pool, as it may still be in use (eg if cancelTouchFocus is called from
		-- touchDragged).
	end
	touchFocuses:end_()

	Pools.free(event)
end

-- cancelTouchFocus(actor): cancels touch focus for the specified actor.
--
-- cancelTouchFocus(): sends a touchUp event to all listeners that are registered to receive touchDragged and touchUp events
-- and removes their touch focus. This method removes all touch focus listeners, but sends a touchUp event so that the state
-- of the listeners remains consistent (listeners typically expect to receive touchUp eventually). The location of the
-- touchUp is Integer.MIN_VALUE. Listeners can use InputEvent:isTouchFocusCancel() to ignore this event if needed.
function Scene.cancelTouchFocus(self: Scene, actor: Element?)
	if actor == nil then
		self:cancelTouchFocusExcept(nil, nil)
		return
	end
	cancelFocuses(self, function(focus: any): boolean
		return focus.listenerActor ~= actor
	end)
end

-- Cancels touch focus for all listeners except the specified listener.
-- @see #cancelTouchFocus()
function Scene.cancelTouchFocusExcept(self: Scene, exceptListener: any, exceptActor: Element?)
	cancelFocuses(self, function(focus: any): boolean
		return focus.listener == exceptListener and focus.listenerActor == exceptActor
	end)
end

-- Adds an actor to the root of the stage.
-- @see Group#addChild(Element)
function Scene.add(self: Scene, actor: Element)
	self.root:addChild(actor)
end

-- Adds an action to the root of the stage.
-- @see Group#addAction(Action)
function Scene.addAction(self: Scene, action: any)
	self.root:addAction(action)
end

-- Returns the root's child actors.
-- @see Group#getChildren()
function Scene.getElements(self: Scene): any
	return self.root.children
end

-- Adds a listener to the root.
-- @see Element#addListener(EventListener)
function Scene.addListener(self: Scene, listener: any): boolean
	return self.root:addListener(listener)
end

-- Removes a listener from the root.
-- @see Element#removeListener(EventListener)
function Scene.removeListener(self: Scene, listener: any): boolean
	return self.root:removeListener(listener)
end

-- Adds a capture listener to the root.
-- @see Element#addCaptureListener(EventListener)
function Scene.addCaptureListener(self: Scene, listener: any): boolean
	return self.root:addCaptureListener(listener)
end

-- Removes a listener from the root.
-- @see Element#removeCaptureListener(EventListener)
function Scene.removeCaptureListener(self: Scene, listener: any): boolean
	return self.root:removeCaptureListener(listener)
end

-- Removes the root's children, actions, and listeners.
function Scene.clear(self: Scene)
	self:unfocusAll()
	self.root:clear()
end

-- Removes the touch, keyboard, and scroll focused actors.
function Scene.unfocusAll(self: Scene)
	self:setScrollFocus(nil)
	self:setKeyboardFocus(nil)
	self:cancelTouchFocus()
end

-- Removes the touch, keyboard, and scroll focus for the specified actor and any descendants.
function Scene.unfocus(self: Scene, actor: Element)
	self:cancelTouchFocus(actor)
	if self.scrollFocus ~= nil and self.scrollFocus:isDescendantOf(actor) then
		self:setScrollFocus(nil)
	end
	if self.keyboardFocus ~= nil and self.keyboardFocus:isDescendantOf(actor) then
		self:setKeyboardFocus(nil)
	end
end

-- setKeyboardFocus and setScrollFocus, over the field each keeps its element in.
local function setFocus(self: Scene, field: string, kind: any, actor: Element?): boolean
	if self[field] == actor then
		return true
	end

	local event = Pools.obtain(FocusEvent, FocusEvent.new)
	event.type = kind
	local old = self[field]
	if old ~= nil then
		event.focused = false
		event.relatedActor = actor
		old:fire(event)
	end
	local success = not event.cancelled
	if success then
		self[field] = actor
		if actor ~= nil then
			event.focused = true
			event.relatedActor = old
			actor:fire(event)
			success = not event.cancelled
			if not success then
				setFocus(self, field, kind, old)
			end
		end
	end
	Pools.free(event)
	return success
end

-- Sets the actor that will receive key events.
-- @param actor May be null.
-- @return true if the unfocus and focus events were not cancelled by a FocusListener.
function Scene.setKeyboardFocus(self: Scene, actor: Element?): boolean
	return setFocus(self, "keyboardFocus", FocusEvent.Type.keyboard, actor)
end

-- Gets the actor that will receive key events.
-- @return May be null.
function Scene.getKeyboardFocus(self: Scene): Element?
	return self.keyboardFocus
end

-- Sets the actor that will receive scroll events.
-- @param actor May be null.
-- @return true if the unfocus and focus events were not cancelled by a FocusListener.
function Scene.setScrollFocus(self: Scene, actor: Element?): boolean
	return setFocus(self, "scrollFocus", FocusEvent.Type.scroll, actor)
end

-- Gets the actor that will receive scroll events.
-- @return May be null.
function Scene.getScrollFocus(self: Scene): Element?
	return self.scrollFocus
end

function Scene.getViewport(self: Scene): any
	return self.viewport
end

function Scene.setViewport(self: Scene, viewport: any)
	self.viewport = viewport
end

-- The viewport's world width.
function Scene.getWidth(self: Scene): number
	return self.viewport:getWorldWidth()
end

-- The viewport's world height.
function Scene.getHeight(self: Scene): number
	return self.viewport:getWorldHeight()
end

-- The viewport's camera.
function Scene.getCamera(self: Scene): any
	return self.viewport:getCamera()
end

-- Returns the Element at the specified location in stage coordinates. Hit testing is performed in the order the actors were
-- inserted into the stage, last inserted actors being tested first. To get stage coordinates from screen coordinates, use
-- screenToStageCoordinates(coords).
-- @param touchable If true, the hit detection will respect the touchability.
-- @return May be null if no actor was hit.
function Scene.hit(self: Scene, stageX: number, stageY: number, touchable: boolean): Element?
	local tempCoords = self.tempCoords
	self.root:parentToLocalCoordinates(tempCoords:set(stageX, stageY))
	return self.root:hit(tempCoords.x, tempCoords.y, touchable)
end

-- Transforms the screen coordinates to stage coordinates.
-- @param screenCoords Input screen coordinates and output for resulting stage coordinates.
function Scene.screenToStageCoordinates(self: Scene, screenCoords: any): any
	self.viewport:unproject(screenCoords)
	return screenCoords
end

-- Transforms the stage coordinates to screen coordinates.
-- @param stageCoords Input stage coordinates and output for resulting screen coordinates.
function Scene.stageToScreenCoordinates(self: Scene, stageCoords: any): any
	self.viewport:project(stageCoords)
	stageCoords.y = f32(self.viewport:getScreenHeight() - stageCoords.y)
	return stageCoords
end

-- Transforms the coordinates to screen coordinates. The coordinates can be anywhere in the stage since the transform matrix
-- describes how to convert them.
-- @see Element#localToStageCoordinates(Vec2)
function Scene.toScreenCoordinates(self: Scene, coords: any, transformMatrix: any): any
	return self.viewport:toScreenCoordinates(coords, transformMatrix)
end

-- Calculates window scissor coordinates from local coordinates using the batch's current transformation matrix.
function Scene.calculateScissors(self: Scene, localRect: any, scissorRect: any)
	self.viewport:calculateScissors(Draw.trans(), localRect, scissorRect)
end

function Scene.getActionsRequestRendering(self: Scene): boolean
	return self.actionsRequestRendering
end

-- If true, any actions executed during a call to act() will result in a call to Graphics:requestRendering(). Widgets that
-- animate or otherwise require additional rendering may check this setting before calling Graphics:requestRendering().
-- Default is true.
function Scene.setActionsRequestRendering(self: Scene, actionsRequestRendering: boolean)
	self.actionsRequestRendering = actionsRequestRendering
end

-- Check if screen coordinates are inside the viewport's screen area.
function Scene.isInsideViewport(self: Scene, screenX: number, screenY: number): boolean
	local viewport = self.viewport
	local x0 = viewport:getScreenX()
	local x1 = x0 + viewport:getScreenWidth()
	local y0 = viewport:getScreenY()
	local y1 = y0 + viewport:getScreenHeight()
	local fromTop = Core.graphics:getHeight() - screenY
	return screenX >= x0 and screenX < x1 and fromTop >= y0 and fromTop < y1
end

-- Updates the viewport.
function Scene.resize(self: Scene, width: number, height: number)
	self.viewport:update(width, height, true)
end

return Scene
