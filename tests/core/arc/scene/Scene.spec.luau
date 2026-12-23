--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.scene's Scene, Group and Element with the listeners of arc.scene.event, and arc.util.viewport, against Java's results
-- in data/upstream/vectors/scene.json (tools/extract/VectorsArcScene.java): scripts of calls over a tree of nine elements,
-- each step with what it returned, what the elements' and listeners' methods were told, and every element it changed.
-- The rest is what Java can't show in a repeatable way, the clock's part, and what the port adds.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Action = require("../../../../src/core/arc/scene/Action")
local Align = require("../../../../src/core/arc/util/Align")
local Batch = require("../../../../src/core/arc/graphics/g2d/Batch")
local Camera = require("../../../../src/core/arc/graphics/Camera")
local ChangeListener = require("../../../../src/core/arc/scene/event/ChangeListener")
local Class = require("../../../../src/core/java/Class")
local ClickListener = require("../../../../src/core/arc/scene/event/ClickListener")
local Core = require("../../../../src/core/arc/Core")
local Cullable = require("../../../../src/core/arc/scene/utils/Cullable")
local Disableable = require("../../../../src/core/arc/scene/utils/Disableable")
local DragListener = require("../../../../src/core/arc/scene/event/DragListener")
local DragScrollListener = require("../../../../src/core/arc/scene/event/DragScrollListener")
local Draw = require("../../../../src/core/arc/graphics/g2d/Draw")
local Drawable = require("../../../../src/core/arc/scene/style/Drawable")
local Element = require("../../../../src/core/arc/scene/Element")
local ElementGestureListener = require("../../../../src/core/arc/scene/event/ElementGestureListener")
local ExtendViewport = require("../../../../src/core/arc/util/viewport/ExtendViewport")
local FillViewport = require("../../../../src/core/arc/util/viewport/FillViewport")
local FitViewport = require("../../../../src/core/arc/util/viewport/FitViewport")
local FocusListener = require("../../../../src/core/arc/scene/event/FocusListener")
local Group = require("../../../../src/core/arc/scene/Group")
local HandCursorListener = require("../../../../src/core/arc/scene/event/HandCursorListener")
local IbeamCursorListener = require("../../../../src/core/arc/scene/event/IbeamCursorListener")
local InputEvent = require("../../../../src/core/arc/scene/event/InputEvent")
local InputListener = require("../../../../src/core/arc/scene/event/InputListener")
local Interp = require("../../../../src/core/arc/math/Interp")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local Mat = require("../../../../src/core/arc/math/Mat")
local MockApplication = require("../../../../src/core/arc/mock/MockApplication")
local MockGraphics = require("../../../../src/core/arc/mock/MockGraphics")
local MockInput = require("../../../../src/core/arc/mock/MockInput")
local Application = require("../../../../src/core/arc/Application")
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")
local Pools = require("../../../../src/core/arc/util/pooling/Pools")
local Rect = require("../../../../src/core/arc/math/geom/Rect")
local ResizeListener = require("../../../../src/core/arc/scene/event/ResizeListener")
local Scaling = require("../../../../src/core/arc/util/Scaling")
local ScalingViewport = require("../../../../src/core/arc/util/viewport/ScalingViewport")
local Scene = require("../../../../src/core/arc/scene/Scene")
local SceneResizeEvent = require("../../../../src/core/arc/scene/event/SceneResizeEvent")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Scl = require("../../../../src/core/arc/scene/ui/layout/Scl")
local ScissorStack = require("../../../../src/core/arc/graphics/g2d/ScissorStack")
local ScreenViewport = require("../../../../src/core/arc/util/viewport/ScreenViewport")
local StretchViewport = require("../../../../src/core/arc/util/viewport/StretchViewport")
local Style = require("../../../../src/core/arc/scene/style/Style")
local Time = require("../../../../src/core/arc/util/Time")
local Touchable = require("../../../../src/core/arc/scene/event/Touchable")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local VisibilityEvent = require("../../../../src/core/arc/scene/event/VisibilityEvent")
local VisibilityListener = require("../../../../src/core/arc/scene/event/VisibilityListener")

local vectors = json.decode(fs.readFile("data/upstream/vectors/scene.json"))

local f32 = Num.f32

local scratch = buffer.create(4)
local function float(x: number): number
	buffer.writeu32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end

-- Floats' bits, apart by spaces, as the vectors write them. A number no float has was never rounded.
local function bits(...: number): string
	local out = {}
	for i = 1, select("#", ...) do
		local x = (select(i, ...))
		if x == x and f32(x) ~= x then
			error(`{x} isn't a float`, 2)
		end
		out[i] = string.format("%d", Num.floatToIntBits(x) % 4294967296)
	end
	return table.concat(out, " ")
end

local function at(v: any): string
	return bits(v.x, v.y)
end

local log: { string } = {}
local function tell(...: any)
	local words = {}
	for i = 1, select("#", ...) do
		words[i] = tostring((select(i, ...)))
	end
	table.insert(log, table.concat(words, " "))
end

local App: any = setmetatable({}, MockApplication :: any)
App.__index = App
function App.getType(self: any): any
	return self.type
end

local Screen: any = setmetatable({}, MockGraphics :: any)
Screen.__index = Screen
function Screen.getWidth(self: any): number
	return self.width
end
function Screen.getHeight(self: any): number
	return self.height
end
Screen.getBackBufferWidth = Screen.getWidth
Screen.getBackBufferHeight = Screen.getHeight
function Screen.getDeltaTime(_self: any): number
	return 0.25
end
function Screen.getDensity(self: any): number
	return self.density
end
function Screen.requestRendering(_self: any)
	tell("render")
end
function Screen.setSystemCursor(_self: any, cursor: any)
	tell("cursor", cursor:toString())
end

local Pointer: any = setmetatable({}, MockInput :: any)
Pointer.__index = Pointer
function Pointer.mouseX(self: any): number
	return self.x
end
function Pointer.mouseY(self: any): number
	return self.y
end
function Pointer.isTouched(self: any, pointer: number?): boolean
	return self.touched[pointer or 0] == true
end
function Pointer.getCurrentEventTime(self: any): number
	return self.now
end
function Pointer.keyDown(self: any, _key: any): boolean
	return self.held
end

-- A batch that draws nothing, and keeps each call it's given.
local Blank: any = setmetatable({}, Batch :: any)
Blank.__index = Blank
function Blank.draw(_self: any) end
function Blank.drawVertices(_self: any) end
function Blank.flush(_self: any) end
function Blank.call(self: any, call: any)
	table.insert(self.calls, call)
end

local app: any, screen: any, pointer: any

