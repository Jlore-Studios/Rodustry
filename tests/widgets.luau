--!strict
-- Rodustry: original file (GPL-3.0).
-- For the widgets' specs: runs the scripts of tools/extract/VectorsUiWidgets.java, whose header says how they're written, on
-- the port's widgets: random calls, touches and frames, each with what it returned, what was told and drawn, and every
-- field of a widget it changed. An "@" op is a function of the step in ops.
local fs = require("@lune/fs")
local assert = require("./assert")
local json = require("../tools/json")
local scenes = require("./scenes")
local Align = require("../src/core/arc/util/Align")
local Application = require("../src/core/arc/Application")
local BaseDrawable = require("../src/core/arc/scene/style/BaseDrawable")
local Button = require("../src/core/arc/scene/ui/Button")
local ButtonGroup = require("../src/core/arc/scene/ui/ButtonGroup")
local ChangeListener = require("../src/core/arc/scene/event/ChangeListener")
local Circle = require("../src/core/arc/math/geom/Circle")
local ClickListener = require("../src/core/arc/scene/event/ClickListener")
local CheckBox = require("../src/core/arc/scene/ui/CheckBox")
local Color = require("../src/core/arc/graphics/Color")
local ColorImage = require("../src/core/arc/scene/ui/ColorImage")
local Core = require("../src/core/arc/Core")
local Dialog = require("../src/core/arc/scene/ui/Dialog")
local Draw = require("../src/core/arc/graphics/g2d/Draw")
local Element = require("../src/core/arc/scene/Element")
local FloatSeq = require("../src/core/arc/struct/FloatSeq")
local GlyphLayout = require("../src/core/arc/graphics/g2d/GlyphLayout")
local Group = require("../src/core/arc/scene/Group")
local Image = require("../src/core/arc/scene/ui/Image")
local ImageButton = require("../src/core/arc/scene/ui/ImageButton")
local IntSeq = require("../src/core/arc/struct/IntSeq")
local Interp = require("../src/core/arc/math/Interp")
local KeyCode = require("../src/core/arc/input/KeyCode")
local Label = require("../src/core/arc/scene/ui/Label")
local NinePatch = require("../src/core/arc/graphics/g2d/NinePatch")
local Num = require("../src/core/java/Num")
local Obj = require("../src/core/java/Obj")
local OrderedSet = require("../src/core/arc/struct/OrderedSet")
local ProgressBar = require("../src/core/arc/scene/ui/ProgressBar")
local Rect = require("../src/core/arc/math/geom/Rect")
local Scaling = require("../src/core/arc/util/Scaling")
local Scene = require("../src/core/arc/scene/Scene")
local Scl = require("../src/core/arc/scene/ui/layout/Scl")
local ScrollPane = require("../src/core/arc/scene/ui/ScrollPane")
local Selection = require("../src/core/arc/scene/utils/Selection")
local Seq = require("../src/core/arc/struct/Seq")
local Slider = require("../src/core/arc/scene/ui/Slider")
local Table = require("../src/core/arc/scene/ui/layout/Table")
local TextArea = require("../src/core/arc/scene/ui/TextArea")
local TextButton = require("../src/core/arc/scene/ui/TextButton")
local TextField = require("../src/core/arc/scene/ui/TextField")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion = require("../src/core/arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../src/core/arc/scene/style/TextureRegionDrawable")
local Timer = require("../src/core/arc/util/Timer")
local Tooltip = require("../src/core/arc/scene/ui/Tooltip")
local Touchpad = require("../src/core/arc/scene/ui/Touchpad")
local TransformDrawable = require("../src/core/arc/scene/style/TransformDrawable")
local TreeElement = require("../src/core/arc/scene/ui/TreeElement")
local Vec2 = require("../src/core/arc/math/geom/Vec2")

local widgets = {} :: any

local f32 = Num.f32
local bits, float, tell = scenes.bits, scenes.float, scenes.tell
local TreeElementNode = (TreeElement :: any).TreeElementNode
local Tooltips = (Tooltip :: any).Tooltips

-- An overload of upstream's by its arguments' kinds, and the port's name for it.
local RENAMED: { [string]: string } = { ["setDisabled:p"] = "setDisabledBoolp", ["setEllipsis:z"] = "setEllipsisBool" }

local INTERPS = { Interp.linear, Interp.fade, Interp.pow2, Interp.pow3In, Interp.smooth, Interp.exp5Out } :: { any }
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
local STYLES: { any } = {
	(Button :: any).ButtonStyle,
	(ImageButton :: any).ImageButtonStyle,
	(ProgressBar :: any).ProgressBarStyle,
	(Slider :: any).SliderStyle,
	(ScrollPane :: any).ScrollPaneStyle,
	(Touchpad :: any).TouchpadStyle,
	(TreeElement :: any).TreeStyle,
}
local VARIANTS = 3
-- A class by its name, a subclass before its parent.
local CLASSES: { { any } } = {
	{ "Label", Label },
	{ "CheckBox", CheckBox },
	{ "TextButton", TextButton },
	{ "TextArea", TextArea },
	{ "TextField", TextField },
	{ "Dialog", Dialog },
	{ "ColorImage", ColorImage },
	{ "Image", Image },
	{ "ImageButton", ImageButton },
	{ "Button", Button },
	{ "Slider", Slider },
	{ "ProgressBar", ProgressBar },
	{ "ScrollPane", ScrollPane },
	{ "Touchpad", Touchpad },
	{ "TreeElementNode", TreeElementNode },
	{ "TreeElement", TreeElement },
	{ "Table", Table },
	{ "Group", Group },
	{ "Element", Element },
	{ "ButtonGroup", ButtonGroup },
	{ "Selection", Selection },
	{ "Tooltip", Tooltip },
}

