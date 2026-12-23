--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/WaveGraph.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the graph's data and geometry, without a Table: layout() returns what the draw code draws.

-- The wave editor's graph: how many units of each type a list of spawn groups sends, wave by wave.
--
-- This is the graph's view-model. A screen keeps one, sets groups, passes its input on (scroll, panBy, zoomBy and
-- zoomEnd, as upstream's listeners do) and draws what layout() returns. The translation:
--   - What upstream's constructor draws inside rect(...) is layout(width, height, mouseX, mouseY, fontHeight). It leaves
--     out the element's own x and y: positions are from its bottom left corner. It sets from and to and rebuilds when
--     they change, as upstream does each frame.
--   - rebuild()'s buttons are what they do: toggleAll() hides or shows every unit, toggle(type) one of them. usedTypes
--     lists the units that get a button, hidden included, in order.
--   - values[i + 1][type.id + 1] is Java's values[i][type.id].
--   - Scl.scl(x) is x times the module's scale, 1 until a host sets the UI's.
--   - After a toggle Java draws the lines in a hash table's order. They stay sorted here.
local Color = require("../arc/graphics/Color")
local JavaEnum = require("../java/JavaEnum")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectSet = require("../arc/struct/ObjectSet")
local OrderedSet = require("../arc/struct/OrderedSet")
local Seq = require("../arc/struct/Seq")
local Vars = require("../Vars")

local f32 = Num.f32

local WaveGraph = {}
WaveGraph.__index = WaveGraph

export type Mode = JavaEnum.Value

local counts: Mode = JavaEnum.value("counts", 0)
local totals: Mode = JavaEnum.value("totals", 1)
local health: Mode = JavaEnum.value("health", 2)
WaveGraph.Mode = table.freeze({ counts = counts, totals = totals, health = health })
WaveGraph.modes = table.freeze({ counts, totals, health })

-- The UI's scale, arc.scene.ui.layout.Scl's product.
WaveGraph.scale = 1

local function scl(amount: number): number
	return f32(amount * WaveGraph.scale)
end

-- A line of the graph: a unit type's in counts mode, or the sum of all of them (type is nil). points is x, y, x, y, ...
export type Line = { type: any?, points: { number } }
export type Mark = { value: number, x: number, y: number }
export type Layout = {
	-- The graph's area: where its zero wave and zero amount are, and its size.
	graphX: number,
	graphY: number,
	graphW: number,
	graphH: number,
	-- The distance between two waves.
	spacing: number,
	-- The number at the graph's top.
	maxY: number,
	lines: { Line },
	-- The wave under the mouse, counted from `from`, or -1, and the units it sends.
	selected: number,
	selectedAmounts: { { type: any, amount: number } },
	-- The numbers up the left side, and a tick for each wave (value is the wave as shown, from 1).
	marks: { Mark },
	ticks: { Mark },
}

export type WaveGraph = any

function WaveGraph.new(): WaveGraph
	local self = setmetatable({}, WaveGraph) :: any
	self.groups = Seq.new()

	self.mode = counts
	self.values = {} :: { { number } }
	self.used = OrderedSet.new()
	self.usedTypes = OrderedSet.new()
	self.max = 0
	self.maxTotal = 0
	self.maxHealth = 0
	self.hidden = ObjectSet.new()

	self.pan = 0
	self.zoom = 1
	self.from = 0
	self.to = 20
	self.lastFrom = -1
	self.lastTo = -1
	self.lastZoom = -1

	self.defaultSpace = scl(40)
	return self
end

function WaveGraph.scroll(self: WaveGraph, amount: number)
	self.zoom = f32(self.zoom - f32(f32(f32(amount * 2) / 10) * self.zoom))
	self:clampZoom()
end

function WaveGraph.panBy(self: WaveGraph, deltaX: number)
	self.pan = f32(self.pan - f32(deltaX / self.zoom))
end

function WaveGraph.zoomBy(self: WaveGraph, initialDistance: number, distance: number)
	if self.lastZoom < 0 then
		self.lastZoom = self.zoom
	end

	self.zoom = f32(f32(distance / initialDistance) * self.lastZoom)
	self:clampZoom()
end

function WaveGraph.zoomEnd(self: WaveGraph)
	self.lastZoom = self.zoom
end

