--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/editor/WaveGraph.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the method color is colorOf, as an Element has a field color.

-- The wave editor's graph: how many units of each type a list of group groups sends, wave by wave.
--
--   - values[i + 1][type.id + 1] is Java's values[i][type.id].
--   - After a unit is hidden or shown Java draws the lines in a hash table's order, which differs from run to run. Here
--     they stay sorted.
--   - countStr, a StringBuilder in Java, is a string.
local Align = require("../arc/util/Align")
local ButtonGroup = require("../arc/scene/ui/ButtonGroup") :: any
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core") :: any
local Draw = require("../arc/graphics/g2d/Draw")
local ElementGestureListener = require("../arc/scene/event/ElementGestureListener") :: any
local Fill = require("../arc/graphics/g2d/Fill") :: any
local Fonts = require("../ui/Fonts") :: any
local GlyphLayout = require("../arc/graphics/g2d/GlyphLayout")
local InputListener = require("../arc/scene/event/InputListener") :: any
local JavaEnum = require("../java/JavaEnum")
local Lines = require("../arc/graphics/g2d/Lines") :: any
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local ObjectSet = require("../arc/struct/ObjectSet")
local OrderedSet = require("../arc/struct/OrderedSet")
local Pal = require("../graphics/Pal")
local Pools = require("../arc/util/pooling/Pools")
local Rect = require("../arc/math/geom/Rect")
local Scaling = require("../arc/util/Scaling")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")
local Styles = require("../ui/Styles") :: any
local Table = require("../arc/scene/ui/layout/Table") :: any
local Tex = require("../gen/Tex") :: any
local Tmp = require("../arc/util/Tmp")
local Touchable = require("../arc/scene/event/Touchable")
local Vars = require("../Vars") :: any

local f32 = Num.f32

local WaveGraph: any = setmetatable({}, Table)
WaveGraph.__index = WaveGraph
WaveGraph.__newindex = Table.__newindex

export type Mode = JavaEnum.Value

local counts: Mode = JavaEnum.value("counts", 0)
local totals: Mode = JavaEnum.value("totals", 1)
local health: Mode = JavaEnum.value("health", 2)
WaveGraph.Mode = table.freeze({ counts = counts, totals = totals, health = health })
WaveGraph.modes = table.freeze({ counts, totals, health })

export type WaveGraph = any

local draw: (self: any, x: number, y: number, width: number, height: number) -> ()

function WaveGraph.new(): WaveGraph
	local self: any = setmetatable({}, WaveGraph)
	Table.construct(self)
	self.groups = Seq.new()

	-- Private.
	self.mode = counts
	self.values = {} :: { { number } }
	self.used = OrderedSet.new()
	self.max, self.maxTotal = 0, 0
	self.maxHealth = 0
	self.colors = nil
	self.hidden = ObjectSet.new()
	self.countStr = ""

	self.pan = 0
	self.zoom = 1
	self.from, self.to = 0, 20
	self.lastFrom, self.lastTo = -1, -1
	self.lastZoom = -1

	self.defaultSpace = Scl.scl(40)
	self.points = {} :: { number }

	self:background(Tex.pane)

	self:scrolled(function(scroll: number)
		self.zoom = f32(self.zoom - f32(f32(f32(scroll * 2) / 10) * self.zoom))
		self:clampZoom()
	end)

	self.touchableField = Touchable.enabled
	local entered = InputListener.new()
	function entered.enter(_: any, _event: any, _x: number, _y: number, _pointer: number, _fromActor: any)
		self:requestScroll()
	end
	self:addListener(entered)

	local gestures = ElementGestureListener.new()
	function gestures.pan(_: any, _event: any, _x: number, _y: number, deltaX: number, _deltaY: number)
		self.pan = f32(self.pan - f32(deltaX / self.zoom))
	end
	function gestures.zoom(_: any, _event: any, initialDistance: number, distance: number)
		if self.lastZoom < 0 then
			self.lastZoom = self.zoom
		end

		self.zoom = f32(f32(distance / initialDistance) * self.lastZoom)
		self:clampZoom()
	end
	function gestures.touchUp(_: any, _event: any, _x: number, _y: number, _pointer: number, _button: any)
		self.lastZoom = self.zoom
	end
	self:addListener(gestures)

	self:rect(function(x: number, y: number, width: number, height: number)
		draw(self, x, y, width, height)
	end)
		:pad(4)
		:padBottom(10)
		:grow()

	self:row()

	self:tableCons(function(t: any)
		self.colors = t
	end):growX()

	self:row()

	self:tableCons(function(t: any)
		t:left()
		local group = ButtonGroup.new()

		for _, m in WaveGraph.modes do
			t:button("@wavemode." .. m.name, Styles.fullTogglet, function()
				self.mode = m
			end)
				:group(group)
				:height(35)
				:update(function(b: any)
					b:setChecked(m == self.mode)
				end)
				:width(130)
		end
	end):growX()
	return self
