--!strict
-- Rodustry: original file (GPL-3.0).
-- MapView, with GridImage, Scl, Binding and the tools' own settings, against data/upstream/vectors/mapview.json
-- (VectorsUi.java's mapView()): upstream's own view, given random clicks, drags, keys and gestures with real tools on real
-- maps. After each step: the map, the view's numbers, where a point projects to, and now and then what it draws.

local fs = require("@lune/fs")
local assert = require("../../assert")
local drawn = require("../../drawn")
local json = require("../../../tools/json")
local tiletext = require("../../tiletext")
local Binding = require("../../../src/core/input/Binding")
local Core = require("../../../src/core/arc/Core")
local EditorTool = require("../../../src/core/editor/EditorTool")
local GestureDetector = require("../../../src/core/arc/input/GestureDetector")
local KeyBind = require("../../../src/core/arc/input/KeyBind")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local MapEditor = require("../../../src/core/editor/MapEditor")
local MapView = require("../../../src/core/editor/MapView")
local Mathf = require("../../../src/core/arc/math/Mathf")
local MockApplication = require("../../../src/core/arc/mock/MockApplication")
local MockGraphics = require("../../../src/core/arc/mock/MockGraphics")
local MockInput = require("../../../src/core/arc/mock/MockInput")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local Scl = require("../../../src/core/arc/scene/ui/layout/Scl")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")

local vectors = json.decode(fs.readFile("data/upstream/vectors/mapview.json"))
local float = Num.intBitsToFloat

local function bits(value: number): number
	return Num.floatToRawIntBits(value) % 4294967296
end

local tests: { [string]: () -> () } = {}

tests["the scale is Java's"] = function()
	local app, graphics = Core.app, Core.graphics
	local ok, err = pcall(function()
		for i, case in vectors.scales do
			local kind, density, addition, product, amount, scaled, scale = table.unpack(case)
			local host = MockApplication.new()
			host.getType = function(): any
				return host.ApplicationType[kind]
			end
			Core.app = host
			Core.graphics = MockGraphics.new()
			Core.graphics.getDensity = function(): number
				return float(density)
			end
			Scl.setAddition(float(addition))
			Scl.setProduct(float(product))
			assert.equal(bits(Scl.scl(float(amount))), scaled, `case {i}`)
			assert.equal(bits(Scl.scl()), scale, `case {i}`)
		end
	end)
	Core.app, Core.graphics = app, graphics
	Scl.setAddition(0)
	Scl.setProduct(1)
	if not ok then
		error(err, 0)
	end
end

tests["the bindings are Java's, in its order"] = function()
	Binding.init()
	local count = 0
	for _, binding in Binding :: any do
		if KeyBind.instanceOf(binding) then
			count += 1
		end
	end
	assert.equal(count, #vectors.bindings)
	local first = KeyBind.all:indexOf(Binding.moveX)
	local function nameOf(code: any): string?
		return if code == nil then nil else code.name
	end
	for i, want in vectors.bindings do
		local bind = KeyBind.all:get(first + i - 1)
		local default = bind.defaultValue
		local axis = KeyBind.Axis.instanceOf(default)
		assert.equal(bind.name, want[1])
		assert.equal(bind.category, want[2], want[1])
		assert.equal(axis, want[3], want[1])
		assert.equal(nameOf(if axis then default.key else default), want[4], want[1])
		assert.equal(nameOf(if axis then default.min else nil), want[5], want[1])
		assert.equal(nameOf(if axis then default.max else nil), want[6], want[1])
	end
end

tests["the tools and brushes are Java's"] = function()
	assert.equal(#EditorTool.all, #vectors.tools)
	for i, want in vectors.tools do
		local tool = EditorTool.all[i]
		assert.equal(tool.name, want[1])
		assert.equal(tool.ordinal, i - 1)
		assert.equal(tool.key.name, want[2], want[1])
		assert.equal(table.concat(tool.altModes, " "), table.concat(want[3], " "), want[1])
		assert.equal(tool.edit, want[4], want[1])
		assert.equal(tool.draggable, want[5], want[1])
	end
	assert.equal(#MapEditor.brushSizes, #vectors.brushes)
	for i, size in vectors.brushes do
		assert.equal(MapEditor.brushSizes[i], float(size))
	end
end

-- An element that only knows what it is inside.
local function element(parent: any?): any
	return {
		isDescendantOf = function(_: any, other: any): boolean
			return parent ~= nil and other == parent
		end,
	}
end

local content: any = nil

local function withContent(fn: () -> ())
	if content == nil or Vars.content ~= content then
		Vars.init()
		content = Vars.content
		content:createBaseContent()
		content:init()
	end
	local old = { Core.batch, Core.camera, Core.atlas, Core.input, Core.scene, Core.app, Vars.ui, Vars.editor, Time.delta }
	local world = Vars.world
	local ok, err = pcall(fn)
	Core.batch, Core.camera, Core.atlas, Core.input, Core.scene, Core.app =
		old[1], old[2], old[3], old[4], old[5], old[6]
	Vars.ui, Vars.editor, Time.delta = old[7], old[8], old[9]
	Vars.world = world
	Vars.mobile = false
	Scl.setProduct(1)
	for _, tool in EditorTool.all do
		tool.mode = -1
	end
	if not ok then
		error(err, 0)
	end
end

-- Performs one step.
local function run(view: any, scene: any, did: { any })
	local editor, listener, keyboard = Vars.editor, view.listener, Core.input:getKeyboard()
	local kind = did[1]
	if kind == "drag" then
		listener:touchDragged(nil, float(did[2]), float(did[3]), 0)
	elseif kind == "up" then
		listener:touchUp(nil, float(did[2]), float(did[3]), 0, KeyCode[did[4]])
	elseif kind == "move" then
		scene.scrollFocus = nil
		listener:mouseMoved(nil, float(did[2]), float(did[3]))
		-- Java's view isn't in a scene there, so it asks for nothing.
		assert.equal(scene.scrollFocus, view)
		scene.scrollFocus = scene.before
	elseif kind == "down" then
		assert.equal(listener:touchDown(nil, float(did[2]), float(did[3]), did[4], KeyCode[did[5]]), did[6])
	elseif kind == "pan" then
		assert.equal(view:pan(0, 0, float(did[2]), float(did[3])), false)
	elseif kind == "zoom" then
		assert.equal(view:zoom(float(did[2]), float(did[3])), false)
	elseif kind == "act" then
		for _, key in did[2] do
			if key[2] then
				keyboard:keyDown(KeyCode[key[1]])
			else
				keyboard:keyUp(KeyCode[key[1]])
			end
		end
		if float(did[3]) ~= 0 then
			keyboard:scrolled(0, float(did[3]))
		end
		Time.delta = float(did[4])
		view:act(Time.delta)
		keyboard:postUpdate()
	elseif kind == "focus" then
		scene.keyboardFocus = scene.focuses[did[2]]
		scene.scrollFocus = if did[3] then view else scene.focuses.other
		scene.before = scene.scrollFocus
		scene.hovered = if did[4] then view else scene.focuses.other
		Vars.ui.dialogShown = did[5]
		Vars.ui.consoleShown = did[6]
	elseif kind == "center" then
		view:center()
	elseif kind == "grid" then
		view:setGrid(not view:isGrid())
	else
		assert.equal(kind, "tool")
		local tool: any = (EditorTool :: any)[did[2]]
		tool.mode = did[3]
		view:setTool(tool)
		assert.equal(view:getTool(), tool)
		editor.drawBlock = Vars.content:block(did[4])
		editor.brushSize = float(did[5])
	end
end

local FIELDS = { "offsetx", "offsety", "zoomField", "mousex", "mousey" }
local PLACES = { "lastx", "lasty", "startx", "starty" }

for m, case in vectors.views do
	tests[`clicks, drags, keys and drawing: view {m}`] = function()
		withContent(function()
			local list = drawn.setup()
			Core.input = MockInput.new()
			Core.app = MockApplication.new()
			Vars.mobile = case.mobile
			Scl.setProduct(float(case.scale))
			Mathf.rand:setSeed(m - 1)

			local dialog: any = {}
			local ui: any = { editor = dialog, consolefrag = {}, resets = 0, dialogShown = true, consoleShown = false }
			function dialog.resetSaved()
				ui.resets += 1
			end
			function dialog.isShown(): boolean
				return ui.dialogShown
			end
			function ui.consolefrag.shown(): boolean
				return ui.consoleShown
			end
			Vars.ui = ui
			local scene: any = { marginLeft = case.margins[1], marginBottom = case.margins[2] }
			scene.focuses = { other = element(), inside = element(dialog), field = element() }
			function scene.getKeyboardFocus(): any
				return scene.keyboardFocus
			end
			function scene.hasField(): boolean
				return scene.keyboardFocus == scene.focuses.field
			end
			function scene.getScrollFocus(): any
				return scene.scrollFocus
			end
			function scene.setScrollFocus(_: any, focus: any)
				scene.scrollFocus = focus
			end
			function scene.getHoverElement(): any
				return scene.hovered
			end
			Core.scene = scene

			local editor = MapEditor.new()
			Vars.editor = editor
			tiletext.withRenderer(function()
				local maps: { { number } } = {}
				editor.renderer.draw = function(_: any, x: number, y: number, width: number, height: number)
					table.insert(maps, { x, y, width, height })
				end
				editor:beginEdit(case.width, case.height)

				local view = MapView.new()
				assert.equal(getmetatable(Core.input:getInputProcessors():first()), GestureDetector)
				view:setBounds(float(case.bounds[1]), float(case.bounds[2]), float(case.bounds[3]), float(case.bounds[4]))

				for i, step in case.steps do
					local words = {}
					for _, part in step.did do
						table.insert(words, if type(part) == "table" then "..." else tostring(part))
					end
					local label = `step {i - 1}: {table.concat(words, " ")}`
					local ok, err = pcall(run, view, scene, step.did)
					if not ok then
						error(`{label}: {err}`, 0)
					end
					assert.equal(Obj.hashCode(tiletext.world()), step.map, `{label}: the map`)

					local at = step.at
					local p = view:project(float(at[1]), float(at[2]))
					assert.equal(p.x, at[3], `{label}: project's x`)
					assert.equal(p.y, at[4], `{label}: project's y`)
					local v = view:unproject(at[3], at[4])
					assert.equal(bits(v.x), at[5], `{label}: unproject's x`)
					assert.equal(bits(v.y), at[6], `{label}: unproject's y`)

					if step.picture ~= nil then
						list:clear()
						table.clear(maps)
						view:draw()
						assert.equal(#maps, #step.picture.maps, `{label}: the map's own picture`)
						for k, map in step.picture.maps do
							for c = 1, 4 do
								assert.equal(bits(maps[k][c]), map[c], `{label}: the map's own picture`)
							end
						end
						assert.equal(drawn.difference(list, step.picture.drawn), nil, `{label}: drawn`)
					end

					for k, name in FIELDS do
						assert.equal(bits(view[name]), step.numbers[k], `{label}: {name}`)
					end
					for k, name in PLACES do
						assert.equal(view[name], step.numbers[k + #FIELDS], `{label}: {name}`)
					end
					local state = step.state
					assert.equal(view.tool.name, state[1], `{label}: tool`)
					assert.equal(if view.lastTool then view.lastTool.name else nil, state[2], `{label}: lastTool`)
					assert.equal(view.drawing, state[3], `{label}: drawing`)
					assert.equal(editor.drawBlock.name, state[4], `{label}: drawBlock`)
					assert.equal(editor:canUndo(), state[5], `{label}: canUndo`)
					assert.equal(ui.resets, state[6], `{label}: resetSaved`)
				end
			end)
		end)
	end
end

return tests
