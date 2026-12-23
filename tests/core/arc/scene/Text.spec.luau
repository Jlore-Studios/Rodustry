--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.scene.ui's widgets with text, arc.scene.utils.Elem, and what Table, Cell, Scene and ButtonGroup make of them, against
-- Java's results in data/upstream/vectors/widgets-text.json (tools/extract/VectorsUiWidgets.java, whose header says how it's
-- written): scripts of random calls, keys, touches and frames, which tests/widgets.luau runs. The fonts are made up: the
-- file has them.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local scenes = require("../../../scenes")
local widgets = require("../../../widgets")
local Actions = require("../../../../src/core/arc/scene/actions/Actions")
local Application = require("../../../../src/core/arc/Application")
local Button = require("../../../../src/core/arc/scene/ui/Button")
local ByteArrayInputStream = require("../../../../src/core/java/ByteArrayInputStream")
local Character = require("../../../../src/core/java/Character")
local CheckBox = require("../../../../src/core/arc/scene/ui/CheckBox")
local Color = require("../../../../src/core/arc/graphics/Color")
local Core = require("../../../../src/core/arc/Core")
local Dialog = require("../../../../src/core/arc/scene/ui/Dialog")
local Elem = require("../../../../src/core/arc/scene/utils/Elem")
local Fi = require("../../../../src/core/arc/files/Fi")
local Font = require("../../../../src/core/arc/graphics/g2d/Font")
local I18NBundle = require("../../../../src/core/arc/util/I18NBundle")
local ImageButton = require("../../../../src/core/arc/scene/ui/ImageButton")
local Interp = require("../../../../src/core/arc/math/Interp")
local KeyCode = require("../../../../src/core/arc/input/KeyCode")
local Label = require("../../../../src/core/arc/scene/ui/Label")
local Num = require("../../../../src/core/java/Num")
local Scene = require("../../../../src/core/arc/scene/Scene")
local ScrollPane = require("../../../../src/core/arc/scene/ui/ScrollPane")
local Slider = require("../../../../src/core/arc/scene/ui/Slider")
local TextArea = require("../../../../src/core/arc/scene/ui/TextArea")
local TextButton = require("../../../../src/core/arc/scene/ui/TextButton")
local TextField = require("../../../../src/core/arc/scene/ui/TextField")
local TextureAtlas = require("../../../../src/core/arc/graphics/g2d/TextureAtlas")
local Time = require("../../../../src/core/arc/util/Time")
local Timer = require("../../../../src/core/arc/util/Timer")
local Touchable = require("../../../../src/core/arc/scene/event/Touchable")
local Vec2 = require("../../../../src/core/arc/math/geom/Vec2")

local VECTORS = "data/upstream/vectors/widgets-text.json"

local f32 = Num.f32
local tell = scenes.tell
local flags, isOf, leaf, made, objects, styleOf, value =
	widgets.flags, widgets.isOf, widgets.leaf, widgets.made, widgets.objects, widgets.styleOf, widgets.value

local LabelStyle = (Label :: any).LabelStyle
local TextButtonStyle = (TextButton :: any).TextButtonStyle
local TextFieldStyle = (TextField :: any).TextFieldStyle
local ButtonStyle = (Button :: any).ButtonStyle
local Filter = (TextField :: any).TextFieldFilter
local STYLES = {
	LabelStyle,
	TextButtonStyle,
	(CheckBox :: any).CheckBoxStyle,
	TextFieldStyle,
	(Dialog :: any).DialogStyle,
	(ImageButton :: any).ImageButtonStyle,
	(ScrollPane :: any).ScrollPaneStyle,
	(Slider :: any).SliderStyle,
	ButtonStyle,
}

local KEYS = {
	KeyCode.left,
	KeyCode.right,
	KeyCode.home,
	KeyCode["end"],
	KeyCode.up,
	KeyCode.down,
	KeyCode.v,
	KeyCode.c,
	KeyCode.x,
	KeyCode.a,
	KeyCode.z,
	KeyCode.insert,
	KeyCode.forwardDel,
	KeyCode.escape,
	KeyCode.back,
	KeyCode.b,
	KeyCode.enter,
} :: { any }
local MODIFIERS = {
	{},
	{ KeyCode.controlLeft },
	{ KeyCode.shiftLeft },
	{ KeyCode.shiftRight, KeyCode.controlRight },
	{ KeyCode.altLeft, KeyCode.controlLeft },
	{ KeyCode.shiftLeft },
	{ KeyCode.sym },
	{},
} :: { any }

