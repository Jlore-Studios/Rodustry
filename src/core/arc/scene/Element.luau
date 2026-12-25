--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/Element.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a field with a method's name has the suffix Field, and the scene is told of actions.

-- A node of the scene graph: a position, a size, a rotation and a scale, listeners for its events and actions that change
-- it over time. It draws nothing itself: a subclass's draw() does.
--
-- The scene is a model like the rest of the core. It lays itself out, answers input and runs without a screen. A host
-- draws it into Core.batch, or reads the tree and shows it its own way.
--
-- A subclass's metatable is its parent class, and its new() calls the parent's construct(self). It copies __newindex too:
--
--   local Button = setmetatable({}, Table)
--   Button.__index = Button
--   Button.__newindex = Element.__newindex
--
-- Java's anonymous subclass is an instance with methods of its own: function element.draw(self) ... end.
--
-- The translation:
-- - A field with a method's name has the suffix Field: visibleField, touchableField, updateField, actionsField and
--   needsLayoutField. Writing element.visible = false would hide the method and change nothing, so it's an error:
--   __newindex refuses a key that names a method, unless its value is a function.
-- - isDescendantOf(Boolf) is isDescendantOfBoolf, and clicked(tweaker, Cons) is clickedCons. clicked(r), clicked(button,
--   r) and clicked(tweaker, r) are one, as are the overloads that differ in how many arguments they take. actions(...)
--   takes an array.
-- - toString() of an unnamed element gives its class's name. Of a class upstream doesn't have, that is the class it
--   extends, where Java writes an anonymous one's own (Scene$2).
local Align = require("../util/Align")
local ChangeListener = require("./event/ChangeListener")
local Class = require("../../java/Class")
local ClickListener = require("./event/ClickListener")
local Color = require("../graphics/Color")
local Core = require("../Core")
local DelayedRemovalSeq = require("../struct/DelayedRemovalSeq")
local Disableable = require("./utils/Disableable")
local InputEvent = require("./event/InputEvent")
local InputListener = require("./event/InputListener")
local KeyCode = require("../input/KeyCode")
local Mathf = require("../math/Mathf")
local Obj = require("../../java/Obj")
local Pools = require("../util/pooling/Pools")
local Rect = require("../math/geom/Rect")
local ScissorStack = require("../graphics/g2d/ScissorStack")
local Seq = require("../struct/Seq")
local Touchable = require("./event/Touchable")
local Vec2 = require("../math/geom/Vec2")

local band = bit32.band

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local LEFT, RIGHT, TOP, BOTTOM = Align.left, Align.right, Align.top, Align.bottom

local Element: any = {}
Element.__index = Element

export type Element = any

function Element.__newindex(self: any, key: any, value: any)
	if type(value) ~= "function" and type(self[key]) == "function" then
		error(`Element: {key} is a method. Its field is {key}Field.`, 2)
	end
	rawset(self, key, value)
end

local function raise(message: string): never
	error(`IllegalArgumentException: {message}`, 0)
end

-- A constructor's own fields are none of the methods, and there are some 70 of them in a table: so while they are set, there is no
-- __newindex to ask. The same in Table.
function Element.construct(self: any)
	local class = getmetatable(self)
	setmetatable(self, nil)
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
	setmetatable(self, class)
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

-- Updates the actor based on time. Typically this is called each frame by Scene:act().
--
-- The default implementation calls Action:act() on each action and removes actions that are complete.
-- delta: time in seconds since the last frame.
function Element.act(self: Element, delta: number)
	local actions = self.actionsField
	if actions.size > 0 then
		if self.stage ~= nil then
			self.stage.acted = true
			if self.stage:getActionsRequestRendering() then
				Core.graphics:requestRendering()
			end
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

function Element.fire(self: Element, event: any): boolean
	event.targetActor = self

	-- Collect ancestors so event propagation is unaffected by hierarchy changes.
	local ancestors: { Element } = {}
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

function Element.notify(self: Element, event: any, capture: boolean): boolean
	if event.targetActor == nil then
		raise("The event target cannot be null.")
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
			if Obj.instanceOf(event, InputEvent) and event.type == InputEvent.InputEventType.touchDown then
				self:getScene():addTouchFocus(listener, self, event.targetActor, event.pointer, event.keyCode)
			end
		end
	end
	listeners:end_()

	return event.cancelled