-- Runs with a screen, a pointer and a batch of the test's, then puts Core's back.
local function hosted(run: () -> ())
	local core = Core :: any
	local names = { "app", "graphics", "input", "scene", "batch" }
	local before = {}
	for _, name in names do
		before[name] = core[name]
	end
	app = setmetatable({ type = Application.ApplicationType.desktop }, App)
	screen = setmetatable({ width = 800, height = 600, density = 1 }, Screen)
	pointer = setmetatable({ now = 1000000000, touched = {}, held = false, x = 0, y = 0 }, Pointer)
	local batch: any = setmetatable({ calls = {} }, Blank)
	Batch.construct(batch)
	screen:restoreCursor()
	core.app, core.graphics, core.input, core.batch = app, screen, pointer, batch
	log = {}
	local ok, e = xpcall(run, function(raised: any): any
		return `{raised}\n{debug.traceback()}`
	end)
	for _, name in names do
		core[name] = before[name]
	end
	if not ok then
		error(e, 0)
	end
end

local function viewport(kind: number, w: number, h: number, maxW: number, maxH: number): any
	if kind == 0 then
		local v = ScreenViewport.new()
		v:setUnitsPerPixel(f32(w / 100))
		return v
	elseif kind == 1 then
		return FitViewport.new(w, h)
	elseif kind == 2 then
		return FillViewport.new(w, h)
	elseif kind == 3 then
		return StretchViewport.new(w, h)
	elseif kind == 4 then
		return ExtendViewport.new(w, h)
	elseif kind == 5 then
		return ExtendViewport.new(w, h, maxW, maxH)
	elseif kind == 6 then
		return ScalingViewport.new(Scaling.bounded, w, h)
	end
	return ScalingViewport.new(Scaling.none, w, h)
end

-- The elements of a script, by number.
local elements: { any } = {}
local root: any

local function name(e: any): string
	if e == nil then
		return "-"
	end
	for i, element in elements do
		if element == e then
			return tostring(i - 1)
		end
	end
	return "?"
end

local function drawn(e: any)
	local t = Draw.trans()
	local own = `{bits(e.x, e.y, e.parentAlpha)} {bits(table.unpack(t.val, 1, 9))}`
	tell("draw", name(e), if e.parent == nil then own else `{own} {bits(e.parent.x, e.parent.y)}`)
end

-- An element that tells what its methods are asked.
local function telling(base: any, prefWidth: number, prefHeight: number): any
	local class: any = setmetatable({}, base)
	class.__index = class
	class.__newindex = base.__newindex
	function class.new(id: number): any
		local self: any = setmetatable({}, class)
		rawset(self, "id", id)
		base.construct(self)
		return self
	end
	function class.draw(self: any)
		drawn(self)
		if base == Group then
			self:validate()
		end
		base.draw(self)
	end
	function class.layout(self: any)
		tell("layout", self.id)
	end
	function class.sizeChanged(self: any)
		-- Java's fields have no id yet while the constructor runs, and nothing there changes a size.
		tell("size", self.id)
		base.sizeChanged(self)
	end
	function class.getPrefWidth(self: any): number
		return f32(self.id * prefWidth)
	end
	function class.getPrefHeight(self: any): number
		return f32(self.id * prefHeight)
	end
	return class
end

local Leaf = telling(Element, 11.5, 7.25)
function Leaf.rotationChanged(self: any)
	tell("rotation", self.id)
end
function Leaf.isDisabled(self: any): boolean
	return self.disabled == true
end
function Leaf.setDisabled(self: any, disabled: boolean)
	self.disabled = disabled
end

local Branch = telling(Group, 31.5, 27.25)
function Branch.childrenChanged(self: any)
	tell("children", self.id)
end

-- What a listener answers, and what it does to its event or its element.
local function answerer(id: number, kind: number, yes: boolean, does: number): any
	local a = { id = id, kind = kind, yes = yes, does = does }
	function a.tell(what: string, e: any, other: any, p: number, key: any, ...: number): boolean
		tell(
			id,
			what,
			if e == nil then "" else `{name(e.targetActor)} {name(e.listenerActor)} {e.capture} {e.handled}`,
			name(other),
			p,
			if key == nil then "-" else key.ordinal,
			bits(...)
		)
		if e ~= nil and what ~= "touchDown" then
			if does == 1 then
				e:stop()
			end
			if does == 2 then
				e:cancel()
			end
			if does == 3 and e.listenerActor ~= nil and e.listenerActor ~= root then
				e.listenerActor:remove()
			end
		elseif e ~= nil and does == 1 then
			e:stop()
		end
		return yes
	end
	return a
end