-- A step of the scripts: tests/widgets.luau's.
type Step = any

local function checked(on: boolean)
	tell("checked", on)
end
local function entered(s: string)
	tell("entered", s)
end
local function pressed()
	tell("run")
end
local function tint(): any
	return Color.new(1, 0.5, 0.25, 0.75)
end
local function provided(o: Step): () -> any
	return function(): any
		tell("prov")
		return if flags[2] then o.text else o.other
	end
end

local function dialog(o: Step): any
	local a, m = o.a, o.m
	local d: any
	if m == 0 then
		d = Dialog.new()
	elseif m < 4 then
		d = Dialog.new(o.text)
	else
		d = Dialog.new(o.text, styleOf(o, STYLES[5]))
	end
	d:setMovable(a[0] < 60)
	d:setResizable(a[1] < 70)
	d:setModal(a[2] < 70)
	d:setCentered(a[3] < 50)
	d.cont:add(TextField.new(o.other))
	d.cont:row()
	if m % 3 == 0 then
		d.cont:pane(Label.new(o.text))
	else
		d.cont:add(leaf(o, 1))
	end
	d.buttons:button("ok", function()
		d:hide()
	end)
	local id = #objects
	if m % 2 == 0 then
		d:shown(function()
			tell("shown", id)
		end)
	else
		d:resizedShown(function()
			tell("resizedShown", id)
		end)
	end
	d:hidden(function()
		tell("hidden", id)
	end)
	d:resized(m % 4 == 0, function()
		tell("resized", id)
	end)
	if m < 3 then
		d:closeOnBack(function()
			tell("back", id)
		end)
	elseif m < 6 then
		d:closeOnBack()
	end
	return d
end

local makers: { [number]: (o: Step, m: number) -> any } = {}
makers[0] = function(o, m)
	if m < 3 then
		return Label.new(o.text)
	elseif m < 6 then
		return Label.new(o.text, styleOf(o, LabelStyle))
	end
	return if m == 6 then Label.new(provided(o)) else Label.new(nil)
end
makers[1] = function(o, m)
	return if m < 4 then TextButton.new(o.text) else TextButton.new(o.text, styleOf(o, TextButtonStyle))
end
makers[2] = function(o, m)
	return if m < 4 then CheckBox.new(o.text) else CheckBox.new(o.text, styleOf(o, STYLES[3]))
end
makers[3] = function(o, m)
	if m == 0 then
		return TextField.new()
	end
	return if m < 4 then TextField.new(o.text) else TextField.new(o.text, styleOf(o, TextFieldStyle))
end
makers[4], makers[5] = makers[3], makers[3]
makers[6] = function(o, m)
	return if m < 4 then TextArea.new(o.text) else TextArea.new(o.text, styleOf(o, TextFieldStyle))
end
makers[7] = makers[6]
makers[8] = function(o, m)
	return ScrollPane.new(made(if m % 2 == 0 then TextField.new(o.text) else Label.new(o.text)))
end
makers[9] = dialog

local function half(o: Step): number
	return f32(o.a[0] / 2)
end
local function scale(o: Step): number
	return f32(0.5 + f32(o.a[0] / 80))
end

local factories: { [number]: (t: any, o: Step, m: number) -> any } = {}
local function off(o: Step): () -> any
	return function(): any
		return if flags[3] then o.other else "off"
	end
end
factories[0] = function(t, o)
	return t:label(off(o))
end
factories[1] = function(t, o)
	return t:labelWrap(off(o))
end
factories[2] = function(t, o)
	return t:labelWrapString(o.text)
end
factories[3] = function(t, o)
	return t:add(o.text)
end
factories[4] = function(t, o)
	return t:add(o.text, scale(o))
end
factories[5] = function(t, o)
	return t:add(o.text, styleOf(o, LabelStyle), scale(o))
