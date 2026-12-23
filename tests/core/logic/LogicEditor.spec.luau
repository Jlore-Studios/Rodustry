--!strict
-- Rodustry: original file (GPL-3.0).
-- The logic editor against upstream's own (tools/extract/VectorsSystems.java, logiceditor.json). Upstream's LCanvas,
-- statements and LogicDialog ran in a scene whose styles, icons and text carry their names. The port repeats what was
-- done there, click by click, in a scene like it, and must show and hold the same after each: every label, field, button
-- and cell of a statement and its popups, the canvas's layout and arrows, and the program it saves.
local assert = require("../../assert")
local json = require("../../../tools/json")
local scenes = require("../../scenes")
local screens = require("../../screens")
local Align = require("../../../src/core/arc/util/Align")
local Button = require("../../../src/core/arc/scene/ui/Button")
local Color = require("../../../src/core/arc/graphics/Color")
local Core: any = require("../../../src/core/arc/Core")
local Element = require("../../../src/core/arc/scene/Element")
local EventType = require("../../../src/core/game/EventType")
local Events = require("../../../src/core/arc/Events")
local Font = require("../../../src/core/arc/graphics/g2d/Font")
local Fonts: any = require("../../../src/core/ui/Fonts")
local GameState = require("../../../src/core/core/GameState")
local GlobalVarsDialog = require("../../../src/core/logic/GlobalVarsDialog")
local Group = require("../../../src/core/arc/scene/Group")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Icon: any = require("../../../src/core/gen/Icon")
local Image = require("../../../src/core/arc/scene/ui/Image")
local ImageButton = require("../../../src/core/arc/scene/ui/ImageButton")
local InputEvent = require("../../../src/core/arc/scene/event/InputEvent")
local InputListener = require("../../../src/core/arc/scene/event/InputListener")
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local LAccess = require("../../../src/core/logic/LAccess")
local LAssembler = require("../../../src/core/logic/LAssembler")
local LCanvas = require("../../../src/core/logic/LCanvas")
local LCategory: any = require("../../../src/core/logic/LCategory")
local LExecutor = require("../../../src/core/logic/LExecutor")
local LStatement = require("../../../src/core/logic/LStatement")
local LStatements = require("../../../src/core/logic/LStatements")
local LVar = require("../../../src/core/logic/LVar")
local Label = require("../../../src/core/arc/scene/ui/Label")
local Lines: any = require("../../../src/core/arc/graphics/g2d/Lines")
local Log = require("../../../src/core/arc/util/Log")
local LogicDialog = require("../../../src/core/logic/LogicDialog")
local LogicFx = require("../../../src/core/logic/LogicFx")
local LogicIO = require("../../../src/core/logic/LogicIO")
local LogicOp = require("../../../src/core/logic/LogicOp")
local MockSettings: any = require("../../../src/core/arc/mock/MockSettings")
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local Rand = require("../../../src/core/arc/math/Rand")
local Scene = require("../../../src/core/arc/scene/Scene")
local Scl = require("../../../src/core/arc/scene/ui/layout/Scl")
local ScrollPane = require("../../../src/core/arc/scene/ui/ScrollPane")
local Sounds: any = require("../../../src/core/gen/Sounds")
local Stack = require("../../../src/core/arc/scene/ui/layout/Stack")
local StringBuilder = require("../../../src/core/java/StringBuilder")
local Styles: any = require("../../../src/core/ui/Styles")
local Table = require("../../../src/core/arc/scene/ui/layout/Table")
local Team = require("../../../src/core/game/Team")
local Tex: any = require("../../../src/core/gen/Tex")
local TextArea = require("../../../src/core/arc/scene/ui/TextArea")
local TextButton = require("../../../src/core/arc/scene/ui/TextButton")
local TextField = require("../../../src/core/arc/scene/ui/TextField")
local TextureRegion = require("../../../src/core/arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../../../src/core/arc/scene/style/TextureRegionDrawable")
local Time = require("../../../src/core/arc/util/Time")
local Tooltip = require("../../../src/core/arc/scene/ui/Tooltip")
local Vars: any = require("../../../src/core/Vars")
local WrapTable = require("../../../src/core/arc/scene/ui/layout/WrapTable")
local fs = require("@lune/fs")

local f32 = Num.f32

-- The file's null, as an array can't hold nil.
local NULL = {}
local vectors: any = json.decode(fs.readFile("data/upstream/vectors/logiceditor.json"), { null = NULL })
local styleVectors: any = json.decode(fs.readFile("data/upstream/vectors/styles.json"))

local scratch = buffer.create(4)

local function stamp(x: number): string
	buffer.writef32(scratch, 0, x)
	return string.format("%x", buffer.readu32(scratch, 0))
end

local function unstamp(text: string): number
	buffer.writeu32(scratch, 0, tonumber(text, 16) :: number)
	return buffer.readf32(scratch, 0)
end

-- Numbers from the stamps in a text.
local function unstamps(text: string): { number }
	local out = {}
	for _, part in string.split(text, " ") do
		table.insert(out, unstamp(part))
	end
	return out
end

local picking: any, shownColor: any, choosing: any = nil, nil, nil
local clipboard: string? = nil
local popup: any = nil

-- What runs after the frame, and running it.
local posted: { () -> () } = {}
local function runPosted()
	while #posted > 0 do
		table.remove(posted, 1)()
	end
end

