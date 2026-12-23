--!strict
-- Rodustry: original file (GPL-3.0).
-- For tests/payloadreplay.luau: the operations of tools/extract/VectorsPayloads.java's MenuScenario, which open a
-- building's configuration and do things to it, and show what its kind adds to the information panel. Every element must
-- be Java's, and where Java has it. Its Menus.tree says how one is written. prepare makes the client they run in.
local Bar = require("../src/core/ui/Bar")
local Building = require("../src/core/entities/Building")
local Button = require("../src/core/arc/scene/ui/Button")
local Cell = require("../src/core/arc/scene/ui/layout/Cell")
local Color = require("../src/core/arc/graphics/Color")
local ContentType = require("../src/core/ctype/ContentType")
local Core = require("../src/core/arc/Core")
local Element = require("../src/core/arc/scene/Element")
local Events = require("../src/core/arc/Events")
local EventType = require("../src/core/game/EventType")
local Font = require("../src/core/arc/graphics/g2d/Font")
local Group = require("../src/core/arc/scene/Group")
local I18NBundle = require("../src/core/arc/util/I18NBundle")
local Icon = require("../src/core/gen/Icon")
local Image = require("../src/core/arc/scene/ui/Image")
local ImageButton = require("../src/core/arc/scene/ui/ImageButton")
local InputEvent = require("../src/core/arc/scene/event/InputEvent")
local ItemSelection = require("../src/core/world/blocks/ItemSelection")
local Label = require("../src/core/arc/scene/ui/Label")
local Locale = require("../src/core/java/Locale")
local MockApplication = require("../src/core/arc/mock/MockApplication")
local MockGraphics = require("../src/core/arc/mock/MockGraphics")
local Num = require("../src/core/java/Num")
local Obj = require("../src/core/java/Obj")
local Planets = require("../src/core/content/Planets")
local ReqImage = require("../src/core/ui/ReqImage")
local Scene = require("../src/core/arc/scene/Scene")
local ScrollPane = require("../src/core/arc/scene/ui/ScrollPane")
local Sector = require("../src/core/type/Sector")
local SectorInfo = require("../src/core/game/SectorInfo")
local Stack = require("../src/core/arc/scene/ui/layout/Stack")
local Styles = require("../src/core/ui/Styles")
local Table = require("../src/core/arc/scene/ui/layout/Table")
local Team = require("../src/core/game/Team")
local Tex = require("../src/core/gen/Tex")
local TextField = require("../src/core/arc/scene/ui/TextField")
local TextFormatter = require("../src/core/arc/util/TextFormatter")
local Texture = require("../src/core/arc/graphics/Texture")
local TextureAtlas = require("../src/core/arc/graphics/g2d/TextureAtlas")
local TextureRegion = require("../src/core/arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../src/core/arc/scene/style/TextureRegionDrawable")
local Tooltip = require("../src/core/arc/scene/ui/Tooltip")
local UnlockableContent = require("../src/core/ctype/UnlockableContent")
local UI: any = require("../src/core/core/UI")
local Vars = require("../src/core/Vars")

local f32 = Num.f32
local vars: any = Vars

local blockmenus = {}

-- What the menus called, the sectors with a base, and who waits for a sector to be chosen.
local log: { string } = {}
local bases: { any } = {}
local chosen: any = nil
-- The two items' selectionSize before prepare.
local sizes: { [string]: number } = {}
-- A button style's name, by its drawable.
local styles: { [any]: string } = {}

local function region(name: string): any
	return (Core.atlas :: any):addRegion(name, Texture.new(name, 32, 32), 0, 0, 32, 32)
end

local function drawable(name: string): any
	return TextureRegionDrawable.new(region(name))
end

local function button(name: string): any
	local style = ImageButton.ImageButtonStyle.new()
	style.up = drawable(name .. "-up")
	style.checked = drawable(name .. "-checked")
	styles[style.up] = name
	return style
