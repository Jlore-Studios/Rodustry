--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/builder/UiTreeBuilder.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a cast of a value to the wrong type is an error by its name.

-- Builds a UI into an existing Table from a NodeBuilder tree.
local Align = require("../../arc/util/Align")
local Button = require("../../arc/scene/ui/Button")
local ButtonGroup = require("../../arc/scene/ui/ButtonGroup")
local CheckBox = require("../../arc/scene/ui/CheckBox")
local Color = require("../../arc/graphics/Color")
local Core = require("../../arc/Core")
local Disableable = require("../../arc/scene/utils/Disableable")
local Icon = require("../../gen/Icon")
local Image = require("../../arc/scene/ui/Image")
local ImageButton = require("../../arc/scene/ui/ImageButton")
local JavaString = require("../../java/JavaString")
local KeyCode = require("../../arc/input/KeyCode")
local Label = require("../../arc/scene/ui/Label")
local MenuResult = require("./MenuResult")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local ObjectMap = require("../../arc/struct/ObjectMap")
local Scaling = require("../../arc/util/Scaling")
local Scl = require("../../arc/scene/ui/layout/Scl")
local ScrollPane = require("../../arc/scene/ui/ScrollPane")
local Seq = require("../../arc/struct/Seq")
local Slider = require("../../arc/scene/ui/Slider")
local Stack = require("../../arc/scene/ui/layout/Stack")
local Strings = require("../../arc/util/Strings")
local Styles = require("../Styles")
local Table = require("../../arc/scene/ui/layout/Table")
local TextButton = require("../../arc/scene/ui/TextButton")
local TextField = require("../../arc/scene/ui/TextField")
local Touchable = require("../../arc/scene/event/Touchable")
local UiBuilder = require("./UiBuilder")
local UiKey = require("./UiKey")
local UiStyleLookup = require("./UiStyleLookup")
local WrapTable = require("../../arc/scene/ui/layout/WrapTable")

local f32 = Num.f32

local UiTreeBuilder = {}

-- DataImagePacker.serverRegionPrefix: what the names of images from the server begin with.
local SERVER_REGION = "net-"

local TextButtonStyle = (TextButton :: any).TextButtonStyle
local ImageButtonStyle = (ImageButton :: any).ImageButtonStyle
local isNode = (UiBuilder :: any).NodeBuilder.instanceOf

type Context = {
	resultListener: ((any) -> ())?,
	idElements: any,
	buttonGroups: any,
	images: any,
}

-- BuildContext.group(name)
local function groupOf(ctx: Context, name: string): any
	return ctx.buttonGroups:getProv(name, ButtonGroup.new)
end

-- Java's cast of a prop's value.
local function cast(value: any, to: string, name: string): any
	if type(value) ~= to then
		error(`ClassCastException: {Obj.toString(value)} is not a {name}`, 0)
	end
	return value
end

local function float(value: any): number
	return cast(value, "number", "Float")
end

local function text(value: any): string
	return cast(value, "string", "String")
end

local ALIGNS: { [string]: number } = {
	center = Align.center,
	top = Align.top,
	bottom = Align.bottom,
	left = Align.left,
	right = Align.right,
	topLeft = Align.topLeft,
	topRight = Align.topRight,
	bottomLeft = Align.bottomLeft,
	botLeft = Align.bottomLeft,
	bottomRight = Align.bottomRight,
	botRight = Align.bottomRight,
}

local function parseAlign(value: string): number
	return ALIGNS[value] or Align.center
end

-- placeholder: shown instead of the error sprite if name isn't streamed from the server yet.
local function findDrawable(name: string, placeholder: string?): any
	if Core.atlas:has(name) then
		return Core.atlas:drawable(name)
	end
	--icons are a fallback (TODO: bad idea?)
	local result = (Icon :: any).icons:get(name)
	if result ~= nil then
		return result
	end

	if placeholder ~= nil then
		return findDrawable(placeholder, nil)
	end
	return Core.atlas:drawable("nomap") -- no placeholder provided, use the default of the map preview texture
end