end
factories[6] = function(t, o)
	return t:add(o.text, tint(), scale(o))
end
factories[7] = function(t, o)
	return t:add(o.text, styleOf(o, LabelStyle))
end
factories[8] = function(t, o)
	return t:add(o.text, tint())
end
factories[9] = function(t, o, m)
	return t:check(o.text, if m == 0 then nil else checked)
end
factories[10] = function(t, o, m)
	return t:check(o.text, m < 4, checked)
end
factories[11] = function(t, o, m)
	return t:check(o.text, half(o), m < 4, checked)
end
factories[12] = function(t, o, m)
	return t:button(o.text, if m == 0 then nil else pressed)
end
factories[13] = function(t, o)
	return t:button(o.text, styleOf(o, TextButtonStyle), pressed)
end
factories[14] = function(t, o)
	return t:field(o.text, entered)
end
factories[15] = function(t, o)
	return t:fieldFilter(o.text, Filter.digitsOnly, entered)
end
factories[16] = function(t, o)
	return t:field(o.text, styleOf(o, TextFieldStyle), entered)
end
factories[17] = function(t, o)
	return t:area(o.text, entered)
end
factories[18] = function(t, o)
	return t:area(o.text, styleOf(o, TextFieldStyle), entered)
end
factories[19] = function(t, o)
	return t:buttonRow(o.text, o.d, pressed)
end
factories[20] = function(t, o)
	return t:button(o.text, o.d, pressed)
end
factories[21] = function(t, o)
	return t:button(o.text, o.d, half(o), pressed)
end
factories[22] = function(t, o)
	return t:button(o.text, o.d, styleOf(o, TextButtonStyle), half(o), pressed)
end
factories[23] = function(t, o)
	return t:button(o.text, o.d, styleOf(o, TextButtonStyle), pressed)
end
factories[24] = function(t, o)
	return t:buttonCenter(o.text, o.d, half(o), pressed)
end
factories[25] = function(t, o)
	return t:buttonCenter(o.text, o.d, pressed)
end
factories[26] = function(t, o)
	return t:buttonCenter(o.text, o.d, styleOf(o, TextButtonStyle), half(o), pressed)
end
factories[27] = function(t, o)
	return t:add(Elem.newCheck(o.text, checked))
end
factories[28] = function(t, o)
	return t:add(Elem.newButton(o.text, pressed))
end
factories[29] = function(t, o, m)
	return t:add(Elem.newButton(o.text, styleOf(o, TextButtonStyle), if m == 0 then nil else pressed))
end
factories[30] = function(t, o, m)
	return t:add(Elem.newImageButton(o.d, if m == 0 then nil else pressed))
end
factories[31] = function(t, o, m)
	return t:add(Elem.newImageButton(o.d, half(o), if m == 0 then nil else pressed))
end
factories[32] = function(t, o, m)
	return t:add(Elem.newImageButton(styleOf(o, STYLES[6]), o.d, half(o), if m == 0 then nil else pressed))
end
factories[33] = function(t, o, m)
	return t:add(Elem.newImageButton(o.d, half(o), tint(), if m == 0 then nil else pressed))
end
factories[34] = function(t, o, m)
	return t:add(Elem.newField(o.text, if m == 0 then nil else entered))
end
local function units(s: string): number
	return utf8.len(s) :: number
end
factories[35] = function(t, o)
	return t:field(o.text, entered):valid(function(s: string): boolean
		return units(s) < 6
	end)
end
for k = 36, 39 do
	factories[k] = factories[14]
end

local function group(o: Step): any
	return objects[2 + o.m % 2]
end

local onCells: { [number]: (c: any, o: Step, m: number) -> any } = {}
onCells[0] = function(c)
	return c:valid(function(s: string): boolean
		return string.find(s, "a", 1, true) == nil
	end)
end
onCells[1] = function(c, _o, m)
	return c:maxTextLength(m * 2)
end
onCells[2] = function(c)
	return c:wrap()
end
onCells[3] = function(c, _o, m)
	return c:wrap(m < 4)
end
onCells[4] = function(c, _o, m)
	return c:ellipsis(m < 5)
end
onCells[5] = function(c, _o, m)
	return c:labelAlign(widgets.ALIGNS[m + 1])