-- What a frame of the graph shows, in a box of width by height with the mouse at a position in it, and digits
-- fontHeight high.
function WaveGraph.layout(
	self: WaveGraph,
	width: number,
	height: number,
	mouseX: number,
	mouseY: number,
	fontHeight: number
): Layout
	local mode = self.mode
	local maxY = if mode == counts
		then WaveGraph.nextStep(self.max)
		elseif mode == health then WaveGraph.nextStep(Num.toInt(self.maxHealth))
		else WaveGraph.nextStep(self.maxTotal)

	local spacing = f32(self.zoom * self.defaultSpace)
	self.pan = Num.max(self.pan, f32(f32(f32(width / 2) / self.zoom) - self.defaultSpace))

	local offsetY = f32(f32(scl(22) + fontHeight) + scl(5))
	local graphX, graphY = f32(f32(-f32(self.pan * self.zoom)) + f32(width / 2)), offsetY
	local graphW, graphH = width, f32(height - offsetY)

	local left, right = f32(f32(-graphX) / spacing), f32(f32(width - graphX) / spacing)

	self.from = Num.toInt(left) - 1
	self.to = Num.toInt(right) + 1

	if self.lastFrom ~= self.from or self.lastTo ~= self.to then
		self:rebuild()
	end

	self.lastFrom = self.from
	self.lastTo = self.to

	local from: number, values: { { number } } = self.from, self.values

	local contains = mouseX >= 0 and mouseX <= width and mouseY >= 0 and mouseY <= height
	local selcol = if contains then Mathf.round(f32(f32(f32(mouseX - graphX) - f32(from * spacing)) / spacing)) else -1
	if selcol + from <= -1 then
		selcol = -1
	end

	local lines: { Line } = {}
	local function line(type_: any?, value: (row: { number }) -> number)
		local points = table.create(#values * 2)
		for i, row in values do
			table.insert(points, f32(graphX + f32((i - 1 + from) * spacing)))
			table.insert(points, f32(graphY + f32(f32(value(row) * graphH) / maxY)))
		end
		table.insert(lines, { type = type_, points = points })
	end
	if mode == counts then
		for _, unit in self.used:orderedItems() do
			line(unit, function(row)
				return row[unit.id + 1]
			end)
		end
	elseif mode == totals then
		line(nil, function(row)
			local sum = 0
			for _, unit in self.used:orderedItems() do
				sum += row[unit.id + 1]
			end
			return sum
		end)
	else
		line(nil, function(row)
			local sum = 0
			for _, unit in self.used:orderedItems() do
				sum = f32(sum + f32(unit.health * row[unit.id + 1]))
			end
			return sum
		end)
	end

	local selectedAmounts = {}
	if selcol >= 0 and selcol < #values then
		for _, unit in self.used:orderedItems() do
			local amount = values[selcol + 1][unit.id + 1]
			if amount > 0 then
				table.insert(selectedAmounts, { type = unit, amount = amount })
			end
		end
	else
		selcol = -1
	end

	--how many numbers can fit here
	local totalMarks = Mathf.clamp(maxY, 1, 10)
	local markSpace = math.max(1, Mathf.ceil(f32(maxY / totalMarks)))

	local marks: { Mark } = {}
	for i = 0, maxY - 1, markSpace do
		table.insert(marks, { value = i, x = 0, y = f32(graphY + f32(f32(i * graphH) / maxY)) })
	end

	local ticks: { Mark } = {}
	for i = 0, #values - 1 do
		local cx = f32(graphX + f32(spacing * (i + from)))
		if cx >= 0 and cx <= graphW then
			table.insert(ticks, { value = i + from + 1, x = cx, y = fontHeight })
		end
	end

	return {
		graphX = graphX,
		graphY = graphY,
		graphW = graphW,
		graphH = graphH,
		spacing = spacing,
		maxY = maxY,
		lines = lines,
		selected = selcol,
		selectedAmounts = selectedAmounts,
		marks = marks,
		ticks = ticks,
	}
end

function WaveGraph.clampZoom(self: WaveGraph)
	self.zoom = Mathf.clamp(self.zoom, f32(0.5 / scl(1)), f32(40 / scl(1)))
end

function WaveGraph.rebuild(self: WaveGraph)
	local from: number, to: number = self.from, self.to
	local unitCount = Vars.content:units().size
	local values: { { number } } = table.create(to - from + 1)
	self.values = values
	self.used:clear()
	self.max, self.maxTotal = 1, 1
	self.maxHealth = 1

	for i = from, to do
		local row = table.create(unitCount, 0)
		values[i - from + 1] = row
		local healthsum = 0
		local sum = 0

		for _, spawn in self.groups do
			local spawned = spawn:getSpawned(i)
			local id = spawn.type.id + 1
			row[id] += spawned
			if spawned > 0 then
				self.used:add(spawn.type)
			end
			self.max = math.max(self.max, row[id])
			healthsum = f32(healthsum + f32(spawned * spawn.type.health))
			sum += spawned
		end
		self.maxTotal = math.max(self.maxTotal, sum)
		self.maxHealth = Num.max(self.maxHealth, healthsum)
	end

	self.used:orderedItems():sort()

	self.usedTypes = OrderedSet.new(self.used)

	for _, unit in self.hidden do
		self.used:remove(unit)
	end
end

-- Whether every unit is hidden, so toggleAll shows them (upstream's button says so).
function WaveGraph.allHidden(self: WaveGraph): boolean
	return self.hidden.size == self.usedTypes.size
end

local function showUsed(self: WaveGraph)
	self.used:clear()
	self.used:addAllOrderedSet(self.usedTypes)
	for _, unit in self.hidden do
		self.used:remove(unit)
	end
end

function WaveGraph.toggleAll(self: WaveGraph)
	if self:allHidden() then
		self.hidden:clear()
	else
		self.hidden:addAll(self.usedTypes)
	end
	showUsed(self)
end

function WaveGraph.toggle(self: WaveGraph, type_: any)
	if not self.hidden:add(type_) then
		self.hidden:remove(type_)
	end
	showUsed(self)
end

-- A unit's color, opaque. Java's keeps the alpha its shared Tmp.c1 has, and sets the alpha where it draws.
function WaveGraph.color(_self: WaveGraph, type_: any): Color.Color
	return Color.new(1, 1, 1, 1):fromHsv(f32(f32(type_.id / Vars.content:units().size) * 360), f32(0.7), 1)
end

function WaveGraph.nextStep(value: number): number
	local order = 1
	while order < value do
		if order * 2 > value then
			return order * 2
		end
		if order * 5 > value then
			return order * 5
		end
		if order * 10 > value then
			return order * 10
		end
		order *= 10
	end
	return order
end

return WaveGraph