local function listener(a: any, interval: number): any
	local l: any
	local say = a.tell
	if a.kind == 0 then
		l = InputListener.new()
		function l.touchDown(_: any, e: any, x: number, y: number, p: number, b: any): boolean
			return say("touchDown", e, nil, p, b, x, y)
		end
		function l.touchUp(_: any, e: any, x: number, y: number, p: number, b: any)
			say(`touchUp {e:isTouchFocusCancel()}`, e, nil, p, b, x, y)
		end
		function l.touchDragged(_: any, e: any, x: number, y: number, p: number)
			say("touchDragged", e, nil, p, nil, x, y)
		end
		function l.mouseMoved(_: any, e: any, x: number, y: number): boolean
			return say("mouseMoved", e, nil, 0, nil, x, y)
		end
		function l.enter(_: any, e: any, x: number, y: number, p: number, from: any)
			say("enter", e, from, p, nil, x, y)
		end
		function l.exit(_: any, e: any, x: number, y: number, p: number, to: any)
			say("exit", e, to, p, nil, x, y)
		end
		function l.scrolled(_: any, e: any, x: number, y: number, ax: number, ay: number): boolean
			return say("scrolled", e, nil, 0, nil, x, y, ax, ay)
		end
		function l.keyDown(_: any, e: any, k: any): boolean
			return say("keyDown", e, nil, 0, k)
		end
		function l.keyUp(_: any, e: any, k: any): boolean
			return say("keyUp", e, nil, 0, k)
		end
		function l.keyTyped(_: any, e: any, c: number): boolean
			return say(`keyTyped {c}`, e, nil, 0, nil)
		end
	elseif a.kind == 1 then
		l = if a.yes then ClickListener.new() else ClickListener.new(nil)
		function l.clicked(self: any, e: any, x: number, y: number)
			say(`clicked {self:getTapCount()}`, e, nil, 0, nil, x, y)
		end
		l:setTapCountInterval(interval)
	elseif a.kind == 2 then
		l = if a.yes
			then HandCursorListener.new()
			else HandCursorListener.new(function(): boolean
				return a.does ~= 1
			end, a.does == 2)
	elseif a.kind == 3 then
		l = IbeamCursorListener.new()
	elseif a.kind == 4 then
		l = FocusListener.new()
		function l.keyboardFocusChanged(_: any, e: any, _element: any, focused: boolean)
			tell(e.type.name)
			say(`keyboard {focused}`, e, e.relatedActor, 0, nil)
		end
		function l.scrollFocusChanged(_: any, e: any, _element: any, focused: boolean)
			tell(e.type.name)
			say(`scroll {focused}`, e, e.relatedActor, 0, nil)
		end
	elseif a.kind == 5 then
		l = ChangeListener.new(function(_: any, e: any, actor: any)
			say("changed", e, actor, 0, nil)
		end)
	elseif a.kind == 6 then
		l = VisibilityListener.new()
		function l.shown(): boolean
			return say("shown", nil, nil, 0, nil)
		end
		function l.hidden(): boolean
			return say("hidden", nil, nil, 0, nil)
		end
	elseif a.kind == 7 then
		l = ResizeListener.new()
		function l.resized()
			say("resized", nil, nil, 0, nil)
		end
	elseif a.kind == 8 then
		l = DragListener.new()
		function l.dragStart(self: any, _e: any, x: number, y: number, p: number)
			say("dragStart", nil, nil, p, nil, x, y, self:getDeltaX(), self:getDeltaY())
		end
		function l.drag(self: any, _e: any, x: number, y: number, p: number)
			say("drag", nil, nil, p, nil, x, y, self:getDeltaX(), self:getDeltaY())
		end
		function l.dragStop(self: any, _e: any, x: number, y: number, p: number)
			say("dragStop", nil, nil, p, nil, x, y, self:getDeltaX(), self:getDeltaY())
		end
	else
		l = ElementGestureListener.new(20, 1000000, 1000000, f32(0.15))
		function l.touchDown(self: any, e: any, x: number, y: number, p: number, b: any)
			say("touchDown", e, self:getTouchDownTarget(), p, b, x, y)
		end
		function l.touchUp(_: any, e: any, x: number, y: number, p: number, b: any)
			say("touchUp", e, nil, p, b, x, y)
		end
		function l.tap(_: any, _e: any, x: number, y: number, count: number, b: any)
			say("tap", nil, nil, count, b, x, y)
		end
		function l.longPress(_: any, actor: any, x: number, y: number): boolean
			return say("longPress", nil, actor, 0, nil, x, y)
		end
		function l.fling(_: any, _e: any, x: number, y: number, b: any)
			say("fling", nil, nil, 0, b, x, y)
		end
		function l.pan(_: any, _e: any, x: number, y: number, dx: number, dy: number)
			say("pan", nil, nil, 0, nil, x, y, dx, dy)
		end
		function l.zoom(_: any, _e: any, initial: number, distance: number)
			say("zoom", nil, nil, 0, nil, initial, distance)
		end
		function l.pinch(_: any, _e: any, i1: any, i2: any, p1: any, p2: any)
			say("pinch", nil, nil, 0, nil, i1.x, i1.y, i2.x, i2.y, p1.x, p1.y, p2.x, p2.y)
		end
	end
	return l
end

local function ordinal(key: any): any
	return if key == nil then "-" else key.ordinal
end

local function kept(l: any): string
	if Obj.instanceOf(l, ClickListener) then
		return `{l.overAny} {l:isPressed()} {l:isOver()} {l:isVisualPressed()} {l:inTapSquare()} {l:inTapSquare(3, 4)} {l:getTapCount()} {l:getPressedPointer()} {ordinal(
			l:getPressedButton()
		)} {ordinal(l:getButton())} {bits(l:getTouchDownX(), l:getTouchDownY(), l:getTapSquareSize())}`
	end
	if Obj.instanceOf(l, DragListener) then
		return `{l:isDragging()} {l:getButton()} {bits(
			l:getTouchDownX(),
			l:getTouchDownY(),
			l:getStageTouchDownX(),
			l:getStageTouchDownY(),
			l:getDeltaX(),
			l:getDeltaY(),
			l:getTapSquareSize()
		)}`
	end
	return ""
end

local Count: any = setmetatable({}, Action)
Count.__index = Count
Class.define(Count, { name = "rodustry.VectorsArcScene$Count", super = "arc.scene.Action" })

function Count.new(id: number, left: number, does: number): any
	local self: any = setmetatable({ id = id, left = left, does = does }, Count)
	Action.construct(self)
	return self
end
function Count.act(self: any, delta: number): boolean
	local actor = self.actor
	tell("act", self.id, self.left, name(actor), name(self.target), bits(delta))
	if self.does == 1 and actor ~= nil then
		actor:clearActions()
	end
	if self.does == 2 and actor ~= nil then
		actor:removeAction(self)
	end
	if self.does == 3 and actor ~= nil and actor:getActions().size < 6 then
		actor:addAction(Count.new(self.id + 100, 1, 0))
	end
	self.left -= 1
	return self.left <= 0
end
function Count.restart(self: any)
	tell("restart", self.id)
end

local pool = {
	free = function(_self: any, action: any)
		tell("free", action.id)
		action:reset()
	end,
}

local ALIGNS = {
	Align.center,
	Align.left,
	Align.right,
	Align.top,
	Align.bottom,
	Align.topLeft,
	Align.topRight,
	Align.bottomLeft,
	Align.bottomRight,
}
local BUTTONS = { KeyCode.mouseLeft, KeyCode.mouseLeft, KeyCode.mouseLeft, KeyCode.mouseRight }
local TOUCHABLES = { Touchable.enabled, Touchable.enabled, Touchable.childrenOnly, Touchable.disabled }

local scene: any
local listeners: { any } = {}
local actions: { any } = {}

-- What an op is given: elements i and j, the group i % 5, the listener n % count, and the rest of the step's arguments.
type Args = {
	i: number,
	j: number,
	n: number,
	a: number,
	b: number,
	c: number,
	d: number,
	x: boolean,
	e: any,
	f: any,
	g: any,
	l: any,
	align: any,
	button: any,
	sx: number,
	sy: number,
}

local ops: { [string]: (o: Args) -> any } = {}

local function adding(add: (o: Args) -> ()): (o: Args) -> any
	return function(o: Args): any
		if o.f == root or o.g:isDescendantOf(o.f) then
			return "loop"
		end
		return add(o)
	end
end
ops.add = adding(function(o)
	o.g:addChild(o.f)
end)
ops.addAt = adding(function(o)
	o.g:addChildAt(o.n, o.f)
end)
local function besides(method: string): (o: Args) -> any
	return adding(function(o): any
		if not o.g:hasChildren() or o.g:getChildren():first() == o.f then
			return "none"
		end
		local child = o.g:getChildren():get(o.n % o.g:getChildren().size)
		if child == o.f then
			return "same"
		end
		o.g[method](o.g, child, o.f)
		return nil
	end)
end
ops.addBefore = besides("addChildBefore")
ops.addAfter = besides("addChildAfter")
function ops.removeChild(o)
	return o.g:removeChild(o.f)
end
function ops.removeKeep(o)
	return o.g:removeChild(o.f, false)
end
function ops.remove(o)
	return o.e:remove()
end
function ops.clearChildren(o)
	if o.n < 3 then
		o.g:clearChildren()
	end