end
onCells[6] = function(c, _o, m)
	return c:labelAlign(widgets.ALIGNS[m + 1], widgets.ALIGNS[(m + 4) % 8 + 1])
end
onCells[7] = function(c, _o, m)
	return c:wrapLabel(m < 4)
end
onCells[8] = function(c, o)
	return c:fontScale(scale(o))
end
onCells[9] = function(c, o, m)
	if m == 0 then
		return c:style(nil)
	elseif isOf(o.on, Label) then
		return c:style(styleOf(o, LabelStyle))
	end
	return c:style(styleOf(o, if isOf(o.on, ScrollPane) then STYLES[7] else ButtonStyle))
end
onCells[10] = function(c, o)
	return c:tooltip(o.text)
end
onCells[11] = function(c, o, m)
	return c:tooltip(o.text, m < 4)
end
onCells[12] = function(c, o)
	return c:group(group(o))
end
onCells[13] = function(c, _o, m)
	return c:checked(m < 4)
end
onCells[14] = function(c, o)
	return c:minWidth(o.a[0])
end

local ops: { [string]: (o: Step) -> any } = {}

ops["@make"] = function(o)
	local e = makers[o.k](o, o.m)
	if isOf(e, Dialog) and o.m % 2 == 0 then
		made(e)
	else
		widgets.place(o, e)
	end
	return value(e)
end
ops["@into"] = function(o)
	if o.m % 3 == 0 then
		o.on:row()
	end
	local c = factories[o.k](o.on, o, o.m)
	if isOf(c:get(), TextArea) then
		c:minSize(70, 110)
	end
	made(c:get())
	return value(c:get())
end
ops["@cell"] = function(o)
	local c = o.on.parent:getCell(o.on)
	return onCells[o.k](c, o, o.m) == c
end
ops["@grow"] = function(o)
	o.on:setSize(200, 160)
	return ""
end
ops["@low"] = function(o)
	local h = 30
	repeat
		o.on:setSize(f32(60 + o.a[0]), h)
		h += 2
	until o.on:getLinesShowing() >= 2
	return tostring(o.on:getLinesShowing())
end
ops["@text"] = function(o)
	o.on:setText(o.text)
	return ""
end
ops["@plain"] = function(o)
	local d = Dialog.new(o.text)
	d:setResizable(true)
	d.cont:add(widgets.leaf(o, 1))
	made(d)
	return `{d:isMovable()} {d:isModal()} {d:isCentered()} {value(d:show())}`
end
ops["@window"] = function(o)
	local d, k, m, a = o.on, o.k, o.m, o.a
	d:setMovable(k % 2 == 0)
	d:setResizable(k % 4 ~= 1)
	d:setModal(m % 2 == 0)
	d:setCentered(k == 7)
	d:setKeepWithinStage(m % 4 < 3)
	d.touchableField = if m < 5 then Touchable.enabled elseif m == 5 then Touchable.childrenOnly else Touchable.disabled
	d:setBounds(f32(a[0] * 3), f32(a[1] * 2), f32(150 + a[2]), f32(120 + a[3]))
	return ""
end
ops["@hitOut"] = function(o)
	return value(o.on:hit(o.x, o.y, o.m < 4))
end
ops["@drag"] = function(o)
	local d, k, m, sx, sy = o.on, o.k, o.m, o.x, o.y
	local w, h = d:getWidth(), d:getHeight()
	local at = d:localToStageCoordinates(
		Vec2.new(
			if k < 2 then 1 elseif k < 5 then f32(w - 1) else f32(w / 2),
			if m < 3 then 1 elseif m < 5 then f32(h - 3) else f32(h / 2)
		)
	)
	local x, y = Num.toInt(at.x), Num.toInt(at.y)
	local scene: any = Core.scene
	scenes.pointer.x, scenes.pointer.y = x, y
	local function place(): string
		return scenes.bits(d.x, d.y, d:getWidth(), d:getHeight())
	end
	local told = `{scene:touchDown(x, y, 0, KeyCode.mouseLeft)} {d:isDragging()}`
	scene:touchDragged(x + Num.idiv(sx, 2), y + Num.idiv(sy, 2), 0)
	told ..= " " .. place()
	scene:touchDragged(x + sx, y + sy, 0)
	told ..= " " .. place()
	scene:touchUp(x + sx, y + sy, 0, KeyCode.mouseLeft)
	return `{told} {d:isDragging()}`