end

-- Returns the deepest actor that contains the specified point and is touchable and visible, or nil if no actor was hit.
-- The point is specified in the actor's local coordinate system (0,0 is the bottom left of the actor and width,height is
-- the upper right).
--
-- This method is used to delegate touchDown, mouse, and enter/exit events. If this method returns nil, those events will
-- not occur on this Actor.
--
-- The default implementation returns this actor if the point is within this actor's bounds.
-- touchable: if true, the hit detection will respect the touchability.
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
function Element.remove(self: Element): boolean
	return self.parent ~= nil and self.parent:removeChild(self, true)
end

-- Adds a listener which listens for drag (touch down and move) events. Results are returned in positive deltas.
function Element.dragged(self: Element, cons: (number, number) -> ())
	local listener = InputListener.new()
	local lastX, lastY = 0, 0

	function listener.touchDragged(_self: any, _event: any, mx: number, my: number, pointer: number)
		if Core.app:isMobile() and pointer ~= 0 then
			return
		end

		cons(f32(mx - lastX), f32(my - lastY))
		lastX = mx
		lastY = my
	end

	function listener.touchDown(_self: any, _event: any, x: number, y: number, pointer: number, _button: any): boolean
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
	function listener.scrolled(
		_self: any,
		_event: any,
		_x: number,
		_y: number,
		_amountX: number,
		amountY: number
	): boolean
		cons(amountY)
		return true
	end
	self:addListener(listener)
end

-- Add a listener to receive events that hit this actor. See fire().
function Element.addListener(self: Element, listener: any): boolean
	if listener == nil then
		raise("listener cannot be null.")
	end
	if not self.listeners:contains(listener, true) then
		self.listeners:add(listener)
		return true
	end
	return false
end

function Element.removeListener(self: Element, listener: any): boolean
	if listener == nil then
		raise("listener cannot be null.")
	end
	return self.listeners:remove(listener, true)
end

function Element.getListeners(self: Element): any
	return self.listeners
end

-- Adds a listener that is only notified during the capture phase.
function Element.addCaptureListener(self: Element, listener: any): boolean
	if listener == nil then
		raise("listener cannot be null.")
	end
	if not self.captureListeners:contains(listener, true) then
		self.captureListeners:add(listener)
	end
	return true
end

function Element.removeCaptureListener(self: Element, listener: any): boolean
	if listener == nil then
		raise("listener cannot be null.")
	end
	return self.captureListeners:remove(listener, true)
end

function Element.getCaptureListeners(self: Element): any
	return self.captureListeners
end

function Element.addAction(self: Element, action: any)
	action:setActor(self)
	self.actionsField:add(action)

	if self.stage ~= nil then
		if self.stage.panes ~= nil then
			self.stage.panes:stir(self)
		end
		if self.stage:getActionsRequestRendering() then
			Core.graphics:requestRendering()
		end
	end
end

-- Adds the actions, an array, as one sequence.
function Element.actions(self: Element, actions: { any })
	-- Required here, since the actions' module needs this one's to be there first.
	local Actions = require("./actions/Actions")
	self:addAction(Actions.sequence(table.unpack(actions)))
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

-- Returns the stage that this actor is currently in, or nil if not in a stage.
function Element.getScene(self: Element): any
	return self.stage
end

-- Called by the framework when this actor or any parent is added to a group that is in the stage.
-- stage may be nil if the actor or any parent is no longer in a stage.
function Element.setScene(self: Element, stage: any)
	self.stage = stage
end

function Element.isDescendantOfBoolf(self: Element, actor: (Element) -> boolean): boolean
	local parent: Element? = self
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
		raise("actor cannot be null.")
	end
	local parent: Element? = self
	while parent ~= nil do
		if parent == actor then
			return true
		end
		parent = parent.parent
	end
	return false
end

-- Returns true if this actor is the same as or is the ascendant of the specified actor.
function Element.isAscendantOf(self: Element, actor: Element): boolean
	if actor == nil then
		raise("actor cannot be null.")
	end
	local at: Element? = actor
	while at ~= nil do
		if at == self then
			return true
		end
		at = at.parent
	end
	return false
end

