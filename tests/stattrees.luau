--!strict
-- Rodustry: original file (GPL-3.0).
-- For StatElements.spec: what tools/extract/VectorsPower.java's Trees sets up, and its text for a tree of elements.
--
-- A Label waits for fonts, so while with() runs a table takes text into a stand-in, which keeps its text and style. When
-- Label is there, labels() can go, and tree() can read the real one.
local Cell = require("../src/core/arc/scene/ui/layout/Cell")
local ClickListener = require("../src/core/arc/scene/event/ClickListener")
local Collapser = require("../src/core/arc/scene/ui/layout/Collapser")
local Color = require("../src/core/arc/graphics/Color")
local Core = require("../src/core/arc/Core")
local Element = require("../src/core/arc/scene/Element")
local GameState = require("../src/core/core/GameState")
local HandCursorListener = require("../src/core/arc/scene/event/HandCursorListener")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local Icon = require("../src/core/gen/Icon")
local Image = require("../src/core/arc/scene/ui/Image")
local ImageButton = require("../src/core/arc/scene/ui/ImageButton")
local Locale = require("../src/core/java/Locale")
local MockApplication = require("../src/core/arc/mock/MockApplication")
local MockGraphics = require("../src/core/arc/mock/MockGraphics")
local Num = require("../src/core/java/Num")
local Obj = require("../src/core/java/Obj")
local Pool = require("../src/core/arc/util/pooling/Pool")
local Settings = require("../src/core/arc/Settings")
local Stack = require("../src/core/arc/scene/ui/layout/Stack")
local Settings = require("../src/core/arc/Settings")
local Styles = require("../src/core/ui/Styles")
local Table = require("../src/core/arc/scene/ui/layout/Table")
local TextFormatter = require("../src/core/arc/util/TextFormatter")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegionDrawable = require("../src/core/arc/scene/style/TextureRegionDrawable")
local Tooltip = require("../src/core/arc/scene/ui/Tooltip")
local UI = require("../src/core/core/UI")
local UnlockableContent = require("../src/core/ctype/UnlockableContent")
local Vars = require("../src/core/Vars")

local stattrees = {}

local OUTLINE = {}
-- A cell's fields, in the vectors' order.
local CELL = {
	"minWidth",
	"minHeight",
	"maxWidth",
	"maxHeight",
	"padTop",
	"padLeft",
	"padBottom",
	"padRight",
	"fillX",
	"fillY",
	"align",
	"expandX",
	"expandY",
	"colspan",
	"uniformX",
	"uniformY",
	"endRow",
}

-- What clicks have asked the content dialog to show.
local shows: { string } = {}

-- The text a Label shows: a key of the bundle after an @, if it has it.
local function labelText(text: string): string
	local first = string.sub(text, 1, 1)
	if first == "@" or first == "$" then
		return Core.bundle:get(string.sub(text, 2), text)
	end
	return text
end

-- Runs body while tables take text.
local function labels(body: () -> ())
	local pool: any = Table.cellPool

	local function add(self: any, element: any): any
		if type(element) ~= "string" then
			return Table.add(self, element)
		end
		local label = Element.new()
		label.text = labelText(element)
		local cell = Table.add(self, label)
		cell.style = function(it: any, style: any): any
			label.labelStyle = style
			return it
		end
		return cell
	end
	-- Every table gets a cell for its defaults before anything is put in it.
	pool.obtain = function(self: any): any
		local cell = Pool.obtain(self)
		rawset(cell, "style", nil)
		cell.setLayout = function(it: any, layout: any)
			Cell.setLayout(it, layout)
			layout.add = add
		end
		return cell
	end
	local ok, err = pcall(body)
	pool.obtain = nil
	pool:clear()
	if not ok then
		error(err, 0)
	end
end

function stattrees.region(name: string): any
	return Core.atlas:addRegion(name, Texture.new(name, 32, 32), 0, 0, 32, 32)
end

local function drawable(name: string): any
	return TextureRegionDrawable.new(stattrees.region(name))
end

-- Runs body(clicks) in the client Trees.setup makes, with the vectors' texts, and puts back what was there. A spec that
-- calls it keeps Core and Vars.
function stattrees.with(java: any, body: () -> ())
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()

	-- A tooltip has a timer.
	Core.app = MockApplication.new()
	Core.graphics = MockGraphics.new()
	Core.settings = Settings.new()
	Core.atlas = TextureAtlas.new()
	local region = stattrees.region
	region("error")
	Core.atlas:setErrorRegion("error")
	region("white")
	region("whiteui")
	for _, list in Vars.content:getContentMap() do
		for _, content: any in list do
			if Obj.instanceOf(content, UnlockableContent) then
				content.uiIcon = if content.id % 7 == 3
					then Core.atlas:find("error")
					else region("icon-" .. content.name)
			end
		end
	end
	local i = 0
	for _, unit: any in Vars.content:units() do
		for _, weapon in unit.weapons do
			weapon.region = if i % 3 == 0
				then Core.atlas:find("error")
				else region(if weapon.name == "" then "noname" else weapon.name)
			if i % 2 == 0 and weapon.name ~= "" then
				region(weapon.name .. "-preview")
			end
			i += 1
		end
	end

	local styles, icons, units = table.clone(Styles :: any), table.clone(Icon :: any), table.clone(UI :: any)
	Styles.outlineLabel = OUTLINE
	Styles.grayPanel = drawable("panel")
	Styles.emptyi = ImageButton.ImageButtonStyle.new()
	Styles.emptyi.imageDown = drawable("empty-down")
	Icon.downOpen = drawable("icon-down-open")
	Icon.upOpen = drawable("icon-up-open")
	Icon.info = drawable("icon-info")
	Icon.arrowNoteSmall = drawable("icon-note")
	UI.billions, UI.millions, UI.thousands = "B", "M", "K"

	Core.bundle = I18NBundle.createEmptyBundle()
	Core.bundle.formatter = TextFormatter.new(Locale.ROOT, true)
	for _, format in java.formats do
		Core.bundle:getProperties():put(format[1], format[2])
	end
	for _, text in java.texts do
		Core.bundle:getProperties():put(text, `({text})`)
	end

	local headless = Vars.headless
	Vars.headless = false
	Vars.state = GameState.new()
	Vars.indexer = {
		isBlockPresent = function(): boolean
			return false
		end,
	} :: any
	local ok, err = pcall(labels, body)
	Vars.headless = headless
	for module, was in { [Styles :: any] = styles, [Icon :: any] = icons, [UI :: any] = units } do
		for name in table.clone(module) do
			module[name] = was[name]
		end
	end
	if not ok then
		error(err, 0)
	end