end

-- VectorsPayloads.java's Menus.font: a letter's width comes from its code.
function blockmenus.font(): any
	local data = Font.FontData.new()
	data.capHeight = 13
	for ch = string.byte(" "), 126 do
		local glyph = Font.Glyph.new()
		glyph.id = ch
		glyph.width = ch % 7 + 3
		glyph.height = 8
		glyph.xadvance = ch % 5 + 4
		data:setGlyph(ch, glyph)
	end
	return Font.new(data, TextureRegion.new(Texture.new("font", 32, 32)), false)
end

-- Menus.setup, and VectorsPower's Trees.setup before it. The content is there, and a spec that calls it keeps Core,
-- Styles, Icon and Tex.
function blockmenus.prepare()
	local core: any = Core
	core.app = MockApplication.new()
	core.graphics = MockGraphics.new()
	core.atlas = TextureAtlas.new()
	region("error")
	core.atlas:setErrorRegion("error")
	region("white")
	region("whiteui")
	for _, list in Vars.content:getContentMap() do
		for _, content: any in list do
			if Obj.instanceOf(content, UnlockableContent) then
				content.uiIcon = if content.id % 7 == 3
					then core.atlas:find("error")
					else region("icon-" .. content.name)
			end
		end
	end

	local font = blockmenus.font()
	core.scene = Scene.new()
	core.scene:addStyle(Label.LabelStyle, Label.LabelStyle.new(font, Color.white))
	core.scene:addStyle(Button.ButtonStyle, Button.ButtonStyle.new())
	UI.thousands = "K"
	Styles.outlineLabel = Label.LabelStyle.new(font, Color.white)
	local field = TextField.TextFieldStyle.new()
	field.font = font
	field.fontColor = Color.white
	core.scene:addStyle(TextField.TextFieldStyle, field)
	Tex.whiteui = drawable("whiteui")
	table.clear(styles)
	for _, name in { "black3", "black6" } do
		Styles[name] = drawable(name)
	end
	for _, name in { "clearNoneTogglei", "clearNonei", "cleari" } do
		Styles[name] = button(name)
	end
	Styles.smallPane = ScrollPane.ScrollPaneStyle.new()
	for _, name in { "cancel", "downOpen", "upOpen", "zoom" } do
		Icon[name] = drawable("icon-" .. name)
	end
	Icon.icons = (getmetatable(Icon.icons) :: any).new()
	for _, command in Vars.content:unitCommands() do
		if command.icon ~= "production" then
			Icon.icons:put(command.icon, drawable("icon-" .. command.icon))
		end
	end

	core.bundle = I18NBundle.createEmptyBundle()
	core.bundle.formatter = TextFormatter.new(Locale.ROOT, true)
	for key, text in
		{
			none = "(none)",
			["launch.destination"] = "to {0}",
			["landing.sources"] = "from {0}",
			["landing.import"] = "{0} at {1}",
		}
	do
		core.bundle:getProperties():put(key, text)
	end
	table.clear(bases)

	-- Icons past what a button has room for, either way.
	sizes = { sand = Vars.content:item("sand").selectionSize, lead = Vars.content:item("lead").selectionSize }
	Vars.content:item("sand").selectionSize = 45
	Vars.content:item("lead").selectionSize = -2
end

-- A whole number as it is, and any other's bits (Trees.number).
local function number(value: any): string
	if type(value) == "boolean" then
		return if value then "1" else "0"
	elseif value == math.floor(value) and math.abs(value) < 2147483648 then
		return string.format("%d", value)
	end
	return string.format("%08x", Num.floatToIntBits(value) % 4294967296)
end

-- A cell's fields, in the vectors' order (Trees.CELL).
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
local function cellField(cell: any, name: string): any
	return if name == "endRow" then cell.endRow else cell[name .. "Field"]
end

local function icon(of: any): string
	return if of == nil then "none" else of:getRegion():toString()
