--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's scene library against data/upstream/vectors/scene.json (VectorsUi.java's sceneTree()): upstream's own scenes, given
-- random calls, input, listeners, actions and frames. After each step: what it returned, what the listeners and the
-- drawing were told on the way, in order, and every element's state. Then the viewports' math, and the drawables.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local drawn = require("../../../drawn")
local json = require("../../../../tools/json")
local Actions = require("../../../../src/core/arc/scene/actions/Actions")
local Application = require("../../../../src/core/arc/Application")
local BaseDrawable = require("../../../../src/core/arc/scene/style/BaseDrawable")
local ChangeListener = require("../../../../src/core/arc/scene/event/ChangeListener")
local ClickListener = require("../../../../src/core/arc/scene/event/ClickListener")
local Color = require("../../../../src/core/arc/graphics/Color")
local Core = require("../../../../src/core/arc/Core")
local Draw = require("../../../../src/core/arc/graphics/g2d/Draw")
local Element = require("../../../../src/core/arc/scene/Element")
local ElementGestureListener = require("../../../../src/core/arc/scene/event/ElementGestureListener")
local FocusListener = require("../../../../src/core/arc/scene/event/FocusListener")
local Group = require("../../../../src/core/arc/scene/Group")
local HandCursorListener = require("../../../../src/core/arc/scene/event/HandCursorListener")
local IbeamCursorListener = require("../../../../src/core/arc/scene/event/IbeamCursorListener")
local InputListener = require("../../../../src/core/arc/scene/event/InputListener")
local Interp = require("../../../../src/core/arc/math/Interp")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local Mat = require("../../../../src/core/arc/math/Mat")
local MockApplication = require("../../../../src/core/arc/mock/MockApplication")
local MockGraphics = require("../../../../src/core/arc/mock/MockGraphics")
local MockInput = require("../../../../src/core/arc/mock/MockInput")
local NinePatch = require("../../../../src/core/arc/graphics/g2d/NinePatch")
local NinePatchDrawable = require("../../../../src/core/arc/scene/style/NinePatchDrawable")
local Num = require("../../../../src/core/java/Num")
local Obj = require("../../../../src/core/java/Obj")
local Pools = require("../../../../src/core/arc/util/pooling/Pools")
local Rect = require("../../../../src/core/arc/math/geom/Rect")
local ResizeListener = require("../../../../src/core/arc/scene/event/ResizeListener")
local ScaledNinePatchDrawable = require("../../../../src/core/arc/scene/style/ScaledNinePatchDrawable")
local Scene = require("../../../../src/core/arc/scene/Scene")
local SceneResizeEvent = require("../../../../src/core/arc/scene/event/SceneResizeEvent")
local ScissorStack = require("../../../../src/core/arc/graphics/g2d/ScissorStack")
local Scl = require("../../../../src/core/arc/scene/ui/layout/Scl")
local ScreenViewport = require("../../../../src/core/arc/util/viewport/ScreenViewport")
local Texture = require("../../../../src/core/arc/graphics/Texture")
local TextureRegion = require("../../../../src/core/arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../../../../src/core/arc/scene/style/TextureRegionDrawable")
local Time = require("../../../../src/core/arc/util/Time")
local Touchable = require("../../../../src/core/arc/scene/event/Touchable")
local TransformDrawable = require("../../../../src/core/arc/scene/style/TransformDrawable")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")
local VisibilityEvent = require("../../../../src/core/arc/scene/event/VisibilityEvent")
local VisibilityListener = require("../../../../src/core/arc/scene/event/VisibilityListener")

-- A null counts among a step's arguments, so it is a value here.
local NULL = {}
local vectors = json.decode(fs.readFile("data/upstream/vectors/scene.json"), { null = NULL })
local float = Num.intBitsToFloat

local function bits(value: number): number
	return Num.floatToRawIntBits(value) % 4294967296
end

local tests: { [string]: () -> () } = {}

