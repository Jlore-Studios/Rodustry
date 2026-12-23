--!strict
-- Rodustry: original file (GPL-3.0).
-- The logic editor against upstream's own (tools/extract/VectorsSystems.java, logiceditor.json). Upstream's LCanvas,
-- statements and LogicDialog ran in a scene whose styles, icons and text carry their names. The port repeats what was
-- done there, click by click, and must show and hold the same after each: every label, field, button and cell of a
-- statement and its popups, the canvas's layout and arrows, and the program it saves.
local assert = require("../../assert")
local json = require("../../../tools/json")
local Align = require("../../../src/core/arc/util/Align")
local Color = require("../../../src/core/arc/graphics/Color")
local Core: any = require("../../../src/core/arc/Core")
local EditorUi = require("../../../src/core/logic/EditorUi")
local fs = require("@lune/fs")
local GameState = require("../../../src/core/core/GameState")
local GlobalVarsDialog = require("../../../src/core/logic/GlobalVarsDialog")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local LAccess = require("../../../src/core/logic/LAccess")
local LAssembler = require("../../../src/core/logic/LAssembler")
local LCanvas = require("../../../src/core/logic/LCanvas")
local LCategory: any = require("../../../src/core/logic/LCategory")
local LExecutor = require("../../../src/core/logic/LExecutor")
local Log = require("../../../src/core/arc/util/Log")
local LogicDialog = require("../../../src/core/logic/LogicDialog")
local LogicFx = require("../../../src/core/logic/LogicFx")
local LogicIO = require("../../../src/core/logic/LogicIO")
local LogicOp = require("../../../src/core/logic/LogicOp")
local LStatement = require("../../../src/core/logic/LStatement")
local LStatements = require("../../../src/core/logic/LStatements")
local LVar = require("../../../src/core/logic/LVar")
local MockSettings: any = require("../../../src/core/arc/mock/MockSettings")
local ObjectMap = require("../../../src/core/arc/struct/ObjectMap")
local Rand = require("../../../src/core/arc/math/Rand")
local Sounds: any = require("../../../src/core/gen/Sounds")
local StringBuilder = require("../../../src/core/java/StringBuilder")
local Team = require("../../../src/core/game/Team")
local Vars: any = require("../../../src/core/Vars")

-- The file's null, as an array can't hold nil.
local NULL = {}
local vectors: any = json.decode(fs.readFile("data/upstream/vectors/logiceditor.json"), { null = NULL })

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

local screen = { width = 1300, height = 900 }
local picking: any, shownColor: any, choosing: any = nil, nil, nil
local clipboard: string? = nil