local objects: { any } = {}
local drawables: { any } = {}
local styles: { any } = {}
local fonts: { any } = {}
local states: { { [string]: string } } = {}
local flags = { true, true, true, true }
local root: any

local function isOf(o: any, class: any): boolean
	return type(o) == "table" and Obj.instanceOf(o, class)
end

-- Text's own: a font, a layout's runs and lists of numbers.
local function textValue(v: any): string?
	local i = table.find(fonts, v)
	if i ~= nil then
		return `T{i - 1}`
	elseif isOf(v, FloatSeq) then
		local all = {}
		for k = 0, v.size - 1 do
			all[k + 1] = bits(v:get(k))
		end
		return "q" .. table.concat(all, " ")
	elseif isOf(v, IntSeq) then
		return "n" .. v:toString(" ")
	elseif isOf(v, GlyphLayout) then
		local all = { "g" .. bits(v.width, v.height) }
		for k = 0, v.runs.size - 1 do
			local run, hash = v.runs:get(k), 1
			for n = 0, run.glyphs.size - 1 do
				hash = Num.int32(31 * hash + run.glyphs:get(n).id)
			end
			for n = 0, run.xAdvances.size - 1 do
				hash = Num.int32(31 * hash + Num.floatToIntBits(run.xAdvances:get(n)))
			end
			table.insert(all, bits(run.x, run.y, run.width, run.color:toFloatBits()))
			table.insert(all, tostring(hash))
		end
		return table.concat(all, " ")
	end
	return nil
end

local function index(of: { any }, o: any): number?
	for i, other in of do
		if rawequal(other, o) then
			return i - 1
		end
	end
	return nil
end

-- A value as the recorder writes it. kind: "f", "i" or "l", for what a number is.
local function value(v: any, kind: string?): string
	if v == nil then
		return "-"
	elseif type(v) == "number" then
		return if kind == "i" then `i{v}` elseif kind == "l" then `l{v ~= 0}` else "f" .. bits(v)
	elseif type(v) == "boolean" then
		return `z{v}`
	elseif type(v) == "string" then
		return `s{v}`
	end
	local i = index(objects, v)
	if i ~= nil then
		return `o{i}`
	end
	i = index(drawables, v)
	if i ~= nil then
		return `d{i}`
	end
	i = index(styles, v)
	if i ~= nil then
		return `S{i}`
	end
	i = index(INTERPS, v)
	if i ~= nil then
		return `I{i}`
	end
	local text = if type(v) == "table" then textValue(v) else nil
	if text ~= nil then
		return text
	elseif isOf(v, Vec2) then
		return "v" .. bits(v.x, v.y)
	elseif isOf(v, Rect) then
		return "r" .. bits(v.x, v.y, v.width, v.height)
	elseif isOf(v, Circle) then
		return "c" .. bits(v.x, v.y, v.radius)
	elseif isOf(v, Color) then
		return "k" .. bits(v.r, v.g, v.b, v.a)
	elseif Seq.instanceOf(v) then
		local all = {}
		for k = 0, v.size - 1 do
			table.insert(all, value(v:get(k)))
		end
		return `[{table.concat(all, " ")}]`
	elseif isOf(v, OrderedSet) then
		return value(v:iterator():toSeq())
	end
	return "?"
end

-- A field, whose name in the port may have the suffix Field.
local function read(o: any, name: string): any
	local own = rawget(o, name .. "Field")
	return if own ~= nil then own else rawget(o, name)
end

local fields: any

local function changed(): { string }
	local out = {}
	for i, o in objects do
		local first = states[i] == nil
		if first then
			states[i] = {}
		end
		local name = ""
		for _, class in CLASSES do
			if isOf(o, class[2]) then
				name = class[1]
				break
			end
		end
		local words = { if first then `o{i - 1} {name}` else `o{i - 1}` }
		for _, field in fields[name] do
			local v = value(read(o, field[1]), field[2])
			if states[i][field[1]] ~= v then
				states[i][field[1]] = v
				table.insert(words, if first then v else `{field[1]} {v}`)
			end
		end
		if first or #words > 1 then
			table.insert(out, table.concat(words, " "))
		end
	end
	return out
end

local function trans(): string
	local v = Draw.trans().val
	return bits(v[1], v[2], v[4], v[5], v[7], v[8])
end

