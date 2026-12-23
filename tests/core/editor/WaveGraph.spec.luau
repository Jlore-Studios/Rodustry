--!strict
-- Rodustry: original file (GPL-3.0).
-- WaveGraph against data/upstream/vectors/wavegraph.json (VectorsUi.java's waveGraph()): upstream's own graph, driven
-- through its listeners and buttons and drawn into a batch that notes shapes. The dots are the ends of a line's points,
-- the boxes the wave under the mouse, and the lines what joins the points, then the marks, then the ticks.

local fs = require("@lune/fs")
local assert = require("../../assert")
local json = require("../../../tools/json")
local Num = require("../../../src/core/java/Num")
local Scl = require("../../../src/core/arc/scene/ui/layout/Scl")
local Vars = require("../../../src/core/Vars")
local WaveGraph = require("../../../src/core/editor/WaveGraph")

local vectors = json.decode(fs.readFile("data/upstream/vectors/wavegraph.json"))
local float = Num.intBitsToFloat

-- Runs fn with the content loaded. Upstream has 70 units, and a unit's color depends on how many there are. The last is
-- BuildTurret's, so until it makes one here a stand-in takes its place.
local function withContent(fn: () -> ())
	assert.equal(Scl.scl(), 1)
	Vars.init()
	Vars.content:createBaseContent()
	Vars.content:init()
	local units = Vars.content:units()
	local missing = units.size < #vectors.colors
	if missing then
		units:add({ id = units.size, name = vectors.colors[units.size + 1][1] })
	end
	assert.equal(units.size, #vectors.colors)
	local ok, err = pcall(fn)
	Scl.setProduct(1)
	if missing then
		units:pop()
	end
	if not ok then
		error(err, 0)
	end
end

local function near(got: number, want: number, label: string)
	assert.near(got, want, 0.002, label)
end

-- Performs one step of the script, through the method upstream's listener or button stands behind.
local function act(graph: any, did: any)
	local what = did[1]
	if what == "scroll" then
		graph:scroll(did[2])
	elseif what == "pan" then
		graph:panBy(float(did[2]))
	elseif what == "zoom" then
		graph:zoomBy(float(did[2]), float(did[3]))
	elseif what == "end" then
		graph:zoomEnd()
	elseif what == "mode" then
		graph.mode = WaveGraph.modes[did[2] + 1]
	elseif what == "all" then
		graph:toggleAll()
	else
		assert.equal(what, "toggle")
		graph:toggle(graph.usedTypes:orderedItems():get(did[2]))
	end
end

local function newGraph(case: any): any
	Scl.setProduct(float(case.scale))
	local graph = WaveGraph.new()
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
	local got = graph:layout(case.width, case.height, frame.mouse[1], frame.mouse[2], 13)

	local fields = frame.fields
	for i, name in { "from", "to", "max", "maxTotal" } do
		assert.equal(graph[name], fields[i], `{label} {name}`)
	end
	for i, name in { "maxHealth", "pan", "zoom" } do
		assert.equal(graph[name], float(fields[4 + i]), `{label} {name}`)
	end

	-- A dot on every point, and another on the last. After a toggle, Java draws the lines in the order of a hash table,
	-- so each is found by its first dot's place in the frame's count and its color.
	local dots: { [number]: { any } } = {}
	local count = 0
	for _, dot in frame.dots do
		local list = dots[dot[1]] or {}
		dots[dot[1]] = list
		table.insert(list, dot)
		count += 1
	end
	local wantLines = 0
	for _, list in dots do
		wantLines += 1
		assert.equal(#list, #graph.values, label)
	end
	assert.equal(#got.lines, wantLines, `{label} lines`)
	for _, line in got.lines do
		if line.type ~= nil then
			local color = Num.floatToRawIntBits(graph:color(line.type):toFloatBits()) % 4294967296
			local list = dots[color]
			assert.truthy(list ~= nil, `{label} {line.type.name}'s color`)
			for i, dot in list do
				near(line.points[2 * i - 1], dot[2] + dot[4] / 2, `{label} {line.type.name} x{i}`)
				near(line.points[2 * i], dot[3] + dot[5] / 2, `{label} {line.type.name} y{i}`)
			end
		else
			local _, list = next(dots)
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

return {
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
			local graph = WaveGraph.new()
			local dagger, flare = Vars.content:unit("dagger"), Vars.content:unit("flare")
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
				local got = graph:layout(640, 300, x, y, 13)
				for _, entry in got.selectedAmounts do
					table.insert(out, `{entry.type.name} {entry.amount}`)
				end
				return `{if got.selected < 0 then "none" else got.selected + graph.from}: {table.concat(out, ", ")}`
			end
			graph:layout(640, 300, -1, -1, 13)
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
			graph:panBy(-120)
			assert.equal(amounts(0, 100), "2: dagger 3")
			assert.equal(amounts(-0.5, 100), "none: ")
		end)
	end,

	["zoom stops at a half and at forty, over the UI's scale"] = function()
		withContent(function()
			for _, scale in { 1, 2 } do
				Scl.setProduct(scale)
				local graph = WaveGraph.new()
				for _ = 1, 100 do
					graph:scroll(1)
				end
				assert.equal(graph.zoom, 0.5 / scale)
				for _ = 1, 100 do
					graph:scroll(-1)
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
			local graph = WaveGraph.new()
			for i, row in vectors.colors do
				-- Red, green and blue: Java's alpha is what its shared color had.
				local color = graph:color(Vars.content:units():get(i - 1))
				assert.equal(color:rgba() // 256, row[2] // 256, row[1])
				assert.equal(color.a, 1)
			end
		end)
	end,

	["the wave under the mouse lists what it sends, and a hidden unit drops out"] = function()
		withContent(function()
			local graph = WaveGraph.new()
			local dagger, flare = Vars.content:unit("dagger"), Vars.content:unit("flare")
			for i, unit in { flare, dagger, dagger } do
				graph.groups:add({
					type = unit,
					getSpawned = function(_self: any, wave: number): number
						return if wave >= 0 then i else 0
					end,
				})
			end
			-- With no pan or zoom the first wave is 40 from the left, and a wave is 40 wide.
			graph:layout(640, 300, -1, -1, 13)
			local got = graph:layout(640, 300, 121, 100, 13)
			assert.equal(got.selected + graph.from, 2)
			assert.equal(#got.selectedAmounts, 2)
			assert.equal(got.selectedAmounts[1].type, dagger)
			assert.equal(got.selectedAmounts[1].amount, 5)
			assert.equal(got.selectedAmounts[2].type, flare)
			assert.equal(got.selectedAmounts[2].amount, 1)
			-- The first tick on screen is the wave before the first, shown as 0.
			assert.equal(got.ticks[1].value, 0)
			assert.equal(got.ticks[2].value, 1)
			assert.equal(got.ticks[2].x, 40)
			assert.equal(got.marks[2].value, 1)
			-- Past the right edge nothing is selected.
			assert.equal(graph:layout(640, 300, 641, 100, 13).selected, -1)
			assert.equal(graph:allHidden(), false)
			graph:toggle(dagger)
			assert.equal(#graph:layout(640, 300, 121, 100, 13).selectedAmounts, 1)
			graph:toggle(dagger)
			graph:toggleAll()
			assert.equal(graph:allHidden(), true)
			assert.equal(#graph:layout(640, 300, 121, 100, 13).lines, 0)
			graph:toggleAll()
			assert.equal(#graph:layout(640, 300, 121, 100, 13).lines, 2)
		end)
	end,
}