end
function ops.swapInt(o)
	return o.g:swapActorInt(o.n - 1, o.j - 1)
end
function ops.swap(o)
	if o.x and o.g:hasChildren() then
		local children = o.g:getChildren()
		return o.g:swapActor(children:get(o.n % children.size), children:get(o.j % children.size))
	end
	return o.g:swapActor(o.e, o.f)
end
function ops.setZIndex(o)
	o.e:setZIndex(o.n - 1)
	return o.e:getZIndex()
end
function ops.toFront(o)
	o.e:toFront()
end
function ops.toBack(o)
	o.e:toBack()
end
function ops.setPosition(o)
	o.e:setPosition(o.a, o.b)
end
function ops.setPositionAlign(o)
	o.e:setPosition(o.a, o.b, o.align)
end
function ops.moveBy(o)
	o.e:moveBy(if o.x then 0 else o.a, o.b)
end
function ops.setWidth(o)
	o.e:setWidth(o.a)
end
function ops.setHeight(o)
	o.e:setHeight(o.b)
end
function ops.setSize(o)
	o.e:setSize(o.a, o.b)
end
function ops.setSizeOne(o)
	o.e:setSize(o.a)
end
function ops.sizeBy(o)
	o.e:sizeBy(if o.x then 0 else o.c, o.d)
end
function ops.sizeByOne(o)
	o.e:sizeBy(if o.x then 0 else o.c)
end
function ops.setBounds(o)
	o.e:setBounds(f32(o.c * 40), f32(o.d * 40), o.a, o.b)
end
function ops.setOrigin(o)
	o.e:setOrigin(f32(o.c * 9), f32(o.d * 9))
end
function ops.setOriginAlign(o)
	o.e:setOrigin(o.align)
end
function ops.setScale(o)
	o.e:setScale(o.c, o.d)
end
function ops.setScaleOne(o)
	o.e:setScale(if o.x then 1 else o.c)
end
function ops.scaleBy(o)
	o.e:scaleBy(f32(o.c / 3), f32(o.d / 3))
end
function ops.scaleByOne(o)
	o.e:scaleBy(f32(o.c / 3))
end
function ops.setRotation(o)
	o.e:setRotation(if o.x then 0 else o.a)
end
function ops.setRotationOrigin(o)
	o.e:setRotationOrigin(if o.x then 0 else o.a, o.align)
end
function ops.rotateBy(o)
	o.e:rotateBy(if o.x then 0 else o.b)
	return bits(o.e:getRotation())
end
function ops.setColor(o)
	o.e:setColor(f32(o.a / 800), f32(o.b / 600), o.c, o.d)
	return bits(o.e.color.r, o.e.color.g, o.e.color.b, o.e.color.a)
end
function ops.setColorOf(o)
	o.e:setColor(o.f.color)
end
function ops.setTranslation(o)
	o.e:setTranslation(if o.x then 0 else f32(o.c * 5), if o.x then 0 else f32(o.d * 5))
end
function ops.getAligned(o)
	return bits(o.e:getX(o.align), o.e:getY(o.align), o.e:getTop(), o.e:getRight())
end
function ops.sizes(o)
	local e = o.e
	return bits(
		e:getWidth(),
		e:getHeight(),
		e:getMinWidth(),
		e:getMinHeight(),
		e:getPrefWidth(),
		e:getPrefHeight(),
		e:getMaxWidth(),
		e:getMaxHeight()
	)
end
for op, method in
	{
		localToStage = "localToStageCoordinates",
		stageToLocal = "stageToLocalCoordinates",
		screenToLocal = "screenToLocalCoordinates",
		localToParent = "localToParentCoordinates",
		parentToLocal = "parentToLocalCoordinates",
	}
do
	ops[op] = function(o)
		return at(o.e[method](o.e, Vec2.new(o.a, o.b)))
	end
end
function ops.localToAscendant(o)
	return at(o.e:localToAscendantCoordinates(o.f, Vec2.new(o.a, o.b)))
end
function ops.localToDescendant(o)
	if o.f ~= o.g and o.f:hasParent() and not o.f:isDescendantOf(o.g) then
		return "none"
	end
	if o.f == o.g then
		return "self"
	end
	return at(o.g:localToDescendantCoordinates(o.f, Vec2.new(o.a, o.b)))
end
function ops.stageToScreen(o)
	return at(scene:stageToScreenCoordinates(Vec2.new(o.a, o.b)))
end
function ops.toScreen(o)
	return at(scene:toScreenCoordinates(Vec2.new(o.a, o.b), Mat.new():setToRotation(f32(o.c * 90))))
end
function ops.hit(o)
	return name(o.e:hit(o.a, o.b, o.x))
end
function ops.sceneHit(o)
	return name(scene:hit(o.a, o.b, o.x))
end
function ops.hasMouse(o)
	pointer.x, pointer.y = o.sx, o.sy
	local s = scene
	return `{o.e:hasMouse()} {s:hasMouse()} {s:hasMouse(o.a, o.b)} {name(s:getHoverElement())} {o.e:hasKeyboard()} {o.e:hasScroll()} {s:hasKeyboard()} {s:hasScroll()} {s:hasField()} {s:hasDialog()} {s:getDialog() == nil}`
end
function ops.relations(o)
	local e = o.e
	local named = e:isDescendantOfBoolf(function(other: any): boolean
		return other.name == `n{o.n}`
	end)
	return `{e:isDescendantOf(o.f)} {e:isAscendantOf(o.f)} {named} {e:hasParent()} {e:isTouchable()} {e:getScene() == scene} {o.g:hasChildren()} {o.g:isTransform()} {e:hasActions()}`
end
function ops.validate(o)
	o.e:validate()
end
function ops.invalidateHierarchy(o)
	o.e:invalidateHierarchy()
end
function ops.pack(o)
	o.e:pack()
end
function ops.fillParent(o)
	o.e:setFillParent(o.x and o.e ~= root)
end
function ops.layoutEnabled(o)
	o.e:setLayoutEnabled(o.x)
end
function ops.keepInStage(o)
	o.e:keepInStage()
end
function ops.visible(o)
	o.e.visibleField = o.x
end
function ops.visibleProv(o)
	o.e:visible(if o.n < 4 or o.e == root
		then nil
		else function(): boolean
			tell("visible", o.i)
			return o.n < 8
		end)
end
function ops.touchable(o)
	o.e.touchableField = TOUCHABLES[o.n % 4 + 1]
end
function ops.touchableProv(o)
	o.e:touchable(if o.n < 4
		then nil
		else function(): any
			tell("touchable", o.i)
			return TOUCHABLES[o.n % 4 + 1]
		end)
end
function ops.update(o)
	return o.e:update(if o.n < 4
		then nil
		else function()
			tell("update", o.i)
		end) == o.e
end
function ops.cullable(o)
	o.e.cullable = o.x