local Leaf: any = setmetatable({}, Element)
Leaf.__index = Leaf
Leaf.__newindex = Element.__newindex
function Leaf.new(w: number, h: number): any
	local self: any = setmetatable({}, Leaf)
	Element.construct(self)
	self.w, self.h = w, h
	self.name = "leaf"
	self.id = #objects
	table.insert(objects, self)
	return self
end
function Leaf.getPrefWidth(self: any): number
	return self.w
end
function Leaf.getPrefHeight(self: any): number
	return self.h
end
function Leaf.draw(self: any)
	tell("leaf", self.id, bits(self.x, self.y, self.parentAlpha), trans())
end

local function drew(self: any, ...: number)
	local c = Draw.getColor()
	tell(`d{index(drawables, self)}`, bits(...), bits(c.r, c.g, c.b, c.a), trans())
end
local Back: any = setmetatable({}, BaseDrawable)
Back.__index = Back
function Back.draw(self: any, x: number, y: number, width: number, height: number)
	drew(self, x, y, width, height)
end
local Turning: any = setmetatable({}, Back)
Turning.__index = Turning
Turning[TransformDrawable] = true
function Turning.draw(self: any, ...: number)
	drew(self, ...)
end

local function region(w: number, h: number, x: number, y: number, width: number, height: number): any
	return TextureRegion.newInt(Texture.new("texture", w, h), x, y, width, height)
end

local function drawable(from: any): any
	local d: any
	if from[1] == 2 then
		d = TextureRegionDrawable.new(region(64, 48, 2, 3, 30, 20))
	else
		d = setmetatable({}, if from[1] == 0 then Back else Turning)
		BaseDrawable.construct(d)
	end
	for i, bit in string.split(from[2], " ") do
		local set = ({
			"setLeftWidth",
			"setRightWidth",
			"setTopHeight",
			"setBottomHeight",
			"setMinWidth",
			"setMinHeight",
		})[i]
		d[set](d, float(tonumber(bit) :: number))
	end
	return d
end