-- Evaluates a condition string: "portrait", "landscape", or "width|height >=|>|<|<= number".
local function evalCondition(cond: string): boolean
	cond = JavaString.trim(cond)
	if cond == "portrait" then
		return Core.graphics:isPortrait()
	elseif cond == "landscape" then
		return not Core.graphics:isPortrait()
	end

	-- Java's split("\\s+"), whose \s has no other space than these.
	local parts = string.split((string.gsub(cond, "[ \t\n\v\f\r]+", " ")), " ")
	if #parts ~= 3 then
		return true -- malformed - don't block layout
	end

	local dim = 0
	if parts[1] == "width" then
		dim = f32(Core.scene:getWidth() / Scl.scl(1))
	elseif parts[1] == "height" then
		dim = f32(Core.scene:getHeight() / Scl.scl(1))
	end
	local num = Strings.parseFloat(parts[3], 0 / 0)
	if num ~= num then
		return true
	end

	local op = parts[2]
	if op == ">=" then
		return dim >= num
	elseif op == ">" then
		return dim > num
	elseif op == "<=" then
		return dim <= num
	elseif op == "<" then
		return dim < num
	end
	return true
end

-- The props of a cell that are true or absent.
local SWITCHES: { [any]: string } = {}
for _, name in
	{
		"grow",
		"growX",
		"growY",
		"fill",
		"fillX",
		"fillY",
		"expand",
		"expandX",
		"expandY",
		"uniform",
		"uniformX",
		"uniformY",
	}
do
	SWITCHES[UiKey[name]] = name
end

-- The props of a cell that are floats.
local FLOATS: { [any]: string } = {}
for _, name in
	{
		"width",
		"height",
		"size",
		"minWidth",
		"maxWidth",
		"minHeight",
		"maxHeight",
		"pad",
		"padTop",
		"padLeft",
		"padBottom",
		"padRight",
	}
do
	FLOATS[UiKey[name]] = name
end

local function applyCellProp(cell: any, key: any, value: any)
	if value == true then
		if SWITCHES[key] ~= nil then
			cell[SWITCHES[key]](cell)
		elseif key == UiKey.disabled then
			--not a cell property, technically, only applies to buttons/sliders/text fields
			local element = cell:get()
			if Disableable.instanceOf(element) then
				element:setDisabled(true)
			end
		end
	elseif FLOATS[key] ~= nil then
		cell[FLOATS[key]](cell, float(value))
	elseif key == UiKey.align then
		cell:align(parseAlign(text(value)))
	elseif key == UiKey.colspan then
		cell:colspan(Num.toInt(float(value)))
	elseif key == UiKey.color then
		--technically not a layout property, but all elements have it, so it's applied here
		if type(value) == "string" then
			cell:color(Strings.parseColor(value, Color.white))
		end
	end
end