-- Runs with the Core a case sets, and puts back what was there.
local function hosted(run: () -> ())
	local saved = {}
	for _, name in { "app", "graphics", "input", "batch", "scene", "camera", "atlas" } do
		saved[name] = { (Core :: any)[name] }
	end
	local ok, err = xpcall(run, function(message)
		return `{message}\n{debug.traceback()}`
	end)
	for name, value in saved do
		(Core :: any)[name] = value[1]
	end
	Scl.setProduct(1)
	if not ok then
		error(err, 0)
	end
end

local function host(case: any): any
	local graphics = MockGraphics.new()
	graphics.requests = 0
	graphics.cursorName = "none"
	function graphics.getWidth(): number
		return case.width
	end
	function graphics.getHeight(): number
		return case.height
	end
	function graphics.requestRendering()
		graphics.requests += 1
	end
	function graphics.setSystemCursor(_: any, cursor: any)
		graphics.cursorName = cursor.name
	end
	Core.graphics = graphics
	return graphics
end

-- A value written as text, as Java's SceneRun.json writes it: floats by their bits, so -0 and 0 differ.
local FLOAT = {}
local function F(value: number): any
	return { FLOAT, value }
end

-- One scene and what the steps made in it.
local function newRun(case: any): any
	-- An event keeps what reset() leaves, so each run starts with new ones, as Java's do.
	Pools.clear()
	local run: any = { elements = {}, kinds = case.kinds, listeners = {}, told = {}, counter = 0, state = {} }
	local graphics = host(case)
	run.graphics = graphics
	local app = MockApplication.new()
	function app.getType(): any
		return (Application.ApplicationType :: any)[case.type]
	end
	Core.app = app
	Core.input = MockInput.new()
	drawn.setup()
	local scene = Scene.new()
	Core.scene = scene
	run.scene = scene
	scene.marginLeft, scene.marginRight, scene.marginTop, scene.marginBottom = table.unpack(case.margins)

	local function idOf(element: any): number
		return (table.find(run.elements, element) or 0) - 1
	end

	local function text(value: any): string
		if value == nil then
			return "null"
		elseif type(value) ~= "table" then
			return tostring(value)
		elseif value[1] == FLOAT then
			return `f{bits(value[2])}`
		elseif Obj.instanceOf(value, Element) then
			return `e{idOf(value)}`
		elseif Obj.instanceOf(value, Vec2) then
			return `v{bits(value.x)},{bits(value.y)}`
		elseif
			KeyCode.a
			and getmetatable(value) == getmetatable(KeyCode.a :: any)
			and (KeyCode :: any)[value.name] == value
		then
			return `k{value.name}`
		end
		return value.name -- an enum's constant
	end
	run.text = text
	run.idOf = idOf

	local function tell(...: any)
		local parts = {}
		for i = 1, select("#", ...) do
			parts[i] = text((select(i, ...)))
		end
		table.insert(run.told, table.concat(parts, " "))
	end
	run.tell = tell

	table.insert(run.elements, scene.root)
	for i = 1, #case.kinds - 1 do
		local kind = case.kinds[i + 1]
		local e: any
		if kind == "group" then
			e = Group.new()
			function e.layout()
				tell("layout", i)
			end
			function e.childrenChanged()
				tell("childrenChanged", i)
			end
		elseif kind == "clipper" then
			e = Group.new()
			function e.draw(self: any)
				local clipped = self:clipBegin()
				tell("clip", i, clipped)
				if not clipped then
					return
				end
				local r = ScissorStack.peek()
				tell("scissor", F(r.x), F(r.y), F(r.width), F(r.height))
				Group.draw(self)
				self:clipEnd()
			end
		else
			e = Element.new()
			function e.layout()
				tell("layout", i)
			end
			function e.getPrefWidth(): number
				return 10 + i
			end
			function e.getPrefHeight(): number
				return 20 - i
			end
			function e.rotationChanged()
				tell("rotationChanged", i)
			end
			function e.draw(self: any)
				Element.draw(self)
				local t = Draw.trans().val
				tell(
					"draw",
					i,
					F(self.x),
					F(self.y),
					F(self.width),
					F(self.height),
					F(self.parentAlpha),
					F(t[1]),
					F(t[2]),
					F(t[4]),
					F(t[5]),
					F(t[7]),
					F(t[8])
				)
			end
			if kind == "toggle" then
				e.disabled = false
				function e.isDisabled(self: any): boolean
					return self.disabled
				end
				function e.setDisabled(self: any, disabled: boolean)
					self.disabled = disabled
				end
			end
		end
		table.insert(run.elements, e)
	end
	return run