-- VectorsSystems.Named: a drawable that carries its name.
local Named: any = setmetatable({}, TextureRegionDrawable)
Named.__index = Named
function Named.new(label: string): any
	local self: any = setmetatable({}, Named)
	TextureRegionDrawable.construct(self, TextureRegion.new())
	self.label = label
	return self
end
function Named.imageSize(_self: any): number
	return 32
end

-- What content's stand-in icons are of.
local contentIcons: { [any]: string } = {}

-- The font of VectorsSystems.scene.
local function font(): any
	local data = Font.FontData.new()
	data.capHeight = 13
	data.lineHeight = 20
	data.down = -20
	for c = 32, 126 do
		local glyph = Font.Glyph.new()
		glyph.id = c
		glyph.width = 8
		glyph.height = 13
		glyph.xadvance = 9
		data:setGlyph(c, glyph)
	end
	return Font.new(data, Core.atlas:find("white"), false)
end

-- The styles, icons and images by their names, in a new scene.
local function standIns()
	local letters = font()
	Fonts.outline, Fonts.def = letters, letters
	for _, module in { Icon, Tex, Styles } do
		for name, value in table.clone(module) do
			if type(value) ~= "table" or type(name) ~= "string" or name == "icons" then
				continue
			elseif value.draw ~= nil then
				module[name] = Named.new(name)
			elseif module == Styles then
				local class = getmetatable(value)
				local style = class.new()
				if value.font ~= nil then
					style.font = letters
				end
				if value.titleFont ~= nil then
					style.titleFont = letters
				end
				style.fontColor, style.titleFontColor = Color.white, Color.white
				if class == TextField.TextFieldStyle then
					style.background = Named.new(name)
				else
					style.up = Named.new(name)
				end
				module[name] = style
			end
		end
	end
	Core.scene = Scene.new()
	Tex.loadStyles()

	table.clear(contentIcons)
	for _, list in
		{
			Vars.content:items(),
			Vars.content:liquids(),
			Vars.content:units(),
			Vars.content:blocks(),
			Vars.content:statusEffects(),
		}
	do
		for _, content in list do
			content.uiIcon = TextureRegion.new()
			contentIcons[content.uiIcon] = content.name
		end
	end
end

local function size(width: number, height: number)
	scenes.screen.width, scenes.screen.height = width, height
end

-- The window, the bundle, the settings, and the dialogs of other packages.
local function setUp()
	Scl.setProduct(1)
	size(1300, 900)
	table.clear(posted)
	popup, picking, choosing = nil, nil, nil
	Core.settings = MockSettings.new()
	function scenes.app.post(_self: any, runnable: () -> ())
		table.insert(posted, runnable)
	end
	function scenes.app.setClipboardText(_self: any, text: string)
		clipboard = text
	end
	function scenes.app.getClipboardText(_self: any): string?
		return clipboard
	end
	local properties = ObjectMap.new()
	for key, text in vectors.bundle do
		properties:put(key, text)
	end
	Core.bundle = I18NBundle.createEmptyBundle()
	Core.bundle:setProperties(properties)

	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	standIns()
	-- A real BlockIndexer would go on listening to the world after the test. Without a world, no block is present.
	Vars.indexer = {
		isBlockPresent = function()
			return false
		end,
	}
	Vars.net = {
		active = function()
			return false
		end,
		client = function()
			return false
		end,
	}
	Vars.ui = {
		picker = {
			showColor = function(_self: any, color: any, consumer: any)
				shownColor, picking = color:cpy(), consumer
			end,
		},
		effects = {
			showCons = function(_self: any, listener: any)
				choosing = listener
			end,
		},
	}
	Vars.ui.logic = LogicDialog.new()
	-- A processor's own program names it.
	Vars.state:set(GameState.State.menu)
end

-- Runs a test with all that set, and puts back what was there.
local function editor(test: () -> ()): () -> ()
	return function()
		local core, vars = table.clone(Core), table.clone(Vars)
		local uiButton, none, delta = Sounds.uiButton, Sounds.none, Time.delta
		local canvas = LCanvas.canvas
		local ok, message = pcall(screens.loaded, styleVectors, function() end, function()
			local passed, thrown = true, nil
			local drop = Events.collect(function()
				passed, thrown = xpcall(function()
					setUp()
					test()
				end, function(raised: any): any
					return `{raised}\n{debug.traceback()}`
				end)
			end)
			drop()
			if not passed then
				error(thrown, 0)
			end
		end)
		for target, before in { [Core] = core, [Vars] = vars } :: { [any]: any } do
			for key in table.clone(target) do
				target[key] = nil
			end
			for key, value in before do
				target[key] = value
			end
		end
		LCanvas.canvas = canvas
		Sounds.uiButton, Sounds.none, Time.delta = uiButton, none, delta;
		(LStatements :: any).PlaySoundStatement.lastPreview = nil
		if not ok then
			error(message, 0)
		end
	end
end

-- An element as VectorsSystems.element writes it.

local function quote(text: string): string
	return '"' .. string.gsub(text, '[\\"]', "\\%0") .. '"'
end

local function number(x: any): string
	return if type(x) == "boolean" then (if x then "1" else "0") elseif x == -math.huge then "-" else tostring(x)
end

local function numbers(from: any, names: { string }): string
	local out = {}
	for i, name in names do
		out[i] = number(from[name])
	end
	return table.concat(out, ",")
end

local function drawable(d: any): string
	if d == nil then
		return "-"
	end
	return d.label or contentIcons[d:getRegion()] or "?"
end