-- Returns true if the actor's parent is not nil.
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
	if band(alignment, RIGHT) ~= 0 then
		x = f32(x + self.width)
	elseif band(alignment, LEFT) == 0 then
		x = f32(x + self.width / 2)
	end
	return x
end

-- Returns the Y position of the specified alignment.
function Element.getY(self: Element, alignment: number): number
	local y = self.y
	if band(alignment, TOP) ~= 0 then
		y = f32(y + self.height)
	elseif band(alignment, BOTTOM) == 0 then
		y = f32(y + self.height / 2)
	end
	return y
end

-- Sets the position of the actor's bottom left corner, or, with an alignment, of what it names. Note this may set the
-- position to non-integer coordinates.
function Element.setPosition(self: Element, x: number, y: number, alignment: number?)
	if alignment ~= nil then
		if band(alignment, RIGHT) ~= 0 then
			x = f32(x - self.width)
		elseif band(alignment, LEFT) == 0 then
			x = f32(x - self.width / 2)
		end

		if band(alignment, TOP) ~= 0 then
			y = f32(y - self.height)
		elseif band(alignment, BOTTOM) == 0 then
			y = f32(y - self.height / 2)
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
		self.x = f32(self.x + x)
		self.y = f32(self.y + y)
	end
end

function Element.getWidth(self: Element): number
	return self.width
end

function Element.setWidth(self: Element, width: number)
	if self.width ~= width then
		self.width = width
		self:sizeChanged()
	end
end

function Element.getHeight(self: Element): number
	return self.height
end

function Element.setHeight(self: Element, height: number)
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

-- Sets the width and height, which is the width if left out.
function Element.setSize(self: Element, width: number, height: number?)
	if height == nil then
		self:setSize(width, width)
		return
	end
	if self.width ~= width or self.height ~= height then
		self.width = width
		self.height = height
		self:sizeChanged()
	end
end

-- Adds the specified size to the current size. The height is the width if left out.
function Element.sizeBy(self: Element, width: number, height: number?)
	local by = if height == nil then width else height
	if width ~= 0 or by ~= 0 then
		self.width = f32(self.width + width)
		self.height = f32(self.height + by)
		self:sizeChanged()
	end
end

-- Set bounds the x, y, width, and height.
function Element.setBounds(self: Element, x: number, y: number, width: number, height: number)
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
		self.originX = a
		self.originY = originY
		return
	end

	if band(a, LEFT) ~= 0 then
		self.originX = 0
	elseif band(a, RIGHT) ~= 0 then
		self.originX = self.width
	else
		self.originX = f32(self.width / 2)
	end

	if band(a, BOTTOM) ~= 0 then
		self.originY = 0
	elseif band(a, TOP) ~= 0 then
		self.originY = self.height
	else
		self.originY = f32(self.height / 2)
	end
end

-- Sets the scale X and scale Y, which is X's if left out.
function Element.setScale(self: Element, scaleX: number, scaleY: number?)
	self.scaleX = f32(scaleX)
	self.scaleY = f32(if scaleY == nil then scaleX else scaleY)
end

-- Adds the specified scale to the current scale. Y's is X's if left out.
function Element.scaleBy(self: Element, scaleX: number, scaleY: number?)
	self.scaleX = f32(self.scaleX + scaleX)
	self.scaleY = f32(self.scaleY + (if scaleY == nil then scaleX else scaleY))
end

function Element.getRotation(self: Element): number
	return self.rotation
end

function Element.setRotation(self: Element, degrees: number)
	if self.rotation ~= degrees then
		self.rotation = degrees
		self:rotationChanged()
	end
end

function Element.setRotationOrigin(self: Element, degrees: number, align: number)
	self:setOrigin(align)
	if self.rotation ~= degrees then
		self.rotation = degrees
		self:rotationChanged()
	end
end

-- Adds the specified rotation to the current rotation.
function Element.rotateBy(self: Element, amountInDegrees: number)
	if amountInDegrees ~= 0 then
		self.rotation = f32(self.rotation + amountInDegrees)
		self:rotationChanged()
	end
end

-- setColor(color), and setColor(r, g, b, a).
function Element.setColor(self: Element, r: any, g: number?, b: number?, a: number?)
	if g == nil then
		self.color:set(r)
	else
		self.color:set(r, g, b, a)
	end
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
		raise("ZIndex cannot be < 0.")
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