end

-- Java's text of a written value, in the form text() gives.
local function wanted(value: any): string
	if value == nil or value == NULL then
		return "null"
	elseif type(value) ~= "table" then
		return tostring(value)
	elseif value[1] == "v" then
		return `v{value[2]},{value[3]}`
	end
	return `{value[1]}{value[2]}`
end

-- What an argument is.
local function argument(run: any, value: any): any
	if value == NULL then
		return nil
	elseif type(value) ~= "table" then
		return value
	end
	local kind, a = value[1], value[2]
	if kind == "f" then
		return float(a)
	elseif kind == "e" then
		return run.elements[a + 1]
	elseif kind == "v" then
		return Vec2.new(float(a), float(value[3]))
	elseif kind == "k" then
		return (KeyCode :: any)[a]
	elseif kind == "i" then
		return if a == NULL then nil else (Interp :: any)[a]
	elseif kind == "t" then
		return (Touchable :: any)[a]
	elseif kind == "l" then
		return run.listeners[a + 1]
	elseif kind == "c" then
		return Color.new(float(a), float(value[3]), float(value[4]), float(value[5]))
	elseif kind == "r" then
		run.counter = a + 1
		return function()
			run.tell("run", a)
		end
	elseif kind == "a" then
		return run.action(a)
	end
	error(`argument {kind}`)
end

local function arguments(run: any, values: { any }, from: number, count: number): { any }
	local out = {}
	for i = from, count do
		out[i - from + 1] = argument(run, values[i])
	end
	return out
end

local function newAction(run: any, spec: { any }): any
	local name = spec[1]
	local count = #spec
	local last
	if name == "rotateTo" or name == "color" then
		last = spec[count]
		count -= 1
	end
	local action = (Actions :: any)[name](table.unpack(arguments(run, spec, 2, count), 1, count - 1))
	if name == "rotateTo" then
		action:setUseShortestDirection(last)
	elseif name == "color" then
		action:setReverse(last)
	end
	return action
end

-- VectorsUi's of(): what a listener is told about its event.
local function eventParts(id: number, name: string, e: any, ...: any): ...any
	local parts = table.pack(name, id, ...)
	local more = table.pack(
		e.type,
		e.targetActor,
		e.listenerActor,
		e.relatedActor,
		F(e.stageX),
		F(e.stageY),
		e.pointer,
		e.keyCode,
		F(e.scrollAmountX),
		F(e.scrollAmountY),
		e.character,
		e.capture,
		e.handled,
		e:isTouchFocusCancel()
	)
	table.move(more, 1, more.n, parts.n + 1, parts)
	return table.unpack(parts, 1, parts.n + more.n)
end

