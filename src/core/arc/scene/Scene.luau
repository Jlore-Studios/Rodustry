--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/Scene.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: two overloads are renamed, and what is in it may be acted and drawn by panes.

-- The root of a scene graph: it passes input to its elements, keeps the keyboard, scroll and touch focus, and acts and
-- draws them. Upstream's comments call it the stage.
--
-- The translation: find(Boolf) is findBoolf, and registerStyles(Class) and registerStyles(Object) are one. A style is
-- kept by its class table: scene:getStyle(Label.LabelStyle).
--
-- A host may set `panes` (src/view/Panes): then those act and draw what is in the root, each when it is due. And `wholeWords`: a word that is too
-- wide for its button is shown smaller then, and not broken (ui/TextButton).
local Class = require("../../java/Class")
local Core = require("../Core")
local Draw = require("../graphics/g2d/Draw")
local FocusListener = require("./event/FocusListener")
local Group = require("./Group")
local InputEvent = require("./event/InputEvent")
local InputProcessor = require("../input/InputProcessor")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectMap = require("../struct/ObjectMap")
local Pool = require("../util/pooling/Pool")
local Pools = require("../util/pooling/Pools")
local ScreenViewport = require("../util/viewport/ScreenViewport")
local SnapshotSeq = require("../struct/SnapshotSeq")
local Touchable = require("./event/Touchable")
local Vec2 = require("../math/geom/Vec2")

local f32 = Num.f32

local Type = InputEvent.InputEventType
local FocusEvent = FocusListener.FocusEvent

-- How many pointers a scene follows.
local POINTERS = 20

-- Java's arrays end there.
local function checkPointer(pointer: number)
	if pointer < 0 or pointer >= POINTERS then
		error(`ArrayIndexOutOfBoundsException: Index {pointer} out of bounds for length {POINTERS}`, 0)
	end
end
-- Integer.MIN_VALUE: where a cancelled touch goes up.
local NOWHERE = -2147483648

-- Internal class for managing touch focus.
-- @author Nathan Sweet
local TouchFocus: any = {}
TouchFocus.__index = TouchFocus
TouchFocus[Pool.Poolable] = true

function TouchFocus.new(): any
	return setmetatable({ listener = nil, listenerActor = nil, target = nil, pointer = 0, button = nil }, TouchFocus)
end

function TouchFocus.reset(self: any)
	self.listenerActor = nil
	self.listener = nil
	self.target = nil
end

local Scene: any = setmetatable({}, InputProcessor :: any)
Scene.__index = Scene

export type Scene = any

local function obtainEvent(kind: any): any
	local event = Pools.obtain(InputEvent, InputEvent.new)
	event.type = kind
	return event
end

-- new(), with a ScreenViewport, and new(viewport), which the caller updates.
function Scene.new(viewport: any?): Scene
	local self: any = setmetatable({}, Scene)
	-- Margins for fill layouts.
	self.marginLeft = 0
	self.marginRight = 0
	self.marginTop = 0
	self.marginBottom = 0
	self.styleDefaults = ObjectMap.new()
	self.tempCoords = Vec2.new()
	-- By pointer, from 1.
	self.pointerOverActors = {}
	self.pointerTouched = table.create(POINTERS, false)
	self.pointerScreenX = table.create(POINTERS, 0)
	self.pointerScreenY = table.create(POINTERS, 0)
	self.touchFocuses = SnapshotSeq.new(true, 4)
	self.viewport = ScreenViewport.new()
	self.mouseScreenX = 0
	self.mouseScreenY = 0
	self.mouseOverElement = nil
	self.keyboardFocus = nil
	self.scrollFocus = nil
	self.actionsRequestRendering = true
	self.panes = nil
	self.wholeWords = false
	-- Whether an element with an action was acted.
	self.acted = false

	local root = Group.new()
	function root.getHeight(_root: any): number
		return f32(f32(self:getHeight() - self.marginTop) - self.marginBottom)
	end
	function root.getWidth(_root: any): number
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

-- The default style of this class table.
function Scene.getStyle(self: Scene, class: any): any
	return self.styleDefaults:getThrow(class, function(): string
		local known = Class.ofModule(class)
		local name = if known ~= nil then known:getSimpleName() else "?"
		return `IllegalArgumentException: No default style for type: {name}`
	end)
