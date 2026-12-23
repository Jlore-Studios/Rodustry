--!strict
-- Rodustry: original file (GPL-3.0).
-- For the editor's dialogs' specs: plays the cases of tools/extract/VectorsEditorDialogs.java, and with a mouse and a
-- clipboard those of VectorsEditorObjectives.java, on tests/screens.luau.
local assert = require("./assert")
local entities = require("./entities")
local scenes = require("./scenes")
local screens = require("./screens")
local BlockIndexer: any = require("../src/core/ai/BlockIndexer")
local Button = require("../src/core/arc/scene/ui/Button")
local CheckBox = require("../src/core/arc/scene/ui/CheckBox")
local ClickListener = require("../src/core/arc/scene/event/ClickListener")
local Color = require("../src/core/arc/graphics/Color")
local Core = require("../src/core/arc/Core")
local EventType = require("../src/core/game/EventType")
local Events = require("../src/core/arc/Events")
local Fonts = require("../src/core/ui/Fonts")
local GameState = require("../src/core/core/GameState")
local Icon = require("../src/core/gen/Icon")
local Dialog = require("../src/core/arc/scene/ui/Dialog")
local Image = require("../src/core/arc/scene/ui/Image")
local ImageButton = require("../src/core/arc/scene/ui/ImageButton")
local KeyCode = require("../src/core/arc/input/KeyCode")
local MapObjectivesCanvas: any = require("../src/core/editor/MapObjectivesCanvas")
local Obj = require("../src/core/java/Obj")
local PlanetGenerator: any = require("../src/core/maps/generators/PlanetGenerator")
local PlanetGrid = require("../src/core/graphics/g3d/PlanetGrid")
local Sector: any = require("../src/core/type/Sector")
local Seq = require("../src/core/arc/struct/Seq")
local TextButton = require("../src/core/arc/scene/ui/TextButton")
local TextField = require("../src/core/arc/scene/ui/TextField")
local Time = require("../src/core/arc/util/Time")
local UnlockableContent: any = require("../src/core/ctype/UnlockableContent")
local Vars = require("../src/core/Vars")
local Vec2 = require("../src/core/arc/math/geom/Vec2")

local Connector = MapObjectivesCanvas.Connector

local dialogs = {} :: any

-- What the current case told, a string at a time.
local told: { string } = {}

function dialogs.tell(...: any)
	for i = 1, select("#", ...) do
		table.insert(told, `{(select(i, ...))} `)
	end
end

-- Forgets what a step has told so far.
function dialogs.untell()
	table.clear(told)
end

-- The nth element of a class in the scene, from 0.
function dialogs.nth(class: any, n: number): any
	local found: { any } = {}
	Core.scene.root:forEach(function(e)
		if Obj.instanceOf(e, class) then
			table.insert(found, e)
		end
	end)
	return found[n + 1]
end

-- The interface, which gives an icon, and says what else it's asked for and does it at once.
local UI = {}
UI.__index = UI
function UI.getIcon(_self: any, name: string): any
	return (Icon :: any).icons:get(name) or (Core.atlas :: any):getDrawable("error")
end

function UI.loadAnd(_self: any, call: () -> ())
	dialogs.tell("loading")
	call()
end

-- Gives a dumped planet, which has none of the port's, sectors and a generator that tells their size. The planet is the
-- caller's to put back.
function dialogs.sectors(planet: any, size: number, scl: number)
	local presets = planet.sectors
	planet.generator = setmetatable({
		getSizeScl = function(): number
			return scl
		end,
	}, PlanetGenerator)
	planet.sectors = Seq.new()
	for _, tile in PlanetGrid.create(size).tiles do
		local sector = Sector.new(planet, tile)
		sector.preset = presets:get(sector.id).preset
		planet.sectors:add(sector)
	end
end

