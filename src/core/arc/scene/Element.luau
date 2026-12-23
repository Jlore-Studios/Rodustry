--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/Element.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a class made in place is an instance with its own functions.

-- 2D scene graph node. An actor has a position, rectangular size, origin, scale, rotation, Z index, and color. The
-- position corresponds to the unrotated, unscaled bottom left corner of the actor. The position is relative to the
-- actor's parent. The origin is relative to the position and is used for scale and rotation.
--
-- An actor has a list of in-progress actions that are applied to the actor (often over time). These are generally used to
-- change the presentation of the actor (moving it, resizing it, etc).
--
-- An actor has two kinds of listeners associated with it: "capture" and regular. The listeners are notified of events the
-- actor or its children receive. The regular listeners are designed to allow an actor to respond to events that have been
-- delivered. The capture listeners are designed to allow a parent or container actor to handle events before child
-- actors.
-- @author mzechner
-- @author Nathan Sweet
--
-- The translation:
--   - A subclass's metatable is its parent class, its new runs the parent's construct, and its className is its Java
--     class's simple name, which toString gives. "new Element(){ ... }" is Element.new() with functions of its own.
--   - Fields named as methods are: visibleField, touchableField and updateField (private in Java), and actionsField. The
--     methods visible(prov), touchable(prov) and update(run) are upstream's.
--   - isDescendantOf(Boolf) is isDescendantOfBoolf. The other overloads tell their arguments apart, and actions(...)
--     takes an array.
--   - x instanceof Element is Obj.instanceOf(x, Element).
local Align = require("../util/Align")
local ChangeListener = require("./event/ChangeListener")
local ClickListener = require("./event/ClickListener")
local Color = require("../graphics/Color")
local Core = require("../Core")
local DelayedRemovalSeq = require("../struct/DelayedRemovalSeq")
local Disableable = require("./utils/Disableable")
local InputEvent = require("./event/InputEvent")
local InputListener = require("./event/InputListener")
local KeyCode = require("../input/KeyCode")
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Pools = require("../util/pooling/Pools")
local Rect = require("../math/geom/Rect")
local ScissorStack = require("../graphics/g2d/ScissorStack")
local Seq = require("../struct/Seq")
local Touchable = require("./event/Touchable")
local Vec2 = require("../math/geom/Vec2")

local f32 = Num.f32
local band = bit32.band
local InputEventType = InputEvent.InputEventType

type KeyCode = KeyCode.KeyCode
type Touchable = Touchable.Touchable

local Element = {}
Element.__index = Element

export type Element = any

Element.className = "Element"

function Element.construct(self: Element)
	self.color = Color.new(1, 1, 1, 1)
	self.originX = 0
	self.originY = 0
	self.scaleX = 1
	self.scaleY = 1
	self.rotation = 0
	self.name = nil
	self.fillParent = false
	self.translation = Vec2.new(0, 0)
	self.visibleField = true
	self.userObject = nil
	self.touchableField = Touchable.enabled
	self.parent = nil
	self.visibility = nil
	self.touchablility = nil
	self.cullable = true

	self.listeners = DelayedRemovalSeq.new(0)
	self.captureListeners = DelayedRemovalSeq.new(0)
	self.actionsField = Seq.new(0)

	self.x = 0
	self.y = 0
	-- DO NOT modify without calling sizeChanged.
	self.width = 0
	self.height = 0
	-- Alpha value of the parent. Should be multiplied with the actor's alpha, allowing a parent's alpha to affect all
	-- children.
	self.parentAlpha = 1

	self.stage = nil
	self.needsLayoutField = true
	self.layoutEnabled = true
	self.updateField = nil
end

function Element.new(): Element
	local self = setmetatable({}, Element)
	Element.construct(self)
	return self
end

-- Draws the element. Does nothing by default.
function Element.draw(self: Element)
	self:validate()
end

-- Updates the actor based on time. Typically this is called each frame by Scene:act(delta).
--
-- The default implementation calls Action:act(delta) on each action and removes actions that are complete.
-- @param delta Time in seconds since the last frame.
function Element.act(self: Element, delta: number)
	local actions = self.actionsField
	if actions.size > 0 then
		if self.stage ~= nil and self.stage:getActionsRequestRendering() then
			Core.graphics:requestRendering()
		end
		local i = 0
		while i < actions.size do
			local action = actions:get(i)
			if action:act(delta) and i < actions.size then
				local current = actions:get(i)
				local actionIndex = if current == action then i else actions:indexOf(action, true)
				if actionIndex ~= -1 then
					actions:removeInt(actionIndex)
					action:setActor(nil)
					i -= 1
				end
			end
			i += 1
		end
	end

	if self.touchablility ~= nil then
		self.touchableField = self.touchablility()
	end
	if self.updateField ~= nil then
		self.updateField()
	end