end

function Scene.hasStyle(self: Scene, class: any): boolean
	return self.styleDefaults:containsKey(class)
end

function Scene.addStyle(self: Scene, class: any, style: any)
	self.styleDefaults:put(class, style)
end

-- Adds the styles in the fields whose names start with "default", of a class table's statics or of an object. Java goes
-- by a field's declared type; Luau by its value's class, so two of one class are an error.
function Scene.registerStyles(self: Scene, holder: any)
	local names: { string } = {}
	for name, value in holder do
		if type(name) == "string" and string.sub(name, 1, 7) == "default" and type(value) == "table" then
			table.insert(names, name)
		end
	end
	table.sort(names)
	local seen: { [any]: string } = {}
	for _, name in names do
		local class = getmetatable(holder[name])
		if seen[class] ~= nil then
			error(`Scene: {seen[class]} and {name} are default styles of the same class`, 2)
		end
		seen[class] = name
		self:addStyle(class, holder[name])
	end
end

function Scene.getHoverElement(self: Scene): any
	return self.mouseOverElement
end

-- A widget's module. It's required where it's used, since it needs this one to be there first.
local function widget(name: string): any
	return (require :: any)(`./ui/{name}`)
end

-- Whether a text field has the keyboard.
function Scene.hasField(self: Scene): boolean
	return Obj.instanceOf(self:getKeyboardFocus(), widget("TextField"))
end

-- hasMouse(): whether the mouse is over an element. hasMouse(x, y): whether that position is.
function Scene.hasMouse(self: Scene, mousex: number?, mousey: number?): boolean
	if mousex == nil then
		return self:getHoverElement() ~= nil
	end
	return self:hit(mousex, mousey, true) ~= nil
end

-- Whether a dialog has the scroll focus, or a dialog, or something in one, the keyboard's.
function Scene.hasDialog(self: Scene): boolean
	local Dialog = widget("Dialog")
	local focus = self:getKeyboardFocus()
	return Obj.instanceOf(self:getScrollFocus(), Dialog)
		or (
			focus ~= nil
			and focus:isDescendantOfBoolf(function(e: any): boolean
				return Obj.instanceOf(e, Dialog)
			end)
		)
end

function Scene.hasKeyboard(self: Scene): boolean
	return self:getKeyboardFocus() ~= nil
end

function Scene.hasScroll(self: Scene): boolean
	return self:getScrollFocus() ~= nil
end

-- The dialog with the focus, or nil.
function Scene.getDialog(self: Scene): any
	local Dialog = widget("Dialog")
	if Obj.instanceOf(self:getKeyboardFocus(), Dialog) then
		return self:getKeyboardFocus()
	elseif Obj.instanceOf(self:getScrollFocus(), Dialog) then
		return self:getScrollFocus()
	end
	return nil
end

function Scene.draw(self: Scene)
	local camera = self.viewport:getCamera()
	camera:update()

	if not self.root.visibleField then
		return
	end

	if self.panes ~= nil then
		self.panes:draw(self.root, camera)
		return
	end

	Draw.proj(camera)

	self.root:draw()
	Draw.flush()
end

-- Calls act() on each actor in the stage. Typically called each frame. This method also fires enter and exit events.
-- delta: time in seconds since the last frame, or Graphics:getDeltaTime() if left out.
function Scene.act(self: Scene, delta: number?)
	if delta == nil then
		self:act(Core.graphics:getDeltaTime())
		return
	end
	local root = self.root
	root.y = self.marginBottom
	root.x = self.marginLeft
	root.height = f32(f32(self:getHeight() - self.marginBottom) - self.marginTop)
	root.width = f32(f32(self:getWidth() - self.marginLeft) - self.marginRight)

	-- Update over actors. Done in act() because actors may change position, which can fire enter/exit without an input
	-- event.
	local pointerOverActors = self.pointerOverActors
	for i = 1, POINTERS do
		local overLast = pointerOverActors[i]
		-- Check if pointer is gone.
		if not self.pointerTouched[i] then
			if overLast ~= nil then
				pointerOverActors[i] = nil
				local tempCoords = self.tempCoords
				self:screenToStageCoordinates(tempCoords:set(self.pointerScreenX[i], self.pointerScreenY[i]))
				-- Exit over last.
				local event = obtainEvent(Type.exit)
				event.stageX = tempCoords.x
				event.stageY = tempCoords.y
				event.relatedActor = overLast
				event.pointer = i - 1
				overLast:fire(event)
				Pools.free(event)
			end
			continue
		end
		-- Update over actor for the pointer.
		pointerOverActors[i] = self:fireEnterAndExit(overLast, self.pointerScreenX[i], self.pointerScreenY[i], i - 1)
	end

	-- Update over element for the mouse on the desktop.
	if Core.app:isDesktop() or Core.app:isWeb() then
		self.mouseOverElement = self:fireEnterAndExit(self.mouseOverElement, self.mouseScreenX, self.mouseScreenY, -1)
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

	if self.panes ~= nil then
		self.panes:act(root, delta)
	else
		root:act(delta)
	end