local function tip(e: any): string
	for _, listener in e:getListeners() do
		if Obj.instanceOf(listener, Tooltip) then
			return "^" .. listener.container:getChildren():first():getText()
		end
	end
	return ""
end

local CELL = {
	"minWidthField",
	"minHeightField",
	"maxWidthField",
	"maxHeightField",
	"padTopField",
	"padLeftField",
	"padBottomField",
	"padRightField",
	"fillXField",
	"fillYField",
	"expandXField",
	"expandYField",
	"alignField",
	"colspanField",
	"uniformXField",
}
local MARGINS = { "marginTopField", "marginLeftField", "marginBot", "marginRightField", "alignField" }

local describe: (any) -> string

local function cells(t: any): string
	local out = {}
	for i, cell in t.cells:toArray() do
		local text = numbers(cell, CELL)
		text = if text == "-,-,-,-,0,0,0,0,0,0,0,0,0,1,0" then "" else (string.gsub(text, ",0,0,0,0,0,1,0", "*"))
		-- Whether the row was ended by a layout, not by the statement.
		local ended = i == t.cells.size and t.implicitEndRow
		out[i] = text .. (if cell:isEndRow() and not ended then "/ " else " ") .. describe(cell:get()) .. ";"
	end
	return "{" .. table.concat(out) .. "}"
end

function describe(e: any): string
	if e == nil then
		return "none"
	end
	local out
	if Obj.instanceOf(e, LCanvas.JumpButton) then
		out = "jump"
	elseif Obj.instanceOf(e, ImageButton) then
		local style = e:getStyle()
		out = `imageButton {drawable(style.imageUp)} {drawable(style.up)} {number(e:getImageCell().maxWidthField)}`
	elseif Obj.instanceOf(e, TextButton) then
		local first = e:getCells():first():get()
		local label = e:getLabel()
		out = `textButton {quote(e:getText())}{if label.wrap then " wrap" else ""} {drawable(e:getStyle().up)} `
			.. (if Obj.instanceOf(first, Image) then drawable(first:getDrawable()) else "-")
		if label.labelAlign == Align.left then
			out ..= ` left {number(e:getLabelCell().padLeftField)}`
		end
	elseif Obj.instanceOf(e, TextField) then
		out = `{if Obj.instanceOf(e, TextArea) then "area" else "field"} {quote(e:getText())} `
			.. drawable(e:getStyle().background)
	elseif Obj.instanceOf(e, Label) then
		out = `label {quote(e:getText())} {e.labelAlign} {number(e.wrap)}`
	elseif Obj.instanceOf(e, Image) then
		out = `image {drawable(e:getDrawable())}`
	elseif Obj.instanceOf(e, Table) then
		out = if Obj.instanceOf(e, Button)
			then "button " .. drawable(e:getStyle().up)
			elseif Obj.instanceOf(e, WrapTable) then "wrap"
			else "table"
		out ..= " " .. string.gsub(numbers(e, MARGINS), "^%-,%-,%-,%-,", "")
	elseif Obj.instanceOf(e, Stack) then
		out = "stack"
	else
		out = "element"
	end
	if not e.color:equals(Color.white) then
		out ..= " #" .. e.color:toString()
	end
	if Obj.instanceOf(e, Button) and not Obj.instanceOf(e, LCanvas.JumpButton) then
		out ..= (if e:isChecked() then " on" else "") .. (if e:isDisabled() then " off" else "")
	end
	out ..= tip(e)
	if Obj.instanceOf(e, Stack) then
		out ..= "{"
		for _, child in e:getChildren() do
			out ..= describe(child)
		end
		out ..= "}"
	elseif Obj.instanceOf(e, Table) and not Obj.instanceOf(e, ImageButton) and not Obj.instanceOf(e, TextButton) then
		out ..= cells(e)
	end
	return out
end

-- The elements of this class in e, in order, but for jumps' buttons. Nothing in one is looked at.
local function all(class: any, e: any): { any }
	local out: { any } = {}
	local function visit(at: any)
		if Obj.instanceOf(at, class) then
			if class == LCanvas.JumpButton or not Obj.instanceOf(at, LCanvas.JumpButton) then
				table.insert(out, at)
			end
		elseif Obj.instanceOf(at, ScrollPane) then
			visit(at:getWidget())
		elseif Obj.instanceOf(at, Group) then
			for _, child in at:getChildren() do
				visit(child)
			end
		end
	end
	visit(e)
	return out
end

-- The body of a statement, which is its second cell, and its title, the first.
local function body(e: any): any
	return e:getCells():get(1):get()
end
local function titleOf(e: any): any
	return e:getCells():first():get()
end

local function onTop(): any
	return Core.scene.root:getChildren():peek()
end

-- Takes away all that's over the editor.
local function closePopup()
	popup = nil
	while Core.scene.root:getChildren().size > 1 do
		onTop():remove()
	end
end

-- A click on a button, and the popup it opened, or whether it closed the one that was open.
local function click(button: any)
	local before = Core.scene.root:getChildren().size
	button:fireClick()
	if Core.scene.root:getChildren().size > before then
		popup = onTop()
		popup:clearActions()
	elseif popup ~= nil and popup:hasActions() then
		popup = nil
	end
	if popup == nil then
		closePopup()
	end
end