local function noteListener(run: any, id: number, answers: number, trick: string, on: string): any
	local listener = InputListener.new()
	local function told(bit: number, name: string, e: any, ...: any): boolean
		run.tell(eventParts(id, name, e, ...))
		if on == e.type.name then
			if trick == "stop" then
				e:stop()
			elseif trick == "cancel" then
				e:cancel()
			elseif trick == "handle" then
				e:handle()
			elseif trick == "remove" then
				e.targetActor:remove()
			elseif trick == "focus" then
				e.listenerActor:requestKeyboard()
			elseif trick == "scroll" then
				e.listenerActor:requestScroll()
			elseif trick == "cancelTouch" then
				run.scene:cancelTouchFocus()
			elseif trick == "drop" then
				e.listenerActor:removeListener(listener)
			elseif trick == "except" then
				run.scene:cancelTouchFocusExcept(listener, e.listenerActor)
			end
		end
		return bit32.btest(answers, bit32.lshift(1, bit))
	end
	function listener.touchDown(_: any, e: any, x: number, y: number, pointer: number, button: any): boolean
		return told(0, "touchDown", e, F(x), F(y), pointer, button)
	end
	function listener.touchUp(_: any, e: any, x: number, y: number, pointer: number, button: any)
		told(0, "touchUp", e, F(x), F(y), pointer, button)
	end
	function listener.touchDragged(_: any, e: any, x: number, y: number, pointer: number)
		told(0, "touchDragged", e, F(x), F(y), pointer)
	end
	function listener.mouseMoved(_: any, e: any, x: number, y: number): boolean
		return told(1, "mouseMoved", e, F(x), F(y))
	end
	function listener.enter(_: any, e: any, x: number, y: number, pointer: number, from: any)
		told(0, "enter", e, F(x), F(y), pointer, from)
	end
	function listener.exit(_: any, e: any, x: number, y: number, pointer: number, to: any)
		told(0, "exit", e, F(x), F(y), pointer, to)
	end
	function listener.scrolled(_: any, e: any, x: number, y: number, amountX: number, amountY: number): boolean
		return told(2, "scrolled", e, F(x), F(y), F(amountX), F(amountY))
	end
	function listener.keyDown(_: any, e: any, key: any): boolean
		return told(3, "keyDown", e, key)
	end
	function listener.keyUp(_: any, e: any, key: any): boolean
		return told(4, "keyUp", e, key)
	end
	function listener.keyTyped(_: any, e: any, character: number): boolean
		return told(5, "keyTyped", e, character)
	end
	return listener
end

local function gestureListener(run: any, id: number, square: number): any
	local listener = ElementGestureListener.new(square, 1e6, 1e6, 0)
	function listener.touchDown(self: any, e: any, x: number, y: number, pointer: number, button: any)
		run.tell(eventParts(id, "touchDown", e, F(x), F(y), pointer, button, self:getTouchDownTarget()))
	end
	function listener.touchUp(_: any, e: any, x: number, y: number, pointer: number, button: any)
		run.tell(eventParts(id, "touchUp", e, F(x), F(y), pointer, button))
	end
	function listener.tap(_: any, e: any, x: number, y: number, count: number, button: any)
		run.tell(eventParts(id, "tap", e, F(x), F(y), count, button))
	end
	function listener.pan(_: any, e: any, x: number, y: number, dx: number, dy: number)
		run.tell(eventParts(id, "pan", e, F(x), F(y), F(dx), F(dy)))
	end
	function listener.fling(_: any, e: any, x: number, y: number, button: any)
		run.tell(eventParts(id, "fling", e, F(x), F(y), button))
	end
	function listener.zoom(_: any, e: any, from: number, to: number)
		run.tell(eventParts(id, "zoom", e, F(from), F(to)))
	end
	function listener.pinch(_: any, e: any, a: any, b: any, c: any, d: any)
		run.tell(eventParts(id, "pinch", e, a, b, c, d))
	end
	return listener
end