end

-- What the constructor's rect draws.
function draw(self: any, x: number, y: number, width: number, height: number)
	Lines.stroke(Scl.scl(3))
	self.countStr = ""

	local mouse = self:stageToLocalCoordinates(Core.input:mouse())

	local lay = Pools.obtain(GlyphLayout, GlyphLayout.new)
	local font = Fonts.outline

	local mode = self.mode
	local maxY = if mode == counts
		then WaveGraph.nextStep(self.max)
		elseif mode == health then WaveGraph.nextStep(Num.toInt(self.maxHealth))
		else WaveGraph.nextStep(self.maxTotal)

	lay:setText(font, "1")

	local spacing = f32(self.zoom * self.defaultSpace)
	self.pan = Num.max(self.pan, f32(f32(f32(width / 2) / self.zoom) - self.defaultSpace))

	local fh = lay.height
	local offsetX, offsetY = 0, f32(f32(Scl.scl(22) + fh) + Scl.scl(5))
	local graphX = f32(f32(f32(x + offsetX) - f32(self.pan * self.zoom)) + f32(width / 2))
	local graphY, graphW, graphH = f32(y + offsetY), f32(width - offsetX), f32(height - offsetY)

	local left, right = f32(f32(x - graphX) / spacing), f32(f32(f32(x + width) - graphX) / spacing)

	self.from = Num.toInt(left) - 1
	self.to = Num.toInt(right) + 1

	if self.lastFrom ~= self.from or self.lastTo ~= self.to then
		self:rebuild()
	end

	self.lastFrom = self.from
	self.lastTo = self.to

	if not self:clipBegin(f32(x + offsetX), f32(y + offsetY), graphW, graphH) then
		return
	end

	local from: number, values: { { number } } = self.from, self.values
	local used = self.used:orderedItems()

	local selcol = if Rect.contains(x, y, width, height, mouse.x, mouse.y)
		then Mathf.round(f32(f32(f32(mouse.x - graphX) - f32(from * spacing)) / spacing))
		else -1
	if selcol + from <= -1 then
		selcol = -1
	end

	-- A point for each wave.
	local function linePoints(value: ({ number }) -> number)
		for i, row in values do
			local cx = f32(graphX + f32((i - 1 + from) * spacing))
			local cy = f32(graphY + f32(f32(value(row) * graphH) / maxY))
			self:linePoint(cx, cy)
		end
	end

	if mode == counts then
		for _, type_ in used do
			Draw.color(self:colorOf(type_))
			Draw.alpha(self.parentAlpha)

			self:beginLine()

			linePoints(function(row)
				return row[type_.id + 1]
			end)

			self:endLine()
		end
	elseif mode == totals then
		self:beginLine()

		Draw.color(Pal.accent)
		linePoints(function(row)
			local sum = 0
			for _, type_ in used do
				sum = Num.int32(sum + row[type_.id + 1])
			end
			return sum
		end)

		self:endLine()
	elseif mode == health then
		self:beginLine()

		Draw.color(Pal.health)
		linePoints(function(row)
			local sum = 0
			for _, type_ in used do
				sum = f32(sum + f32(type_.health * row[type_.id + 1]))
			end
			return sum
		end)

		self:endLine()
	end

	if selcol >= 0 and selcol < #values then
		local at = f32(f32(f32((selcol + from) * spacing) + graphX) - f32(spacing / 2))
		Draw.color(1, 0, 0, f32(0.2))
		Fill.crect(at, graphY, spacing, graphH)
		Draw.color()
		font:getData():setScale(1.5)
		for _, type_ in used do
			local amount = values[Mathf.clamp(selcol, 0, #values - 1) + 1][type_.id + 1]
			if amount > 0 then
				self.countStr ..= `{type_:emoji()} {amount}\n`
			end
		end
		local pad = Scl.scl(5)
		font:draw(self.countStr, f32(at + pad), f32(f32(graphY + graphH) - pad))
		font:getData():setScale(1)
	end

	self:clipEnd()

	--how many numbers can fit here
	local totalMarks = Mathf.clamp(maxY, 1, 10)

	local markSpace = math.max(1, Mathf.ceil(f32(maxY / totalMarks)))

	Draw.color(Color.lightGray)
	Draw.alpha(f32(0.1))

	for i = 0, maxY - 1, markSpace do
		local cy, cx = f32(graphY + f32(f32(i * graphH) / maxY)), x

		Lines.line(cx, cy, f32(cx + graphW), cy)

		lay:setText(font, tostring(i))

		font:draw(tostring(i), cx, f32(cy + f32(lay.height / 2)), Align.left)
	end
	Draw.alpha(1)

	local len = Scl.scl(4)
	font:setColor(Color.lightGray)

	for i = 0, #values - 1 do
		local cy, cx = f32(y + fh), f32(graphX + f32(spacing * (i + from)))

		if cx >= f32(x + offsetX) and cx <= f32(f32(x + offsetX) + graphW) then
			Lines.line(cx, cy, cx, f32(cy + len))
		end
		if i == selcol then
			font:draw(tostring(i + from + 1), cx, f32(cy - Scl.scl(2)), Align.center)
		end
	end
	font:setColor(Color.white)

	Pools.free(lay)

	Draw.reset()
end

function WaveGraph.clampZoom(self: WaveGraph)
	self.zoom = Mathf.clamp(self.zoom, f32(0.5 / Scl.scl(1)), f32(40 / Scl.scl(1)))
end

function WaveGraph.linePoint(self: WaveGraph, x: number, y: number)
	local points = self.points
	table.insert(points, x)
	table.insert(points, y)
end

function WaveGraph.beginLine(self: WaveGraph)
	table.clear(self.points)
end

function WaveGraph.endLine(self: WaveGraph)
	local items: { number } = self.points
	for i = 1, #items - 2, 2 do
		Lines.line(items[i], items[i + 1], items[i + 2], items[i + 3], false)
		Fill.circle(items[i], items[i + 1], f32(Lines.getStroke() / 2))
	end
	Fill.circle(items[#items - 1], items[#items], Lines.getStroke())
	table.clear(items)
end

function WaveGraph.rebuild(self: WaveGraph)
	local from: number, to: number = self.from, self.to
	local unitCount = Vars.content:units().size
	local values: { { number } } = table.create(to - from + 1)
	self.values = values
	local used, hidden = self.used, self.hidden
	used:clear()
	self.max, self.maxTotal = 1, 1
	self.maxHealth = 1

	for i = from, to do
		local row = table.create(unitCount, 0)
		values[i - from + 1] = row
		local healthsum = 0
		local sum = 0

		for _, spawn_ in self.groups do
			local spawned = spawn_:getSpawned(i)
			local id = spawn_.type.id + 1
			row[id] = Num.int32(row[id] + spawned)
			if spawned > 0 then
				used:add(spawn_.type)
			end
			self.max = math.max(self.max, row[id])
			healthsum = f32(healthsum + f32(spawned * spawn_.type.health))
			sum = Num.int32(sum + spawned)
		end
		self.maxTotal = math.max(self.maxTotal, sum)
		self.maxHealth = Num.max(self.maxHealth, healthsum)
	end

	used:orderedItems():sort()

	local usedCopy = OrderedSet.new(used)

	-- The units that aren't hidden.
	local function show()
		used:clear()
		used:addAllOrderedSet(usedCopy)
		for _, o in hidden do
			used:remove(o)
		end
	end

	local colors = self.colors
	colors:clear()
	colors:left()
	colors
		:button("@waves.units.hide", Styles.flatt, function()
			if hidden.size == usedCopy.size then
				hidden:clear()
			else
				hidden:addAll(usedCopy)
			end

			show()
		end)
		:update(function(b: any)
			b:setText(if hidden.size == usedCopy.size then "@waves.units.show" else "@waves.units.hide")
		end)
		:height(32)
		:width(130)
	colors
		:paneCons(function(t: any)
			t:left()
			for _, type_ in used do
				t:buttonCons(
					function(b: any)
						local tcolor = self:colorOf(type_):cpy()
						b:image()
							:size(32)
							:update(function(i: any)
								i:setColor(if b:isChecked() then Tmp.c1:set(tcolor):mul(0.5) else tcolor)
							end)
							:get()
							:act(1)
						b:image(type_.uiIcon)
							:size(32)
							:scaling(Scaling.fit)
							:padRight(20)
							:update(function(i: any)
								i:setColor(if b:isChecked() then Color.gray else Color.white)
							end)
							:get()
							:act(1)
						b:margin(0)
					end,
					Styles.fullTogglet,
					function()
						if not hidden:add(type_) then
							hidden:remove(type_)
						end

						show()
					end
				):update(function(b: any)
					b:setChecked(hidden:contains(type_))
				end)
			end
		end)
		:scrollY(false)

	colors:act(f32(0.000001))

	for _, type_ in hidden do
		used:remove(type_)
	end
end

-- A unit's color, in Tmp.c1, whose alpha stays.
function WaveGraph.colorOf(_self: WaveGraph, type_: any): Color.Color
	return Tmp.c1:fromHsv(f32(f32(type_.id / Vars.content:units().size) * 360), f32(0.7), 1)
end

-- value: a float, so an int over 2^24 is rounded.
function WaveGraph.nextStep(value: number): number
	value = f32(value)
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

Class.define(WaveGraph, {
	name = "mindustry.editor.WaveGraph",
	kind = "class",
	super = "arc.scene.ui.layout.Table",
	make = "0",
	opaque = true,
})

return WaveGraph