-- A touch outside the popup, on what lies under it.
local function hide()
	for _, listener in Core.scene.root:getChildren():get(1):getListeners() do
		if Obj.instanceOf(listener, InputListener) then
			listener:touchDown(InputEvent.new(), 0, 0, 0, KeyCode.mouseLeft)
		end
	end
	assert.truthy(popup:hasActions(), "the popup is still there")
	closePopup()
end

-- Puts the dialog that the canvas is in on the scene, or takes it off.
local function onScene(on: boolean)
	local root = Core.scene.root
	local top = LCanvas.canvas
	while top.parent ~= nil and top.parent ~= root do
		top = top.parent
	end
	root:clearChildren()
	if on then
		root:addChild(top)
	end
end

local function typed(field: any, text: string)
	field:setProgrammaticChangeEvents(true)
	field:setText(text)
	field:setProgrammaticChangeEvents(false)
end

-- Where two texts first differ, with what's around it.
local function same(got: string, want: string, where: string)
	if got == want then
		return
	end
	local at = 1
	while string.byte(got, at) == string.byte(want, at) do
		at += 1
	end
	local from = math.max(1, at - 80)
	error(`{where}, at {at}:\n  Java {string.sub(want, from, at + 120)}\n  Luau {string.sub(got, from, at + 120)}`, 0)
end

local function state(index: number): string
	return vectors.states[index + 1]
end

-- VectorsSystems.Heard and soundFiles: sounds that note what they're asked, as Core.assets has them.
local function soundFiles(): { string }
	local heard: { string } = {}
	local entries: { any } = {}
	local bus = {}
	for _, path in vectors.sounds do
		local sound: any
		local playing = false
		sound = {
			file = if string.find(path, "nofile", 1, true) then nil else {},
			countPlaying = function(): number
				return if playing then 1 else 0
			end,
			stop = function()
				table.insert(heard, path .. " stop")
				playing = false
			end,
			playAudioBus = function(_self: any, volume, pitch, pan, loop, checkFrame, on): number
				local where = if on == bus then "ui" else "another bus"
				table.insert(heard, `{path} {volume} {pitch} {pan} {loop} {checkFrame} {where}`)
				playing = #path % 2 == 0
				return 1
			end,
		}
		table.insert(entries, { key = path, value = sound })
		if path == "sounds/ui/uiButton.ogg" then
			Sounds.uiButton = sound
		elseif path == "sounds/none.ogg" then
			Sounds.none = sound
		end
	end
	Core.assets = {
		getAllEntries = function(_self: any, _type: any, out: any): any
			for _, entry in entries do
				out:add(entry)
			end
			return out
		end,
	}
	Vars.control = { sound = { uiBus = bus } }
	(LStatements :: any).PlaySoundStatement.lastPreview = nil
	return heard
end

-- One statement's session: its steps are { what it did..., the body's state, the popup's or null, its text }.
local function replayStatement(session: any, prov: () -> any)
	local canvas = LCanvas.canvas
	canvas:clearStatements()
	canvas:addLStatement(prov())
	local e = canvas.statements:getChildren():first()
	assert.equal(e.st.simpleName, session.statement)
	local heard = soundFiles()
	onScene(true)

	for i, step in session.steps do
		local where = `{session.statement} at {session.width}, step {i} {tostring(step[1])} {tostring(step[2])}`
		local did = step[1]
		if did == "open" then
			click(all(Button, body(e))[step[2] + 1])
			picking, choosing = nil, nil
		elseif did == "pick" then
			click(all(Button, popup)[step[2] + 1])
		elseif did == "hide" then
			hide()
		elseif did == "type" then
			typed(all(TextField, body(e))[step[2] + 1], step[3])
		elseif did == "color" then
			click(all(Button, body(e))[step[2] + 1])
			assert.equal(shownColor:toString(), step[3], where)
			local consumer = picking
			picking = nil
			consumer(Color.valueOf(step[4]))
		elseif did == "effect" then
			click(all(Button, body(e))[step[2] + 1])
			local entries = {}
			for _, entry in LogicFx.entries() do
				table.insert(entries, entry)
			end
			local consumer = choosing
			choosing = nil
			consumer(entries[step[3] + 1])
		end
		runPosted()
		e:act(0)

		local count = #step
		e.st:saveUI()
		local code = StringBuilder.new()
		e.st:write(code)
		same(code:toString(), step[count], where .. ", its text")
		local shown: string? = nil
		if popup ~= nil then
			local content = popup:getCells():first():get():getWidget()
			content:act(0)
			shown = describe(content)
		end
		same(describe(body(e)), state(step[count - 2]), where)
		local want = step[count - 1]
		if want == NULL then
			assert.equal(shown, nil, where .. ", its popup")
		else
			same(shown or "", state(want), where .. ", its popup")
		end
	end
	onScene(false)

	same(describe(titleOf(e)), session.title, session.statement .. "'s title")
	assert.equal(heard, session.heard or {}, session.statement .. "'s sounds")
end