local function newRect(): any
	return Rect.new()
end

-- Clips the specified screen aligned rectangle, specified relative to the transform matrix of the stage's Batch, or, with
-- none given, this actor's bounds. The transform matrix and the stage's camera must not have rotational components.
-- Calling this method must be followed by a call to clipEnd() if true is returned.
-- Returns false if the clipping area is zero and no drawing should occur.
function Element.clipBegin(self: Element, x: number?, y: number?, width: number?, height: number?): boolean
	if x == nil then
		return self:clipBegin(self.x, self.y, self.width, self.height)
	end
	if width :: number <= 0 or height :: number <= 0 then
		return false
	end
	local tableBounds: any = Rect.tmp
	tableBounds.x = x
	tableBounds.y = y
	tableBounds.width = width
	tableBounds.height = height
	local scissorBounds = Pools.obtain(Rect, newRect)
	self.stage:calculateScissors(tableBounds, scissorBounds)
	if ScissorStack.push(scissorBounds) then
		return true
	end
	Pools.free(scissorBounds)
	return false
end

-- Ends clipping begun by clipBegin().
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
	local scaleX, scaleY = self.scaleX, self.scaleY
	local x = f32(self.x + self.translation.x)
	local y = f32(self.y + self.translation.y)

	if rotation == 0 then
		if scaleX == 1 and scaleY == 1 then
			localCoords.x = f32(localCoords.x + x)
			localCoords.y = f32(localCoords.y + y)
		else
			local originX, originY = self.originX, self.originY
			localCoords.x = f32(f32(f32(f32(localCoords.x - originX) * scaleX) + originX) + x)
			localCoords.y = f32(f32(f32(f32(localCoords.y - originY) * scaleY) + originY) + y)
		end
	else
		local radians = f32(rotation * Mathf.degreesToRadians)
		local cos, sin = f32(math.cos(radians)), f32(math.sin(radians))
		local originX, originY = self.originX, self.originY
		local tox = f32(f32(localCoords.x - originX) * scaleX)
		local toy = f32(f32(localCoords.y - originY) * scaleY)
		localCoords.x = f32(f32(f32(f32(tox * cos) + f32(toy * sin)) + originX) + x)
		localCoords.y = f32(f32(f32(f32(tox * -sin) + f32(toy * cos)) + originY) + y)
	end
	return localCoords
end

-- Converts coordinates for this actor to those of a parent actor. The ascendant does not need to be a direct parent. Nil
-- is above the root.
function Element.localToAscendantCoordinates(self: Element, ascendant: Element?, localCoords: any): any
	local actor: Element? = self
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
	local scaleX, scaleY = self.scaleX, self.scaleY
	local childX = f32(self.x + self.translation.x)
	local childY = f32(self.y + self.translation.y)

	if rotation == 0 then
		if scaleX == 1 and scaleY == 1 then
			parentCoords.x = f32(parentCoords.x - childX)
			parentCoords.y = f32(parentCoords.y - childY)
		else
			local originX, originY = self.originX, self.originY
			parentCoords.x = f32(f32(f32(f32(parentCoords.x - childX) - originX) / scaleX) + originX)
			parentCoords.y = f32(f32(f32(f32(parentCoords.y - childY) - originY) / scaleY) + originY)
		end
	else
		local radians = f32(rotation * Mathf.degreesToRadians)
		local cos, sin = f32(math.cos(radians)), f32(math.sin(radians))
		local originX, originY = self.originX, self.originY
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

-- If true, this actor will be sized to the parent in validate(). If the parent is the stage, the actor will be sized to
-- the stage. This method is for convenience only when the widget's parent does not set the size of its children (such as
-- the stage).
function Element.setFillParent(self: Element, fillParent: boolean)
	self.fillParent = fillParent
end

-- Computes and caches any information needed for drawing and, if this actor has children, positions and sizes each child,
-- calls invalidate() on any each child whose width or height has changed, and calls validate() on each child. This method
-- should almost never be called directly, instead validate() should be used.
function Element.layout(_self: Element) end