end

local cells: (any, number) -> string

local function tree(e: any): string
	if e == nil then
		return "-"
	end
	local out: string
	if Obj.instanceOf(e, ScrollPane) then
		local own = e:getStyle() == Styles.smallPane
		out = `P {e.disableX} {e.disableY} {e.overscrollX} {e.overscrollY} {own} [{tree(e:getWidget())}]`
	elseif Obj.instanceOf(e, TextField) then
		out = `F '{e:getText()}' '{e:getMessageText()}'`
	elseif Obj.instanceOf(e, Image) then
		out = `I {icon(e:getDrawable())} {e.scaling.name}`
	elseif Obj.instanceOf(e, Label) then
		out = `L '{e:getText()}' {e.wrap}`
	elseif Obj.instanceOf(e, Table) then
		out = if Obj.instanceOf(e, ImageButton)
			then `B {styles[e:getStyle().up]} {icon(e:getStyle().imageUp)} {e:isChecked()}`
			else `T {icon(e:getBackground())}`
		out ..= ` {e:getAlign()} {cells(e, 0)}`
	elseif Obj.instanceOf(e, ReqImage) then
		out = `R {e:valid()} {tree(e:getChildren():first())}`
	elseif Obj.instanceOf(e, Bar) then
		out = `Bar '{e.nameText}' {number(f32(e.fraction()))}`
	elseif Obj.instanceOf(e, Stack) then
		out = "S ["
		for _, child in e:getChildren() do
			out ..= tree(child) .. ";"
		end
		out ..= "]"
	else
		error("an element Menus doesn't know")
	end
	if not e.color:equals(Color.white) then
		out ..= " *" .. e.color:toString()
	end
	if type(e.isDisabled) == "function" and e:isDisabled() then
		out ..= " off"
	end
	for _, listener in e:getListeners() do
		if Obj.instanceOf(listener, Tooltip) then
			out ..= " t" .. cells(listener:getContainer(), 0)
		end
	end
	for _, at in { e.x, e.y, e:getWidth(), e:getHeight() } do
		out ..= " " .. number(at)
	end
	return out
end

local plain = Cell.defaults() :: any
function cells(of: any, from: number): string
	local out: { string } = {}
	for i = from, of:getCells().size - 1 do
		local cell = of:getCells():get(i)
		local one = tree(cell:get())
		for _, name in CELL do
			local value = number(cellField(cell, name))
			if value ~= number(cellField(plain, name)) then
				one ..= ` {name}={value}`
			end
		end
		table.insert(out, one)
	end
	return `[{table.concat(out, ", ")}]`
end

-- Every element of a class in this one, in Java's order.
local function all(e: any, class: any, out: { any }?): { any }
	local found = out or {}
	if Obj.instanceOf(e, class) then
		table.insert(found, e)
	end
	if Obj.instanceOf(e, Group) then
		for _, child in e:getChildren() do
			all(child, class, found)
		end
	end
	return found
end

local function bits(value: number): number
	return Num.floatToIntBits(value) % 4294967296
end

local function sectors(): { any }
	local out = {}
	for i, sector in bases do
		local rates = sector.info.importRateCache
		out[i] = {
			if sector.info.destination == nil then -1 else sector.info.destination.id,
			if rates == nil then "null" else bits(rates[Vars.content:item("copper").id + 1]),
		} :: { any }
	end
	return out
end

local function configuration(value: any): string
	return if type(value) == "table" and value.name ~= nil then value.name else Obj.toString(value)
end

type Same = (what: string, ours: any, java: any) -> ()