-- The sessions of one in every four statements, from the given one.
local function statements(part: number): () -> ()
	return editor(function()
		local provs = {}
		for _, prov in LogicIO.allStatements do
			table.insert(provs, prov)
		end
		assert.equal(#vectors.statements, 2 * #provs)
		for n = part, #vectors.statements - 1, 4 do
			local round = n // #provs
			size(vectors.statements[n + 1].width, 900)
			Core.settings:put("logiclocalization", round == 0 or n % 4 ~= 0)
			Vars.state.rules.logicUnitBuild = n % 3 ~= 0
			Vars.state.rules.logicUnitDeconstruct = n % 2 ~= 0
			LCanvas.canvas:rebuild()
			replayStatement(vectors.statements[n + 1], provs[n % #provs + 1])
		end
	end)
end

-- A full canvas's text is only its end in the file.
local function sameEnd(got: string, want: string, where: string)
	if #got > 20000 then
		got = string.sub(got, -1000)
	end
	same(got, want, where)
end

-- Where the canvas shows that a dragged statement will go.
local function placement(canvas: any): string
	if canvas.dragging == nil then
		return ""
	end
	local place = ""
	local drawn = {}
	Tex.pane = Named.new("pane")
	function Tex.pane.draw(_self: any, x: number, y: number, width: number, height: number)
		place = `{stamp(x)} {stamp(y)} {stamp(width)} {stamp(height)}`
		error(drawn)
	end
	local ok, thrown = pcall(function()
		canvas.statements:draw()
	end)
	if not ok and thrown ~= drawn then
		error(thrown, 0)
	end
	return place
end

-- The line a curve draws.
local function lineOf(curve: any, ends: { number }): string
	local points = {}
	local linePoint = Lines.linePoint
	function Lines.linePoint(x: number, y: number)
		table.insert(points, stamp(x))
		table.insert(points, stamp(y))
		linePoint(x, y)
	end
	local ok, thrown = pcall(function()
		curve:drawCurve(ends[1], ends[2], ends[3], ends[4])
	end)
	Lines.linePoint = linePoint
	assert.truthy(ok, thrown)
	return table.concat(points, ",")
end

-- Lays the canvas out until nothing moves, as VectorsSystems.canvasState does, and looks at all it holds.
local function checkCanvas(canvas: any, step: any, where: string)
	runPosted()
	local layout = canvas.statements
	local children = layout:getChildren()
	local function act()
		for _, e in children:toArray() do
			e:act(0)
		end
	end
	for _ = 1, 3 do
		act()
		layout:invalidate()
		layout:validate()
	end
	local heights = {}
	local from = 0
	for i = 0, children.size - 1 do
		local height = children:get(i):getPrefHeight()
		if i + 1 >= children.size or children:get(i + 1):getPrefHeight() ~= height then
			table.insert(heights, `{stamp(height)}*{i + 1 - from}`)
			from = i + 1
		end
	end
	same(table.concat(heights, " "), step.heights, where .. ", its statements' heights")
	layout:invalidate()
	layout:validate()
	act()

	same(
		`{stamp(layout.width)} {stamp(layout.height)} {stamp(canvas.targetWidth)} {layout.insertPosition}`,
		step.size,
		where .. ", its size"
	)
	local rows = {}
	for _, e in children do
		local title = titleOf(e):getCells()
		local name = string.gsub(title:first():get():getText(), " ", "_")
		table.insert(
			rows,
			`{e.index}:{stamp(e.y)}:{stamp(e.height)}:{stamp(e.translation.x)}:{stamp(e.translation.y)}:{name}:{title
				:get(2)
				:get()
				:getText()}`
		)
	end
	sameEnd(table.concat(rows, " "), step.rows, where .. ", its rows")
	same(placement(canvas), step.placement, where .. ", where the dragged one goes")

	local ends = unstamps(step.ends)
	local curves = {}
	for _, curve in layout.jumps:getChildren() do
		table.insert(
			curves,
			`{curve.button.elem.index}:{curve.predHeight}:{curve.jumpUIBegin}:{curve.jumpUIEnd}:{number(curve.flipped)}:{lineOf(
				curve,
				ends
			)}`
		)
	end
	sameEnd(table.concat(curves, " "), step.curves, where .. ", its jumps")
	sameEnd(canvas:save(), step.code, where .. ", its program")
end

-- The dialog to add a statement: its list, a line for a category and a line for a button.
local function adding(dialog: any): string
	local list = dialog.cont:getCells():first():get():getCells():get(1):get():getWidget()
	local out = {}
	for _, cell in list:getCells() do
		local part = cell:get()
		for _, e in part:getChildren() do
			if part.name ~= nil then
				table.insert(out, `{part.name} {e:getText()} {e:getStyle().fontColor:toString()}{tip(e)}\n`)
			elseif Obj.instanceOf(e, Label) then
				table.insert(out, `= {e:getText()}{tip(e)}`)
			else
				local image = drawable(e:getDrawable())
				table.insert(out, if image == "whiteui" then "\n" else image .. " ")
			end
		end
	end
	return table.concat(out)
end

-- What LCanvas listens to an element's touches with.
local function listener(e: any): any
	for _, l in e:getListeners() do
		if rawget(l, "touchDragged") ~= nil then
			return l
		end
	end
	error("no listener")
end

-- A touch on a button that listens with tapped.
local function tap(e: any)
	for _, l in e:getListeners() do
		if getmetatable(l) == InputListener and rawget(l, "touchDown") ~= nil then
			l:touchDown(InputEvent.new(), 0, 0, 0, KeyCode.mouseLeft)
		end
	end
end

local TITLE_ADD, TITLE_COPY, TITLE_REMOVE = 3, 4, 5

local function titleButton(e: any, at: number): any
	return titleOf(e):getCells():get(at):get()
end

local function replaySession(session: any, index: number)
	local dialog = Vars.ui.logic
	size(session.width, 900)
	Vars.state.rules.logicUnitControl = session.unitControl
	local seenStates = string.split(session.states, " ")
	Vars.state:set((GameState.State :: any)[seenStates[1]])
	local seen = { seenStates[1] }
	local function see()
		table.insert(seen, Vars.state:getState().name)
	end

	local executor: any = LExecutor.new()
	executor:load(LAssembler.assemble(session.code, session.privileged))
	for _ = 1, 20 do
		executor:runOnce()
	end
	local result: string? = nil
	dialog:show(session.code, executor, session.privileged, function(text)
		result = text
	end)
	dialog:clearActions()
	see()

	local canvas = dialog.canvas
	local dragged: any, touched: any = nil, nil
	local event = InputEvent.new()
	-- A place in the statements' coordinates, in the dragged one's.
	local function own(text: string): (number, number)
		local at = unstamps(text)
		return at[1] - f32(dragged.x + dragged.translation.x), at[2] - f32(dragged.y + dragged.translation.y)
	end
	for i, step in session.steps do
		local did = step.did
		local where = `session {index}, step {i} {table.concat(did, " ")}`
		local what = did[1]
		local children = canvas.statements:getChildren()
		local e = if type(did[2]) == "number"
				and did[2] >= 0
				and did[2] < children.size
			then children:get(did[2])
			else nil
		if what == "add" then
			if e == nil then
				dialog:showAddDialog()
			else
				titleButton(e, TITLE_ADD):fireClick()
			end
			if did[3] == "full" then
				assert.truthy(onTop() == dialog, where)
			else
				runPosted()
				local box = onTop()
				assert.truthy(box ~= dialog, where)
				local outer = box.cont:getCells():first():get()
				local field = all(TextField, outer:getCells():first():get())[1]
				field:setProgrammaticChangeEvents(true)
				field:setText(did[3])
				same(adding(box), state(did[4]), where)
				if did[5] == "enter" then
					for _, l in field:getListeners():copy() do
						if getmetatable(l) == InputListener and rawget(l, "keyDown") ~= nil then
							l:keyDown(InputEvent.new(), KeyCode.enter)
						end
					end
				else
					all(Button, outer:getCells():get(1):get())[did[5] + 1]:fireClick()
				end
				box:hide(nil)
			end
		elseif what == "remove" then
			titleButton(e, TITLE_REMOVE):fireClick()
		elseif what == "copy" then
			tap(titleButton(e, TITLE_COPY))
		elseif what == "down" then
			dragged = e
			local x, y = own(did[3])
			event.targetActor = titleOf(e)
			assert.truthy(listener(titleOf(e)):touchDown(event, x, y, 0, KeyCode.mouseLeft), where)
		elseif what == "dragged" then
			local x, y = own(did[2])
			listener(titleOf(dragged)):touchDragged(event, x, y, 0)
		elseif what == "up" then
			listener(titleOf(dragged)):touchUp(event, 0, 0, 0, KeyCode.mouseLeft)
		elseif what == "jumpdown" then
			touched = all(LCanvas.JumpButton, e)[1]
			assert.truthy(listener(touched):touchDown(nil, 3, 4, 0, KeyCode.mouseLeft), where)
		elseif what == "jumpup" then
			canvas.hoveredField = if did[3] == -1 then nil else children:get(did[3])
			listener(touched):touchUp(nil, 3, 4, 0, KeyCode.mouseLeft)
			canvas.hoveredField = nil
		elseif what == "resize" then
			size(did[2], did[3])
			Events.fire(EventType.ResizeEvent.new())
		end
		checkCanvas(canvas, step, where)
	end

	if not Vars.state:isMenu() then
		assert.truthy(dialog:shouldShowVariables())
		dialog.buttons:find("variables"):fireClick()
		see()
		local box = onTop()
		local pane = box.cont:getCells():first():get():getWidget()
		pane:act(1)
		local labels, images = all(Label, pane), all(Image, pane)
		local variables = {}
		for i = 0, #labels // 3 - 1 do
			variables[i + 1] = {
				labels[i * 3 + 1]:getText(),
				labels[i * 3 + 2]:getText(),
				labels[i * 3 + 3]:getText(),
				images[i * 5 + 5].color:toString(),
			}
		end
		assert.equal(variables, session.variables)
		box:hide()
		box:remove()
		see()
	else
		assert.equal(dialog:shouldShowVariables(), false)
	end
	dialog:hide()
	see()
	dialog:remove()
	Core.scene.root:clearChildren()
	assert.equal(seen, seenStates)
	assert.equal(result, if session.result == NULL then nil else session.result)
end

-- Clicks the nth button of the edit menu, from 1.
local function editButton(n: number)
	Vars.ui.logic.buttons:find("edit"):fireClick()
	all(Button, onTop().cont)[n]:fireClick()
end

-- Lets frames pass, each of a delta of 1.
local function frames(count: number)
	Time.delta = 1
	for _ = 1, count do
		runPosted()
		Core.scene:act(1 / 60)
		Core.scene:draw()
	end
end

return {
	["statements, 1 of 4: what each builds, and what using it does"] = statements(0),
	["statements, 2 of 4"] = statements(1),
	["statements, 3 of 4"] = statements(2),
	["statements, 4 of 4"] = statements(3),

	["the dialog and the canvas"] = editor(function()
		for index, session in vectors.sessions do
			replaySession(session, index - 1)
		end
	end),

	["what a field's text becomes"] = function()
		for _, pair in vectors.sanitized do
			assert.equal(LStatement.sanitize(pair[1]), pair[2], pair[1])
		end
	end,

	["categories sort in their order"] = function()
		assert.equal(LCategory.io:compareTo(LCategory.unit), LCategory.io.id - LCategory.unit.id)
		assert.truthy(LCategory.io:compareTo(LCategory.unit) < 0)
	end,

	["an element that leaves a table leaves its cell empty"] = function()
		local t = Table.new()
		local a, b = Element.new(), Element.new()
		t:add(a)
		t:add(b)
		assert.equal(b:remove(), true)
		assert.equal(b:remove(), false)
		assert.equal(t.cells.size, 2)
		assert.truthy(t.cells:get(0):get() == a)
		assert.equal(t.cells:get(1):get(), nil)
	end,

	["kinds of variables"] = editor(function()
		local function named(kind: string, name: string): any
			return Vars.content[kind](Vars.content, name)
		end
		local message = named("block", "message"):newBuilding()
		local values: { any } = {
			"text",
			named("item", "copper"),
			named("block", "duo"),
			named("unit", "dagger"),
			named("statusEffect", "burning"),
			Team.crux,
			LAccess.health,
			LogicOp.add,
			message,
		}
		local wanted = { 3, 4, 5, 6, 7, 8, 9, 10, 14 }
		local v = LVar.new("v")
		assert.equal({ LogicDialog.typeName(v), LogicDialog.typeColor(v, Color.new()):toString() }, vectors.kinds[1])
		v.isobj = true
		assert.equal({ LogicDialog.typeName(v), LogicDialog.typeColor(v, Color.new()):toString() }, vectors.kinds[2])
		for i, value in values do
			v.objval = value
			assert.equal(
				{ LogicDialog.typeName(v), LogicDialog.typeColor(v, Color.new()):toString() },
				vectors.kinds[wanted[i]]
			)
		end
	end),

	["the global variables"] = editor(function()
		local dialog = GlobalVarsDialog.new()
		dialog:setup()
		local texts = {}
		for i, label in all(Label, dialog.cont) do
			texts[i] = label:getText()
		end
		assert.equal(texts, vectors.globals)
	end),

	["without sounds there is no list of them"] = editor(function()
		local canvas = LCanvas.canvas
		soundFiles()
		Core.assets.getAllEntries = function(_self: any, _type: any, out: any): any
			return out
		end
		canvas:clearStatements()
		canvas:addLStatement((LStatements :: any).PlaySoundStatement.new())
		onScene(true)
		click(all(Button, body(canvas.statements:getChildren():first()))[2])
		assert.equal(popup, nil)
	end),

	["a program that can't be read is logged, and the canvas left empty"] = editor(function()
		local logger = Log.logger
		local told = {}
		Log.logger = function(level: any, text: string)
			table.insert(told, level.name .. " " .. text)
		end
		local ok, err = pcall(function()
			Vars.ui.logic:show('end\nprint "open', nil, false, function() end)
		end)
		Log.logger = logger
		assert.equal(ok, true, err)
		assert.equal(Vars.ui.logic.canvas:save(), "")
		assert.equal(#told, 1)
		local text = 'err java.lang.RuntimeException: Invalid code. Missing closing quote " before end of file.'
		assert.equal(string.sub(told[1], 1, #text), text)
		Vars.ui.logic:hide()
	end),

	["the edit menu: the clipboard, a restart, a name"] = editor(function()
		local dialog = Vars.ui.logic
		local results = {}
		local function done(text: string)
			table.insert(results, text)
		end
		local confirmed, shown = 0, nil
		function Vars.ui.showConfirm(_self: any, text: string, run: () -> ())
			assert.equal(text, "@logic.clear.confirm")
			confirmed += 1
			run()
		end
		function Vars.ui.showException(_self: any, thrown: any)
			shown = thrown
		end
		local input: any = nil
		function Vars.ui.showTextInput(_self: any, ...: any)
			input = { ... }
		end
		local editing = false
		Vars.ui.editor = {
			isShown = function()
				return editing
			end,
		}

		dialog:show("set x 1\n", nil, false, done)
		dialog:hide()
		assert.equal(#results, 0, "an unchanged program isn't sent")
		dialog:show("set x 1\n", nil, false, done)
		editButton(4)
		assert.equal(results, { "set x 1\n" })

		dialog:show("set x 1\n", nil, false, done)
		editButton(2)
		assert.equal(clipboard, "set x 1\n")
		clipboard = "end\nend\n"
		editButton(3)
		assert.equal(dialog.canvas:save(), "end\nend\n")
		clipboard = 'print "open'
		editButton(3)
		assert.truthy(shown ~= nil)
		editButton(1)
		assert.equal(confirmed, 1)
		assert.equal(dialog.canvas:save(), "")
		clipboard = nil
		dialog.buttons:find("edit"):fireClick()
		onTop():act(0)
		assert.equal(all(Button, onTop().cont)[3]:isDisabled(), true, "nothing to load")
		dialog:hide()

		local function choices(): number
			dialog.buttons:find("edit"):fireClick()
			return #all(Button, onTop().cont)
		end
		dialog:show("", { build = {}, vars = {} }, false, done)
		assert.equal(choices(), 4, "no name without privileges")
		dialog:hide()

		local configured = {}
		local build = {
			configure = function(_self: any, value: string)
				table.insert(configured, value)
			end,
			tag = nil :: string?,
		}
		dialog:show("", { build = build, vars = {} }, true, done)
		editing = true
		assert.equal(choices(), 4, "no name in the editor")
		editing = false
		assert.equal(choices(), 5)
		editButton(1)
		assert.equal({ input[2], input[3], input[4] }, { "@editor.name", 32, "" })
		input[5]("base")
		assert.equal(configured, { "base" })
		assert.equal(build.tag, "base")
		dialog:hide()
	end),

	["a processor's own dialog configures it"] = editor(function()
		local block = Vars.content:block("micro-processor")
		local build = block:newBuilding()
		build.block = block
		build:updateCode("set x 1\n")
		local configured: { any } = {}
		build.configure = function(_self: any, value: any)
			table.insert(configured, { value, Vars.state.rules.editor })
		end
		local message: string? = nil
		Vars.ui.showErrorMessage = function(_self: any, text: string)
			message = text
		end

		-- what a processor asks of the config's table (SecondReadingUi.spec.luau holds that to Java's): its one button
		local open: () -> ()
		build:buildConfiguration({
			button = function(_self: any, _icon: any, _style: any, clicked: () -> ()): any
				open = clicked
				return { size = function() end }
			end,
		})
		open()
		local dialog = Vars.ui.logic
		assert.truthy(dialog:isShown())
		assert.equal(dialog.canvas:save(), "set x 1\n")
		dialog.canvas:load("end\n")
		dialog:hide()
		assert.equal(#configured, 1)
		assert.equal(configured[1][2], false)
		build:readCompressed(configured[1][1], false)
		assert.equal(build.code, "end\n")

		build:showEditDialog(true)
		editButton(4)
		assert.equal(configured[2][2], true, "as the editor, while it is configured")
		assert.equal(Vars.state.rules.editor, false)

		-- Text that doesn't compress, too long to send.
		build:showEditDialog()
		local rand = Rand.new(5)
		local lines = {}
		for i = 1, 900 do
			local word = {}
			for k = 1, 40 do
				word[k] = string.char(97 + rand:randomInt(25))
			end
			lines[i] = "set x " .. table.concat(word)
		end
		dialog.canvas:load(table.concat(lines, "\n"))
		dialog:hide()
		assert.equal(#configured, 2)
		assert.truthy(message)
	end),

	["a drag near the canvas's edge scrolls it"] = editor(function()
		local dialog = Vars.ui.logic
		dialog:show(string.rep("end\n", 40), nil, false, function() end)
		frames(4)
		local canvas = dialog.canvas
		local pane = canvas.paneField
		scenes.pointer.touched[0] = true
		scenes.pointer.y = 80
		canvas:act(0)
		assert.equal(pane:getScrollY(), 15)
		pane:setScrollY(pane:getMaxY() - 5)
		canvas:act(0)
		assert.equal(pane:getScrollY(), pane:getMaxY(), "no further than the end")
		scenes.pointer.y = 450
		canvas:act(0)
		assert.equal(pane:getScrollY(), pane:getMaxY(), "not from the middle")
		scenes.pointer.y = 880
		canvas:act(0)
		assert.equal(pane:getScrollY(), pane:getMaxY() - 15)
	end),

	["a popup goes with its statement"] = editor(function()
		local canvas = LCanvas.canvas
		canvas:addLStatement(LStatements.OperationStatement.new())
		onScene(true)
		local e = canvas.statements:getChildren():first()
		local hidden = 0
		LStatement.showSelectTable(all(Button, body(e))[1], function(t: any)
			t:add("text")
		end, function()
			hidden += 1
		end)
		local children = Core.scene.root:getChildren()
		assert.equal(children.size, 3)
		frames(1)
		runPosted()
		assert.equal(hidden, 0)
		e:remove()
		frames(1)
		runPosted()
		assert.equal(hidden, 1)
		assert.equal(children.size, 1)
	end),

	["a popup stays out of the scene's margins"] = editor(function()
		local canvas = LCanvas.canvas
		canvas:addLStatement(LStatements.OperationStatement.new())
		onScene(true)
		local scene = Core.scene
		local op = all(Button, body(canvas.statements:getChildren():first()))[1]
		local function top(rows: number): (number, number)
			LStatement.showSelectTable(op, function(t: any)
				for _ = 1, rows do
					t:add("text"):height(38):row()
				end
			end)
			frames(3)
			local popup_ = onTop()
			local at, low = popup_:getY(Align.top), popup_:getY(Align.bottom)
			closePopup()
			return at, low
		end
		size(1300, 400)
		scene:resize(1300, 400)
		-- As upstream, without margins: the whole screen.
		local high, low = top(20)
		assert.equal({ high, low }, { 400, 0 })
		scene.marginTop, scene.marginBottom = 58, 10
		high, low = top(20)
		assert.equal({ high, low }, { 342, 10 })
		high, low = top(8)
		assert.truthy(high <= 342 and low >= 10)
	end),

	["a statement is as wide as the scene's margins leave"] = editor(function()
		-- As upstream, without margins: of the whole window.
		size(1200, 900)
		local whole = LCanvas.getTargetWidth()
		assert.near(whole, 1200 * 0.95 - 80, 0.01)
		assert.equal(LCanvas.isCompact(), false)
		-- Beside a notch it's a smaller window's.
		size(1300, 900)
		Core.scene.marginLeft, Core.scene.marginRight = 60, 40
		assert.equal(LCanvas.getTargetWidth(), whole)
		Core.scene.marginLeft, Core.scene.marginRight = 160, 140
		assert.equal(LCanvas.isCompact(), true)
		assert.equal(LCanvas.getTargetWidth(), 410)
	end),
}