end

function Element.updateVisibility(self: Element)
	if self.visibility ~= nil then
		self.visibleField = self.visibility()
	end
end

function Element.hasMouse(self: Element): boolean
	local e = Core.scene:hit(Core.input:mouseX(), Core.input:mouseY(), true)
	return e == self or (e ~= nil and e:isDescendantOf(self))
end

function Element.hasKeyboard(self: Element): boolean
	return Core.scene:getKeyboardFocus() == self
end

function Element.hasScroll(self: Element): boolean
	return Core.scene:getScrollFocus() == self
end

function Element.requestKeyboard(self: Element)
	Core.scene:setKeyboardFocus(self)
end

function Element.requestScroll(self: Element)
	Core.scene:setScrollFocus(self)
end

-- Sets this actor as the event target and propagates the event to this actor and ancestor actors as necessary. If this
-- actor is not in the stage, the stage must be set before calling this method.
--
-- Events are fired in 2 phases.
-- 1. The first phase (the "capture" phase) notifies listeners on each actor starting at the root and propagating downward
--    to (and including) this actor.
-- 2. The second phase notifies listeners on each actor starting at this actor and, if bubbles is true, propagating upward
--    to the root.
-- If the event is stopped at any time, it will not propagate to the next actor.
-- @return true if the event was cancelled.
function Element.fire(self: Element, event: any): boolean
	event.targetActor = self

	-- Collect ancestors so event propagation is unaffected by hierarchy changes.
	local ancestors = {}
	local parent = self.parent
	while parent ~= nil do
		table.insert(ancestors, parent)
		parent = parent.parent
	end

	-- Notify all parent capture listeners, starting at the root. Ancestors may stop an event before children receive it.
	for i = #ancestors, 1, -1 do
		ancestors[i]:notify(event, true)
		if event.stopped then
			return event.cancelled
		end
	end

	-- Notify the target capture listeners.
	self:notify(event, true)
	if event.stopped then
		return event.cancelled
	end

	-- Notify the target listeners.
	self:notify(event, false)
	if not event.bubbles then
		return event.cancelled
	end
	if event.stopped then
		return event.cancelled
	end

	-- Notify all parent listeners, starting at the target. Children may stop an event before ancestors receive it.
	for _, ancestor in ancestors do
		ancestor:notify(event, false)
		if event.stopped then
			return event.cancelled
		end
	end

	return event.cancelled
end

-- Notifies this actor's listeners of the event. The event is not propagated to any parents. Before notifying the
-- listeners, this actor is set as the listener actor. The event target must be set before calling this method. If this
-- actor is not in the stage, the stage must be set before calling this method.
-- @param capture If true, the capture listeners will be notified instead of the regular listeners.
-- @return true of the event was cancelled.
function Element.notify(self: Element, event: any, capture: boolean): boolean
	if event.targetActor == nil then
		error("IllegalArgumentException: The event target cannot be null.", 2)
	end

	local listeners = if capture then self.captureListeners else self.listeners
	if listeners.size == 0 then
		return event.cancelled
	end

	event.listenerActor = self
	event.capture = capture

	listeners:begin()
	for i = 0, listeners.size - 1 do
		local listener = listeners:get(i)
		if listener:handle(event) then
			event:handle()
			if Obj.instanceOf(event, InputEvent) then
				if event.type == InputEventType.touchDown then
					self:getScene():addTouchFocus(listener, self, event.targetActor, event.pointer, event.keyCode)
				end
			end
		end
	end
	listeners:end_()

	return event.cancelled
end

-- Returns the deepest actor that contains the specified point and is touchable and visible, or null if no actor was hit.
-- The point is specified in the actor's local coordinate system (0,0 is the bottom left of the actor and width,height is
-- the upper right).
--
-- This method is used to delegate touchDown, mouse, and enter/exit events. If this method returns null, those events will
-- not occur on this Actor.
--
-- The default implementation returns this actor if the point is within this actor's bounds.
-- @param touchable If true, the hit detection will respect the touchability.
-- @see Touchable
function Element.hit(self: Element, x: number, y: number, touchable: boolean): Element?
	if touchable and self.touchableField ~= Touchable.enabled then
		return nil
	end
	local translation = self.translation
	return if x >= translation.x
			and x < f32(self.width + translation.x)
			and y >= translation.y
			and y < f32(self.height + translation.y)
		then self
		else nil