end
ops["@keys"] = function(o)
	scenes.pointer.keys = MODIFIERS[o.k + 1]
	return ""
end
ops["@keyDown"] = function(o)
	return Core.scene:keyDown(KEYS[o.x + 1])
end
ops["@keyUp"] = function(o)
	return Core.scene:keyUp(KEYS[o.x + 1])
end
ops["@typed"] = function(o)
	local focused: any = Core.scene:getKeyboardFocus()
	if focused ~= nil and isOf(focused, TextField) then
		focused.lastChangeTime = if o.m < 5 then 0 else 2 ^ 60
	end
	return Core.scene:keyTyped(o.x)
end
ops["@listener"] = function(o)
	local field, m = o.on, o.m
	if m < 2 then
		field:setTextFieldListener(function(f: any, c: number)
			tell("heard", value(f), c)
		end)
	elseif m < 4 then
		field:typed(98, function()
			tell("typed b")
		end)
	elseif m < 6 then
		field:typed(function(c: number)
			tell("typed char", c)
		end)
	else
		field:setTextFieldListener(nil)
	end
	return ""
end
ops["@filter"] = function(o)
	local m = o.m
	if m < 4 then
		o.on:setFilter(if m < 2 then Filter.digitsOnly else Filter.floatsOnly)
	elseif m < 6 then
		o.on:setFilter(function(_f: any, c: number): boolean
			return c ~= 97
		end)
	else
		o.on:setFilter(nil)
	end
	return o.on:getFilter() == nil
end
ops["@validator"] = function(o)
	if o.m < 3 then
		o.on:setValidator(function(s: string): boolean
			return units(s) < 6
		end)
	elseif o.m < 5 then
		o.on:setValidator(function(): boolean
			return flags[4]
		end)
	else
		o.on:setValidator(nil)
	end
	return o.on:getValidator() == nil
end
ops["@word"] = function(o)
	local left, right = o.on:wordUnderCursor(o.m * 2)
	local from, to = o.on:wordUnderCursor(o.on:letterUnderCursor(o.a[0]))
	return `[{left}, {right}] [{from}, {to}]`
end
ops["@ime"] = function(o)
	o.on.imeData = if o.on.imeData == nil then "ime" else nil
	return ""
end
ops["@focus"] = function(o)
	return Core.scene:setKeyboardFocus(o.on)
end
ops["@clipboard"] = function(o)
	scenes.app.clipboard = if o.m == 0 then nil else o.text
	return ""
end
ops["@continuous"] = function(o)
	scenes.screen.continuous = o.m < 5
	return ""
end
ops["@useKeyboard"] = function(o)
	Core.input:setUseKeyboard(o.m < 4)
	return ""
end
ops["@answer"] = function(o)
	local asked = scenes.pointer.asked
	if asked == nil then
		return "none"
	end
	scenes.pointer.asked = nil
	if o.m < 5 then
		asked.accepted(o.text)
	else
		asked.canceled()
	end
	return ""
end
ops["@prov"] = function(o)
	o.on:setTextProv(provided(o))
	return ""
end
ops["@dialog"] = function(o)
	local d, m = o.on, o.m
	if m < 2 then
		return value(d:show())
	elseif m == 2 then
		return value(d:show(Core.scene))
	elseif m == 3 then
		return value(d:show(Core.scene, if o.k % 2 == 0 then nil else Actions.fadeIn(f32(0.1))))
	elseif m == 4 then
		d:hide(nil)
	elseif m == 5 then
		d:hide(Actions.fadeOut(f32(0.1)))
	else
		d:hide()
	end
	return "-"
end
local function fadeIn(): any
	return Actions.sequence(Actions.alpha(0), Actions.fadeIn(f32(0.4), Interp.fade))
end
local function fadeOut(): any
	return Actions.fadeOut(f32(0.4), Interp.fade)