local function newListener(run: any, id: number, spec: { any }): any
	local kind = spec[4]
	if kind == "note" then
		return noteListener(run, id, spec[5], spec[6], spec[7])
	elseif kind == "click" then
		local enabled, check = spec[6], spec[7]
		local listener: any
		if spec[5] == "hand" then
			listener = HandCursorListener.new(function(): boolean
				return enabled
			end, check)
		elseif spec[5] == "ibeam" then
			listener = IbeamCursorListener.new()
		else
			listener = ClickListener.new()
		end
		function listener.clicked(_: any, _e: any, x: number, y: number)
			run.tell("clicked", id, F(x), F(y))
		end
		listener:setButton(if spec[8] == NULL then nil else (KeyCode :: any)[spec[8]])
		listener:setTapCountInterval(if spec[9] == 0 then 0 else 1e8)
		listener:setTapSquareSize(spec[10])
		listener.stop = spec[11]
		return listener
	elseif kind == "gesture" then
		return gestureListener(run, id, spec[5])
	elseif kind == "focus" then
		local listener = FocusListener.new()
		local function note(name: string, e: any, element: any, focused: boolean)
			run.tell("focus", id, name, element, focused, e.type, e.relatedActor, e.listenerActor)
			if focused and spec[5] == "gain" then
				e:cancel()
			end
		end
		function listener.keyboardFocusChanged(_: any, e: any, element: any, focused: boolean)
			note("keyboard", e, element, focused)
		end
		function listener.scrollFocusChanged(_: any, e: any, element: any, focused: boolean)
			note("scroll", e, element, focused)
		end
		return listener
	elseif kind == "change" then
		return ChangeListener.new(function(_: any, e: any, actor: any)
			run.tell("changed", id, actor, e.listenerActor)
		end)
	elseif kind == "resize" then
		local listener = ResizeListener.new()
		function listener.resized()
			run.tell("resized", id)
		end
		return listener
	end
	local listener = VisibilityListener.new()
	function listener.shown(): boolean
		run.tell("shown", id)
		return spec[5]
	end
	function listener.hidden(): boolean
		run.tell("hidden", id)
		return spec[5]
	end
	return listener
end

local function easy(run: any, id: number, e: any, name: string)
	local function plain()
		run.tell("easy", id)
	end
	if name == "dragged" then
		e:dragged(function(x: number, y: number)
			run.tell("easy", id, F(x), F(y))
		end)
	elseif name == "scrolled" then
		e:scrolled(function(x: number)
			run.tell("easy", id, F(x))
		end)
	elseif name == "clickedKey" then
		e:clicked(KeyCode.mouseRight, plain)
	elseif name == "clickedTweak" then
		e:clicked(function(listener: any)
			listener:setTapSquareSize(3)
		end, function(listener: any)
			run.tell("easy", id, F(listener:getTapSquareSize()))
		end)
	elseif name == "keyDown" then
		e:keyDown(function(key: any)
			run.tell("easy", id, key)
		end)
	elseif name == "keyDownKey" then
		e:keyDown(KeyCode.a, plain)
	else
		e[name](e, plain)
	end
	local listener = e:getListeners():peek()
	if Obj.instanceOf(listener, ClickListener) then
		listener:setTapCountInterval(1e8)
	end
	run.listeners[id + 1] = listener
end

local function setField(run: any, e: any, name: string, value: any)
	if name == "visible" then
		e.visibleField = value
	elseif name == "touchable" then
		e.touchableField = (Touchable :: any)[value]
	elseif name == "cullable" or name == "name" then
		e[name] = if value == NULL then nil else value
	elseif name == "culling" then
		if Obj.instanceOf(e, Group) then
			e:setCullingArea(if value == NULL then nil else Rect.new(value[1], value[2], value[3], value[4]))
		end
	elseif name == "disabled" then
		if value ~= NULL then
			e.disabled = value
		end
	elseif name == "update" then
		e:update(if value
			then function()
				e:moveBy(0.25, -0.5)
			end
			else nil)
	elseif name == "visibility" then
		e:visible(if value
			then function(): boolean
				run.counter += 1
				return (run.counter - 1) % 4 ~= 0
			end
			else nil)
	else
		e:touchable(if value
			then function(): any
				run.counter += 1
				return if (run.counter - 1) % 5 ~= 0 then Touchable.enabled else Touchable.childrenOnly
			end
			else nil)
	end
end