end

-- Removes this actor from its parent, if it has a parent.
-- @see Group#removeChild(Element)
function Element.remove(self: Element): boolean
	return self.parent ~= nil and self.parent:removeChild(self, true)
end

-- Adds a listener which listens for drag (touch down and move) events. Results are returned in positive deltas.
function Element.dragged(self: Element, cons: (number, number) -> ())
	local listener = InputListener.new()
	local lastX, lastY = 0, 0

	function listener.touchDragged(_: any, _event: any, mx: number, my: number, pointer: number)
		if Core.app:isMobile() and pointer ~= 0 then
			return
		end
		cons(f32(mx - lastX), f32(my - lastY))
		lastX = mx
		lastY = my
	end

	function listener.touchDown(_: any, _event: any, x: number, y: number, pointer: number, _button: KeyCode): boolean
		if Core.app:isMobile() and pointer ~= 0 then
			return false
		end
		lastX = x
		lastY = y
		return true
	end

	self:addListener(listener)
end

function Element.scrolled(self: Element, cons: (number) -> ())
	local listener = InputListener.new()
	function listener.scrolled(_: any, _event: any, _x: number, _y: number, _amountX: number, amountY: number): boolean
		cons(amountY)
		return true
	end
	self:addListener(listener)
end

-- Add a listener to receive events that hit this actor. See fire(event).
-- @see InputListener
-- @see ClickListener
function Element.addListener(self: Element, listener: any): boolean
	if listener == nil then
		error("IllegalArgumentException: listener cannot be null.", 2)
	end
	if not self.listeners:contains(listener, true) then
		self.listeners:add(listener)
		return true
	end
	return false
end

function Element.removeListener(self: Element, listener: any): boolean
	if listener == nil then
		error("IllegalArgumentException: listener cannot be null.", 2)
	end
	return self.listeners:remove(listener, true)
end

function Element.getListeners(self: Element): any
	return self.listeners
end

-- Adds a listener that is only notified during the capture phase.
-- @see #fire(SceneEvent)
function Element.addCaptureListener(self: Element, listener: any): boolean
	if listener == nil then
		error("IllegalArgumentException: listener cannot be null.", 2)
	end
	if not self.captureListeners:contains(listener, true) then
		self.captureListeners:add(listener)
	end
	return true
end

function Element.removeCaptureListener(self: Element, listener: any): boolean
	if listener == nil then
		error("IllegalArgumentException: listener cannot be null.", 2)
	end
	return self.captureListeners:remove(listener, true)
end

function Element.getCaptureListeners(self: Element): any
	return self.captureListeners
end

function Element.addAction(self: Element, action: any)
	action:setActor(self)
	self.actionsField:add(action)

	if self.stage ~= nil and self.stage:getActionsRequestRendering() then
		Core.graphics:requestRendering()
	end
end

function Element.actions(self: Element, actions: { any })
	local Actions = (require :: any)("./actions/Actions")
	self:addAction(Actions.sequence(actions))
end

function Element.removeAction(self: Element, action: any)
	if self.actionsField:remove(action, true) then
		action:setActor(nil)
	end
end

function Element.getActions(self: Element): any
	return self.actionsField
end

-- Returns true if the actor has one or more actions.
function Element.hasActions(self: Element): boolean
	return self.actionsField.size > 0
end

-- Removes all actions on this actor.
function Element.clearActions(self: Element)
	local actions = self.actionsField
	for i = actions.size - 1, 0, -1 do
		actions:get(i):setActor(nil)
	end
	actions:clear()
end

-- Removes all listeners on this actor.
function Element.clearListeners(self: Element)
	self.listeners:clear()
	self.captureListeners:clear()
end

-- Removes all actions and listeners on this actor.
function Element.clear(self: Element)
	self:clearActions()
	self:clearListeners()
end

-- Returns the stage that this actor is currently in, or null if not in a stage.
function Element.getScene(self: Element): any
	return self.stage
end

-- Called by the framework when this actor or any parent is added to a group that is in the stage.
-- @param stage May be null if the actor or any parent is no longer in a stage.
function Element.setScene(self: Element, stage: any)
	self.stage = stage