-- Runs as the recorder's cases do, then puts back what that set. texts: the bundle's, none if none are given.
function dialogs.hosted(vectors: any, run: () -> (), texts: { [string]: string }?)
	local vars = Vars :: any
	entities.content()
	local before = {}
	for _, name in { "state", "ui", "maps", "editor", "world", "logic" } do
		before[name] = vars[name]
	end
	local remove
	local ok, e = pcall(screens.hosted, vectors, function()
		for _, font in { (Fonts :: any).def, (Fonts :: any).outline } do
			local data = font:getData()
			for ch = 33, 126 do
				if string.find("abcxMFE", string.char(ch), 1, true) == nil then
					data:setGlyph(ch, data:getGlyph(string.byte(if ch % 2 == 0 then "b" else "a")))
				end
			end
		end
		vars.state = GameState.new()
		vars.ui = setmetatable({}, UI)
		remove = Events.collect(run)
	end, texts or {})
	if remove ~= nil then
		remove()
	end
	for _, name in { "state", "ui", "maps", "editor", "world", "logic" } do
		vars[name] = before[name]
	end
	if not ok then
		error(e, 0)
	end
end

-- Types a text in a field.
local function write(field: any, text: string)
	field:setProgrammaticChangeEvents(true)
	field:setText(text)
	dialogs.tell(field:isValid())
end