end

function Scene.find(self: Scene, name: string): any
	return self.root:find(name)
end

function Scene.findVisible(self: Scene, name: string): any
	return self.root:findVisible(name)
end

function Scene.findBoolf(self: Scene, pred: (any) -> boolean): any
	return self.root:findBoolf(pred)
end

-- table(), table(cons) and table(style, cons): adds and returns a table. This table will fill the whole scene.
function Scene.table(self: Scene, a: any, cons: ((any) -> ())?): any
	local style: any = a
	if cons == nil then
		style, cons = nil, a
	end
	-- Required here, since Table's module needs the scene's to be there first.
	local filling = (require :: any)("./ui/layout/Table").new(style)
	filling:setFillParent(true)
	self:add(filling)
	if cons ~= nil then
		cons(filling)
	end
	return filling
end

function Scene.fireEnterAndExit(self: Scene, overLast: any, screenX: number, screenY: number, pointer: number): any
	-- Find the actor under the point.
	local tempCoords = self.tempCoords
	self:screenToStageCoordinates(tempCoords:set(screenX, screenY))
	local over = self:hit(tempCoords.x, tempCoords.y, true)
	if over == overLast then
		return overLast
	end

	-- Exit overLast.
	if overLast ~= nil then
		local event = obtainEvent(Type.exit)
		event.stageX = tempCoords.x
		event.stageY = tempCoords.y
		event.pointer = pointer
		event.relatedActor = over
		overLast:fire(event)
		Pools.free(event)
	end
	-- Enter over.
	if over ~= nil then
		local event = obtainEvent(Type.enter)
		event.stageX = tempCoords.x
		event.stageY = tempCoords.y
		event.pointer = pointer
		event.relatedActor = overLast
		over:fire(event)
		Pools.free(event)
	end
	return over
end

-- Applies a touch down event to the stage and returns true if an actor in the scene handled the event.
function Scene.touchDown(self: Scene, screenX: number, screenY: number, pointer: number, button: any): boolean
	if not self:isInsideViewport(screenX, screenY) then
		return false
	end

	checkPointer(pointer)
	self.pointerTouched[pointer + 1] = true
	self.pointerScreenX[pointer + 1] = screenX
	self.pointerScreenY[pointer + 1] = screenY

	local tempCoords = self.tempCoords
	self:screenToStageCoordinates(tempCoords:set(screenX, screenY))

	local event = obtainEvent(Type.touchDown)
	event.stageX = tempCoords.x
	event.stageY = tempCoords.y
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
	checkPointer(pointer)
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

	local event = obtainEvent(Type.touchDragged)
	event.stageX = tempCoords.x
	event.stageY = tempCoords.y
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
function Scene.touchUp(self: Scene, screenX: number, screenY: number, pointer: number, button: any): boolean
	checkPointer(pointer)
	self.pointerTouched[pointer + 1] = false
	self.pointerScreenX[pointer + 1] = screenX
	self.pointerScreenY[pointer + 1] = screenY

	local touchFocuses = self.touchFocuses
	if touchFocuses.size == 0 then
		return false
	end

	local tempCoords = self.tempCoords
	self:screenToStageCoordinates(tempCoords:set(screenX, screenY))

	local event = obtainEvent(Type.touchUp)
	event.stageX = tempCoords.x
	event.stageY = tempCoords.y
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

	local event = obtainEvent(Type.mouseMoved)
	event.stageX = tempCoords.x
	event.stageY = tempCoords.y

	local target = self:hit(tempCoords.x, tempCoords.y, true)
	if target == nil then
		target = self.root
	end

	target:fire(event)
	local handled = event.handled
	Pools.free(event)
	return handled