-- Properties that apply to the table itself rather than to a cell (found loose in a table's body).
local function applyTableProp(root: any, key: any, value: any)
	if key == UiKey.background then
		root:setBackground(findDrawable(text(value), "error"))
	elseif key == UiKey.margin then
		root:margin(float(value))
	elseif key == UiKey.align then
		root:align(parseAlign(text(value)))
	end
end

local function fireResult(ctx: Context, result: string)
	local res = MenuResult.new(result)
	for _, entry in ctx.idElements do
		local id, el = entry.key, entry.value
		if el == nil then
			continue
		elseif Obj.instanceOf(el, Slider) then
			res.values:put(id, el:getValue())
		elseif
			Obj.instanceOf(el, Stack)
			and el:getChildren().size > 0
			and Obj.instanceOf(el:getChildren():get(0), Slider)
		then
			res.values:put(id, el:getChildren():get(0):getValue())
		elseif Obj.instanceOf(el, TextField) then
			res.values:put(id, el:getText())
		elseif Obj.instanceOf(el, CheckBox) then
			res.values:put(id, el:isChecked())
		elseif Obj.instanceOf(el, Button) and el:getStyle().checked ~= nil then
			--the only thing distinguishing buttons that can be checked is that they have a style for it; it's just not
			--visible otherwise.
			res.values:put(id, el:isChecked())
		end
	end
	local listener = ctx.resultListener
	if listener == nil then
		error("NullPointerException: no listener for the result", 0)
	end
	listener(res)
end

-- Sets up the click callback and button group, if present.
local function wireButton(element: any, node: any, ctx: Context)
	local group = node:str(UiKey.group)
	if group ~= nil then
		groupOf(ctx, group):add(element)
	end

	element:setChecked(node:bool(UiKey.checked))

	local result = node:str(UiKey.clicked)
	if result ~= nil and ctx.resultListener ~= nil then
		element:clicked(function()
			fireResult(ctx, result)
		end)
	end
end

-- Looks up a style by the node's "style" value (if set) and applies it; no-op if absent/unknown.
local function applyStyle(node: any, styleType: any, element: any): boolean
	local name = node:str(UiKey.style)
	if name == nil then
		return false
	end
	local style = UiStyleLookup.get(styleType, name)
	if style ~= nil then
		element:setStyle(style)
		return true
	end
	return false
end

-- Track server-streamed images so that they can be reloaded when streaming finishes.
local function track(ctx: Context, region: string, image: any)
	if string.sub(region, 1, #SERVER_REGION) == SERVER_REGION then
		ctx.images:getProv(region, Seq.new):add(image)
	end
end

local buildInto: (root: any, entries: any, ctx: Context) -> ()

local nodes: { [any]: (node: any, ctx: Context) -> any } = {}

-- Constructs the element for one node. nil for one that isn't known or supported.
local function addNode(kind: any, node: any, ctx: Context): any
	local make = nodes[kind]
	return if make == nil then nil else make(node, ctx)
end

nodes[UiKey.table] = function(node, ctx)
	local bg = node:str(UiKey.background)
	local t = if node:bool(UiKey.wrap) then WrapTable.new() else Table.new()
	if bg ~= nil then
		t:background(findDrawable(bg, "error"))
	end
	local margin = node:num(UiKey.margin)
	if margin ~= nil then
		t:margin(margin)
	end

	buildInto(t, node.entries, ctx) -- recurse with a fresh defaults scope
	return t
end

nodes[UiKey.stack] = function(node, ctx)
	local stack: any = Stack.new()
	stack.touchableField = Touchable.childrenOnly

	--simplified creation compared to table; no cells are involved
	for _, entry in node.entries do
		local child = entry.value
		if not isNode(child) then
			continue
		end
		local cond = child:str(UiKey.condition)
		if cond ~= nil and not evalCondition(cond) then
			continue
		end

		local element = addNode(entry.key, child, ctx)
		if element == nil then
			continue -- unknown/unsupported node - skip for forward compat
		end
		local id = child:str(UiKey.id)
		if id ~= nil then
			element.name = id
			ctx.idElements:put(id, element)
		end
		local color = child:str(UiKey.color) -- Apply color if provided
		if color ~= nil then
			element:setColor(Strings.parseColor(color, Color.white))
		end

		stack:add(element)
	end
	return stack
end

nodes[UiKey.pane] = function(node, ctx)
	local inner = Table.new()
	buildInto(inner, node.entries, ctx)
	local pane = ScrollPane.new(inner)
	applyStyle(node, (ScrollPane :: any).ScrollPaneStyle, pane)
	return pane
end

nodes[UiKey.label] = function(node, _ctx)
	local label = Label.new(node:str(UiKey.text, ""))
	label:setWrap(node:bool(UiKey.wrap))
	local labelAlign = node:str(UiKey.labelAlign)
	if labelAlign ~= nil then
		label:setAlignment(parseAlign(labelAlign))
	end
	applyStyle(node, (Label :: any).LabelStyle, label)
	return label
end

nodes[UiKey.image] = function(node, ctx)
	local region = node:str(UiKey.region, node:str(UiKey.icon, "error"))
	local image = Image.new(findDrawable(region, node:str(UiKey.placeholder)))
	track(ctx, region, image)
	local scl = node:str(UiKey.scaling)
	if scl ~= nil then
		for _, scaling in Scaling.all do
			if scaling.name == scl then
				image:setScaling(scaling)
			end
		end
	end
	return image
end

nodes[UiKey.button] = function(node, ctx)
	local btn = TextButton.new(node:str(UiKey.text, ""))
	applyStyle(node, TextButtonStyle, btn)

	local icon = node:str(UiKey.icon)
	if icon ~= nil then
		local iconImage = Image.new(findDrawable(icon, node:str(UiKey.placeholder))):setScaling(Scaling.fit)
		track(ctx, icon, iconImage)
		btn:add(iconImage):size(32)
		btn:getCells():reverse()
	end
	wireButton(btn, node, ctx)
	return btn
end

nodes[UiKey.imageButton] = function(node, ctx)
	local icon = node:str(UiKey.icon)
	local btn = ImageButton.new(if icon ~= nil then findDrawable(icon, node:str(UiKey.placeholder)) else nil)
	if icon ~= nil then
		track(ctx, icon, btn:getImage())
	end
	applyStyle(node, ImageButtonStyle, btn)
	wireButton(btn, node, ctx)
	return btn
end

nodes[UiKey.field] = function(node, ctx)
	local field = TextField.new(node:str(UiKey.text, ""))
	local hint = node:str(UiKey.hint)
	if hint ~= nil then
		field:setMessageText(hint)
	end
	local maxLen = node:num(UiKey.maxLength)
	field:setMaxLength(if maxLen == nil then 1000 else math.min(Num.toInt(maxLen), 1000))
	local enter = node:str(UiKey.enter)
	if enter ~= nil then
		field:keyDown(KeyCode.enter, function()
			fireResult(ctx, enter)
		end)
	end
	applyStyle(node, (TextField :: any).TextFieldStyle, field)
	return field
end

nodes[UiKey.check] = function(node, ctx)
	local box = CheckBox.new(node:str(UiKey.text, ""))
	box:setChecked(node:bool(UiKey.checked))
	local group = node:str(UiKey.group)
	if group ~= nil then
		groupOf(ctx, group):add(box)
	end
	applyStyle(node, (CheckBox :: any).CheckBoxStyle, box)
	return box
end

nodes[UiKey.slider] = function(node, _ctx)
	local slider =
		Slider.new(node:num(UiKey.min, 0), node:num(UiKey.max, 1), node:num(UiKey.step, f32(0.1)), false, nil)
	local def = node:num(UiKey.defaultValue)
	if def ~= nil then
		slider:setValue(def)
	end
	applyStyle(node, (Slider :: any).SliderStyle, slider)

	local said = node:str(UiKey.text)
	local bundleKey = if said ~= nil and string.sub(said, 1, 1) == "@" then string.sub(said, 2) else nil

	local label: any = Label.new(function(): string
		local formatted = Strings.autoFixed(slider:getValue(), 2)
		if bundleKey ~= nil then
			return (Core.bundle :: any):format(bundleKey, { formatted })
		elseif said ~= nil then
			return `{said}: {formatted}`
		end
		return formatted
	end)
	label:setAlignment(Align.center)
	label.touchableField = Touchable.disabled
	label:setStyle((Styles :: any).outlineLabel)
	return Stack.new({ slider, label } :: { any })
end

nodes[UiKey.buttonTable] = function(node, ctx)
	local btn = Button.new()
	--can use any button style
	if not applyStyle(node, TextButtonStyle, btn) then
		applyStyle(node, ImageButtonStyle, btn)
	end
	local margin = node:num(UiKey.margin)
	if margin ~= nil then
		btn:margin(margin)
	end
	buildInto(btn, node.entries, ctx) -- build the button's own contents into it, like table/pane
	wireButton(btn, node, ctx)
	return btn
end

function buildInto(root: any, entries: any, ctx: Context)
	-- defaults{} only affects cells added later within this same block, not nested table/pane blocks
	local defaults: { any } = {}

	for _, entry in entries do
		local node = entry.value
		if entry.key == UiKey.row then
			root:row()
		elseif isNode(node) then
			if entry.key == UiKey.defaults then
				for _, e in node.entries do
					table.insert(defaults, e)
				end
				continue
			end

			local cond = node:str(UiKey.condition)
			if cond ~= nil and not evalCondition(cond) then
				continue -- condition false - node is not added at all
			end

			local cell = if entry.key == UiKey.space then root:add() else root:add(addNode(entry.key, node, ctx))

			for _, d in defaults do
				applyCellProp(cell, d.key, d.value)
			end
			for _, e in node.entries do
				if not isNode(e.value) then
					applyCellProp(cell, e.key, e.value)
				end
			end

			local id = node:str(UiKey.id)
			if id ~= nil then
				cell:name(id) -- assigns element.name via Cell.name()
				ctx.idElements:put(id, cell:get())
			end
		else
			applyTableProp(root, entry.key, node) -- a loose prop on this table's own body (background, margin, ...)
		end
	end
end

-- Result of building a NodeBuilder: named elements (those with an explicit id), plus any server-streamed images, keyed by
-- region name.
export type BuildResult = { idElements: any, images: any }

function UiTreeBuilder.build(root: any, builder: any, resultListener: ((any) -> ())?): BuildResult
	local ctx: Context = {
		resultListener = resultListener,
		idElements = ObjectMap.new(),
		buttonGroups = ObjectMap.new(),
		images = ObjectMap.new(),
	}
	buildInto(root, builder.entries, ctx)
	return { idElements = ctx.idElements, images = ctx.images }
end

return table.freeze(UiTreeBuilder)