local ACTS: { [string]: (b: any, into: any, pane: any, given: string) -> () } = {
	open = function(b, into)
		b:buildConfiguration(into)
	end,
	click = function(_b, into, _pane, given)
		all(into, ImageButton)[tonumber(given) :: number + 1]:fireClick()
	end,
	type = function(_b, into, _pane, given)
		local field = all(into, TextField)[1]
		field:setText(given)
		field:change()
	end,
	scroll = function(_b, _into, pane, given)
		pane:setScrollYForce(tonumber(given) :: number)
	end,
	choose = function(_b, _into, _pane, given)
		chosen(Planets.serpulo.sectors:get(tonumber(given)))
	end,
	abroad = function(_b, _into, _pane, given)
		chosen(Planets.erekir.sectors:get(tonumber(given)))
	end,
	wait = function() end,
}
local function leave(pane: any, focus: any)
	local scene: any = Core.scene
	scene:setScrollFocus(focus)
	local event = InputEvent.new()
	event.type = InputEvent.InputEventType.exit
	pane:fire(event)
	table.insert(log, `focus {scene:getScrollFocus() == focus}`)
end
function ACTS.leave(_b, _into, pane)
	leave(pane, pane)
end
function ACTS.pass(_b, into, pane)
	leave(pane, into)
end

local function menu(op: any, same: Same)
	local b = Vars.world:build(op.x, op.y)
	vars.control = {
		input = {
			config = {
				getSelected = function()
					return b
				end,
				hideConfig = function()
					table.insert(log, "hide")
				end,
			},
		},
	}
	vars.ui = {
		planet = {
			showSelect = function(_self: any, from: any, listener: any)
				table.insert(log, `select from {from.id}`)
				chosen = listener
			end,
		},
	}
	local function configured(e: any)
		table.insert(log, "configure " .. configuration(e.value))
	end
	Events.on(EventType.ConfigEvent, configured)
	Vars.headless = false

	local scene: any = Core.scene
	local into: any = Table.new()
	scene:add(into)
	for i, act in op.acts do
		table.clear(log)
		local what, given = string.match(act[1], "^(%S+) ?(.*)$")
		ACTS[what :: string](b, into, all(into, ScrollPane)[1], given :: string)
		into:pack()
		scene:act(f32(1 / 60))
		into:pack()
		local at = `act {i}, {act[1]}`
		same(`{at}: what it called`, table.clone(log), act[2])
		same(`{at}: its elements`, tree(into), act[3])
		same(`{at}: selectScroll`, bits(b.block.selectScroll), act[4])
		same(`{at}: the sectors`, sectors(), act[5])
	end
	into:remove()
	Events.remove(EventType.ConfigEvent, configured)
end

-- Every overload of buildTable.
local function overloads(op: any, same: Same)
	local block, items = Vars.content:block("sorter"), Vars.content:items()
	local function holder(): any
		return Vars.content:item("lead")
	end
	local function consumer() end
	local tables: { any } = {}
	for i = 1, 8 do
		tables[i] = Table.new()
	end
	ItemSelection.buildTable(tables[1], items, holder, consumer)
	ItemSelection.buildTable(tables[2], items, holder, consumer, false)
	ItemSelection.buildTable(tables[3], items, holder, consumer, 7)
	ItemSelection.buildTable(block, tables[4], items, holder, consumer)
	ItemSelection.buildTable(block, tables[5], items, holder, consumer, false)
	ItemSelection.buildTable(block, tables[6], items, holder, consumer, 2, 6)
	ItemSelection.buildTable(tables[7], items, holder, consumer, 3, 5)
	ItemSelection.buildTable(block, tables[8], items, holder, consumer, false, 4, 3)
	for i, into in tables do
		into:pack()
		same(`overload {i}`, tree(into), op.out[i])
	end
end