-- Does a step, returning what Java's returned, as text, or nil where it returns nothing.
local function step(run: any, spec: any): string
	local kind, on = spec[1], spec[2]
	local scene = run.scene
	if kind == "call" then
		local target = if on == "scene" then scene else run.elements[on + 1]
		local count = #spec
		local result = target[spec[3]](target, table.unpack(arguments(run, spec, 4, count), 1, count - 3))
		return run.text(if type(result) == "number" then run.number(result) else result)
	elseif kind == "input" then
		local count = #spec
		return run.text(scene[on](scene, table.unpack(arguments(run, spec, 3, count), 1, count - 2)))
	elseif kind == "act" then
		scene:act(float(on))
	elseif kind == "draw" then
		scene:draw()
	elseif kind == "listen" then
		local e = run.elements[on + 1]
		local listener = newListener(run, #run.listeners, spec)
		table.insert(run.listeners, listener)
		return tostring(if spec[3] then e:addCaptureListener(listener) else e:addListener(listener))
	elseif kind == "easy" then
		easy(run, #run.listeners, run.elements[on + 1], spec[3])
	elseif kind == "action" then
		local action = newAction(run, spec[3])
		run.elements[on + 1]:addAction(action)
		return action:toString()
	elseif kind == "set" then
		setField(run, run.elements[on + 1], spec[3], spec[4])
	elseif kind == "fire" then
		local event = if spec[3] == "resize" then SceneResizeEvent.new() else VisibilityEvent.new(spec[3] == "hide")
		return tostring(run.elements[on + 1]:fire(event))
	else
		local actions = run.elements[on + 1]:getActions()
		if actions.size > 0 then
			run.elements[on + 1]:removeAction(actions:first())
		end
	end
	return "null"
end

-- The state of an element, in SceneRun.state's order. The first 16 are floats.
local function stateOf(run: any, e: any): { any }
	local color, translation = e.color, e.translation
	local state: { any } = {
		e.x,
		e.y,
		e.width,
		e.height,
		e.originX,
		e.originY,
		e.scaleX,
		e.scaleY,
		e.rotation,
		translation.x,
		translation.y,
		color.r,
		color.g,
		color.b,
		color.a,
		e.parentAlpha,
	}
	for i = 1, 16 do
		state[i] = bits(state[i])
	end
	table.insert(state, e.visibleField)
	table.insert(state, e.touchableField.name)
	table.insert(state, e:needsLayout())
	table.insert(state, e:getScene() ~= nil)
	table.insert(state, if e.parent == nil then -1 else run.idOf(e.parent))
	table.insert(state, e:getActions().size)
	table.insert(state, e:getListeners().size)
	table.insert(state, e:getCaptureListeners().size)
	local children = {}
	if Obj.instanceOf(e, Group) then
		for _, child in e:getChildren() do
			table.insert(children, run.idOf(child))
		end
	end
	table.insert(state, table.concat(children, ","))
	return state
end

local function describe(value: any): string
	if type(value) ~= "table" or value == NULL then
		return wanted(value)
	elseif value[1] == "f" then
		return tostring(float(value[2]))
	end
	local parts = {}
	for i, part in value do
		parts[i] = describe(part)
	end
	return `[{table.concat(parts, " ")}]`
end

local STATE = string.split(
	"x y width height originX originY scaleX scaleY rotation translation.x translation.y r g b a parentAlpha visible "
		.. "touchable needsLayout inScene parent actions listeners captureListeners children",
	" "
)

local function checkRun(index: number)
	local case = vectors.runs[index]
	local run = newRun(case)
	function run.action(spec: any): any
		return newAction(run, spec)
	end
	local sceneState: any
	for i, written in case.steps do
		local spec, want, told, changed = written[1], written[2], written[3], written[4]
		local label = `scene {index}, step {i}: {describe(spec)}`
		run.told = {}
		-- A float or an int: Java's says which.
		function run.number(value: number): any
			return if type(want) == "table" then F(value) else value
		end
		Time.updateGlobal()
		local result = step(run, spec)
		for l, listener in run.listeners do
			if Obj.instanceOf(listener, ClickListener) and listener:isPressed() then
				run.tell(
					"click",
					l - 1,
					listener:isPressed(),
					listener:isOver(),
					listener:getTapCount(),
					listener:inTapSquare(),
					F(listener:getTouchDownX()),
					F(listener:getTouchDownY()),
					listener:getPressedPointer(),
					listener:getPressedButton()
				)
			end
		end
		for k = 1, math.max(#told, #run.told) do
			local line = told[k]
			local java
			if line ~= nil then
				local parts = {}
				for p = 1, #line do
					parts[p] = wanted(line[p])
				end
				java = table.concat(parts, " ")
			end
			assert.equal(run.told[k], java, `{label}: told {k}`)
		end
		assert.equal(result, wanted(want), `{label}: returned`)

		for _, entry in changed do
			entry[2][25] = table.concat(entry[2][25], ",")
			run.state[entry[1] + 1] = entry[2]
		end
		for e, element in run.elements do
			local got = stateOf(run, element)
			for k, value in run.state[e] do
				if got[k] ~= value then
					local a, b = got[k], value
					if k <= 16 then
						a, b = float(a), float(b)
					end
					error(`{label}: element {e - 1}'s {STATE[k]}: got {a}, Java {b}`, 0)
				end
			end
		end
		sceneState = written[5] or sceneState
		local scene = run.scene
		assert.equal(run.text(scene:getKeyboardFocus()), wanted(sceneState[1]), `{label}: keyboard focus`)
		assert.equal(run.text(scene:getScrollFocus()), wanted(sceneState[2]), `{label}: scroll focus`)
		assert.equal(run.text(scene:getHoverElement()), wanted(sceneState[3]), `{label}: hover`)
		assert.equal(scene.touchFocuses.size, sceneState[4], `{label}: touch focuses`)
		assert.equal(run.graphics.requests, sceneState[5], `{label}: requests`)
		assert.equal(run.graphics.cursorName, sceneState[6], `{label}: cursor`)
	end
end

for i in vectors.runs do
	tests[`a scene does what Java's does: {i}`] = function()
		hosted(function()
			checkRun(i)
		end)
	end
end

local function sameBits(got: { number }, want: { number }, label: string)
	assert.equal(#got, #want, label)
	for i, value in got do
		if bits(value) ~= want[i] then
			error(`{label}, number {i}: got {value}, Java {float(want[i])}`, 0)
		end
	end
end

local function floats(values: { number }): { number }
	local out = {}
	for i, value in values do
		out[i] = float(value)
	end
	return out
end

tests["a viewport's math is Java's"] = function()
	hosted(function()
		for i, case in vectors.viewports do
			local width, height, center, bounds, args, results, ints = table.unpack(case)
			local label = `viewport {i}`
			host({ width = width, height = height })
			local units, cx, cy, tx, ty, sx, sy, x, y, ax, ay, aw, ah = table.unpack(floats(args))
			local view = ScreenViewport.new()
			view:setUnitsPerPixel(units)
			view:update(width, height, center)
			if not center then
				view:getCamera().position:set(cx, cy)
				view:apply()
			end
			if bounds ~= NULL then
				view:setScreenBounds(table.unpack(bounds))
			end
			local m = Mat.new():translate(tx, ty):scale(sx, sy)
			local a = view:unproject(Vec2.new(x, y))
			local b = view:project(Vec2.new(x, y))
			local c = view:toScreenCoordinates(Vec2.new(x, y), m)
			local scissor = Rect.new()
			view:calculateScissors(m, Rect.new(ax, ay, aw, ah), scissor)
			local camera = view:getCamera()
			sameBits({
				a.x,
				a.y,
				b.x,
				b.y,
				c.x,
				c.y,
				scissor.x,
				scissor.y,
				scissor.width,
				scissor.height,
				view:getWorldWidth(),
				view:getWorldHeight(),
				view:getUnitsPerPixel(),
				camera.width,
				camera.height,
				camera.position.x,
				camera.position.y,
			}, results, label)
			local got = {
				view:getScreenX(),
				view:getScreenY(),
				view:getScreenWidth(),
				view:getScreenHeight(),
				view:getLeftGutterWidth(),
				view:getRightGutterX(),
				view:getRightGutterWidth(),
				view:getBottomGutterHeight(),
				view:getTopGutterY(),
				view:getTopGutterHeight(),
			}
			assert.equal(table.concat(got, " "), table.concat(ints, " "), label)
		end
	end)
end

local function sizesOf(d: any): { number }
	return {
		d:getLeftWidth(),
		d:getRightWidth(),
		d:getTopHeight(),
		d:getBottomHeight(),
		d:getMinWidth(),
		d:getMinHeight(),
	}
end

local SETTERS = { "setLeftWidth", "setRightWidth", "setTopHeight", "setBottomHeight", "setMinWidth", "setMinHeight" }

tests["the drawables are Java's"] = function()
	hosted(function()
		local texture = Texture.new("white", 40, 30)
		for i, case in vectors.drawables do
			local label = `drawable {i}, {case.kind}, {case.tweak}`
			Scl.setProduct(float(case.scale))
			local list = drawn.setup()
			local own = float(case.own)
			local cut, nine, pads = case.cut, case.nine, case.pads
			local c = floats(case.colors)
			local color, tint = Color.new(c[1], c[2], c[3], c[4]), Color.new(c[5], c[6], c[7], c[8])
			local region = TextureRegion.newInt(texture, cut[1], cut[2], cut[3], cut[4])
			local patch = NinePatch.new(region, nine[1], nine[2], nine[3], nine[4])
			patch:setPadding(pads[1], pads[2], pads[3], pads[4])
			local kind, tweak = case.kind, case.tweak
			local d: any
			if kind == "base" then
				d = BaseDrawable.new()
			elseif kind == "region" then
				d = TextureRegionDrawable.new(region)
			elseif kind == "scaledRegion" then
				d = TextureRegionDrawable.new(region, own)
			elseif kind == "nine" then
				d = NinePatchDrawable.new(patch)
			elseif kind == "scaledNine" then
				d = ScaledNinePatchDrawable.new(patch)
			else
				d = ScaledNinePatchDrawable.new(patch, own)
			end
			sameBits(sizesOf(d), case.before, `{label}: before`)
			assert.equal(d:toString(), case.unnamed, label)
			if i % 2 == 1 then
				d:setName(`d{i - 1}`)
			end
			for k, size in case.sizes do
				if size >= 0 then
					d[SETTERS[k]](d, size)
				end
			end
			local isPatch = Obj.instanceOf(d, NinePatchDrawable)
			if tweak == "copy" then
				d = (getmetatable(d) :: any).new(d)
			elseif tweak == "baseCopy" then
				d = BaseDrawable.new(d)
			elseif tweak == "tint" or (tweak == "tint4" and isPatch) then
				d = d:tint(tint)
			elseif tweak == "tint4" then
				d = d:tint(tint.r, tint.g, tint.b, tint.a)
			elseif tweak == "set" and isPatch then
				d:setPatch(NinePatch.new(patch, tint))
			elseif tweak == "set" then
				d:set(TextureRegion.newInt(texture, 0, 0, 7, 9))
			end
			local at = floats(case.at)
			Draw.color(color)
			d:draw(at[1], at[2], at[5], at[6])
			local transforms = TransformDrawable.instanceOf(d)
			assert.equal(transforms, case.transforms, label)
			if transforms then
				d:draw(table.unpack(at))
			end
			sameBits(sizesOf(d), case.after, `{label}: after`)
			assert.equal(d:toString(), case.name, label)
			assert.equal(bits(d:imageSize()), case.imageSize, `{label}: imageSize`)
			assert.equal(drawn.difference(list, case.drawn), nil, `{label}: drawn`)
		end
	end)
end

return tests