-- Plays a case. typed: its texts. ops: the steps of its own.
function dialogs.play(case: any, typed: { string }, build: () -> (), ops: { [string]: (number) -> () })
	assert.truthy(case)
	local all: { [string]: (number) -> () } = table.clone(ops)
	all.press = function(v)
		dialogs.nth(Button, v):fireClick()
	end
	all.type = function(v)
		write(dialogs.nth(TextField, v // 100), typed[v % 100 + 1])
	end
	all.size = function(v)
		scenes.screen.width = v
		Core.scene:resize(v, 600)
		Events.fire(EventType.ResizeEvent.new())
	end
	all.text = function(v)
		dialogs.nth(TextButton, v):fireClick()
	end
	all.back = function()
		dialogs.tell(Core.scene:keyDown(KeyCode.back))
		Core.scene:keyUp(KeyCode.back)
	end
	screens.play(case, build, all, told, true)
end

-- Puts each element where its number is, in vectors with "elements". One comes after those that it has.
function dialogs.shared(vectors: any): any
	local elements = vectors.elements
	for _, element in elements do
		if element.children ~= nil then
			for i, child in element.children do
				element.children[i] = elements[child + 1]
			end
		end
		if element.tooltip ~= nil then
			element.tooltip = elements[element.tooltip + 1]
		end
	end
	for _, case in vectors.cases do
		for i, step in case do
			if type(step) == "number" then
				case[i] = elements[step + 1]
			elseif type(step[3]) == "number" then
				step[3] = elements[step[3] + 1]
			end
		end
	end
	return vectors
end

local function clicks(e: any): boolean
	for _, l in e:getListeners() do
		if Obj.instanceOf(l, ClickListener) then
			return true
		end
	end
	return false
end

-- The elements of a class in the dialog on top.
local function all(class: any, filter: ((any) -> boolean)?): { any }
	local found = {}
	local dialog: any = Core.scene:getDialog()
	if dialog == nil then
		-- one that hides can leave the one under it without the focus
		for _, e in Core.scene.root:getChildren() do
			if Obj.instanceOf(e, Dialog) then
				dialog = e
			end
		end
	end
	if dialog ~= nil then
		dialog:forEach(function(e)
			if Obj.instanceOf(e, class) and (filter == nil or filter(e)) then
				table.insert(found, e)
			end
		end)
	end
	return found
end

dialogs.all = all

local function click(class: any, n: number, filter: ((any) -> boolean)?)
	local found = all(class, filter)
	if #found == 0 then
		dialogs.tell("none")
	else
		found[n % #found + 1]:fireClick()
	end
end

local function other(e: any): boolean
	return not (Obj.instanceOf(e, ImageButton) or Obj.instanceOf(e, TextButton) or Obj.instanceOf(e, Connector))
end

-- Plays the case of that name as VectorsEditorObjectives' acting does: with a mouse, a clipboard and an interface that say
-- what's asked of them, and each content named and drawn. after runs once its steps are done, while what they set is there. The rest is play's.
function dialogs.acting(
	vectors: any,
	name: string,
	typed: { string },
	build: () -> (),
	own: { [string]: (number) -> () },
	after: (() -> ())?
)
	local tell = dialogs.tell
	dialogs.hosted(vectors, function()
		local vars = Vars :: any
		local time, mobile, indexer = Time.time, vars.mobile, vars.indexer
		vars.indexer = BlockIndexer.new()
		local had: { [any]: any } = {}
		for _, content in Vars.content:getContentMap() do
			for _, u in content do
				if Obj.instanceOf(u, UnlockableContent) then
					had[u] = { u.uiIcon, u.localizedName }
					u.uiIcon = (Core.atlas :: any):find(u.name)
					u.localizedName = u.name
				end
			end
		end
		local clipboard: string?
		local tapped: any
		local app, input = scenes.app, scenes.pointer
		function app.getClipboardText(): string?
			return clipboard
		end
		function app.setClipboardText(_self: any, text: string)
			clipboard = text
			tell("clipboard", text)
		end
		input.mouseReturn = Vec2.new()
		function input.ctrl(): boolean
			return tapped ~= nil
		end
		function input.keyTap(_self: any, key: any): boolean
			return key == tapped
		end
		local ui = vars.ui
		function ui.showInfoFade(_self: any, info: string)
			tell("info", info)
		end
		function ui.showInfo(_self: any, info: string)
			tell("showInfo", info)
		end
		function ui.showErrorMessage(_self: any, text: string)
			tell("error", text)
		end
		function ui.showConfirm(_self: any, title: string, text: string, confirmed: () -> ())
			tell("confirm", title, text)
			confirmed()
		end
		ui.picker = {
			showColor = function(_self: any, color: any, consumer: (any) -> ())
				tell("picker", color:toString())
				consumer(Color.new(0.25, 0.5, 0.75, 1))
			end,
		}
		ui.logic = {
			show = function(_self: any, code: string?, executor: any, privileged: boolean, modified: (string) -> ())
				tell("logic", code or "null", executor or "null", privileged)
				modified("end")
			end,
		}
		local ops: { [string]: (number) -> () } = {
			x = function(v)
				input.x = v
			end,
			y = function(v)
				input.y = v
			end,
			down = function(v)
				tell(Core.scene:touchDown(input.x, input.y, v, KeyCode.mouseLeft))
			end,
			right = function(v)
				tell(Core.scene:touchDown(input.x, input.y, v, KeyCode.mouseRight))
			end,
			drag = function(v)
				Core.scene:touchDragged(input.x, input.y, v)
			end,
			up = function(v)
				Core.scene:touchUp(input.x, input.y, v, KeyCode.mouseLeft)
			end,
			wait = function()
				Time.setMillis(Time.millis() + 120)
			end,
			time = function(v)
				Time.time = v
			end,
			key = function(v)
				tapped = if v == 0 then nil elseif v == 1 then KeyCode.c else KeyCode.v
			end,
			clip = function(v)
				clipboard = if v < 0 then nil else typed[v + 1]
			end,
			icon = function(v)
				click(ImageButton, v)
			end,
			choice = function(v)
				click(TextButton, v)
			end,
			pick = function(v)
				click(TextButton, v, function(b)
					return string.find(b:getText(), "back", 1, true) == nil
				end)
			end,
			image = function(v)
				click(Image, v, clicks)
			end,
			other = function(v)
				click(Button, v, other)
			end,
			checks = function()
				for _, box in all(CheckBox) do
					box:fireClick()
				end
			end,
			write = function(v)
				local field = all(TextField)[v // 100 + 1]
				if field == nil then
					tell("none")
				else
					write(field, typed[v % 100 + 1])
				end
			end,
			fill = function(v)
				for i, field in all(TextField) do
					write(field, typed[(v + i - 1) % #typed + 1])
				end
			end,
			mobile = function(v)
				vars.mobile = v > 0
			end,
		}
		for step, act in own do
			ops[step] = act
		end
		local millis, duration = Time.millis(), ClickListener.visualPressedDuration
		ClickListener.visualPressedDuration = 0
		local ok, e = pcall(dialogs.play, vectors.cases[name], typed, build, ops)
		if ok and after ~= nil then
			ok, e = pcall(after)
		end
		for u, was in had do
			u.uiIcon, u.localizedName = was[1], was[2]
		end
		Time.setMillis(millis)
		ClickListener.visualPressedDuration = duration
		Time.time, vars.mobile, vars.indexer = time, mobile, indexer
		if not ok then
			error(e, 0)
		end
	end)
end

return dialogs