-- The whole panel, then what the kind adds alone: there, what every building shows is one cell.
local function display(op: any, same: Same)
	local b = Vars.world:build(op.x, op.y)
	vars.player = { team = Team.get(op.team) }
	Vars.headless = false
	local whole: any = Table.new();
	(Core.scene :: any):add(whole)
	b:display(whole)
	whole:pack();
	(Core.scene :: any):act(f32(1 / 60))
	whole:pack()
	same("the panel", tree(whole), op.panel)
	whole:remove()
	local common = (Building :: any).display;
	(Building :: any).display = function(_self: any, into: any)
		into:add(Element.new())
	end

	local scene: any = Core.scene
	local into: any = Table.new()
	scene:add(into)
	local ok, err = pcall(b.display, b, into);
	(Building :: any).display = common
	if not ok then
		error(err, 0)
	end
	into:pack()
	scene:act(f32(1 / 60))
	local alone: any = Table.new()
	local row = into:getCells().size > 1 and into:getCells():get(0):isEndRow()
	for i = 1, into:getCells().size - 1 do
		local cell = into:getCells():get(i)
		alone:add(cell:get()):set(cell)
	end
	scene:add(alone)
	alone:pack()
	same("whether it starts a row", row, op.row)
	same("what it adds", tree(alone), op.tree)
	alone:remove()
	into:remove()
end

-- An operation that sees the game as a client does, and what it has of one put back after.
local function client(run: (any, Same) -> ()): (any, Same) -> ()
	return function(op, same)
		local headless, control, ui, player = Vars.headless, vars.control, vars.ui, vars.player
		local saveInfo = Sector.saveInfo
		-- It needs the settings, which another lane has.
		Sector.saveInfo = function(sector: any)
			table.insert(log, `saved {sector.id}`)
		end
		local ok, err = xpcall(run, function(message: any): string
			return `{message}\n{debug.traceback()}`
		end, op, same)
		Vars.headless, vars.control, vars.ui, vars.player = headless, control, ui, player
		Sector.saveInfo = saveInfo
		if not ok then
			error(err, 0)
		end
	end
end

blockmenus.tree = tree
blockmenus.all, blockmenus.button, blockmenus.drawable, blockmenus.log = all, button, drawable, log

-- What the operations changed of the content, for clear: each content's fields as they were.
local changed: { [any]: { [string]: any } } = {}
local function change(content: any, name: string, value: any)
	local was = changed[content] or {}
	changed[content] = was
	if was[name] == nil then
		was[name] = content[name]
	end
	content[name] = value
end

blockmenus.ops = {
	menu = client(menu),
	display = client(display),
	overloads = client(overloads),
	unitFlag = function(op: any)
		local unit: any = Vars.content:getByName(ContentType.unit, op.type)
		assert(type(unit[op.name]) == "boolean", op.name)
		change(unit, op.name, op.value)
	end,
	planet = function(op: any)
		Vars.state.rules.planet = Vars.content:planet(op.name)
	end,
	unlock = function(op: any)
		local kind = (ContentType :: any)[op.type]
		local content: any = Vars.content:getByName(kind, op.name)
		change(content, "unlocked", op.unlocked)
	end,
	base = function(op: any)
		local sector = Planets.serpulo.sectors:get(op.sector)
		if sector ~= Vars.state.rules.sector then
			sector.info = SectorInfo.new()
		end
		sector.info.hasCore = true
		sector.save = {}
		sector.info.destination = Planets.serpulo.sectors:get(op.destination)
		local stat = SectorInfo.ExportStat.new()
		stat.mean = Num.intBitsToFloat(op.rate)
		sector.info.export:put(Vars.content:item(op.item), stat)
		table.insert(bases, sector)
	end,
	legacy = function(op: any)
		Planets.serpulo.campaignRules.legacyLaunchPads = op.value
	end,
} :: { [string]: (any, Same) -> () }

-- Takes what prepare and the operations left away again.
function blockmenus.clear()
	for content, was in changed do
		for name, value in was do
			content[name] = value
		end
	end
	table.clear(changed)
	for name, size in sizes do
		Vars.content:item(name).selectionSize = size
	end
	for _, sector in bases do
		sector.save = nil
		sector.info = SectorInfo.new()
	end
	table.clear(bases)
end

return blockmenus