end
ops["@actions"] = function(o)
	Dialog.setShowAction(if o.m < 4
		then function(): any
			return Actions.alpha(0.5)
		end
		else fadeIn)
	Dialog.setHideAction(if o.m % 2 == 0
		then function(): any
			return Actions.fadeOut(f32(0.2))
		end
		else fadeOut)
	return ""
end
ops["@resize"] = function(o)
	Core.scene:resize(700 + o.m * 20, 520 + o.k * 10)
	return ""
end
ops["@scene"] = function()
	local scene = Core.scene
	return `{scene:hasField()} {scene:hasDialog()} {value(scene:getDialog())} {value(scene:getKeyboardFocus())} {value(
		scene:getScrollFocus()
	)}`
end
ops["@groupText"] = function(o)
	group(o):setChecked(o.text)
	return value(group(o):getChecked())
end
ops["@wrongStyle"] = function(o)
	o.on:setStyle(ButtonStyle.new())
	return ""
end
local ticks = 0
ops["@timer"] = function()
	ticks += 1
	Timer.instance():update(2 ^ 50 + 1000 * ticks, 0)
	return Timer.instance():isEmpty()
end

local function file(text: string): any
	local Memory: any = setmetatable({}, Fi :: any)
	Memory.__index = Memory
	function Memory.read(_self: any): any
		return ByteArrayInputStream.new(buffer.fromstring(text))
	end
	return setmetatable(Fi.new("fonts/font.fnt") :: any, Memory)
end

-- What the text's scripts ask of the host besides.
local function host()
	scenes.screen.isContinuousRendering = function(self: any): boolean
		return self.continuous
	end
	scenes.app.getClipboardText = function(self: any): string?
		return self.clipboard
	end
	scenes.app.setClipboardText = function(self: any, text: string)
		tell("clip", text)
		self.clipboard = text
	end
	scenes.pointer.keyDown = function(self: any, key: any): boolean
		return table.find(self.keys, key) ~= nil
	end
	scenes.pointer.setOnscreenKeyboardVisible = function(_: any, visible: boolean)
		tell("keyboard", visible)
	end
	scenes.pointer.getTextInput = function(self: any, input: any)
		self.asked = input
		tell("input", input.multiline, input.maxLength, input.text)
	end
	(Core.batch :: any).drawVertices = function(
		_: any,
		texture: any,
		vertices: { number },
		offset: number,
		count: number
	)
		local hash = 1
		for i = offset + 1, offset + count do
			hash = Num.int32(31 * hash + Num.floatToIntBits(vertices[i]))
		end
		tell("vertices", texture.width, count, hash)
	end
end

local cases: { [string]: () -> () } = {}

