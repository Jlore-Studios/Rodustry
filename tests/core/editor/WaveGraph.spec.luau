--!strict
-- Rodustry: original file (GPL-3.0).
-- WaveGraph against data/upstream/vectors/wavegraph.json (VectorsUi.java's waveGraph()): upstream's own graph, driven
-- through its listeners and buttons and drawn into a batch that notes shapes, as this drives and draws the port's. The dots are the ends of a line's points,
-- the boxes the wave under the mouse, and the lines what joins the points, then the marks, then the ticks.

local fs = require("@lune/fs")
local assert = require("../../assert")
local keep = require("../../keep")
local scenes = require("../../scenes")
local json = require("../../../tools/json")
local Align = require("../../../src/core/arc/util/Align")
local Button = require("../../../src/core/arc/scene/ui/Button") :: any
local Color = require("../../../src/core/arc/graphics/Color")
local Core = require("../../../src/core/arc/Core") :: any
local ElementGestureListener = require("../../../src/core/arc/scene/event/ElementGestureListener")
local Font = require("../../../src/core/arc/graphics/g2d/Font") :: any
local Fonts = require("../../../src/core/ui/Fonts") :: any
local KeyCode = require("../../../src/core/arc/input/KeyCode")
local Label = require("../../../src/core/arc/scene/ui/Label") :: any
local Num = require("../../../src/core/java/Num")
local Obj = require("../../../src/core/java/Obj")
local Scene = require("../../../src/core/arc/scene/Scene") :: any
local Scl = require("../../../src/core/arc/scene/ui/layout/Scl")
local ScrollPane = require("../../../src/core/arc/scene/ui/ScrollPane") :: any
local Styles = require("../../../src/core/ui/Styles") :: any
local TextButton = require("../../../src/core/arc/scene/ui/TextButton") :: any
local Texture = require("../../../src/core/arc/graphics/Texture") :: any
local TextureAtlas = require("../../../src/core/arc/graphics/g2d/TextureAtlas") :: any
local TextureRegion = require("../../../src/core/arc/graphics/g2d/TextureRegion") :: any
local Vars = require("../../../src/core/Vars") :: any
local Vec2 = require("../../../src/core/arc/math/geom/Vec2")
local WaveGraph = require("../../../src/core/editor/WaveGraph")

local vectors = json.decode(fs.readFile("data/upstream/vectors/wavegraph.json"))
local float = Num.intBitsToFloat

-- What the graph drew last: its dots, its boxes, its quads (each x, y, width and height) and its texts.
local dots: { { number } } = {}
local boxes: { { number } } = {}
local quads: { { number } } = {}
local texts: { { text: string, align: number? } } = {}

local function record(batch: any)
	local circle = Core.atlas:find("circle")
	function batch.draw(_self: any, region: any, x: number, y: number, _ox: number, _oy: number, w: number, h: number)
		local packed = Num.floatToRawIntBits(batch:getPackedColor()) % 4294967296
		table.insert(if region == circle then dots else boxes, { packed, x, y, w, h })
	end
	function batch.drawVertices(_self: any, _texture: any, v: { number }, offset: number, count: number)
		for i = offset, offset + count - 1, 24 do
			local x, y =
				math.min(v[i + 1], v[i + 7], v[i + 13], v[i + 19]), math.min(v[i + 2], v[i + 8], v[i + 14], v[i + 20])
			local x2, y2 =
				math.max(v[i + 1], v[i + 7], v[i + 13], v[i + 19]), math.max(v[i + 2], v[i + 8], v[i + 14], v[i + 20])
			table.insert(quads, { 0, x, y, x2 - x, y2 - y })
		end
	end
end

-- Runs fn with the content loaded, and with what the recorder draws the graph on: a font without a character, 13 high,
-- and styles without a drawable. Upstream has 70 units, and a unit's color depends on how many there are.
local function withContent(fn: () -> ())
	assert.equal(Scl.scl(), 1)
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	assert.equal(Vars.content:units().size, #vectors.colors)
	local fonts, styles = table.clone(Fonts), table.clone(Styles)
	local ok, err = pcall(scenes.hosted, function()
		local sheet: any = Texture.new("sheet", 201, 201)
		Core.atlas = TextureAtlas.new()
		for _, name in { "white", "circle", "error" } do
			Core.atlas:addRegion(name, TextureRegion.newInt(sheet, 0, 0, 201, 201))
		end
		Core.scene = Scene.new()
		scenes.pointer.mouseReturn = Vec2.new()
		record(Core.batch)
		local data = Font.FontData.new()
		data.capHeight = 13
		local font: any = Font.new(data, TextureRegion.new(sheet), false)
		function font.draw(_self: any, text: string, _x: number, _y: number, align: number?)
			table.insert(texts, { text = text, align = align })
		end
		Fonts.outline, Fonts.def = font, font
		local button = TextButton.TextButtonStyle.new()
		button.font = font
		Styles.fullTogglet, Styles.flatt = button, button
		Core.scene:addStyle(TextButton.TextButtonStyle, button)
		Core.scene:addStyle(Button.ButtonStyle, button)
		Core.scene:addStyle(Label.LabelStyle, Label.LabelStyle.new(font, Color.white))
		Core.scene:addStyle(ScrollPane.ScrollPaneStyle, ScrollPane.ScrollPaneStyle.new())
		fn()
	end)
	for module, had in { [Fonts] = fonts, [Styles] = styles } :: { [any]: any } do
		for name in table.clone(module) do
			module[name] = had[name]
		end
	end
	Scl.setProduct(1)
	if not ok then
		error(err, 0)
	end
end

local function make(): any
	local graph = WaveGraph.new()
	-- As the recorder's: nothing is cut off.
	function graph.clipBegin(): boolean
		return true
	end
	function graph.clipEnd() end
	return graph
end

-- The graph's buttons: one that hides all, and one for each unit.
local function hideAll(graph: any): any
	return graph.colors:getChildren():first()
end
local function units(graph: any): any
	return graph.colors:getChildren():get(1):getWidget():getChildren()
end

-- Whether every unit is hidden, so the first button shows them, and says so.
local function allHidden(graph: any): boolean
	hideAll(graph):act(0.1)
	return hideAll(graph):getText() == "@waves.units.show"
end

type Mark = { value: number, x: number, y: number }

-- Draws the graph in a box with the mouse at a place in it, and reads what it shows off what it drew.
local function look(graph: any, width: number, height: number, mouseX: number, mouseY: number): any
	local area = graph:getChildren():first()
	area:setBounds(0, 0, width, height)
	scenes.pointer.x, scenes.pointer.y = mouseX, mouseY
	scenes.pointer.mouse = function(): any
		return Vec2.new(mouseX, mouseY)
	end
	for _, list in { dots, boxes, quads, texts } :: { any } do
		table.clear(list)
	end
	area:draw()

	local spacing = graph.zoom * graph.defaultSpace
	local graphX = width / 2 - graph.pan * graph.zoom
	local waves = #graph.values
	local lines = {}
	for first = 1, #dots, waves do
		local points = {}
		for i = first, first + waves - 1 do
			local dot = dots[i]
			table.insert(points, dot[2] + dot[4] / 2)
			table.insert(points, dot[3] + dot[5] / 2)
		end
		local type_ = nil
		if graph.mode == WaveGraph.modes[1] then
			for _, unit in graph.used:orderedItems() do
				local color = graph:colorOf(unit)
				color.a = 1
				if Num.floatToRawIntBits(color:toFloatBits()) % 4294967296 == dots[first][1] then
					type_ = unit
				end
			end
			assert.truthy(type_ ~= nil, "a line is a unit's")
		end
		table.insert(lines, { type = type_, points = points })
	end

	local box = boxes[1]
	local selected = if box ~= nil then math.round((box[2] + box[4] / 2 - graphX) / spacing) - graph.from else -1
	local amounts = {}
	for line in string.gmatch(graph.countStr, "[^\n]+") do
		table.insert(amounts, line)
	end

	-- The quads after those between points: a mark for each text on the left, and the ticks.
	local cap = 1.5 * Scl.scl()
	local at = #dots - #lines
	local marks: { Mark }, ticks: { Mark } = {}, {}
	for _, text in texts do
		if text.align == Align.left then
			at += 1
			local quad = quads[at]
			local value = tonumber(text.text) :: number
			table.insert(marks, { value = value, x = quad[2] + cap, y = quad[3] + quad[5] / 2 })
		end
	end
	for i = at + 1, #quads do
		local x = quads[i][2] + quads[i][4] / 2
		local value = math.round((x - graphX) / spacing) + 1
		table.insert(ticks, { value = value, x = x, y = quads[i][3] + cap })
	end
	return {
		graphX = graphX,
		graphY = if box ~= nil then box[3] else 0,
		graphH = if box ~= nil then box[5] else 0,
		graphW = quads[#dots - #lines + 1][4] - 2 * cap,
		spacing = if box ~= nil then box[4] else spacing,
		lines = lines,
		selected = selected,
		selectedAmounts = amounts,
		marks = marks,
		ticks = ticks,
	}
end

-- A unit's color. Upstream's keeps the alpha its shared Tmp.c1 has, and sets the alpha where it draws.
local function opaque(graph: any, unit: any): any
	local color = graph:colorOf(unit)
	color.a = 1
	return color
end

local function near(got: number, want: number, label: string)
	assert.near(got, want, 0.002, label)
end

-- Performs one step of the script, as the recorder does.
local function act(graph: any, did: any)
	local what = did[1]
	local gestures: any = nil
	for _, listener in graph:getListeners() do
		if Obj.instanceOf(listener, ElementGestureListener) then
			gestures = listener
		elseif what == "scroll" then
			listener:scrolled(nil, 0, 0, 0, did[2])
		end
	end
	if what == "pan" then
		gestures:pan(nil, 0, 0, float(did[2]), 0)
	elseif what == "zoom" then
		gestures:zoom(nil, float(did[2]), float(did[3]))
	elseif what == "end" then
		gestures:touchUp(nil, 0, 0, 0, KeyCode.mouseLeft)
	elseif what == "mode" then
		graph:getChildren():get(2):getChildren():get(did[2]):fireClick()
	elseif what == "all" then
		hideAll(graph):fireClick()
	elseif what == "toggle" then
		units(graph):get(did[2]):fireClick()
	else
		assert.equal(what, "scroll")
	end
end

-- A unit whose emoji is its name.
local function named(name: string): any
	local unit = Vars.content:unit(name)
	function unit.emoji(): string
		return name
	end
	return unit
end

local function newGraph(case: any): any
	Scl.setProduct(float(case.scale))
	local graph = make()
	for _, group in case.groups do
		graph.groups:add({
			type = Vars.content:unit(group[1]),
			getSpawned = function(_self: any, wave: number): number
				return group[2][wave + 3]
			end,
		})
	end
	return graph
end

local function checkFrame(graph: any, case: any, frame: any, label: string)
	local got = look(graph, case.width, case.height, frame.mouse[1], frame.mouse[2])

	local fields = frame.fields
	for i, name in { "from", "to", "max", "maxTotal" } do
		assert.equal(graph[name], fields[i], `{label} {name}`)
	end
	for i, name in { "maxHealth", "pan", "zoom" } do
		assert.equal(graph[name], float(fields[4 + i]), `{label} {name}`)
	end

	-- A dot on every point, and another on the last. After a toggle, Java draws the lines in the order of a hash table,
	-- so each is found by its first dot's place in the frame's count and its color.
	local byColor: { [number]: { any } } = {}
	local count = 0
	for _, dot in frame.dots do
		local list = byColor[dot[1]] or {}
		byColor[dot[1]] = list
		table.insert(list, dot)
		count += 1
	end
	local wantLines = 0
	for _, list in byColor do
		wantLines += 1
		assert.equal(#list, #graph.values, label)
	end
	assert.equal(#got.lines, wantLines, `{label} lines`)
	for _, line in got.lines do
		if line.type ~= nil then
			local color = Num.floatToRawIntBits(opaque(graph, line.type):toFloatBits()) % 4294967296
			local list = byColor[color]
			assert.truthy(list ~= nil, `{label} {line.type.name}'s color`)
			for i, dot in list do
				near(line.points[2 * i - 1], dot[2] + dot[4] / 2, `{label} {line.type.name} x{i}`)
				near(line.points[2 * i], dot[3] + dot[5] / 2, `{label} {line.type.name} y{i}`)
			end
		else
			local _, list = next(byColor)
			for i, dot in list :: any do
				near(line.points[2 * i - 1], dot[2] + dot[4] / 2, `{label} sum x{i}`)
				near(line.points[2 * i], dot[3] + dot[5] / 2, `{label} sum y{i}`)
			end
		end
	end

	-- The wave under the mouse.
	assert.equal(got.selected >= 0, #frame.boxes == 1, `{label} selected`)
	if got.selected >= 0 then
		local box = frame.boxes[1]
		near((got.selected + graph.from) * got.spacing + got.graphX - got.spacing / 2, box[2], `{label} selected x`)
		near(got.graphY, box[3], `{label} selected y`)
		near(got.spacing, box[4], `{label} spacing`)
		near(got.graphH, box[5], `{label} height`)
	end

	-- The lines after those between points: a mark's spans the graph, and a tick's goes up. Half a stroke caps each end.
	local cap = 1.5 * Scl.scl()
	local joins = count - wantLines
	assert.equal(#frame.lines, joins + #got.marks + #got.ticks, `{label} marks and ticks`)
	for i, mark in got.marks do
		local line = frame.lines[joins + i]
		near(mark.y, line[3] + line[5] / 2, `{label} mark {i}`)
		near(got.graphW, line[4] - 2 * cap, `{label} mark {i}'s width`)
		near(mark.x, line[2] + cap, `{label} mark {i}'s x`)
	end
	for i, tick in got.ticks do
		local line = frame.lines[joins + #got.marks + i]
		near(tick.x, line[2] + line[4] / 2, `{label} tick {i}`)
		near(tick.y, line[3] + cap, `{label} tick {i}'s y`)
	end
end

return keep({ Vars, Core }, {
	["every frame of upstream's graph: its waves, zoom, lines, marks and selection"] = function()
		withContent(function()
			assert.equal(#vectors.graphs, 4)
			for g, case in vectors.graphs do
				local graph = newGraph(case)
				for i, frame in case.frames do
					if type(frame.did) == "table" then
						act(graph, frame.did)
					end
					checkFrame(graph, case, frame, `graph {g} frame {i}`)
				end
			end
		end)
	end,

	["the edges of the graph's box count, and each wave lists its own amounts"] = function()
		withContent(function()
			for i, name in { "counts", "totals", "health" } do
				assert.equal(WaveGraph.modes[i].name, name)
				assert.equal(WaveGraph.modes[i].ordinal, i - 1)
			end
			local graph = make()
			local dagger, flare = named("dagger"), named("flare")
			graph.groups:add({
				type = dagger,
				getSpawned = function(_self: any, wave: number): number
					return if wave >= 0 then wave + 1 else 0
				end,
			})
			graph.groups:add({
				type = flare,
				getSpawned = function(_self: any, wave: number): number
					return if wave == 3 then 7 else 0
				end,
			})
			local function amounts(x: number, y: number): string
				local out = {}
				local got = look(graph, 640, 300, x, y)
				for _, entry in got.selectedAmounts do
					table.insert(out, entry)
				end
				return `{if got.selected < 0 then "none" else got.selected + graph.from}: {table.concat(out, ", ")}`
			end
			look(graph, 640, 300, -1, -1)
			-- Wave n is at 40 + 40n.
			assert.equal(amounts(40, 100), "0: dagger 1")
			assert.equal(amounts(120, 100), "2: dagger 3")
			assert.equal(amounts(160, 100), "3: dagger 4, flare 7")
			assert.equal(amounts(200, 100), "4: dagger 5")
			-- The box's own edges are in it, and just past them isn't.
			assert.equal(amounts(640, 0), "15: dagger 16")
			assert.equal(amounts(640, 300), "15: dagger 16")
			assert.equal(amounts(640.5, 100), "none: ")
			assert.equal(amounts(640, -0.5), "none: ")
			assert.equal(amounts(640, 300.5), "none: ")
			-- At its left edge the wave would be the one before the first.
			assert.equal(amounts(0, 100), "none: ")
			-- Panned right by three waves, the left edge is wave 2.
			act(graph, { "pan", Num.floatToRawIntBits(-120) })
			assert.equal(amounts(0, 100), "2: dagger 3")
			assert.equal(amounts(-0.5, 100), "none: ")
		end)
	end,

	["zoom stops at a half and at forty, over the UI's scale"] = function()
		withContent(function()
			for _, scale in { 1, 2 } do
				Scl.setProduct(scale)
				local graph = make()
				for _ = 1, 100 do
					act(graph, { "scroll", 1 })
				end
				assert.equal(graph.zoom, 0.5 / scale)
				for _ = 1, 100 do
					act(graph, { "scroll", -1 })
				end
				assert.equal(graph.zoom, 40 / scale)
			end
		end)
	end,

	["the steps of the axis and the units' colors"] = function()
		withContent(function()
			for _, row in vectors.steps do
				assert.equal(WaveGraph.nextStep(float(row[1])), row[2], tostring(float(row[1])))
			end
			local graph = make()
			for i, row in vectors.colors do
				-- Red, green and blue: Java's alpha is what its shared color had.
				local color = opaque(graph, Vars.content:units():get(i - 1))
				assert.equal(color:rgba() // 256, row[2] // 256, row[1])
				assert.equal(color.a, 1)
			end
		end)
	end,

	["the wave under the mouse lists what it sends, and a hidden unit drops out"] = function()
		withContent(function()
			local graph = make()
			local dagger, flare = named("dagger"), named("flare")
			for i, unit in { flare, dagger, dagger } do
				graph.groups:add({
					type = unit,
					getSpawned = function(_self: any, wave: number): number
						return if wave >= 0 then i else 0
					end,
				})
			end
			-- With no pan or zoom the first wave is 40 from the left, and a wave is 40 wide.
			look(graph, 640, 300, -1, -1)
			local got = look(graph, 640, 300, 121, 100)
			assert.equal(got.selected + graph.from, 2)
			assert.equal(#got.selectedAmounts, 2)
			assert.equal(got.selectedAmounts[1], "dagger 5")
			assert.equal(got.selectedAmounts[2], "flare 1")
			-- The first tick on screen is the wave before the first, shown as 0.
			assert.equal(got.ticks[1].value, 0)
			assert.equal(got.ticks[2].value, 1)
			assert.equal(got.ticks[2].x, 40)
			assert.equal(got.marks[2].value, 1)
			-- Past the right edge nothing is selected.
			assert.equal(look(graph, 640, 300, 641, 100).selected, -1)
			assert.equal(allHidden(graph), false)
			act(graph, { "toggle", 0 })
			assert.equal(#look(graph, 640, 300, 121, 100).selectedAmounts, 1)
			act(graph, { "toggle", 0 })
			act(graph, { "all" })
			assert.equal(allHidden(graph), true)
			assert.equal(#look(graph, 640, 300, 121, 100).lines, 0)
			act(graph, { "all" })
			assert.equal(#look(graph, 640, 300, 121, 100).lines, 2)
		end)
	end,
})