function Element.keepInStage(self: Element)
	local stage = self.stage
	if stage == nil then
		return
	end
	local position = stage:getCamera().position
	local halfWidth = f32(stage:getWidth() / 2)
	local halfHeight = f32(stage:getHeight() / 2)
	if f32(self:getX(RIGHT) - position.x) > halfWidth then
		self:setPosition(f32(position.x + halfWidth), self:getY(RIGHT), RIGHT)
	end
	if f32(self:getX(LEFT) - position.x) < -halfWidth then
		self:setPosition(f32(position.x - halfWidth), self:getY(LEFT), LEFT)
	end
	if f32(self:getY(TOP) - position.y) > halfHeight then
		self:setPosition(self:getX(TOP), f32(position.y + halfHeight), TOP)
	end
	if f32(self:getY(BOTTOM) - position.y) < -halfHeight then
		self:setPosition(self:getX(BOTTOM), f32(position.y - halfHeight), BOTTOM)
	end
end

function Element.setTranslation(self: Element, x: number, y: number)
	self.translation.x = x
	self.translation.y = y
end

-- keyDown(cons): adds a keydown input listener. keyDown(key, l): one for that key.
function Element.keyDown(self: Element, a: any, l: (() -> ())?)
	if l ~= nil then
		self:keyDown(function(k: any)
			if k == a then
				l()
			end
		end)
		return
	end

	local listener = InputListener.new()
	function listener.keyDown(_self: any, _event: any, keycode: any): boolean
		a(keycode)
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

-- clicked(r), clicked(button, r) and clicked(tweaker, r): adds a click listener, which is returned.
function Element.clicked(self: Element, a: any, r: (() -> ())?): any
	if r == nil then
		return self:clicked(KeyCode.mouseLeft, a)
	elseif type(a) ~= "function" then
		return self:clicked(function(l: any)
			l:setButton(a)
		end, r)
	end
	return self:clickedCons(a, function()
		r()
	end)
end

-- Adds a click listener, whose click the runner, unless it's nil, is given.
function Element.clickedCons(self: Element, tweaker: (any) -> (), runner: ((any) -> ())?): any
	local click = ClickListener.new()
	local elem = self
	function click.clicked(listener: any, _event: any, _x: number, _y: number)
		if runner ~= nil and not (Disableable.instanceOf(elem) and elem:isDisabled()) then
			runner(listener)
		end
	end
	self:addListener(click)
	tweaker(click)
	return click
end

-- Adds a touch listener.
function Element.tapped(self: Element, r: () -> ()): any
	local result = InputListener.new()
	function result.touchDown(_self: any, event: any, _x: number, _y: number, _pointer: number, _button: any): boolean
		r()
		event:stop()
		return true
	end
	self:addListener(result)
	return result
end

-- Adds a hover/mouse enter listener.
function Element.hovered(self: Element, r: () -> ())
	local listener = InputListener.new()
	function listener.enter()
		r()
	end
	self:addListener(listener)
end

-- Adds a hover/mouse exit listener.
function Element.exited(self: Element, r: () -> ())
	local listener = InputListener.new()
	function listener.exit()
		r()
	end
	self:addListener(listener)
end

-- Adds a mouse up listener.
function Element.released(self: Element, r: () -> ())
	local listener = InputListener.new()
	function listener.touchDown(): boolean
		return true
	end
	function listener.touchUp()
		r()
	end
	self:addListener(listener)
end

-- Fires a change event on all listeners.
function Element.change(self: Element)
	self:fire(ChangeListener.ChangeEvent.new())
end

-- Adds a change listener.
function Element.changed(self: Element, r: () -> ())
	local elem = self
	self:addListener(ChangeListener.new(function()
		if not (Disableable.instanceOf(elem) and elem:isDisabled()) then
			r()
		end
	end))
end

function Element.update(self: Element, r: (() -> ())?): Element
	self.updateField = r
	return self
end

function Element.visible(self: Element, vis: (() -> boolean)?): Element
	self.visibility = vis
	return self
end

function Element.touchable(self: Element, touch: (() -> any)?)
	self.touchablility = touch
end

-- The name, or the class's.
function Element.toString(self: Element): string
	local name = self.name
	if name == nil then
		local class = Class.of(self)
		name = if class ~= nil then string.match(class:getName(), "[^.]*$") else "Element"
	end
	return name
end

return table.freeze(Element) :: any