end

function Element.isDescendantOfBoolf(self: Element, actor: (Element) -> boolean): boolean
	local parent = self
	while parent ~= nil do
		if actor(parent) then
			return true
		end
		parent = parent.parent
	end
	return false
end

-- Returns true if this actor is the same as or is the descendant of the specified actor.
function Element.isDescendantOf(self: Element, actor: Element): boolean
	if actor == nil then
		error("IllegalArgumentException: actor cannot be null.", 2)
	end
	local parent = self
	while true do
		if parent == nil then
			return false
		end
		if parent == actor then
			return true
		end
		parent = parent.parent
	end
end

-- Returns true if this actor is the same as or is the ascendant of the specified actor.
function Element.isAscendantOf(self: Element, actor: Element): boolean
	if actor == nil then
		error("IllegalArgumentException: actor cannot be null.", 2)
	end
	while true do
		if actor == nil then
			return false
		end
		if actor == self then
			return true
		end
		actor = actor.parent
	end
end

-- Returns true if the actor's parent is not null.
function Element.hasParent(self: Element): boolean
	return self.parent ~= nil
end

-- Returns true if input events are processed by this actor.
function Element.isTouchable(self: Element): boolean
	return self.touchableField == Touchable.enabled
end

-- Returns the X position of the specified alignment.
function Element.getX(self: Element, alignment: number): number
	local x = self.x
	if band(alignment, Align.right) ~= 0 then
		x = f32(x + self.width)
	elseif band(alignment, Align.left) == 0 then
		x = f32(x + f32(self.width / 2))
	end
	return x
end

-- Returns the Y position of the specified alignment.
function Element.getY(self: Element, alignment: number): number
	local y = self.y
	if band(alignment, Align.top) ~= 0 then
		y = f32(y + self.height)
	elseif band(alignment, Align.bottom) == 0 then
		y = f32(y + f32(self.height / 2))
	end
	return y
end

-- Sets the position of the actor's bottom left corner. With an alignment, sets the position using it. Note this may set
-- the position to non-integer coordinates.
function Element.setPosition(self: Element, x: number, y: number, alignment: number?)
	x, y = f32(x), f32(y)
	if alignment ~= nil then
		if band(alignment, Align.right) ~= 0 then
			x = f32(x - self.width)
		elseif band(alignment, Align.left) == 0 then
			x = f32(x - f32(self.width / 2))
		end

		if band(alignment, Align.top) ~= 0 then
			y = f32(y - self.height)
		elseif band(alignment, Align.bottom) == 0 then
			y = f32(y - f32(self.height / 2))
		end
	end

	if self.x ~= x or self.y ~= y then
		self.x = x
		self.y = y
	end
end

-- Add x and y to current position
function Element.moveBy(self: Element, x: number, y: number)
	if x ~= 0 or y ~= 0 then
		self.x = f32(self.x + f32(x))
		self.y = f32(self.y + f32(y))
	end
end

function Element.getWidth(self: Element): number
	return self.width
end

function Element.setWidth(self: Element, width: number)
	width = f32(width)
	if self.width ~= width then
		self.width = width
		self:sizeChanged()
	end
end

function Element.getHeight(self: Element): number
	return self.height
end

function Element.setHeight(self: Element, height: number)
	height = f32(height)
	if self.height ~= height then
		self.height = height
		self:sizeChanged()
	end
end

-- Returns y plus height.
function Element.getTop(self: Element): number
	return f32(self.y + self.height)
end

-- Returns x plus width.
function Element.getRight(self: Element): number
	return f32(self.x + self.width)
end

-- Called when the actor's size has been changed.
function Element.sizeChanged(self: Element)
	self:invalidate()
end

-- Called when the actor's rotation has been changed.
function Element.rotationChanged(_self: Element) end

-- setSize(size), and setSize(width, height): sets the width and height.
function Element.setSize(self: Element, width: number, height: number?)
	local w = f32(width)
	local h = if height == nil then w else f32(height)
	if self.width ~= w or self.height ~= h then
		self.width = w
		self.height = h
		self:sizeChanged()
	end
end

-- sizeBy(size), and sizeBy(width, height): adds the specified size to the current size.
function Element.sizeBy(self: Element, width: number, height: number?)
	local w = f32(width)
	local h = if height == nil then w else f32(height)
	if w ~= 0 or h ~= 0 then
		self.width = f32(self.width + w)
		self.height = f32(self.height + h)
		self:sizeChanged()
	end