-- What the port asks the host for: a window's size, the bundle, settings, and the dialogs of other packages.
local function setUp()
	screen.width, screen.height = 1300, 900
	Core.graphics = {
		getWidth = function()
			return screen.width
		end,
		getHeight = function()
			return screen.height
		end,
		isPortrait = function()
			return screen.width < screen.height
		end,
	}
	Core.input = nil
	Core.settings = MockSettings.new()
	Core.app = {
		isDesktop = function()
			return true
		end,
		setClipboardText = function(_self: any, text: string)
			clipboard = text
		end,
		getClipboardText = function()
			return clipboard
		end,
	}
	local properties = ObjectMap.new()
	for key, text in vectors.bundle do
		properties:put(key, text)
	end
	Core.bundle = I18NBundle.createEmptyBundle()
	Core.bundle:setProperties(properties)

	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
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
		local uiButton, none = Sounds.uiButton, Sounds.none
		local canvas = LCanvas.canvas
		local ok, message = pcall(function()
			setUp()
			test()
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
		Sounds.uiButton, Sounds.none = uiButton, none;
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

local function number(x: number?): string
	return if x == nil then "-" else tostring(x)
end

local function drawable(icon: any): string
	return if icon == nil then "-" elseif type(icon) == "string" then icon else icon.name
end

local describe: (any) -> string

local function cells(t: any): string
	local out = {}
	for i, cell in t.cells do
		local size = if cell.minWidth == nil
				and cell.minHeight == nil
				and cell.maxWidth == nil
				and cell.maxHeight == nil
			then "-,-,-,-"
			else `{number(cell.minWidth)},{number(cell.minHeight)},{number(cell.maxWidth)},{number(cell.maxHeight)}`
		local text = `{size},{cell.padTopField},{cell.padLeftField},{cell.padBottomField},{cell.padRightField},{cell.fillX},`
			.. `{cell.fillY},{cell.expandX},{cell.expandY},{cell.alignField},{cell.colspanField},{if cell.uniformXField
				then 1
				else 0}`
		if text == "-,-,-,-,0,0,0,0,0,0,0,0,0,1,0" then
			text = ""
		end
		text = string.gsub(text, ",0,0,0,0,0,1,0$", "*")
		out[i] = text .. (if cell.endRow then "/ " else " ") .. describe(cell.element) .. ";"
	end
	return "{" .. table.concat(out) .. "}"
end

function describe(e: any): string
	if e == nil then
		return "none"
	end
	local kind = e.kind
	local out
	if kind == "imageButton" then
		out = `imageButton {drawable(e:getIcon())} {e.style} {e.iconSize or 32}`
	elseif kind == "textButton" then
		out = `textButton {quote(e.text)}{if e.wrap then " wrap" else ""} {e.style} {drawable(e.icon)}`
		if e.labelAlign == Align.left then
			out ..= ` left {number(e.labelPadLeft)}`
		end
	elseif kind == "field" or kind == "area" then
		out = `{kind} {quote(e:getText())} {e.style}`
	elseif kind == "label" then
		out = `label {quote(e:getText())} {e.labelAlign} {if e.wrap then 1 else 0}`
	elseif kind == "image" then
		out = `image {drawable(e.icon)}`
	elseif kind == "table" or kind == "button" then
		local margins = ""
		if e.marginTopField or e.marginLeftField or e.marginBottomField or e.marginRightField then
			margins = `{number(e.marginTopField)},{number(e.marginLeftField)},{number(e.marginBottomField)},{number(
				e.marginRightField
			)},`
		end
		out = (if kind == "button" then "button " .. e.style elseif e.wrapping then "wrap" else "table")
			.. ` {margins}{e.align}`
	else
		out = kind
	end
	local color = e.color:toString()
	if color ~= "ffffffff" then
		out ..= " #" .. color
	end
	if kind == "button" or kind == "textButton" or kind == "imageButton" then
		out ..= (if e.isChecked then " on" else "") .. (if e:isDisabled() then " off" else "")
	end
	if e.tip ~= nil then
		out ..= "^" .. e.tip
	end
	if kind == "stack" then
		out ..= "{"
		for _, child in e.children do
			out ..= describe(child)
		end
		out ..= "}"
	elseif kind == "table" or kind == "button" then
		out ..= cells(e)
	end
	return out
end

local BUTTONS = { button = true, textButton = true, imageButton = true }
local FIELDS = { field = true, area = true }

-- The elements of these kinds under e, in order.
local function all(kinds: { [string]: boolean }, e: any): { any }
	if kinds[e.kind] then
		return { e }
	end
	local out = {}
	if e.children ~= nil and e.kind ~= "jump" then
		for _, child in e.children do
			for _, found in all(kinds, child) do
				table.insert(out, found)
			end
		end
	end
	return out
end

local function jump(e: any): any
	if e.kind == "jump" then
		return e
	end
	if e.children ~= nil then
		for _, child in e.children do
			local found = jump(child)
			if found ~= nil then
				return found
			end
		end
	end
	return nil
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
	canvas:add(prov())
	local e = canvas.statements:getChildren():first()
	assert.equal(e.st.simpleName, session.statement)
	local heard = soundFiles()

	for i, step in session.steps do
		local where = `{session.statement} at {session.width}, step {i} {tostring(step[1])} {tostring(step[2])}`
		local did = step[1]
		if did == "open" then
			all(BUTTONS, e.body)[step[2] + 1]:click()
		elseif did == "pick" then
			all(BUTTONS, canvas.popup.content)[step[2] + 1]:click()
		elseif did == "hide" then
			canvas.popup:hide()
		elseif did == "type" then
			all(FIELDS, e.body)[step[2] + 1]:typed(step[3])
		elseif did == "color" then
			all(BUTTONS, e.body)[step[2] + 1]:click()
			assert.equal(shownColor:toString(), step[3], where)
			picking(Color.valueOf(step[4]))
		elseif did == "effect" then
			all(BUTTONS, e.body)[step[2] + 1]:click()
			local entries = {}
			for _, entry in LogicFx.entries() do
				table.insert(entries, entry)
			end
			choosing(entries[step[3] + 1])
		end
		canvas:act(0)

		local count = #step
		e.st:saveUI()
		local code = StringBuilder.new()
		e.st:write(code)
		same(code:toString(), step[count], where .. ", its text")
		same(describe(e.body), state(step[count - 2]), where)
		local shown = if canvas.popup == nil then nil else describe(canvas.popup.content)
		local want = step[count - 1]
		if want == NULL then
			assert.equal(shown, nil, where .. ", its popup")
		else
			same(shown or "", state(want), where .. ", its popup")
		end
	end

	same(describe(e.cells[1].element), session.title, session.statement .. "'s title")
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
			screen.width = vectors.statements[n + 1].width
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

local function checkCanvas(canvas: any, step: any, where: string)
	local layout = canvas.statements
	local children = layout:getChildren()
	local i = 0
	for _, run in string.split(step.heights, " ") do
		local parts = string.split(run, "*")
		if parts[2] ~= nil then
			for _ = 1, tonumber(parts[2]) :: number do
				children:get(i):setPrefHeight(unstamp(parts[1]))
				i += 1
			end
		end
	end
	assert.equal(i, children.size, where .. ", how many statements")
	canvas:act(0)
	layout:validate()

	same(
		`{stamp(layout.width)} {stamp(layout.height)} {stamp(canvas.targetWidth)} {layout.insertPosition}`,
		step.size,
		where .. ", its size"
	)
	local rows = {}
	for _, e in children do
		local title = string.gsub(e.titleLabel:getText(), " ", "_")
		table.insert(
			rows,
			`{e.index}:{stamp(e.y)}:{stamp(e.height)}:{stamp(e.translation.x)}:{stamp(e.translation.y)}:{title}:{e.addressLabel:getText()}`
		)
	end
	sameEnd(table.concat(rows, " "), step.rows, where .. ", its rows")

	local place = {}
	for k, x in { layout:getPlacement() } do
		place[k] = stamp(x)
	end
	same(table.concat(place, " "), step.placement, where .. ", where the dragged one goes")

	local ends = unstamps(step.ends)
	local curves = {}
	for _, curve in layout.jumps:getChildren() do
		local points = {}
		for k, x in curve:drawCurve(ends[1], ends[2], ends[3], ends[4]) do
			points[k] = stamp(x)
		end
		table.insert(
			curves,
			`{curve.button.elem.index}:{curve.predHeight}:{curve.jumpUIBegin}:{curve.jumpUIEnd}:{if curve.flipped
				then 1
				else 0}:{table.concat(points, ",")}`
		)
	end
	sameEnd(table.concat(curves, " "), step.curves, where .. ", its jumps")
	sameEnd(canvas:save(), step.code, where .. ", its program")
end

-- The list of statements to add, as VectorsSystems.adding writes it.
local function adding(dialog: any): string
	local out = {}
	for _, cat in dialog.categories do
		local category = cat.category
		local icon = if category.icon == nil then "" else drawable(category.icon) .. " "
		local tip = category:description()
		table.insert(out, `{icon}= {category:localized()}{if tip == nil then "" else "^" .. tip}\n`)
		for _, st in cat.statements do
			local suffix = if st.tip == nil then "" else "^" .. st.tip
			table.insert(out, `{category.name} {st.name} {st.color:toString()}{suffix}\n`)
		end
	end
	return table.concat(out)
end

local TITLE_ADD, TITLE_COPY, TITLE_REMOVE = 4, 5, 6

local function titleButton(e: any, at: number): any
	return e.cells[1].element.cells[at].element
end

local function replaySession(session: any, index: number)
	local dialog = Vars.ui.logic
	screen.width, screen.height = session.width, 900
	Vars.state.rules.logicUnitControl = session.unitControl
	local states = string.split(session.states, " ")
	Vars.state:set((GameState.State :: any)[states[1]])
	local seen = { states[1] }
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
	see()

	local canvas = dialog.canvas
	local dragged: any, touched: any = nil, nil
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
				titleButton(e, TITLE_ADD):click()
			end
			local add = dialog.addDialog
			if did[3] == "full" then
				assert.equal(add, nil, where)
			else
				add:search(did[3])
				same(adding(add), state(did[4]), where)
				if did[5] == "enter" then
					add:enter()
				else
					local at = did[5]
					for _, cat in add.categories do
						if at < #cat.statements then
							add:add(cat.statements[at + 1].prov)
							break
						end
						at -= #cat.statements
					end
					assert.equal(dialog.addDialog, nil, where)
				end
				dialog.addDialog = nil
			end
		elseif what == "remove" then
			titleButton(e, TITLE_REMOVE):click()
		elseif what == "copy" then
			titleButton(e, TITLE_COPY):click()
		elseif what == "down" then
			dragged = e
			local at = unstamps(did[3])
			assert.truthy(e:touchDown(at[1], at[2]), where)
		elseif what == "dragged" then
			local at = unstamps(did[2])
			dragged:touchDragged(at[1], at[2])
		elseif what == "up" then
			dragged:touchUp()
		elseif what == "jumpdown" then
			touched = jump(e)
			assert.truthy(touched:touchDown(3, 4), where)
		elseif what == "jumpup" then
			canvas.hovered = if did[3] == -1 then nil else children:get(did[3])
			touched:touchUp()
			canvas.hovered = nil
		elseif what == "resize" then
			screen.width, screen.height = did[2], did[3]
			dialog:resize()
		end
		checkCanvas(canvas, step, where)
	end

	if not Vars.state:isMenu() then
		assert.truthy(dialog:shouldShowVariables())
		dialog:setVariablesShown(true)
		see()
		local variables = {}
		for _, s in dialog:variables() do
			local color = LogicDialog.typeColor(s, Color.new())
			table.insert(
				variables,
				{ ` {s.name} `, LogicDialog.valueText(s), ` {LogicDialog.typeName(s)} `, color:toString() }
			)
		end
		assert.equal(variables, session.variables)
		dialog:setVariablesShown(false)
		see()
	else
		assert.equal(dialog:shouldShowVariables(), false)
	end
	dialog:hide()
	see()
	assert.equal(seen, states)
	assert.equal(result, if session.result == NULL then nil else session.result)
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
		local t = EditorUi.Table.new()
		local a, b = EditorUi.Element.new(), EditorUi.Element.new()
		t:add(a)
		t:add(b)
		assert.equal(b:remove(), true)
		assert.equal(b:remove(), false)
		assert.equal(#t.cells, 2)
		assert.truthy(t.cells[1].element == a)
		assert.equal(t.cells[2].element, nil)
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
		local texts = {}
		for _, row in GlobalVarsDialog.new():setup() do
			if row.section ~= nil then
				table.insert(texts, row.section)
			else
				table.insert(texts, ` {row.name} `)
				table.insert(texts, row.description)
			end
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
		canvas:add((LStatements :: any).PlaySoundStatement.new())
		all(BUTTONS, canvas.statements:getChildren():first().body)[2]:click()
		assert.equal(canvas.popup, nil)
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
		dialog:show("set x 1\n", nil, false, done)
		dialog:hide()
		assert.equal(#results, 0, "an unchanged program isn't sent")
		dialog:show("set x 1\n", nil, false, done)
		dialog:restart()
		assert.equal(results, { "set x 1\n" })

		dialog:show("set x 1\n", nil, false, done)
		dialog:copyClipboard()
		assert.equal(clipboard, "set x 1\n")
		clipboard = "end\nend\n"
		dialog:loadClipboard()
		assert.equal(dialog.canvas:save(), "end\nend\n")
		dialog.canvas:clearStatements()
		assert.equal(dialog.canvas:save(), "")
		assert.equal(dialog:canEditName(), false)
		dialog:hide()
		dialog:show("", { build = {}, vars = {} }, false, done)
		assert.equal(dialog:canEditName(), false)
		dialog:editName("base")
		dialog:hide()

		local configured = {}
		local build = {
			configure = function(_self: any, value: string)
				table.insert(configured, value)
			end,
			tag = nil :: string?,
		}
		dialog:show("", { build = build, vars = {} }, true, done)
		assert.truthy(dialog:canEditName())
		dialog:editName("base")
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
		dialog:restart()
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
		local canvas = LCanvas.canvas
		local mouse = 50
		Core.input = {
			isTouched = function()
				return true
			end,
			mouseY = function()
				return mouse
			end,
		}
		canvas.pane.maxY = 20
		canvas:act(1)
		assert.equal(canvas.pane.scrollY, 15)
		canvas:act(1)
		assert.equal(canvas.pane.scrollY, 20, "no further than the end")
		mouse = 450
		canvas:act(1)
		assert.equal(canvas.pane.scrollY, 20, "not from the middle")
		mouse = 880
		canvas:act(1)
		assert.equal(canvas.pane.scrollY, 5)
	end),

	["a popup goes with its statement"] = editor(function()
		local canvas = LCanvas.canvas
		canvas:add(LStatements.OperationStatement.new())
		local e = canvas.statements:getChildren():first()
		local hidden = 0
		LStatement.showSelectTable(all(BUTTONS, e.body)[1], function(t: any)
			t:add("text")
		end, function()
			hidden += 1
		end)
		assert.equal(canvas.popup.content.kind, (EditorUi.Table.new() :: any).kind)
		canvas:act(0)
		assert.equal(hidden, 0)
		e:remove()
		canvas:act(0)
		assert.equal(hidden, 1)
		assert.equal(canvas.popup, nil)
	end),
}