end
function ops.cullingArea(o)
	o.g:setCullingArea(
		if o.n < 5 then nil else Rect.new(f32(o.c * 40), f32(o.d * 40), f32(math.abs(o.a) / 5), f32(math.abs(o.b) / 5))
	)
	return o.g:getCullingArea() == nil
end
function ops.transform(o)
	o.g:setTransform(o.x)
end
function ops.disabled(o)
	if Obj.instanceOf(o.e, Leaf) then
		o.e:setDisabled(o.n < 3)
	end
end
function ops.find(o)
	return `{name(scene:find(`n{o.n}`))} {name(o.g:find(`n{o.j}`))}`
end
function ops.findVisible(o)
	return `{name(scene:findVisible(`n{o.n}`))} {name(o.g:findVisible(`n{o.j}`))}`
end
function ops.findBoolf(o)
	return `{name(scene:findBoolf(function(e: any): boolean
		return e.x > o.a
	end))} {name(o.g:findBoolf(function(e: any): boolean
		return e.name == `n{o.j}`
	end))}`
end
function ops.forEach(o)
	local names = {}
	o.g:forEach(function(e: any)
		table.insert(names, name(e))
	end)
	return table.concat(names, " ")
end
function ops.toString(o)
	return o.e:toString()
end
function ops.fillRect(o)
	local filled = o.g:fillDrawRect(function(x: number, y: number, w: number, h: number)
		tell("rect", bits(x, y, w, h))
	end)
	scene:draw()
	filled.name = "filled"
	local s = `{filled.touchableField.name} {filled.fillParent} {o.g:getChildren().size}`
	filled:remove()
	return s