end

-- Set bounds the x, y, width, and height.
function Element.setBounds(self: Element, x: number, y: number, width: number, height: number)
	x, y, width, height = f32(x), f32(y), f32(width), f32(height)
	if self.x ~= x or self.y ~= y then
		self.x = x
		self.y = y
	end
	if self.width ~= width or self.height ~= height then
		self.width = width
		self.height = height
		self:sizeChanged()
	end
end

-- setOrigin(originX, originY): sets the origin position which is relative to the actor's bottom left corner.
-- setOrigin(alignment): sets the origin position to the specified alignment.
function Element.setOrigin(self: Element, a: number, originY: number?)
	if originY ~= nil then
		self.originX = f32(a)
		self.originY = f32(originY)
		return
	end

	if band(a, Align.left) ~= 0 then
		self.originX = 0
	elseif band(a, Align.right) ~= 0 then
		self.originX = self.width
	else
		self.originX = f32(self.width / 2)
	end

	if band(a, Align.bottom) ~= 0 then
		self.originY = 0
	elseif band(a, Align.top) ~= 0 then
		self.originY = self.height
	else
		self.originY = f32(self.height / 2)
	end
end

-- setScale(scaleXY): sets the scale for both X and Y. setScale(scaleX, scaleY): sets the scale X and scale Y.
function Element.setScale(self: Element, scaleX: number, scaleY: number?)
	self.scaleX = f32(scaleX)
	self.scaleY = if scaleY == nil then self.scaleX else f32(scaleY)
end

-- scaleBy(scale), and scaleBy(scaleX, scaleY): adds the specified scale to the current scale.
function Element.scaleBy(self: Element, scaleX: number, scaleY: number?)
	self.scaleX = f32(self.scaleX + f32(scaleX))
	self.scaleY = f32(self.scaleY + f32(if scaleY == nil then scaleX else scaleY))
end

function Element.getRotation(self: Element): number
	return self.rotation
end

function Element.setRotation(self: Element, degrees: number)
	degrees = f32(degrees)
	if self.rotation ~= degrees then
		self.rotation = degrees
		self:rotationChanged()
	end
end

function Element.setRotationOrigin(self: Element, degrees: number, align: number)
	self:setOrigin(align)
	degrees = f32(degrees)
	if self.rotation ~= degrees then
		self.rotation = degrees
		self:rotationChanged()
	end
end

-- Adds the specified rotation to the current rotation.
function Element.rotateBy(self: Element, amountInDegrees: number)
	if amountInDegrees ~= 0 then
		self.rotation = f32(self.rotation + f32(amountInDegrees))
		self:rotationChanged()
	end
end

-- setColor(r, g, b, a) and setColor(color).
function Element.setColor(self: Element, r: any, g: number?, b: number?, a: number?)
	self.color:set(r, g, b, a)
end

-- Changes the z-order for this actor so it is in front of all siblings.
function Element.toFront(self: Element)
	self:setZIndex(2147483647)
end

-- Changes the z-order for this actor so it is in back of all siblings.
function Element.toBack(self: Element)
	self:setZIndex(0)
end

-- Returns the z-index of this actor.
-- @see #setZIndex(int)
function Element.getZIndex(self: Element): number
	local parent = self.parent
	if parent == nil then
		return -1
	end
	return parent.children:indexOf(self, true)
end

-- Sets the z-index of this actor. The z-index is the index into the parent's children, where a lower index is below a
-- higher index. Setting a z-index higher than the number of children will move the child to the front. Setting a z-index
-- less than zero is invalid.
function Element.setZIndex(self: Element, index: number)
	if index < 0 then
		error("IllegalArgumentException: ZIndex cannot be < 0.", 2)
	end
	local parent = self.parent
	if parent == nil then
		return
	end
	local children = parent.children
	if children.size == 1 then
		return
	end
	index = math.min(index, children.size - 1)
	if children:get(index) == self then
		return
	end
	if not children:remove(self, true) then
		return
	end
	children:insert(index, self)
end