end

-- Applies a mouse scroll event to the stage and returns true if an actor in the scene handled the event. This event only
-- occurs on the desktop.
function Scene.scrolled(self: Scene, amountX: number, amountY: number): boolean
	local target = if self.scrollFocus == nil then self.root else self.scrollFocus

	local tempCoords = self.tempCoords
	self:screenToStageCoordinates(tempCoords:set(self.mouseScreenX, self.mouseScreenY))

	local event = obtainEvent(Type.scrolled)
	event.scrollAmountX = amountX
	event.scrollAmountY = amountY
	event.stageX = tempCoords.x
	event.stageY = tempCoords.y
	target:fire(event)
	local handled = event.handled
	Pools.free(event)
	return handled
end

-- Fires a key's event at the actor with the keyboard focus, or the root.
local function fireKey(self: Scene, event: any): boolean
	local target = if self.keyboardFocus == nil then self.root else self.keyboardFocus
	target:fire(event)
	local handled = event.handled
	Pools.free(event)
	return handled
end

-- Applies a key down event to the actor that has keyboard focus, if any, and returns true if the event was handled.
function Scene.keyDown(self: Scene, keyCode: any): boolean
	local event = obtainEvent(Type.keyDown)
	event.keyCode = keyCode
	return fireKey(self, event)
end

-- Applies a key up event to the actor that has keyboard focus, if any, and returns true if the event was handled.
function Scene.keyUp(self: Scene, keyCode: any): boolean
	local event = obtainEvent(Type.keyUp)
	event.keyCode = keyCode
	return fireKey(self, event)
end

-- Applies a key typed event to the actor that has keyboard focus, if any, and returns true if the event was handled.
function Scene.keyTyped(self: Scene, character: number): boolean
	local event = obtainEvent(Type.keyTyped)
	event.character = character
	return fireKey(self, event)
end

-- Adds the listener to be notified for all touchDragged and touchUp events for the specified pointer and button.
function Scene.addTouchFocus(self: Scene, listener: any, listenerActor: any, target: any, pointer: number, button: any)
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
	listenerActor: any,
	target: any,
	pointer: number,
	button: any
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

-- Sends a cancelling touchUp to each focus that `cancels` picks, allowing for concurrent modification, and never cancels
-- the same focus twice.
local function cancelFocuses(self: Scene, cancels: (focus: any) -> boolean)
	local event = obtainEvent(Type.touchUp)
	event.stageX = NOWHERE
	event.stageY = NOWHERE

	local touchFocuses = self.touchFocuses
	local items = touchFocuses:begin()
	for i = 1, touchFocuses.size do
		local focus = items[i]
		if not cancels(focus) then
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

-- Cancels touch focus for the specified actor.
--
-- With none given, sends a touchUp event to all listeners that are registered to receive touchDragged and touchUp events
-- and removes their touch focus. This method removes all touch focus listeners, but sends a touchUp event so that the state
-- of the listeners remains consistent (listeners typically expect to receive touchUp eventually). The location of the
-- touchUp is Java's Integer.MIN_VALUE. Listeners can use InputEvent:isTouchFocusCancel() to ignore this event if needed.
function Scene.cancelTouchFocus(self: Scene, actor: any?)
	if actor == nil then
		self:cancelTouchFocusExcept(nil, nil)
		return
	end
	cancelFocuses(self, function(focus: any): boolean
		return focus.listenerActor == actor
	end)
end

-- Cancels touch focus for all listeners except the specified listener.
function Scene.cancelTouchFocusExcept(self: Scene, exceptListener: any, exceptActor: any)
	cancelFocuses(self, function(focus: any): boolean
		return focus.listener ~= exceptListener or focus.listenerActor ~= exceptActor
	end)
end

-- Adds an actor to the root of the stage.
function Scene.add(self: Scene, actor: any)
	self.root:addChild(actor)
end

-- Adds an action to the root of the stage.
function Scene.addAction(self: Scene, action: any)
	self.root:addAction(action)