end

-- A whole number as it is, and any other's bits.
local function number(value: any): string
	if type(value) == "boolean" then
		return if value then "1" else "0"
	elseif value == math.floor(value) and math.abs(value) < 2147483648 then
		return string.format("%d", value)
	elseif value == value and Num.f32(value) ~= value then
		error(`{value} isn't a float`, 2)
	end
	return string.format("%08x", Num.floatToIntBits(value) % 4294967296)
end

local function icon(of: any): string
	return if of == nil then "none" else of:getRegion():toString()
end

local plain = Cell.defaults() :: any
local function field(cell: any, name: string): any
	return if name == "endRow" then cell.endRow else cell[name .. "Field"]
end

-- An element and those in it, as Trees.tree writes them.
local function tree(e: any): string
	if e == nil then
		return "-"
	end
	local out: { string } = {}
	local function put(...: string)
		for i = 1, select("#", ...) do
			table.insert(out, (select(i, ...)))
		end
	end
	local button = Obj.instanceOf(e, ImageButton)
	if button then
		put("B ", icon(e:getStyle().imageUp), " ", icon(e:getStyle().imageDown))
	elseif Obj.instanceOf(e, Table) then
		put("T ", icon(e:getBackground()))
		for _, margin in { e:getMarginTop(), e:getMarginLeft(), e:getMarginBottom(), e:getMarginRight(), e:getAlign() } do
			put(" ", number(margin))
		end
		put(" [")
		for i, cell in e:getCells() do
			put(if i > 0 then ", " else "", tree(cell:get()))
			for _, name in CELL do
				local value = number(field(cell, name))
				if value ~= number(field(plain, name)) then
					put(" ", name, "=", value)
				end
			end
		end
		put("]")
	elseif Obj.instanceOf(e, Collapser) then
		put("C ", number(e.collapsed), " ", number(e.seconds), " ")
		put(e.touchableField.name, " [", tree(e.table), "]")
	elseif Obj.instanceOf(e, Stack) then
		put("S [")
		for i, child in e:getChildren() do
			put(if i > 0 then ", " else "", tree(child))
		end
		put("]")
	elseif Obj.instanceOf(e, Image) then
		put("I ", icon(e:getDrawable()), " ", e.scaling.name)
	elseif e.text ~= nil then
		put(if e.labelStyle == OUTLINE then "Lo" else "L", " '", e.text, "'")
	else
		error("an element Trees doesn't know")
	end
	if e.name ~= nil then
		put(" #", e.name)
	end
	if not e.color:equals(Color.white) then
		put(" *", e.color:toString())
	end
	if e.updateField ~= nil then
		put(" u")
	end
	-- A fold that is still moving.
	if e:hasActions() then
		put(" a")
	end
	if not button then
		for _, listener in e:getListeners() do
			if Obj.instanceOf(listener, Tooltip) then
				put(" t", if listener.allowMobile then "m" else "", tree(listener:getContainer()))
			elseif Obj.instanceOf(listener, HandCursorListener) then
				put(" h", number(listener.enabled()), number(listener.checkEnabled))
			elseif Obj.instanceOf(listener, ClickListener) then
				table.clear(shows)
				-- Only a click has a UI: some stats ask whether there is one.
				Vars.ui = {
					content = {
						show = function(_self: any, content: any)
							table.insert(shows, content.name)
						end,
					},
				}
				listener:clicked(nil, 0, 0)
				Vars.ui = nil
				put(" c(", table.concat(shows, " "), ")")
			else
				error("a listener Trees doesn't know")
			end
		end
	end
	return table.concat(out)
end
stattrees.tree = tree

-- What the value puts in a table that holds a cell already, as a stat's does its name.
function stattrees.table(value: (any) -> ()): any
	local t = Table.new()
	t:add("name")
	t:add("wide"):colspan(2)
	t:row()
	t:add("name")
	value(t)
	return t
end

-- What a table shows once its buttons, but for every nth, are clicked.
function stattrees.clicked(t: any, nth: number): any
	local buttons: { any } = {}
	local function find(e: any)
		if Obj.instanceOf(e, ImageButton) then
			table.insert(buttons, e)
		elseif e.getChildren ~= nil then
			for _, child in e:getChildren() do
				find(child)
			end
		end
	end
	find(t)
	if #buttons == 0 then
		return nil
	end
	for i, button in buttons do
		if (i - 1) % nth ~= nth - 1 then
			button:fireClick()
		end
	end
	t:act(0)
	return tree(t)
end

-- The first place two trees part, with what's around it.
function stattrees.parts(got: string, want: string): string
	local at = 1
	while at <= #got and string.byte(got, at) == string.byte(want, at) do
		at += 1
	end
	local from = math.max(at - 60, 1)
	return `at {at}: {string.sub(got, from, at + 60)}\n    Java's: {string.sub(want, from, at + 60)}`
end

return stattrees