-- clipBegin(): clips this actor's bounds.
--
-- clipBegin(x, y, width, height): clips the specified screen aligned rectangle, specified relative to the transform matrix
-- of the stage's Batch. The transform matrix and the stage's camera must not have rotational components. Calling this
-- method must be followed by a call to clipEnd() if true is returned.
-- @return false if the clipping area is zero and no drawing should occur.
-- @see ScissorStack
function Element.clipBegin(self: Element, x: number?, y: number?, width: number?, height: number?): boolean
	if x == nil then
		return self:clipBegin(self.x, self.y, self.width, self.height)
	end
	if width :: number <= 0 or height :: number <= 0 then
		return false
	end
	local tableBounds: any = Rect.tmp
	tableBounds.x = f32(x)
	tableBounds.y = f32(y :: number)
	tableBounds.width = f32(width :: number)
	tableBounds.height = f32(height :: number)
	local stage = self.stage
	local scissorBounds = Pools.obtain(Rect, Rect.new)
	stage:calculateScissors(tableBounds, scissorBounds)
	if ScissorStack.push(scissorBounds) then
		return true
	end
	Pools.free(scissorBounds)
	return false
end

-- Ends clipping begun by clipBegin(x, y, width, height).
function Element.clipEnd(_self: Element)
	Pools.free(ScissorStack.pop())
end

-- Transforms the specified point in screen coordinates to the actor's local coordinate system.
function Element.screenToLocalCoordinates(self: Element, screenCoords: any): any
	local stage = self.stage
	if stage == nil then
		return screenCoords
	end
	return self:stageToLocalCoordinates(stage:screenToStageCoordinates(screenCoords))
end

-- Transforms the specified point in the stage's coordinates to the actor's local coordinate system.
function Element.stageToLocalCoordinates(self: Element, stageCoords: any): any
	if self.parent ~= nil then
		self.parent:stageToLocalCoordinates(stageCoords)
	end
	self:parentToLocalCoordinates(stageCoords)
	return stageCoords
end

-- Transforms the specified point in the actor's coordinates to be in the stage's coordinates.
function Element.localToStageCoordinates(self: Element, localCoords: any): any
	return self:localToAscendantCoordinates(nil, localCoords)
end

-- Transforms the specified point in the actor's coordinates to be in the parent's coordinates.
function Element.localToParentCoordinates(self: Element, localCoords: any): any
	local rotation = -self.rotation
	local scaleX = self.scaleX
	local scaleY = self.scaleY
	local x = f32(self.x + self.translation.x)
	local y = f32(self.y + self.translation.y)
	local originX = self.originX
	local originY = self.originY
	if rotation == 0 then
		if scaleX == 1 and scaleY == 1 then
			localCoords.x = f32(localCoords.x + x)
			localCoords.y = f32(localCoords.y + y)
		else
			localCoords.x = f32(f32(f32(f32(localCoords.x - originX) * scaleX) + originX) + x)
			localCoords.y = f32(f32(f32(f32(localCoords.y - originY) * scaleY) + originY) + y)
		end
	else
		local radians = f32(rotation * Mathf.degreesToRadians)
		local cos = f32(math.cos(radians))
		local sin = f32(math.sin(radians))
		local tox = f32(f32(localCoords.x - originX) * scaleX)
		local toy = f32(f32(localCoords.y - originY) * scaleY)
		localCoords.x = f32(f32(f32(f32(tox * cos) + f32(toy * sin)) + originX) + x)
		localCoords.y = f32(f32(f32(f32(tox * -sin) + f32(toy * cos)) + originY) + y)
	end
	return localCoords
end

-- Converts coordinates for this actor to those of a parent actor. The ascendant does not need to be a direct parent.
function Element.localToAscendantCoordinates(self: Element, ascendant: Element?, localCoords: any): any
	local actor = self
	while actor ~= nil do
		actor:localToParentCoordinates(localCoords)
		actor = actor.parent
		if actor == ascendant then
			break
		end
	end
	return localCoords
end

-- Converts the coordinates given in the parent's coordinate system to this actor's coordinate system.
function Element.parentToLocalCoordinates(self: Element, parentCoords: any): any
	local rotation = self.rotation
	local scaleX = self.scaleX
	local scaleY = self.scaleY
	local childX = f32(self.x + self.translation.x)
	local childY = f32(self.y + self.translation.y)
	local originX = self.originX
	local originY = self.originY
	if rotation == 0 then
		if scaleX == 1 and scaleY == 1 then
			parentCoords.x = f32(parentCoords.x - childX)
			parentCoords.y = f32(parentCoords.y - childY)
		else
			parentCoords.x = f32(f32(f32(f32(parentCoords.x - childX) - originX) / scaleX) + originX)
			parentCoords.y = f32(f32(f32(f32(parentCoords.y - childY) - originY) / scaleY) + originY)
		end
	else
		local radians = f32(rotation * Mathf.degreesToRadians)
		local cos = f32(math.cos(radians))
		local sin = f32(math.sin(radians))
		local tox = f32(f32(parentCoords.x - childX) - originX)
		local toy = f32(f32(parentCoords.y - childY) - originY)
		parentCoords.x = f32(f32(f32(f32(tox * cos) + f32(toy * sin)) / scaleX) + originX)
		parentCoords.y = f32(f32(f32(f32(tox * -sin) + f32(toy * cos)) / scaleY) + originY)
	end
	return parentCoords