end

-- Returns the root's child actors.
function Scene.getElements(self: Scene): any
	return self.root.children
end

-- Adds a listener to the root.
function Scene.addListener(self: Scene, listener: any): boolean
	return self.root:addListener(listener)
end

-- Removes a listener from the root.
function Scene.removeListener(self: Scene, listener: any): boolean
	return self.root:removeListener(listener)
end

-- Adds a capture listener to the root.
function Scene.addCaptureListener(self: Scene, listener: any): boolean
	return self.root:addCaptureListener(listener)
end

-- Removes a listener from the root.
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
function Scene.unfocus(self: Scene, actor: any)
	self:cancelTouchFocus(actor)
	if self.scrollFocus ~= nil and self.scrollFocus:isDescendantOf(actor) then
		self:setScrollFocus(nil)
	end
	if self.keyboardFocus ~= nil and self.keyboardFocus:isDescendantOf(actor) then
		self:setKeyboardFocus(nil)
	end
end

-- setKeyboardFocus and setScrollFocus, which differ in the field they set and in their event's type.
local function setFocus(self: Scene, field: string, kind: any, actor: any): boolean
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

-- Sets the actor that will receive key events. It may be nil.
-- Returns true if the unfocus and focus events were not cancelled by a FocusListener.
function Scene.setKeyboardFocus(self: Scene, actor: any): boolean
	return setFocus(self, "keyboardFocus", FocusEvent.Type.keyboard, actor)
end

-- Gets the actor that will receive key events. May be nil.
function Scene.getKeyboardFocus(self: Scene): any
	return self.keyboardFocus
end

-- Sets the actor that will receive scroll events. It may be nil.
-- Returns true if the unfocus and focus events were not cancelled by a FocusListener.
function Scene.setScrollFocus(self: Scene, actor: any): boolean
	return setFocus(self, "scrollFocus", FocusEvent.Type.scroll, actor)
end

-- Gets the actor that will receive scroll events. May be nil.
function Scene.getScrollFocus(self: Scene): any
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

-- Returns the Element at the specified location in stage coordinates. Hit testing is performed in the order the actors
-- were inserted into the stage, last inserted actors being tested first. To get stage coordinates from screen
-- coordinates, use screenToStageCoordinates().
-- touchable: if true, the hit detection will respect the touchability.
-- May be nil if no actor was hit.
function Scene.hit(self: Scene, stageX: number, stageY: number, touchable: boolean): any
	local tempCoords = self.tempCoords
	self.root:parentToLocalCoordinates(tempCoords:set(stageX, stageY))
	return self.root:hit(tempCoords.x, tempCoords.y, touchable)
end

-- Transforms the screen coordinates to stage coordinates.
-- screenCoords: input screen coordinates and output for resulting stage coordinates.
function Scene.screenToStageCoordinates(self: Scene, screenCoords: any): any
	self.viewport:unproject(screenCoords)
	return screenCoords
end

-- Transforms the stage coordinates to screen coordinates.
-- stageCoords: input stage coordinates and output for resulting screen coordinates.
function Scene.stageToScreenCoordinates(self: Scene, stageCoords: any): any
	self.viewport:project(stageCoords)
	stageCoords.y = f32(self.viewport:getScreenHeight() - stageCoords.y)
	return stageCoords
end

-- Transforms the coordinates to screen coordinates. The coordinates can be anywhere in the stage since the transform
-- matrix describes how to convert them.
function Scene.toScreenCoordinates(self: Scene, coords: any, transformMatrix: any): any
	return self.viewport:toScreenCoordinates(coords, transformMatrix)
end

-- Calculates window scissor coordinates from local coordinates using the batch's current transformation matrix.
function Scene.calculateScissors(self: Scene, localRect: any, scissorRect: any)
	local transformMatrix = Draw.trans()
	self.viewport:calculateScissors(transformMatrix, localRect, scissorRect)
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
	screenY = Core.graphics:getHeight() - screenY
	return screenX >= x0 and screenX < x1 and screenY >= y0 and screenY < y1
end

-- Updates the viewport.
function Scene.resize(self: Scene, width: number, height: number)
	self.viewport:update(width, height, true)
end

return table.freeze(Scene) :: any