end
local function addingListener(method: string): (o: Args) -> any
	return function(o: Args): any
		local kind = if o.n < 3 then 0 elseif o.n < 5 then 1 else o.j % 8 + 2
		local made = listener(
			answerer(#listeners, kind, o.x, math.floor(f32(math.abs(o.a) * 7)) % 8),
			if o.b > 300 then 1000000000 else -1
		)
		local added = o.e[method](o.e, made)
		table.insert(listeners, made)
		return `{added} {o.e[method](o.e, made)} {kind} {o.e:getListeners().size} {o.e:getCaptureListeners().size}`
	end
end
ops.addListener = addingListener("addListener")
ops.addCaptureListener = addingListener("addCaptureListener")
function ops.removeListener(o)
	return if o.l == nil then "none" else o.e:removeListener(o.l)
end
function ops.removeCaptureListener(o)
	return if o.l == nil then "none" else o.e:removeCaptureListener(o.l)
end
function ops.clearListeners(o)
	if o.n < 3 then
		o.e:clearListeners()
	end
end
function ops.helper(o)
	local e, i, n = o.e, o.i, o.n
	if n == 0 then
		e:dragged(function(dx: number, dy: number)
			tell("dragged", bits(dx, dy))
		end)
	elseif n == 1 then
		e:scrolled(function(s: number)
			tell("scrolled", bits(s))
		end)
		scene:setScrollFocus(e)
		return scene:scrolled(o.c, o.d)
	elseif n == 2 then
		e:keyDown(KeyCode.a, function()
			tell("key a")
		end)
	elseif n == 3 then
		e:keyDown(function(k: any)
			tell("key", k.ordinal)
		end)
	elseif n == 4 then
		table.insert(
			listeners,
			e:clicked(function()
				tell("clicked", i)
			end)
		)
	elseif n == 5 then
		table.insert(
			listeners,
			e:clicked(if o.x then KeyCode.mouseRight else nil, function()
				tell("clicked button", i)
			end)
		)
	elseif n == 6 then
		table.insert(
			listeners,
			e:clickedCons(function(t: any)
				t:setTapSquareSize(o.a)
			end, function(t: any)
				tell("clicked runner", bits(t:getTapSquareSize()))
			end)
		)
	elseif n == 7 then
		table.insert(
			listeners,
			e:tapped(function()
				tell("tapped", i)
			end)
		)
	else
		for _, method in { "hovered", "exited", "released", "changed" } do
			e[method](e, function()
				tell(method, i)
			end)
		end
	end
	return nil
end
function ops.fireClick(o)
	o.e:fireClick()
end
function ops.change(o)
	o.e:change()
end
function ops.fireVisibility(o)
	return o.e:fire(if o.x then VisibilityEvent.new() else VisibilityEvent.new(true))
end
function ops.fireResize(o)
	return o.e:fire(SceneResizeEvent.new())
end
function ops.kept(o)
	return if o.l == nil then "none" else kept(o.l)
end
function ops.clickCancel(o)
	if o.l ~= nil and Obj.instanceOf(o.l, ClickListener) then
		o.l:cancel()
	end
end
-- What upstream never calls: the button's an int.
function ops.drag(o)
	local drag: any = nil
	for _, l in listeners do
		if Obj.instanceOf(l, DragListener) then
			drag = l
		end
	end
	if drag == nil then
		drag = listener(answerer(#listeners, 8, o.x, 0), -1)
		table.insert(listeners, drag)
		o.e:addListener(drag)
	end
	local event = InputEvent.new()
	event.stageX = o.a
	event.stageY = o.b
	local s = ""
	for q = 0, 7 do
		local m = (o.n + q * (o.j + 1)) % 9
		local dx = f32((if q % 3 == 1 then -o.c else o.c) * 9)
		local dy = if q % 4 == 1 then f32(-o.d * 9) else o.d
		if m < 3 then
			s ..= `{drag:touchDownInt(event, dx, dy, o.j // 6, m - 1)} `
		elseif m < 6 then
			drag:touchDragged(event, dy, dx, o.j // 6)
		elseif m < 8 then
			drag:touchUpInt(event, dx, dy, o.j // 6, 0)
		else
			drag:setButton(o.j - 1)
		end
		s ..= kept(drag) .. " "
	end
	return s
end
function ops.addAction(o)
	local action = Count.new(#actions, o.n % 3, o.j % 5)
	if o.x then
		action:setPool(pool)
	end
	table.insert(actions, action)
	o.e:addAction(action)
	return `{o.e:getActions().size} {action:toString()} {action:getPool() == nil} {name(action:getActor())}`
end
function ops.removeAction(o)
	if #actions > 0 then
		o.e:removeAction(actions[o.n % #actions + 1])
	end
end
function ops.clearActions(o)
	o.e:clearActions()
end
function ops.sceneAction(_o)
	table.insert(actions, Count.new(#actions, 1, 0))
	scene:addAction(actions[#actions])
end
function ops.touchDown(o)
	pointer.touched[o.n % 2] = true
	pointer.held = o.j ~= 0
	pointer.now += o.j * 20000000
	return scene:touchDown(o.sx, o.sy, o.n % 2, o.button)
end
function ops.touchDragged(o)
	pointer.now += o.j * 20000000
	return scene:touchDragged(o.sx, o.sy, o.n % 2)
end
function ops.touchUp(o)
	pointer.touched[o.n % 2] = false
	pointer.now += o.j * 20000000
	return scene:touchUp(o.sx, o.sy, o.n % 2, o.button)
end
function ops.mouseMoved(o)
	return scene:mouseMoved(o.sx, o.sy)
end
function ops.scrolled(o)
	return scene:scrolled(o.c, o.d)
end
function ops.keyDown(o)
	return scene:keyDown(if o.x then KeyCode.a else KeyCode.b)
end
function ops.keyUp(o)
	return scene:keyUp(if o.x then KeyCode.a else KeyCode.b)
end
function ops.keyTyped(o)
	return scene:keyTyped(60 + o.n)
end
function ops.keyboardFocus(o)
	return scene:setKeyboardFocus(o.e)
end
function ops.keyboardFocusNone(_o)
	return scene:setKeyboardFocus(nil)
end
function ops.scrollFocus(o)
	return scene:setScrollFocus(o.e)
end
function ops.scrollFocusNone(_o)
	return scene:setScrollFocus(nil)
end
function ops.request(o)
	o.e:requestKeyboard()
	o.f:requestScroll()
end
function ops.unfocus(o)
	scene:unfocus(o.e)
end
function ops.unfocusAll(_o)
	scene:unfocusAll()
end
function ops.cancelTouchFocus(o)
	scene:cancelTouchFocus(o.e)
end
function ops.cancelTouchFocusAll(_o)
	scene:cancelTouchFocus()
end
function ops.cancelTouchFocusExcept(o)
	scene:cancelTouchFocusExcept(o.l, o.e)
end
function ops.removeTouchFocus(o)
	local focuses = scene.touchFocuses
	if focuses.size == 0 then
		return "none"
	end
	-- one there is, or all of it but one part
	local focus, j = focuses:get(o.n % focuses.size), o.j
	scene:removeTouchFocus(
		if j == 1 then nil else focus.listener,
		if j == 2 then nil else focus.listenerActor,
		if j == 3 then nil else focus.target,
		if j == 4 then 7 else focus.pointer,
		if j == 5 then KeyCode.unknown else focus.button
	)
	return focuses.size
end
function ops.rootTouch(o)
	local before = root.touchableField
	root.touchableField = Touchable.enabled
	local handled = scene:touchDown(o.sx, o.sy, 0, o.button)
	root.touchableField = before
	return handled
end
function ops.act(o)
	if o.x then
		scene:act(o.c)
	else
		scene:act()
	end
end
function ops.draw(_o)
	scene:draw()
	return `{at(scene:getCamera().position)} {bits(table.unpack(Draw.proj().val, 1, 9))}`
end
function ops.margins(o)
	local none = o.n < 5
	scene.marginLeft = if none then 0 else f32(o.c * 10)
	scene.marginRight = if none then 0 else f32(o.d * 10)
	scene.marginTop = if none then 0 else f32(o.a / 10)
	scene.marginBottom = if none then 0 else f32(o.b / 10)
	return bits(root:getWidth(), root:getHeight())
end
function ops.resize(o)
	screen.width = 300 + o.j * 90
	screen.height = 200 + o.n * 70
	scene:resize(screen.width, screen.height)
	return bits(scene:getWidth(), scene:getHeight())
end
function ops.viewport(o)
	scene:setViewport(viewport(if o.n < 5 then 0 else o.n - 1, 100 + o.j * 80, 90 + o.i * 60, 1500, 1200))
	scene:getViewport():update(screen.width, screen.height, o.x)
end
function ops.clip(o)
	if o.e:getScene() == nil then
		return "none"
	end
	local clipped = if o.x then o.e:clipBegin() else o.e:clipBegin(f32(o.c * 10), f32(o.d * 10), o.a, o.b)
	if not clipped then
		return "false"
	end
	local rect = ScissorStack.peek()
	local s = bits(rect.x, rect.y, rect.width, rect.height)
	local inner = Rect.new()
	local again = o.f:getScene() ~= nil and o.f:clipBegin()
	if again then
		inner:set(ScissorStack.peek())
		o.f:clipEnd()
	end
	o.e:clipEnd()
	return `{s} {again} {bits(inner.x, inner.y, inner.width, inner.height)}`
end
function ops.clear(o)
	if o.n == 0 then
		scene:clear()
	elseif o.n < 3 then
		o.e:clear()
	end
end
function ops.app(o)
	app.type = if o.x then Application.ApplicationType.desktop else Application.ApplicationType.android
end
function ops.requestRendering(o)
	scene:setActionsRequestRendering(o.x)
	return scene:getActionsRequestRendering()
end

-- Scene's class for a touch focus, which is its own.
local TouchFocus: any

-- How many objects each pool has free.
local function free(): string
	local FocusEvent = FocusListener.FocusEvent
	return `{Pools.get(InputEvent, InputEvent.new):getFree()} {Pools.get(FocusEvent, FocusEvent.new):getFree()} {Pools
		.get(TouchFocus, TouchFocus.new)
		:getFree()}`
end

-- What an element is, for a script to tell when it changes.
local function state(e: any): string
	local t = e.translation
	local s = `{bits(
		e.x,
		e.y,
		e.width,
		e.height,
		e.originX,
		e.originY,
		e.scaleX,
		e.scaleY,
		e.rotation,
		t.x,
		t.y,
		e.parentAlpha
	)} {e.visibleField} {e.touchableField.name} {e:needsLayout()} {name(e.parent)} {e:getZIndex()} {e:getScene() ~= nil} {e:getActions().size}`
	if Obj.instanceOf(e, Group) then
		local children = {}
		for _, child in e:getChildren() do
			table.insert(children, " " .. name(child))
		end
		s ..= ` [{table.concat(children)} ]`
	end
	return s
end

local function replay(script: any, number: number)
	hosted(function()
		Draw.trans(Mat.new())
		ClickListener.visualPressedDuration = if number % 2 == 0 then 1000000 else -1000000
		ClickListener.clickedField = function()
			tell("click")
		end
		listeners, actions = {}, {}
		if number % 5 == 4 then
			scene = Scene.new(viewport(4, 500, 400, 0, 0))
			scene:getViewport():update(800, 600, true)
		else
			scene = Scene.new()
		end
		Core.scene = scene
		root = scene.root
		elements = { root }
		for id = 1, 8 do
			table.insert(elements, if id < 5 then Branch.new(id) else Leaf.new(id))
		end
		scene:addTouchFocus(nil, nil, nil, 0, nil)
		TouchFocus = getmetatable(scene.touchFocuses:pop())
		Pools.clear()
		local freed = free()
		local states = {}
		for i, element in elements do
			element.name = `n{i - 1}`
			states[i] = state(element)
		end
		for k, step in script do
			local i, j, n = step[2], step[3], step[4]
			local a, b = float(step[5]), float(step[6])
			local o: Args = {
				i = i,
				j = j,
				n = n,
				a = a,
				b = b,
				c = float(step[7]),
				d = float(step[8]),
				x = step[9],
				e = elements[i + 1],
				f = elements[j + 1],
				g = elements[i % 5 + 1],
				l = listeners[if #listeners == 0 then 1 else n % #listeners + 1],
				align = ALIGNS[n + 1],
				button = BUTTONS[j % 4 + 1],
				sx = Num.toInt(a),
				sy = Num.toInt(b),
			}
			log = {}
			local where = `script {number}, step {k - 1}, {step[1]}`
			local ok, result = xpcall(ops[step[1]], function(e: any): any
				return if type(e) == "string" and string.find(e, "^IllegalArgumentException")
					then e
					else `{where}: {e}\n{debug.traceback()}`
			end, o)
			if not ok and not string.find(result, "^IllegalArgumentException") then
				error(result, 0)
			end
			assert.equal(if result == nil then "" else tostring(result), step[10], where)
			assert.equal(table.concat(log, ";"), step[11], where)
			local changed = {}
			for id, element in elements do
				local now = state(element)
				if now ~= states[id] then
					states[id] = now
					table.insert(changed, `{id - 1}: {now}`)
				end
			end
			if free() ~= freed then
				freed = free()
				table.insert(changed, `free: {freed}`)
			end
			assert.equal(table.concat(changed, "\n"), table.concat(step[12], "\n"), where)
		end
	end)
end

return {
	["a viewport fits its world to the screen, and converts between them, as Java's does"] = function()
		hosted(function()
			for i, row in vectors.viewports do
				local kind, sw, sh, center = row[1], row[2], row[3], row[6]
				screen.width, screen.height = row[4], row[5]
				local w, h, maxW, maxH = float(row[7]), float(row[8]), float(row[9]), float(row[10])
				local x, y, cx, cy = float(row[11]), float(row[12]), float(row[13]), float(row[14])
				local v = viewport(kind, w, h, maxW, maxH)
				v:getCamera().position:set(cx, cy)
				if center then
					v:update(sw, sh, true)
				else
					v:update(sw, sh)
				end
				local mat =
					Mat.new():setToTranslation(cx, cy):rotate(if (i - 1) % 3 == 0 then 0 else x):scale(1.5, 0.75)
				local scissor = Rect.new()
				v:calculateScissors(mat, Rect.new(cx, cy, f32(w / 2), f32(h / 3)), scissor)
				local camera = v:getCamera()
				assert.equal(
					table.concat({
						v:getScreenX(),
						v:getScreenY(),
						v:getScreenWidth(),
						v:getScreenHeight(),
						bits(
							v:getWorldWidth(),
							v:getWorldHeight(),
							camera.width,
							camera.height,
							camera.position.x,
							camera.position.y
						),
						v:getLeftGutterWidth(),
						v:getRightGutterX(),
						v:getRightGutterWidth(),
						v:getBottomGutterHeight(),
						v:getTopGutterY(),
						v:getTopGutterHeight(),
						at(v:unproject(Vec2.new(x, y))),
						at(v:project(Vec2.new(x, y))),
						at(v:toScreenCoordinates(Vec2.new(x, y), mat)),
						bits(scissor.x, scissor.y, scissor.width, scissor.height),
					}, " "),
					row[15],
					`viewport {i - 1}, kind {kind}`
				)
			end
		end)
	end,

	["Scl scales by the screen's density, as Java's does"] = function()
		hosted(function()
			for i, row in vectors.scl do
				app.type = if row[1] then Application.ApplicationType.android else Application.ApplicationType.desktop
				screen.density = float(row[2])
				Scl.setProduct(float(row[4]))
				Scl.setAddition(float(row[3]))
				assert.equal({ bits(Scl.scl()), bits(Scl.scl(float(row[5]))) }, {
					tostring(row[6]),
					tostring(row[7]),
				}, `row {i - 1}`)
			end
			app.type = Application.ApplicationType.desktop
			Scl.setProduct(1)
			Scl.setAddition(0)
		end)
	end,

	["scripts of calls on a scene do what Java's do, to the bit"] = function()
		local duration, clicked = ClickListener.visualPressedDuration, ClickListener.clickedField
		local ok, e = pcall(function()
			for i, script in vectors.scripts do
				replay(script, i - 1)
			end
		end)
		ClickListener.visualPressedDuration = duration
		ClickListener.clickedField = clicked
		if not ok then
			error(e, 0)
		end
	end,

	["a click shows as pressed for a tenth of a second, and a second one within 0.4 seconds counts"] = function()
		hosted(function()
			scene = Scene.new()
			Core.scene = scene
			local taps: { number } = {}
			local e = Element.new()
			e:setBounds(0, 0, 100, 100)
			scene:add(e)
			local l = e:clicked(function() end)
			function l.clicked(self: any)
				table.insert(taps, self:getTapCount())
			end
			pointer.held = true
			local function click()
				scene:touchDown(50, 50, 0, KeyCode.mouseLeft)
				assert.equal(l:isPressed(), true)
				scene:touchUp(50, 50, 0, KeyCode.mouseLeft)
			end
			local function pass(ticks: number)
				for _ = 1, ticks do
					Time.updateGlobal()
				end
			end
			click()
			assert.equal(l:isVisualPressed(), true)
			pass(5)
			assert.equal(l:isVisualPressed(), true)
			pass(2)
			assert.equal(l:isVisualPressed(), false)
			assert.equal(l.visualPressedTime, 0)
			pass(16)
			click()
			pass(23)
			click()
			pass(25)
			click()
			assert.equal(taps, { 1, 2, 3, 1 })
			l:setTapCount(7)
			assert.equal(l:getTapCount(), 7)
			-- a button of its own ignores the other
			l:setButton(KeyCode.mouseRight)
			assert.equal(scene:touchDown(50, 50, 0, KeyCode.mouseLeft), false)
			assert.equal(scene:touchDown(50, 50, 0, KeyCode.mouseRight), true)
		end)
	end,

	["a drag out of a scroll pane scrolls it, faster as it goes on"] = function()
		hosted(function()
			-- an application whose listeners the timer can join
			local joined = Seq.new()
			function app.getListeners(): any
				return joined
			end
			local y = 100
			local pane = {
				getWidth = function(): number
					return 200
				end,
				getHeight = function(): number
					return 80
				end,
				getScrollY = function(): number
					return y
				end,
				setScrollY = function(_: any, to: number)
					y = to
				end,
			}
			local l = DragScrollListener.new(pane)
			-- above the pane: up, by the slowest at first
			l:drag(nil, 10, 80, 0)
			assert.equal({ l.scrollUp:isScheduled(), l.scrollDown:isScheduled() }, { true, false })
			l.scrollUp.run()
			assert.near(y, 85, 1e-4)
			for _ = 1, 60 do
				Time.updateGlobal()
			end
			-- below it: down
			l:drag(nil, 199, -1, 0)
			assert.equal({ l.scrollUp:isScheduled(), l.scrollDown:isScheduled() }, { false, true })
			l.scrollDown.run()
			assert.near(y, 100, 1e-4)
			local started = l.startTime
			for _ = 1, 120 do
				Time.updateGlobal()
			end
			-- it keeps its start while it goes on, and has the full speed after the ramp
			l:drag(nil, 199, -1, 0)
			assert.equal(l.startTime, started)
			l.scrollDown.run()
			assert.equal(y, 175)
			l:setup(1, 2, 0.5, 4)
			assert.equal({ l.minSpeed, l.maxSpeed, l.tickSecs, l.rampTime }, { 1, 2, 0.5, 4000 })
			-- half way up a linear ramp
			l.interpolation = Interp.linear
			assert.equal(l:getScrollPixels(), 1.5)
			-- inside it, beside it, or let go: neither
			for _, outside in { { 10, 40 }, { 200, 90 }, { -1, -5 } } do
				l:drag(nil, 10, 90, 0)
				l:drag(nil, 10, -5, 0)
				l:drag(nil, outside[1], outside[2], 0)
				assert.equal({ l.scrollUp:isScheduled(), l.scrollDown:isScheduled() }, { false, false })
			end
			l:drag(nil, 10, 90, 0)
			l:dragStop(nil, 0, 0, 0)
			assert.equal({ l.scrollUp:isScheduled(), l.scrollDown:isScheduled() }, { false, false })
		end)
	end,

	["a scene keeps a default style for each class"] = function()
		hosted(function()
			local s = Scene.new()
			local A, B: any, C: any = {}, setmetatable({}, Style), setmetatable({}, Style)
			B.__index, C.__index = B, C
			local a, b, c = setmetatable({}, A), setmetatable({}, B), setmetatable({}, C)
			assert.equal(s:hasStyle(B), false)
			assert.errors(function()
				s:getStyle(Element)
			end, "IllegalArgumentException: No default style for type: Element")
			s:addStyle(A, a)
			s:registerStyles({ defaultb = b, c = c, defaultName = "text" })
			assert.equal({ s:getStyle(A) == a, s:getStyle(B) == b, s:hasStyle(C) }, { true, true, false })
			s:registerStyles({ defaultc = c })
			assert.equal(s:getStyle(C), c)
			assert.errors(function()
				s:registerStyles({ defaultb = b, defaultx = setmetatable({}, B) })
			end, "defaultb and defaultx are default styles of the same class")
		end)
	end,

	["what the port adds: a field a method hides can't be set by the method's name, and what waits says so"] = function()
		hosted(function()
			local e, g = Element.new(), Group.new()
			assert.errors(function()
				e.visible = false
			end, "visible is a method. Its field is visibleField.")
			assert.errors(function()
				g.touchable = Touchable.disabled
			end, "touchable is a method. Its field is touchableField.")
			function e.layout() end
			assert.errors(function()
				e:actions({})
			end, "not yet ported")
			assert.errors(function()
				g:fill(function() end)
			end, "not yet ported")
			assert.errors(function()
				Scene.new():table()
			end, "not yet ported")
			assert.errors(function()
				e:addListener(nil)
			end, "IllegalArgumentException: listener cannot be null.")
			assert.errors(function()
				e:isDescendantOf(nil)
			end, "IllegalArgumentException: actor cannot be null.")
			assert.equal({ e:toString(), g:toString() }, { "Element", "Group" })
			local detector = ElementGestureListener.new():getGestureDetector()
			assert.equal({ detector.longPressSeconds, detector.tapRectangleWidth }, { f32(1.1), 20 })
			local plain: any = setmetatable({}, Action)
			assert.equal(plain:toString(), "")

			assert.equal({ Disableable.instanceOf(Leaf.new(1)), Disableable.instanceOf(e) }, { true, false })
			assert.equal({ Cullable.instanceOf(g), Cullable.instanceOf(e) }, { true, false })
			local drawable = {
				imageSize = Drawable.imageSize,
				getLeftWidth = function(): number
					return 1
				end,
				getMinWidth = function(): number
					return 12
				end,
			}
			assert.equal({ Drawable.instanceOf(drawable), Drawable.instanceOf(g) }, { true, false })
			assert.equal(drawable:imageSize(), 12)
			assert.equal(InputEvent.InputEventType.keyTyped.ordinal, 9)
			assert.equal(Touchable.childrenOnly.name, "childrenOnly")
		end)
	end,

	["a viewport's bounds and world are the caller's to set"] = function()
		hosted(function()
			local v = ExtendViewport.new(100, 50, 300, 200)
			assert.equal({ v:getMinWorldWidth(), v:getMinWorldHeight(), v:getMaxWorldWidth(), v:getMaxWorldHeight() }, {
				100,
				50,
				300,
				200,
			})
			v:setMinWorldWidth(400)
			v:setMinWorldHeight(100)
			assert.equal(v:getMinWorldHeight(), 100)
			v:setMaxWorldWidth(0)
			v:setMaxWorldHeight(0)
			v:update(800, 400)
			assert.equal({ v:getWorldWidth(), v:getWorldHeight() }, { 400, 200 })
			assert.equal({ v:getCamera().position.x, v:getCamera().position.y }, { 0, 0 })
			v:setScreenBounds(5, 6, 700, 300)
			assert.equal({ v:getLeftGutterWidth(), v:getRightGutterX(), v:getTopGutterY() }, { 5, 705, 306 })
			v:setScreenPosition(1, 2)
			v:setScreenSize(3, 4)
			assert.equal({ v:getScreenX(), v:getScreenY(), v:getScreenWidth(), v:getScreenHeight() }, { 1, 2, 3, 4 })
			v:setScreenX(9)
			v:setScreenY(8)
			v:setScreenWidth(7)
			v:setScreenHeight(6)
			assert.equal({ v:getScreenX(), v:getScreenY(), v:getScreenWidth(), v:getScreenHeight() }, { 9, 8, 7, 6 })
			v:setWorldSize(11, 12)
			assert.equal({ v:getWorldWidth(), v:getWorldHeight() }, { 11, 12 })
			v:setWorldWidth(13)
			v:setWorldHeight(14)
			assert.equal({ v:getWorldWidth(), v:getWorldHeight() }, { 13, 14 })
			local camera = Camera.new()
			v:setCamera(camera)
			assert.equal(v:getCamera(), camera)

			local fit = FitViewport.new(10, 10)
			assert.equal(fit:getScaling(), Scaling.fit)
			fit:setScaling(Scaling.stretch)
			assert.equal(fit:getScaling(), Scaling.stretch)
			local s = ScreenViewport.new(camera)
			assert.equal({ s:getUnitsPerPixel(), s:getCamera() == camera }, { 1, true })
		end)
	end,
}