cases["the widgets with text do what Java's do"] = function()
	local files: any
	local function play(_: number, from: any)
		local number = from[8]
		widgets.begin(number, from[1])
		ticks = 0
		Dialog.setShowAction(fadeIn)
		Dialog.setHideAction(fadeOut)
		scenes.app.clipboard = "clip"
		scenes.app.type = if from[5] then Application.ApplicationType.android else Application.ApplicationType.desktop
		scenes.screen.continuous = number % 2 == 0
		scenes.pointer.keys, scenes.pointer.asked = {}, nil
		scenes.pointer.useKeyboardField = false
		local atlas = TextureAtlas.new()
		atlas:addRegion("whiteui", widgets.region(32, 32, 1, 1, 9, 11))
		Core.atlas = atlas
		Core.bundle = nil
		if from[6] then
			local bundle = I18NBundle.createEmptyBundle()
			bundle:getProperties():put("key", "from the bundle")
			Core.bundle = bundle
		end
		for i, f in from[2] do
			local font = Font.new(
				Font.FontData.new(file(files[f[1] + 1]), f[2]),
				widgets.region(300 + f[1], 256, 0, 0, 256, 256),
				f[4]
			)
			font:getData().markupEnabled = f[3]
			widgets.fonts[i] = font
		end
		local names = widgets.furnish(from[3], from[4], number % 6 == 2 or number % 6 == 3)
		widgets.follow(number, from[7], names)
	end

	local bundle, delta = Core.bundle, Time.millis()
	local styles, others = table.clone(widgets.STYLES), table.clone(widgets.ops)
	table.clear(widgets.STYLES)
	table.move(STYLES, 1, #STYLES, 1, widgets.STYLES)
	for name, op in ops do
		widgets.ops[name] = op
	end
	-- Java's clock is far from 0.
	Time.setMillis(1000000000)
	local ok, e = pcall(widgets.run, VECTORS, play, function(vectors: any)
		files = vectors.fonts
		host()
	end)
	Time.setMillis(delta)
	Core.bundle = bundle
	table.clear(widgets.STYLES)
	table.move(styles, 1, #styles, 1, widgets.STYLES)
	table.clear(widgets.ops)
	for name, op in others do
		widgets.ops[name] = op
	end
	if not ok then
		error(e, 0)
	end
end

cases["a style made without another has what Java gives it"] = function()
	local up, down, on, font = {}, {}, {}, {}
	local style = (TextButton :: any).TextButtonStyle.new(up, down, on, font)
	assert.equal(style.up, up)
	assert.equal(style.down, down)
	assert.equal(style.checked, on)
	assert.equal(style.font, font)
	assert.equal(style.fontColor, nil)
	assert.equal(scenes.bits(Dialog.DialogStyle.new().titleFontColor:toFloatBits()), scenes.bits(Color.whiteFloatBits))
	-- A label without a style keeps its text.
	assert.equal(Label.new("ab", nil):getText(), "ab")
	assert.equal(Label.new(nil, nil):getText(), "null")
end

cases["a field joins the halves of a character, and undoes what was typed at once"] = function()
	local files = json.decode(fs.readFile(VECTORS)).fonts
	local atlas, millis = Core.atlas, Time.millis()
	local ok, e = pcall(scenes.hosted, function()
		host()
		scenes.pointer.keys = {}
		local regions = TextureAtlas.new()
		regions:addRegion("whiteui", widgets.region(32, 32, 1, 1, 9, 11))
		Core.atlas = regions
		local scene: any = Scene.new()
		Core.scene = scene
		local style = (TextField :: any).TextFieldStyle.new()
		style.font = Font.new(Font.FontData.new(file(files[1]), false), widgets.region(300, 256, 0, 0, 256, 256), true)
		style.fontColor = Color.white
		local field = TextField.new("", style)
		scene:add(field)
		scene:setKeyboardFocus(field)
		field:setOnlyFontChars(false)

		-- Java's string of the two chars is one code point.
		Time.setMillis(1000000)
		scene:keyTyped(97)
		scene:keyTyped(0xd83d)
		scene:keyTyped(0xde00)
		scene:keyTyped(98)
		assert.equal(field:getText(), `a{utf8.char(0x1f600)}b`)
		assert.equal(field:getCursorPosition(), 4)

		-- What's typed within 750 ms of the last change is undone with it.
		local function type(at: number, char: number)
			Time.setMillis(1000000 + at)
			scene:keyTyped(char)
		end
		local function undo()
			scenes.pointer.keys = { KeyCode.controlLeft }
			scene:keyDown(KeyCode.z)
			scenes.pointer.keys = {}
		end
		field:setText("")
		type(10000, 97)
		type(10750, 98)
		undo()
		assert.equal(field:getText(), "")
		field:setText("")
		type(20000, 97)
		type(20751, 98)
		undo()
		assert.equal(field:getText(), "a")

		-- One point, and no more, in a field for numbers.
		local floats = (TextField :: any).TextFieldFilter.floatsOnly
		field:setText("12")
		assert.equal(floats(field, 46), true)
		assert.equal(floats(field, 47), false)
		field:setText("1.2")
		assert.equal(floats(field, 46), false)
		assert.equal(floats(field, 50), true)
	end)
	Time.setMillis(millis)
	Core.atlas = atlas
	if not ok then
		error(e, 0)
	end
end

cases["the letters and digits are Java's"] = function()
	local runs = json.decode(fs.readFile(VECTORS)).letters
	local at = 1
	for c = 0, 65535 do
		local run = runs[at]
		assert.equal(Character.isLetterOrDigit(c), run ~= nil and c >= run[1], `U+{string.format("%04X", c)}`)
		if run ~= nil and c == run[2] then
			at += 1
		end
	end
	assert.equal(at, #runs + 1)
end

return cases