end

function Element.getMinWidth(self: Element): number
	return self:getPrefWidth()
end

function Element.getMinHeight(self: Element): number
	return self:getPrefHeight()
end

function Element.getPrefWidth(_self: Element): number
	return 0
end

function Element.getPrefHeight(_self: Element): number
	return 0
end

function Element.getMaxWidth(_self: Element): number
	return 0
end

function Element.getMaxHeight(_self: Element): number
	return 0
end

function Element.setLayoutEnabled(self: Element, enabled: boolean)
	self.layoutEnabled = enabled
	if enabled then
		self:invalidateHierarchy()
	end
end

-- Ensures the actor has been laid out. Calls layout() if invalidate() has been called since the last time validate() was
-- called, or if the actor otherwise needs to be laid out. This method is usually called in draw() by the actor itself
-- before drawing is performed.
function Element.validate(self: Element)
	if not self.layoutEnabled then
		return
	end

	local parent = self.parent
	if self.fillParent and parent ~= nil then
		self:setSize(parent:getWidth(), parent:getHeight())
	end

	if not self.needsLayoutField then
		return
	end
	self.needsLayoutField = false
	self:layout()
end

-- Returns true if the widget's layout has been invalidated.
function Element.needsLayout(self: Element): boolean
	return self.needsLayoutField
end