-- The fields of a style, in upstream's order: a class's, then its parent's.
local BUTTON = {
	"up",
	"down",
	"over",
	"checked",
	"checkedOver",
	"disabled",
	"pressedOffsetX",
	"pressedOffsetY",
	"unpressedOffsetX",
	"unpressedOffsetY",
	"checkedOffsetX",
	"checkedOffsetY",
}
local BAR = {
	"background",
	"disabledBackground",
	"knob",
	"disabledKnob",
	"knobBefore",
	"knobAfter",
	"disabledKnobBefore",
	"disabledKnobAfter",
}
local function with(first: { string }, rest: { string }): { string }
	return table.move(rest, 1, #rest, #first + 1, table.clone(first))
end
local TEXT_BUTTON = with({
	"font",
	"fontColor",
	"downFontColor",
	"overFontColor",
	"checkedFontColor",
	"checkedOverFontColor",
	"disabledFontColor",
}, BUTTON)
local STYLE_FIELDS: { [string]: { string } } = {
	LabelStyle = { "font", "fontColor", "background" },
	TextButtonStyle = TEXT_BUTTON,
	CheckBoxStyle = with({
		"checkboxOn",
		"checkboxOff",
		"checkboxOver",
		"checkboxOnDisabled",
		"checkboxOffDisabled",
		"checkboxOnOver",
	}, TEXT_BUTTON),
	TextFieldStyle = {
		"font",
		"fontColor",
		"focusedFontColor",
		"disabledFontColor",
		"background",
		"focusedBackground",
		"disabledBackground",
		"invalidBackground",
		"cursor",
		"selection",
		"messageFont",
		"messageFontColor",
	},
	DialogStyle = { "background", "titleFont", "titleFontColor", "stageBackground" },
	ButtonStyle = BUTTON,
	ImageButtonStyle = with({
		"imageUp",
		"imageDown",
		"imageOver",
		"imageChecked",
		"imageCheckedOver",
		"imageDisabled",
		"imageUpColor",
		"imageCheckedColor",
		"imageDownColor",
		"imageOverColor",
		"imageDisabledColor",
	}, BUTTON),
	ProgressBarStyle = BAR,
	SliderStyle = with({ "knobOver", "knobDown" }, BAR),
	ScrollPaneStyle = { "background", "corner", "hScroll", "hScrollKnob", "vScroll", "vScrollKnob" },
	TouchpadStyle = { "background", "knob" },
	TreeStyle = { "plus", "minus", "over", "selection", "background" },
}

local decode: (text: string) -> any

local function made(o: any): any
	if index(objects, o) ~= nil then
		return o
	end
	table.insert(objects, o)
	if isOf(o, Group) then
		for _, child in o:getChildren() do
			made(child)
		end
	end
	if isOf(o, TreeElement) then
		made(o:getSelection())
	end
	if isOf(o, Tooltip) then
		made(o.container)
	end
	if isOf(o, Button) or isOf(o, ProgressBar) or isOf(o, TreeElement) then
		local id = index(objects, o) :: number
		o:addListener(ChangeListener.new(function(_, event: any, actor: any)
			tell("changed", id, value(actor))
			if not flags[id % 4 + 1] then
				event:cancel()
			end
		end))
	end
	if isOf(o, TextField) then
		local id = index(objects, o) :: number
		-- The clock's part: the cursor blinks each time it's drawn, or never.
		o:setBlinkTime(if id % 2 == 0 then -1 else f32(1000000000000))
		o:changed(function()
			tell("typed", id, o:getText())
		end)
		o:addListener(ChangeListener.new(function(_, event: any)
			if not flags[id % 4 + 1] then
				event:cancel()
			end
		end))
	end
	return o
end

-- A step's own numbers, as the recorder's: k, m, floats a from 0, a style's variant, three drawables and a touch.
type Step = {
	on: any,
	k: number,
	m: number,
	a: { [number]: number },
	style: number,
	d: any,
	e: any,
	f: any,
	x: number,
	y: number,
	-- The scripts about text: the step's texts.
	text: any,
	other: any,
}

local function leaf(o: Step, by: number): any
	return Leaf.new(f32(o.a[0] * by), f32(o.a[1] * by))
end

local function styleOf(o: Step, class: any): any
	return styles[(table.find(STYLES, class) :: number - 1) * VARIANTS + o.style + 1]
end

local function place(o: Step, e: any)
	made(e)
	local i = index(objects, e) :: number
	root:addChild(e)
	if isOf(e, TextArea) then
		-- Upstream searches forever for the line of an area that shows none.
		e:setBounds(i % 5 * 160 + 5, i // 5 % 4 * 150 + 5, f32(50 + o.a[2]), f32(65 + o.a[3]))
		return
	end
	e:setBounds(i % 5 * 160 + 5, i // 5 % 4 * 150 + 5, f32(30 + o.a[2]), f32(25 + o.a[3]))
	if o.m % 4 ~= 0 then
		e:validate()
	end
end

local function node(o: Step): any
	local n = made(TreeElementNode.new(leaf(o, 1)))
	n:setObject("n" .. #objects)
	if o.m % 3 == 0 then
		n:setIcon(o.e)
	end
	if o.m % 4 == 1 then
		local one, two = leaf(o, 1), leaf(o, 1)
		n:children(function(add: any)
			tell("asked")
			add(made(TreeElementNode.new(one)))
			add(made(TreeElementNode.new(two)))
		end)
	end
	return n
end

local makers: { [number]: (o: Step, m: number) -> any } = {}
makers[0] = function(o, m)
	if m == 0 then
		return Image.new()
	elseif m == 1 then
		return Image.new(o.d, Color.new(0.5, 0.25, 1, 0.5))
	elseif m == 2 then
		return Image.new(region(100, 80, 5, 6, 40, 30))
	elseif m == 3 then
		return Image.new(Texture.new("texture", 37, 41))
	elseif m == 4 then
		return Image.new((NinePatch :: any).new(region(100, 80, 5, 6, 40, 30), 3, 4, 5, 6))
	end
	return Image.new(if m == 5 then nil else o.d)
end
makers[1] = function(o, m)
	local all = Scaling.all
	if m < 4 then
		return Image.new(o.d, all[m * 2 % #all + 1])
	end
	return Image.new(o.d, all[m % #all + 1], ALIGNS[Num.toInt(o.a[0]) % 9 + 1])
end
makers[2] = function()
	return ColorImage.new(Color.new(0.25, 1, 0.5, 0.75))
end
makers[3] = function(o, m)
	if m == 0 then
		return Button.new()
	elseif m == 1 then
		return Button.new(o.d)
	elseif m == 2 then
		return Button.new(o.d, o.e)
	elseif m == 3 then
		return Button.new(o.d, o.e, o.f)
	end
	return Button.new(styleOf(o, STYLES[1]))
end
makers[4] = function(o, m)
	local shown = region(100, 80, 5, 6, 40, 30)
	if m == 0 then
		return ImageButton.new()
	elseif m == 1 then
		return ImageButton.new(o.d, styleOf(o, STYLES[2]))
	elseif m == 2 then
		return ImageButton.new(shown)
	elseif m == 3 then
		return ImageButton.new(shown, styleOf(o, STYLES[2]))
	elseif m == 4 then
		return ImageButton.new(o.d)
	elseif m == 5 then
		return ImageButton.new(o.d, o.e)
	elseif m == 6 then
		return ImageButton.new(o.d, o.e, o.f)
	end
	return ImageButton.new(styleOf(o, STYLES[2]))
end
makers[5] = function(o, m)
	return ProgressBar.new(
		m - 3,
		f32(m - 4 + f32(o.a[0] / 10)),
		if m < 3 then 1 else f32(o.a[1] / 100),
		m % 2 == 0,
		styleOf(o, STYLES[3])
	)
end
makers[6] = function(o, m)
	if m < 3 then
		return Slider.new(m - 3, f32(m + f32(o.a[0] / 5)), 1 + m / 2, m == 1)
	end
	return Slider.new(-10, o.a[0], f32(o.a[1] / 40), m % 2 == 0, styleOf(o, STYLES[4]))
end
makers[7], makers[8] = makers[6], makers[6]
makers[9] = function(o, m)
	local inside: any = nil
	if m == 1 then
		inside = made(Slider.new(0, 10, 1, false))
	elseif m == 2 then
		inside = made(Table.new(function(t: any)
			t:add(leaf(o, 3))
			t:row()
			t:add(leaf(o, 2))
		end))
	elseif m ~= 0 then
		inside = leaf(o, if m < 6 then 5 else 2)
	end
	return if m % 2 == 0 then ScrollPane.new(inside) else ScrollPane.new(inside, styleOf(o, STYLES[5]))
end
makers[10], makers[11] = makers[9], makers[9]
makers[12] = function(o, m)
	return Touchpad.new(f32(o.a[0] / 10), if m < 4 then styleOf(o, STYLES[6]) else nil)
end
makers[13] = function(o, m)
	local tree = if m < 4 then TreeElement.new() else TreeElement.new(styleOf(o, STYLES[7]))
	place(o, tree)
	tree:add(node(o))
	tree:add(node(o))
	return tree
end

local function run()
	tell("run")
end
local function moved(v: number)
	tell("moved", bits(v))
end

local factories: { [number]: (t: any, o: Step, m: number) -> any } = {}
local function fill(o: Step): (any) -> ()
	return function(inner: any)
		made(inner)
		inner:add(leaf(o, 2))
		inner:row()
		inner:add(leaf(o, 3))
	end
end
local function content(o: Step): (any) -> ()
	return function(b: any)
		b:add(leaf(o, 1))
	end
end
factories[0] = function(t, o)
	return t:paneCons(fill(o))
end
factories[1] = function(t, o)
	return t:paneCons(styleOf(o, STYLES[5]), fill(o))
end
factories[2] = function(t, o)
	return t:pane(leaf(o, 3))
end
factories[3] = function(t, o)
	return t:pane(styleOf(o, STYLES[5]), leaf(o, 3))
end
factories[4] = function(t)
	return t:image()
end
factories[5] = function(t, o)
	return t:image(o.d)
end
factories[6] = function(t, o)
	return t:image(o.d, Color.new(1, 0, 0.5, 0.25))
end
factories[7] = function(t)
	return t:image(region(100, 80, 5, 6, 40, 30))
end
factories[8] = function(t)
	local c = t:imageProv(function(): any
		tell("prov")
		return region(100, 80, 5, 6, 40, 30)
	end)
	c:get().name = "prov"
	return c
end
factories[9] = function(t, o, m)
	return t:imageDraw(function(): any
		return if flags[m % 4 + 1] then o.d else o.e
	end)
end
factories[10] = function(t, o)
	return t:buttonCons(content(o), run)
end
factories[11] = function(t, o)
	return t:buttonCons(content(o), styleOf(o, STYLES[1]), run)
end
factories[12] = function(t, o, m)
	return t:button(o.d, if m == 0 then nil else run)
end
factories[13] = function(t, o)
	return t:button(o.d, f32(o.a[0] / 3), run)
end
factories[14] = function(t, o)
	return t:button(o.d, styleOf(o, STYLES[2]), f32(o.a[0] / 3), run)
end
factories[15] = function(t, o)
	return t:button(o.d, styleOf(o, STYLES[2]), run)
end
factories[16] = function(t, _o, m)
	return t:slider(0, 10, 0.5, if m == 0 then nil else moved)
end
factories[17] = function(t, o, m)
	return t:slider(-5, o.a[0], 1, 3, if m == 0 then nil else moved)
end
factories[18] = function(t, _o, m)
	return t:slider(0, 100, 5, 20, m < 4, if m == 0 then nil else moved)
end

local function hint(o: Step): (any) -> ()
	return function(t: any)
		made(t)
		t:add(leaf(o, 1))
	end
end
local onCells: { [number]: (c: any, o: Step, m: number) -> any } = {}
onCells[0] = function(c, _o, m)
	return c:disabledBoolf(function(x: any): boolean
		tell("disabled", value(x))
		return not flags[m % 4 + 1]
	end)
end
onCells[1] = function(c, _o, m)
	return c:disabled(m < 4)
end
onCells[2] = function(c, _o, m)
	return c:scrollX(m < 4)
end
onCells[3] = function(c, _o, m)
	return c:scrollY(m < 4)
end
onCells[4] = function(c, _o, m)
	return c:scaling(Scaling.all[m % #Scaling.all + 1])
end
onCells[5] = function(c, _o, m)
	return c:group(objects[2 + m % 2])
end
onCells[6] = function(c, _o, m)
	return c:checked(m < 4)
end
onCells[7] = function(c, _o, m)
	return c:checkedBoolf(function(): boolean
		return flags[m % 4 + 1]
	end)
end
onCells[8] = function(c, o, m)
	local of = o.on
	if m == 0 or isOf(of, ImageButton) then
		return c:style(nil)
	end
	return c:style(styleOf(o, STYLES[if isOf(of, Button) then 1 elseif isOf(of, ScrollPane) then 5 else 4]))
end
onCells[9] = function(c, o)
	return c:tooltipCons(hint(o))
end
onCells[10] = function(c, o, m)
	return c:tooltipCons(m < 4, hint(o))
end
onCells[11] = function(c, o)
	return c:size(o.a[0], o.a[1])
end

local ops: { [string]: (o: Step) -> any } = {}

ops["@make"] = function(o)
	local e = makers[o.k](o, o.m)
	if o.k ~= 13 then
		place(o, e)
	end
	return value(e)
end
ops["@pane"] = function(o)
	local k, m = o.k, o.m
	local pane = ScrollPane.new(leaf(o, 8), styleOf(o, STYLES[5]))
	pane:setFadeScrollBars(k % 2 == 0)
	pane:setScrollbarsOnTop(k // 2 % 2 == 0)
	pane:setScrollBarPositions(m // 4 == 0, k // 4 == 0)
	pane:setFlickScroll(m % 2 == 0)
	pane:setSmoothScrolling(m // 2 % 2 == 0)
	pane:setVariableSizeKnobs(o.a[2] < 55)
	pane:setCancelTouchFocus(o.a[3] < 55)
	root:addChild(made(pane))
	pane:setBounds(100, 100, 200, 180)
	pane:validate()
	return value(pane)
end
ops["@into"] = function(o)
	if o.m % 3 == 0 then
		o.on:row()
	end
	local c = factories[o.k](o.on, o, o.m)
	made(c:get())
	return value(c:get())
end
ops["@cell"] = function(o)
	local c = o.on.parent:getCell(o.on)
	return onCells[o.k](c, o, o.m) == c
end
ops["@tooltip"] = function(o)
	local tip = Tooltip.new(
		function(t: any)
			t:add(leaf(o, if o.m == 7 then 6 else 1))
		end,
		if o.m < 3
			then function()
				tell("showing")
			end
			else nil
	)
	tip.allowMobile = o.k % 2 == 0
	tip:setInstant(o.k % 3 ~= 0)
	tip:setAlways(o.m % 2 == 0)
	made(tip)
	o.on:addListener(tip)
	return `{value(tip)} {tip:getManager() == Tooltips.getInstance()} {value(tip:getContainer())}`
end
ops["@show"] = function(o)
	local children = root:getChildren()
	o.on:show(children:get(o.m % children.size), o.a[0], o.a[1])
	return ""
end
ops["@manager"] = function(o)
	local t, kind = Tooltips.getInstance(), o.k % 7
	if kind == 0 then
		t.enabled = o.m < 5
	elseif kind == 1 then
		t.animations = o.m < 4
	elseif kind == 2 then
		t:instant()
	elseif kind == 3 then
		t.offsetX, t.offsetY = f32(o.a[0] / 4), f32(-o.a[1] / 4)
	elseif kind == 4 then
		t.edgeDistance = f32(o.a[0] / 3)
	else
		t.initialTime = if o.m < 4 then 0 else 1000
	end
	return `{bits(t.time)} {value(t.showTooltip)} {t.showTask:isScheduled()} {t.resetTask:isScheduled()}`
end
ops["@addNode"] = function(o)
	o.on:add(node(o))
	return ""
end
ops["@insertNode"] = function(o)
	o.on:insert(0, node(o))
	return ""
end
ops["@addTo"] = function(o)
	return value(o.on:add(node(o)))
end
ops["@addAllTo"] = function(o)
	local one, two = node(o), node(o)
	return value(o.on:addAll(Seq.with(one, two)))
end
ops["@findExpanded"] = function(o)
	local all = Seq.new()
	o.on:findExpandedObjects(all)
	if isOf(o.on, TreeElement) then
		o.on:collapseAll()
		o.on:restoreExpandedObjects(all)
	end
	return value(all)
end
ops["@groupAll"] = function(o)
	local g = o.on
	local x, y = made(Button.new(o.d)), made(Button.new(o.e))
	if o.k % 3 == 0 then
		g:addAll({ x, y })
		if o.m < 3 then
			g:removeAll({ x, y })
		end
		return value(g:getButtons())
	end
	local other = made(ButtonGroup.new({ x, y }))
	other:clear()
	return value(other:getButtons())
end
ops["@selectionList"] = function(o)
	local s = o.on
	local items = Seq.with("a" .. o.m % 3, "b", "a" .. o.k % 3)
	if s ~= objects[4] then
		-- A tree's is of its nodes.
		local nodes = {}
		for _, object in objects do
			if isOf(object, TreeElementNode) then
				table.insert(nodes, object)
			end
		end
		local n = #nodes
		items = Seq.with(nodes[o.m % n + 1], nodes[o.k % n + 1], nodes[(o.m + o.k) % n + 1])
	end
	local set = ({ "setAll", "addAll", "removeAll" })[o.k % 3 + 1]
	s[set](s, items)
	return `{value(s:toArray())} {value(s:toArray(Seq.with("x")))}`
end
ops["@flag"] = function(o)
	flags[o.m % 4 + 1] = not flags[o.m % 4 + 1]
	return ""
end
ops["@held"] = function()
	scenes.pointer.held = not scenes.pointer.held
	return ""
end
ops["@mobile"] = function(o)
	scenes.app.type = if o.m < 3 then Application.ApplicationType.android else Application.ApplicationType.desktop
	return ""
end
ops["@act"] = function(o)
	Core.scene:act(if o.k == 0 then 0 else f32(o.a[0] / 400))
	return ""
end
ops["@draw"] = function()
	Core.scene:draw()
	return ""
end
ops["@timer"] = function()
	Timer.instance():update(2 ^ 50, 0)
	return Timer.instance():isEmpty()
end
local function point(o: Step)
	if o.m == 0 then
		scenes.pointer.x, scenes.pointer.y = o.x, o.y
	end
	scenes.pointer.now += 16000000
end
local function mouse(o: Step): any
	return if o.k == 0 then KeyCode.mouseRight else KeyCode.mouseLeft
end
ops["@touchDown"] = function(o)
	scenes.pointer.touched[o.m] = true
	point(o)
	return Core.scene:touchDown(o.x, o.y, o.m, mouse(o))
end
ops["@touchDragged"] = function(o)
	point(o)
	return Core.scene:touchDragged(o.x, o.y, o.m)
end
ops["@touchUp"] = function(o)
	scenes.pointer.touched[o.m] = false
	point(o)
	return Core.scene:touchUp(o.x, o.y, o.m, mouse(o))
end
ops["@mouseMoved"] = function(o)
	point(o)
	return Core.scene:mouseMoved(o.x, o.y)
end
ops["@scrolled"] = function(o)
	return Core.scene:scrolled(o.k - 3, o.m - 3)
end
ops["@scrollFocus"] = function(o)
	return Core.scene:setScrollFocus(o.on)
end
ops["@removeElement"] = function(o)
	return o.on:remove()
end

function decode(text: string): any
	local kind, rest = string.sub(text, 1, 1), string.sub(text, 2)
	local n = tonumber(rest)
	if kind == "-" then
		return nil
	elseif kind == "f" then
		return float(n :: number)
	elseif kind == "i" or kind == "h" then
		return n
	elseif kind == "T" then
		return fonts[n :: number + 1]
	elseif kind == "z" then
		return rest == "true"
	elseif kind == "s" then
		return rest
	elseif kind == "o" then
		return objects[n :: number + 1]
	elseif kind == "d" then
		return drawables[n :: number + 1]
	elseif kind == "S" then
		return styles[n :: number + 1]
	elseif kind == "I" then
		return INTERPS[n :: number + 1]
	elseif kind == "x" then
		return Scaling.all[n :: number + 1]
	elseif kind == "p" then
		return function(): boolean
			return not flags[n :: number + 1]
		end
	end
	local all = {}
	for _, bit in string.split(rest, " ") do
		table.insert(all, float(tonumber(bit) :: number))
	end
	if kind == "l" then
		return Leaf.new(all[1], all[2])
	end
	if kind == "k" then
		return Color.new(all[1], all[2], all[3], all[4])
	end
	assert.equal(kind, "F", text)
	return all
end

-- What a style's copy has.
local function copied(from: any, class: any, name: string): string
	local copy = class.new(from)
	local out = {}
	for i, field in STYLE_FIELDS[name] do
		out[i] = value(copy[field])
	end
	return table.concat(out, " ")
end

local function called(step: any, names: { string }): any
	local op, args = step[1], step[3]
	local on = objects[step[2] + 1]
	if op == "@styleCopy" then
		local i = args[1]
		if step[4] == "none" then
			return "none"
		end
		return copied(styles[i + 1], STYLES[i // VARIANTS + 1], names[i + 1])
	elseif string.sub(op, 1, 1) == "@" then
		local a: { [number]: number } = {}
		for i, bit in string.split(args[3], " ") do
			a[i - 1] = float(tonumber(bit) :: number)
		end
		return ops[op]({
			on = on,
			k = args[1],
			m = args[2],
			a = a,
			style = args[4],
			d = drawables[args[5] + 1],
			e = drawables[args[6] + 1],
			f = drawables[args[7] + 1],
			x = args[8],
			y = args[9],
			text = if args[10] == nil then nil else decode(args[10]),
			other = if args[11] == nil then nil else decode(args[11]),
		})
	end
	local name = RENAMED[op] or string.match(op, "^(.-):") :: string
	local count = #args
	local given: { any } = {}
	for i, text in args do
		given[i] = decode(text)
	end
	local method = on[name]
	assert.equal(type(method), "function", `{name} is no method`)
	local got = method(on, table.unpack(given, 1, count))
	-- What a void method returns doesn't matter.
	if step[4] == "" then
		return ""
	end
	return value(got, string.sub(step[4], 1, 1))
end

-- Whether both drew one region. The port draws those in doubles, where Java rounds to floats.
local function sameRegion(got: string?, want: string?): boolean
	if got == nil or want == nil or string.sub(got, 1, 7) ~= "region " or string.sub(want, 1, 7) ~= "region " then
		return false
	end
	local mine, theirs = string.split(got, " "), string.split(want, " ")
	for i = 2, #theirs do
		local expected = float(tonumber(theirs[i]) :: number)
		if math.abs(tonumber(mine[i]) :: number - expected) > 5e-5 + 1e-5 * math.abs(expected) then
			return false
		end
	end
	return #mine == #theirs
end

-- What a script begins with. scale: the bits of the scale's product.
local function begin(number: number, scale: number)
	Timer.instance():clear()
	table.clear(objects)
	table.clear(drawables)
	table.clear(styles)
	table.clear(fonts)
	table.clear(states)
	for i = 1, 4 do
		flags[i] = true
	end
	ClickListener.visualPressedDuration = if number % 3 == 0 then 1000000 else -1000000
	local manager = Tooltips.getInstance()
	manager.enabled, manager.animations = true, false
	manager.offsetX, manager.offsetY, manager.edgeDistance = 15, 19, 7
	manager.initialTime, manager.subsequentTime, manager.resetTime, manager.time = 0, 0, 1000, 0
	manager.showTooltip = nil
	Scl.setProduct(float(scale))
	Core.scene = Scene.new()
end

-- The drawables, the styles and what holds the widgets. Returns the styles' names.
local function furnish(drawn: any, styled: any, isTable: boolean): { string }
	for i, d in drawn do
		drawables[i] = drawable(d)
	end
	local names: { string } = {}
	for i, s in styled do
		local class = STYLES[(i - 1) // VARIANTS + 1]
		local style = class.new()
		for k, text in string.split(s[2], ",") do
			style[STYLE_FIELDS[s[1]][k]] = decode(text)
		end
		styles[i], names[i] = style, s[1]
		if (i - 1) % VARIANTS == 0 then
			Core.scene:addStyle(class, style)
		end
	end

	root = if isTable then Table.new() else Group.new()
	Core.scene:add(root)
	root:setBounds(0, 0, 800, 600)
	table.insert(objects, root)
	table.insert(objects, ButtonGroup.new())
	table.insert(objects, ButtonGroup.new())
	return names
end

local function follow(number: number, steps: any, names: { string })
	for i, step in steps do
		local where = `script {number}, step {i - 1}: {step[1]} on o{step[2]}`
		scenes.log = {}
		local ok, got = xpcall(called, function(e: any): any
			local message = tostring(e)
			return if string.match(message, "^Illegal%a+Exception: ") then message else `{e}\n{debug.traceback()}`
		end, step, names)
		if step[4] == "!" then
			-- Upstream failed on its own, so the script ended.
			assert.equal(ok, false, where)
			return
		end
		if not ok and not string.match(got, "^Illegal%a+Exception: ") then
			error(`{where}: {got}`, 0)
		end
		assert.equal(tostring(got), step[4], where)
		local log = if step[5] == "" then {} else string.split(step[5], ";")
		for k = 1, math.max(#log, #scenes.log) do
			if not sameRegion(scenes.log[k], log[k]) then
				assert.equal(scenes.log[k], log[k], `{where}, what it told: {k}`)
			end
		end
		local all = changed()
		assert.equal(table.concat(all, "\n"), table.concat(step[6], "\n"), `{where}, what changed`)
	end
end

-- A script of widgets.json.
local function script(number: number, from: any)
	begin(number, from[1])
	local atlas = TextureAtlas.new()
	atlas:addRegion(if number % 2 == 0 then "whiteui" else "white", region(32, 32, 1, 1, 9, 11))
	Core.atlas = atlas
	local names = furnish(from[2], from[3], number % 2 == 1)
	table.insert(objects, Selection.new())
	follow(number, from[4], names)
end

-- Runs a file's scripts: play(number, script) each, after prepare(vectors).
function widgets.run(file: string, play: (number, any) -> (), prepare: ((any) -> ())?)
	local vectors = json.decode(fs.readFile(file))
	fields = vectors.fields
	local duration, atlas = ClickListener.visualPressedDuration, Core.atlas
	scenes.hosted(function()
		scenes.pointer.isTouched = function(self: any, pointer: number?): boolean
			return self.touched[pointer or 0] == true
		end
		(Core.batch :: any).draw = function(_: any, _region: any, ...: number)
			tell("region", ...)
		end
		(Core.batch :: any).drawVertices = function(
			_: any,
			_texture: any,
			_vertices: any,
			_offset: number,
			count: number
		)
			tell("vertices", count)
		end
		local ok, e = pcall(function()
			if prepare ~= nil then
				prepare(vectors)
			end
			for i, from in vectors.scripts do
				scenes.pointer.held, scenes.pointer.touched, scenes.pointer.now = false, {}, 1000000000
				scenes.pointer.x, scenes.pointer.y = 0, 0
				scenes.app.type = Application.ApplicationType.desktop
				play(i - 1, from)
			end
		end)
		Scl.setProduct(1)
		ClickListener.visualPressedDuration, Core.atlas = duration, atlas
		if not ok then
			error(e, 0)
		end
	end)
end

widgets.script = script
widgets.begin, widgets.furnish, widgets.follow = begin, furnish, follow
widgets.STYLES, widgets.VARIANTS, widgets.ALIGNS = STYLES, VARIANTS, ALIGNS
widgets.objects, widgets.fonts, widgets.flags = objects, fonts, flags
widgets.ops, widgets.factories = ops, factories
widgets.isOf, widgets.value, widgets.made, widgets.place = isOf, value, made, place
widgets.leaf, widgets.styleOf, widgets.region = leaf, styleOf, region

return widgets