-- Invalidates this actor's layout, causing layout() to happen the next time validate() is called. This method should be
-- called when state changes in the actor that requires a layout but does not change the minimum, preferred, maximum, or
-- actual size of the actor (meaning it does not affect the parent actor's layout).
function Element.invalidate(self: Element)
	self.needsLayoutField = true
end

-- Invalidates this actor and its ascendants, calling invalidate() on each. This method should be called when state changes
-- in the actor that affects the minimum, preferred, maximum, or actual size of the actor (meaning it potentially affects
-- the parent actor's layout).
function Element.invalidateHierarchy(self: Element)
	if not self.layoutEnabled then
		return
	end
	self:invalidate()
	local parent = self.parent
	if parent ~= nil then
		parent:invalidateHierarchy()
	end
end

-- Sizes this actor to its preferred width and height, then calls validate().
--
-- Generally this method should not be called in an actor's constructor because it calls layout(), which means a subclass
-- would have layout() called before the subclass' constructor. Instead, in constructors simply set the actor's size to
-- getPrefWidth() and getPrefHeight(). This allows the actor to have a size at construction time for more convenient use
-- with groups that do not layout their children.
function Element.pack(self: Element)
	self:setSize(self:getPrefWidth(), self:getPrefHeight())
	self:validate()
end

-- If true, this actor will be sized to the parent in validate(). If the parent is the stage, the actor will be sized to the
-- stage. This method is for convenience only when the widget's parent does not set the size of its children (such as the
-- stage).
function Element.setFillParent(self: Element, fillParent: boolean)
	self.fillParent = fillParent
end

-- Computes and caches any information needed for drawing and, if this actor has children, positions and sizes each child,
-- calls invalidate() on any each child whose width or height has changed, and calls validate() on each child. This method
-- should almost never be called directly, instead validate() should be used.
function Element.layout(_self: Element) end

function Element.keepInStage(self: Element)
	if self.stage == nil then
		return
	end
	local stage = self.stage
	local position = stage:getCamera().position
	local halfWidth = f32(stage:getWidth() / 2)
	local halfHeight = f32(stage:getHeight() / 2)
	if f32(self:getX(Align.right) - position.x) > halfWidth then
		self:setPosition(f32(position.x + halfWidth), self:getY(Align.right), Align.right)
	end
	if f32(self:getX(Align.left) - position.x) < -halfWidth then
		self:setPosition(f32(position.x - halfWidth), self:getY(Align.left), Align.left)
	end
	if f32(self:getY(Align.top) - position.y) > halfHeight then
		self:setPosition(self:getX(Align.top), f32(position.y + halfHeight), Align.top)
	end
	if f32(self:getY(Align.bottom) - position.y) < -halfHeight then
		self:setPosition(self:getX(Align.bottom), f32(position.y - halfHeight), Align.bottom)
	end
end

function Element.setTranslation(self: Element, x: number, y: number)
	self.translation.x = f32(x)
	self.translation.y = f32(y)
end

-- keyDown(cons): adds a keydown input listener. keyDown(key, run): runs it on that key alone.
function Element.keyDown(self: Element, a: any, run: (() -> ())?)
	local cons = a
	if run ~= nil then
		cons = function(k: KeyCode)
			if k == a then
				run()
			end
		end
	end
	local listener = InputListener.new()
	function listener.keyDown(_: any, _event: any, keycode: KeyCode): boolean
		cons(keycode)
		return true
	end
	self:addListener(listener)
end

-- Fakes a click event on all ClickListeners.
function Element.fireClick(self: Element)
	for _, listener in self:getListeners() do
		if Obj.instanceOf(listener, ClickListener) then
			listener:clicked(InputEvent.new(), -1, -1)
		end
	end
end

local function isDisabled(elem: any): boolean
	return Disableable.instanceOf(elem) and elem:isDisabled()
end

-- Adds a click listener: clicked(run) for the left mouse button, clicked(button, run), and clicked(tweaker, run), where
-- tweaker is given the listener as it is made. run is given the listener too, as upstream's Cons<ClickListener> is.
function Element.clicked(self: Element, a: any, run: ((any) -> ())?): any
	local tweaker: ((any) -> ())?
	local runner = run
	if run == nil then
		-- clicked(run): KeyCode.mouseLeft, which a new listener has.
		runner = a
	elseif type(a) == "function" then
		tweaker = a
	else
		tweaker = function(listener: any)
			listener:setButton(a)
		end
	end

	local click: any = ClickListener.new()
	function click.clicked(listener: any, _event: any, _x: number, _y: number)
		if runner ~= nil and not isDisabled(self) then
			runner(listener)
		end
	end
	self:addListener(click)
	if tweaker ~= nil then
		tweaker(click)
	end
	return click
end

-- Adds a touch listener.
function Element.tapped(self: Element, run: () -> ()): any
	local result = InputListener.new()
	function result.touchDown(_: any, event: any, _x: number, _y: number, _pointer: number, _button: KeyCode): boolean
		run()
		event:stop()
		return true
	end
	self:addListener(result)
	return result
end

-- Adds a hover/mouse enter listener.
function Element.hovered(self: Element, run: () -> ())
	local listener = InputListener.new()
	function listener.enter(_: any, _event: any, _x: number, _y: number, _pointer: number, _fromActor: any)
		run()
	end
	self:addListener(listener)
end

-- Adds a hover/mouse exit listener.
function Element.exited(self: Element, run: () -> ())
	local listener = InputListener.new()
	function listener.exit(_: any, _event: any, _x: number, _y: number, _pointer: number, _toActor: any)
		run()
	end
	self:addListener(listener)
end

-- Adds a mouse up listener.
function Element.released(self: Element, run: () -> ())
	local listener = InputListener.new()
	function listener.touchDown(
		_: any,
		_event: any,
		_x: number,
		_y: number,
		_pointer: number,
		_button: KeyCode
	): boolean
		return true
	end
	function listener.touchUp(_: any, _event: any, _x: number, _y: number, _pointer: number, _button: KeyCode)
		run()
	end
	self:addListener(listener)
end

-- Fires a change event on all listeners.
function Element.change(self: Element)
	self:fire(ChangeListener.ChangeEvent.new())
end

-- Adds a click listener.
function Element.changed(self: Element, run: () -> ())
	self:addListener(ChangeListener.new(function(_: any, _event: any, _actor: any)
		if not isDisabled(self) then
			run()
		end
	end))
end

function Element.update(self: Element, run: (() -> ())?): Element
	self.updateField = run
	return self
end

function Element.visible(self: Element, vis: (() -> boolean)?): Element
	self.visibility = vis
	return self
end

function Element.touchable(self: Element, touch: (() -> Touchable)?)
	self.touchablility = touch
end

function Element.toString(self: Element): string
	return self.name or self.className
end

return Element
