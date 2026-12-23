--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.scene.ui.layout against Java's results in data/upstream/vectors/scene-layout.json
-- (tools/extract/VectorsArcLayout.java, whose header says how a step is written): scripts of random calls on tables, their
-- cells, stacks, collapsers and what is in them, each with what it returned, what was told and drawn, and every field of an
-- element or a cell it changed. The rest is what the port adds.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local scenes = require("../../../scenes")
local Align = require("../../../../src/core/arc/util/Align")
local BaseDrawable = require("../../../../src/core/arc/scene/style/BaseDrawable")
local ButtonGroup = require("../../../../src/core/arc/scene/ui/ButtonGroup")
local Cell = require("../../../../src/core/arc/scene/ui/layout/Cell")
local Collapser = require("../../../../src/core/arc/scene/ui/layout/Collapser")
local Color = require("../../../../src/core/arc/graphics/Color")
local Core = require("../../../../src/core/arc/Core")
local Draw = require("../../../../src/core/arc/graphics/g2d/Draw")
local Element = require("../../../../src/core/arc/scene/Element")
local Group = require("../../../../src/core/arc/scene/Group")
local Mat = require("../../../../src/core/arc/math/Mat")
local Num = require("../../../../src/core/java/Num")
local Scene = require("../../../../src/core/arc/scene/Scene")
local Scl = require("../../../../src/core/arc/scene/ui/layout/Scl")
local ScissorStack = require("../../../../src/core/arc/graphics/g2d/ScissorStack")
local Stack = require("../../../../src/core/arc/scene/ui/layout/Stack")
local Table = require("../../../../src/core/arc/scene/ui/layout/Table")
local Touchable = require("../../../../src/core/arc/scene/event/Touchable")
local WidgetGroup = require("../../../../src/core/arc/scene/ui/layout/WidgetGroup")
local WrapTable = require("../../../../src/core/arc/scene/ui/layout/WrapTable")

local f32 = Num.f32
local bits, float, tell = scenes.bits, scenes.float, scenes.tell

local ALIGNS = {
	Align.center,
	Align.left,
	Align.right,
	Align.top,
	Align.bottom,
	Align.topLeft,
	Align.topRight,
	Align.bottomLeft,
	Align.bottomRight,
}

local elements: { any } = {}
local cells: { any } = {}
local ids: { [any]: number } = {}
local amounts = { 0, 0, 0, 0 }
local flags = { true, true, true, true }

local function made(element: any): any
	table.insert(elements, element)
	ids[element] = #elements - 1
	return element
end

local function id(element: any): number
	return if element == nil then -1 else ids[element] or -1
end

local function cellId(cell: any): number
	if cell == nil then
		return -1
	end
	if ids[cell] == nil then
		table.insert(cells, cell)
		ids[cell] = #cells - 1
	end
	return ids[cell]
end

local Leaf: any = setmetatable({}, Element)
Leaf.__index = Leaf
Leaf.__newindex = Element.__newindex

local function leaf(o: any, k: number): any
	local a = o.a
	local by = f32(1 + f32(k * f32(0.37)))
	local self: any = setmetatable({}, Leaf)
	self.sizes = {
		f32(a[1] * by),
		f32(a[2] * by),
		f32(a[3] * by),
		f32(a[4] * by),
		if o.n4 % 3 == 0 then a[5] else 0,
		if o.n4 % 4 == 0 then a[6] else 0,
	}
	self.disabled = false
	Element.construct(self)
	return made(self)
end

for i, get in { "getPrefWidth", "getPrefHeight", "getMinWidth", "getMinHeight", "getMaxWidth", "getMaxHeight" } do
	Leaf[get] = function(self: any): number
		return self.sizes[i]
	end
end
function Leaf.layout(self: any)
	tell("layout", id(self))
end
function Leaf.draw(self: any)
	Element.draw(self)
	-- It refuses an empty stack.
	local clipped, clip = pcall(ScissorStack.peek)
	local trans = Draw.trans().val
	local at = bits(self.x, self.y, self.parentAlpha, trans[Mat.M02 + 1], trans[Mat.M12 + 1])
	if clipped then
		at ..= " in " .. bits(clip.x, clip.y, clip.width, clip.height)
	end
	tell("draw", id(self), at)
end
function Leaf.isDisabled(self: any): boolean
	return self.disabled
end
function Leaf.setDisabled(self: any, disabled: boolean)
	self.disabled = disabled
	tell("disabled", id(self), disabled)
end

local Back: any = setmetatable({}, BaseDrawable)
Back.__index = Back
function Back.draw(_self: any, x: number, y: number, width: number, height: number)
	tell("back", bits(x, y, width, height, Draw.getColor().a))
end

function Back.new(): any
	local self: any = setmetatable({}, Back)
	BaseDrawable.construct(self)
	return self
end

local function back(o: any): any
	if o.n3 == 0 then
		return nil
	end
	local a = o.a
	local self: any = Back.new()
	self:setLeftWidth(f32(a[3] / 4))
	self:setRightWidth(f32(a[4] / 4))
	self:setTopHeight(f32(a[5] / 9))
	self:setBottomHeight(f32(a[6] / 9))
	self:setMinWidth(a[1])
	self:setMinHeight(a[2])
	return self
end

-- A script's step: what it's called on (e or c), its floats a and ints k, m, n3 and n4.
type Step = { e: any, c: any, a: { number }, k: number, m: number, n3: number, n4: number }

local ops: { [string]: (o: Step) -> any } = {}

local function filled(o: Step): (any) -> ()
	return function(inner: any)
		made(inner)
		inner:add(leaf(o, 0))
	end
end
local function amount(m: number): () -> number
	return function(): number
		return amounts[m % 4 + 1]
	end
end
local function flag(m: number): () -> boolean
	return function(): boolean
		return flags[m % 4 + 1]
	end
end

function ops.addLeaf(o)
	return cellId(o.e:add(leaf(o, 0)))
end
function ops.addNone(o)
	return cellId(o.e:add())
end
function ops.addOld(o)
	return cellId(o.e:add(elements[o.m + 1]))
end
function ops.addElements(o)
	o.e:addElements({ leaf(o, 0), leaf(o, 1) })
	return ""
end
ops["table"] = function(o)
	local t, kind = o.e, o.k % 5
	if kind == 2 then
		return cellId(t:tableCons(filled(o)))
	elseif kind == 3 then
		return cellId(t:table(back(o), function(inner: any)
			made(inner)
			inner:add(leaf(o, 0)):grow()
		end))
	elseif kind == 4 then
		return cellId(t:table(back(o), ALIGNS[o.m + 1], function(inner: any)
			made(inner)
			inner:add(leaf(o, 0))
			inner:row()
			inner:add(leaf(o, 1))
		end))
	end
	local c = if kind == 0 then t:table() else t:table(back(o))
	made(c:get())
	return cellId(c)
end
function ops.wrapTable(o)
	return cellId(o.e:wrapTable(function(inner: any)
		made(inner)
		for i = 0, 1 + o.m % 5 do
			inner:add(leaf(o, i)):pad(f32(o.a[5] / 20))
		end
	end))
end
function ops.stack(o)
	local kind = o.k % 4
	if kind == 0 then
		return cellId(o.e:stack({ made(Stack.new()) }))
	end
	local inside = if kind == 1 then nil elseif kind == 2 then { leaf(o, 0) } else { leaf(o, 0), leaf(o, 1) }
	local c = o.e:stack(inside)
	made(c:get())
	return cellId(c)
end
function ops.widgets(o)
	return cellId(o.e:add(made(WidgetGroup.new({ leaf(o, 0), leaf(o, 1) }))))
end
function ops.spacer(o)
	local kind = o.k % 3
	local c = if kind == 0
		then o.e:spacer(amount(o.m), amount(o.m + 1))
		elseif kind == 1 then o.e:spacerX(amount(o.m))
		else o.e:spacerY(amount(o.m))
	made(c:get())
	return cellId(c)
end
function ops.collapser(o)
	local cons = filled(o)
	local inner: any = nil
	if o.k % 2 == 0 then
		inner = made(Table.new(nil, function(t: any)
			t:add(leaf(o, 0))
		end))
	end
	local kind, shown = o.k % 4, flag(o.m)
	local c = if kind == 0
		then o.e:collapser(inner, shown)
		elseif kind == 1 then o.e:collapserCons(cons, shown)
		elseif kind == 2 then o.e:collapser(inner, true, shown)
		else o.e:collapserCons(cons, o.k < 6, shown)
	made(c:get())
	return cellId(c)
end
function ops.ownCollapser(o)
	return cellId(
		o.e:add(
			made(if o.k % 2 == 0 then Collapser.new(filled(o), o.m < 4) else Collapser.new(made(Table.new()), o.m < 4))
		)
	)
end
function ops.rect(o)
	local c = o.e:rect(function(x: number, y: number, width: number, height: number)
		tell("rect", bits(x, y, width, height))
	end)
	made(c:get())
	return cellId(c)
end
function ops.fill(o)
	local kind = o.k % 4
	if kind == 0 then
		made(o.e:fill())
	elseif kind == 1 then
		o.e:fill(filled(o))
	elseif kind == 2 then
		o.e:fill(back(o), function(inner: any)
			made(inner)
			inner:add(leaf(o, 0)):growX()
		end)
	else
		made(o.e:fillDrawRect(function(x: number, y: number, width: number, height: number)
			tell("fill", bits(x, y, width, height))
		end))
	end
	return ""
end
function ops.sceneTable(o)
	local kind = o.k % 3
	if kind == 0 then
		made(Core.scene:table())
	elseif kind == 1 then
		Core.scene:table(filled(o))
	else
		Core.scene:table(back(o), function(inner: any)
			made(inner)
			inner:add(leaf(o, 0)):grow()
		end)
	end
	return ""
end
function ops.row(o)
	return o.e:row() == o.e
end
function ops.margin(o)
	local a = o.a
	if o.k % 2 == 0 then
		o.e:margin(f32(a[1] / 9))
	else
		o.e:margin(f32(a[1] / 9), f32(a[2] / 9), f32(a[3] / 9), f32(a[4] / 9))
	end
	return ""
end
function ops.marginSide(o)
	local set = ({ "marginTop", "marginLeft", "marginBottom", "marginRight" })[o.k % 4 + 1]
	o.e[set](o.e, f32(o.a[1] / 9))
	return ""
end
function ops.align(o)
	local kind = o.k % 6
	if kind == 0 then
		o.e:align(ALIGNS[o.m + 1])
	else
		local set = ({ "center", "top", "left", "bottom", "right" })[kind]
		o.e[set](o.e)
	end
	return o.e:getAlign()
end
function ops.background(o)
	o.e:background(back(o))
	return o.e:getBackground() == nil
end
function ops.setClip(o)
	o.e:setClip(o.k < 5)
	return o.e:getClip()
end
function ops.setRound(o)
	o.e:setRound(o.k < 5)
	return ""
end
function ops.removeChild(o)
	return o.e:removeChild(elements[o.m + 1])
end
function ops.remove(o)
	return o.e:remove()
end
function ops.getRow(o)
	local rows = {}
	for i = 0, 11 do
		rows[i + 1] = o.e:getRow(f32(f32(o.a[1] / 3) + i * 17))
	end
	return table.concat(rows, " ")
end
function ops.resize(o)
	o.e.sizes = leaf(o, 0).sizes
	o.e:invalidateHierarchy()
	return ""
end
function ops.counts(o)
	return `{o.e:getRows()} {o.e:getColumns()}`
end
function ops.getCell(o)
	return cellId(o.e:getCell(elements[o.m + 1]))
end
function ops.rowHeight(o)
	return bits(o.e:getRowHeight(o.m))
end
function ops.columnWidth(o)
	return bits(o.e:getColumnWidth(o.m))
end
function ops.defaults(o)
	return cellId(o.e:defaults())
end
function ops.sizes(o)
	local e = o.e
	return bits(
		e:getPrefWidth(),
		e:getPrefHeight(),
		e:getMinWidth(),
		e:getMinHeight(),
		e:getMaxWidth(),
		e:getMaxHeight()
	)
end
function ops.reset(o)
	if o.k < 6 then
		o.e:align(ALIGNS[o.m + 1]):margin(o.a[5])
	end
	o.e:reset()
	return ""
end
function ops.swapBack(o)
	o.e:validate()
	local old = o.e:getBackground()
	if old == nil then
		return ""
	end
	local new = Back.new()
	local left, right, top, bottom = old:getLeftWidth(), old:getRightWidth(), old:getTopHeight(), old:getBottomHeight()
	if o.k < 5 then
		left, right = right, left
	else
		top, bottom = bottom, top
	end
	new:setLeftWidth(left)
	new:setRightWidth(right)
	new:setTopHeight(top)
	new:setBottomHeight(bottom)
	new:setMinWidth(old:getMinWidth())
	new:setMinHeight(old:getMinHeight())
	o.e:setBackground(new)
	return ""
end
function ops.alpha(o)
	o.e.color.a = f32(o.a[1] / 100)
	return ""
end
function ops.grid(o)
	local t, a, k, m = o.e, o.a, o.k, o.m
	for i = 0, 8 do
		local c = t:add(leaf(o, i % 4)):expand((i * k + m) % 4, (i + k * m) % 4)
		if i % 2 == 0 then
			c:pad(f32(a[5] / 20)):fill(f32(a[1] / 90), f32(a[2] / 90))
		end
		cellId(c)
		if i % 3 == 2 then
			t:row()
		end
	end
	return ""
end
for _, name in { "clearChildren", "pack", "validate", "invalidate", "invalidateHierarchy" } do
	ops[name] = function(o)
		o.e[name](o.e)
		return ""
	end
end
function ops.setBounds(o)
	o.e:setBounds(o.a[1], o.a[2], f32(o.a[3] * 5), f32(o.a[4] * 5))
	return ""
end
function ops.setSize(o)
	o.e:setSize(f32(o.a[1] * 4), f32(o.a[2] * 4))
	return ""
end
function ops.setLayoutEnabled(o)
	o.e:setLayoutEnabled(o.k < 6)
	return ""
end
function ops.setFillParent(o)
	o.e:setFillParent(o.k < 5)
	return ""
end
function ops.hit(o)
	local e, x, y = o.e, o.a[1], o.a[2]
	local points = {
		{ x, y },
		{ 0, y },
		{ x, 0 },
		{ f32(-x / 9), y },
		{ x, f32(-y / 9) },
		{ e:getWidth(), y },
		{ x, e:getHeight() },
	}
	local hits = {}
	for i, point in points do
		hits[i] = tostring(id(e:hit(point[1], point[2], o.k < 5)))
	end
	return table.concat(hits, " ")
end
function ops.sceneHit(o)
	return id(Core.scene:hit(f32(o.a[1] * 6), f32(o.a[2] * 5), o.k < 5))
end
function ops.touchable(o)
	o.e.touchableField = if o.k < 5 then Touchable.disabled else Touchable.enabled
	return ""
end
function ops.act(o)
	Core.scene:act(f32(o.a[5] / 200))
	return ""
end
function ops.draw()
	Core.scene:draw()
	return ""
end
function ops.amount(o)
	amounts[o.m % 4 + 1] = o.a[1]
	return ""
end
function ops.flag(o)
	flags[o.m % 4 + 1] = not flags[o.m % 4 + 1]
	return ""
end
ops["global"] = function(o)
	Cell.defaults():pad(f32(o.a[5] / 30))
	return ""
end
function ops.addChild(o)
	o.e:addChild(leaf(o, 0))
	return ""
end
function ops.stackAdd(o)
	o.e:add(leaf(o, 0))
	return ""
end
function ops.toggle(o)
	if o.k % 3 == 0 then
		o.e:toggle()
	else
		o.e:toggle(o.k % 3 == 1)
	end
	return ""
end
function ops.setCollapsed(o)
	if o.k % 3 == 0 then
		o.e:setCollapsed(o.m < 5)
	else
		o.e:setCollapsed(o.m < 5, o.k % 3 == 1)
	end
	return ""
end
function ops.collapsedFunc(o)
	if o.k % 3 == 0 then
		o.e:setCollapsedBoolp(flag(o.m))
	else
		o.e:setCollapsedBoolp(o.k % 3 == 1, flag(o.m))
	end
	return ""
end
function ops.duration(o)
	return `{o.e:setDuration(f32(o.a[5] / 50)) == o.e} {o.e:isCollapsed()}`
end
function ops.enforce(o)
	o.e:setEnforceMinSize(o.k < 5)
	return ""
end
function ops.setTable(o)
	o.e:setTable(made(Table.new(function(inner: any)
		inner:add(leaf(o, 0))
	end)))
	return ""
end

-- The calls on a cell that return it: each returns what the call did.
local onCell: { [string]: (c: any, o: Step, p: number, q: number) -> any } = {}

function onCell.size1(c, o)
	return c:size(o.a[1])
end
function onCell.size2(c, o)
	return c:size(o.a[1], o.a[2])
end
function onCell.width(c, o)
	return c:width(o.a[1])
end
function onCell.height(c, o)
	return c:height(o.a[1])
end
function onCell.minSize1(c, o)
	return c:minSize(o.a[3])
end
function onCell.minSize2(c, o)
	return c:minSize(o.a[3], o.a[4])
end
function onCell.maxSize1(c, o)
	return c:maxSize(o.a[5])
end
function onCell.maxSize2(c, o)
	return c:maxSize(o.a[5], o.a[6])
end
function onCell.minWidth(c, o)
	return c:minWidth(o.a[3])
end
function onCell.minHeight(c, o)
	return c:minHeight(o.a[3])
end
function onCell.maxWidth(c, o)
	return c:maxWidth(o.a[5])
end
function onCell.maxHeight(c, o)
	return c:maxHeight(o.a[5])
end
function onCell.pad1(c, _o, p)
	return c:pad(p)
end
function onCell.pad4(c, o, p, q)
	return c:pad(p, q, f32(o.a[1] / 9), f32(o.a[2] / 9))
end
function onCell.padTop(c, _o, p)
	return c:padTop(p)
end
function onCell.padLeft(c, _o, p)
	return c:padLeft(p)
end
function onCell.padBottom(c, _o, p)
	return c:padBottom(p)
end
function onCell.padRight(c, _o, p)
	return c:padRight(p)
end
function onCell.fill2(c, o)
	return c:fill(f32(o.a[1] / 90), f32(o.a[2] / 90))
end
function onCell.fillBool1(c, o)
	return c:fillBool(o.k < 5)
end
function onCell.fillBool2(c, o)
	return c:fillBool(o.k < 5, o.m < 5)
end
function onCell.align(c, o)
	return c:align(ALIGNS[o.m + 1])
end
function onCell.expand2(c, o)
	return c:expand(o.k % 4, o.m % 4)
end
function onCell.expandBool(c, o)
	return c:expandBool(o.k < 5, o.m < 5)
end
function onCell.uniform2(c, o)
	return c:uniform(o.k < 5, o.m < 5)
end
function onCell.colspan(c, o)
	return c:colspan(1 + o.k % 3)
end
function onCell.set(c, o)
	return c:set(cells[o.m + 1])
end
function onCell.setElement(c, o)
	return c:setElement(leaf(o, 0))
end
function onCell.name(c, o)
	return c:name("n" .. o.m)
end
function onCell.color(c)
	return c:color(Color.new(0.5, 0.25, 1, 0.5))
end
for _, name in
	{
		"fill",
		"fillX",
		"fillY",
		"center",
		"top",
		"left",
		"bottom",
		"right",
		"grow",
		"growX",
		"growY",
		"expand",
		"expandX",
		"expandY",
		"uniform",
		"uniformX",
		"uniformY",
		"clearElement",
	}
do
	onCell[name] = function(c)
		return c[name](c)
	end
end
function onCell.cellBounds(c, o)
	c:setBounds(o.a[1], o.a[2], o.a[3], o.a[4])
	return c
end
function onCell.marginCell(c, o, p)
	local set = ({ "margin", "marginTop", "marginBottom", "marginLeft", "marginRight" })[o.k % 5 + 1]
	return c[set](c, p)
end
function onCell.disabled(c, o)
	if o.k % 2 == 0 then
		return c:disabled(o.m < 5)
	end
	return c:disabledBoolf(function(e: any): boolean
		tell("asked", id(e))
		return o.m < 5
	end)
end
function onCell.cellTouchable(c, o)
	if o.k % 2 == 0 then
		return c:touchable(if o.m < 5 then Touchable.disabled else Touchable.enabled)
	end
	return c:touchableProv(function(): any
		return if flags[o.m % 4 + 1] then Touchable.childrenOnly else Touchable.enabled
	end)
end
function onCell.visible(c, o)
	return if o.k % 2 == 0 then c:visible(o.m < 6) else c:visibleBoolp(flag(o.m))
end
function onCell.cellRow(c)
	c:row()
	return c
end
onCell["with"] = function(c, o)
	if o.k % 3 == 0 then
		return c:with(function(e: any)
			tell("with", id(e))
		end)
	elseif o.k % 3 == 1 then
		return c:self(function(other: any)
			tell("self", other == c)
		end)
	end
	return c:update(function(e: any)
		tell("update", id(e))
	end)
end

local function cellOp(op: string, o: Step): any
	local c = o.c
	if op == "cellGet" then
		return `{id(c:get())} {c:hasElement()} {c:isEndRow()} {id(c:getTable())}`
	elseif op == "cellSizes" then
		return bits(c:prefWidth(), c:prefHeight(), c:minWidth(), c:minHeight(), c:maxWidth(), c:maxHeight())
	end
	local same = onCell[op](c, o, f32(o.a[5] / 9), f32(o.a[6] / 9))
	return if op == "name" then `{same == c} {c:toString()}` else same == c
end

-- What is compared: the vectors' name of a field, then the port's.
local ELEMENT = { { "x", "x" }, { "y", "y" }, { "width", "width" }, { "height", "height" } }
local TABLE = {
	{ "columns", "columns" },
	{ "rows", "rows" },
	{ "implicitEndRow", "implicitEndRow" },
	{ "sizeInvalid", "sizeInvalid" },
	{ "tableMinWidth", "tableMinWidth" },
	{ "tableMinHeight", "tableMinHeight" },
	{ "tablePrefWidth", "tablePrefWidth" },
	{ "tablePrefHeight", "tablePrefHeight" },
	{ "align", "alignField" },
	{ "marginTop", "marginTopField" },
	{ "marginLeft", "marginLeftField" },
	{ "marginBot", "marginBot" },
	{ "marginRight", "marginRightField" },
}
local COLLAPSER =
	{ { "collapsed", "collapsed" }, { "actionRunning", "actionRunning" }, { "currentHeight", "currentHeight" } }
local CELL = {
	{ "minWidth", "minWidthField" },
	{ "minHeight", "minHeightField" },
	{ "maxWidth", "maxWidthField" },
	{ "maxHeight", "maxHeightField" },
	{ "padTop", "padTopField" },
	{ "padLeft", "padLeftField" },
	{ "padBottom", "padBottomField" },
	{ "padRight", "padRightField" },
	{ "fillX", "fillXField" },
	{ "fillY", "fillYField" },
	{ "align", "alignField" },
	{ "expandX", "expandXField" },
	{ "expandY", "expandYField" },
	{ "colspan", "colspanField" },
	{ "uniformX", "uniformXField" },
	{ "uniformY", "uniformYField" },
	{ "element", "element" },
	{ "elementX", "elementX" },
	{ "elementY", "elementY" },
	{ "elementWidth", "elementWidth" },
	{ "elementHeight", "elementHeight" },
	{ "endRow", "endRow" },
	{ "column", "column" },
	{ "row", "rowField" },
	{ "cellAboveIndex", "cellAboveIndex" },
	{ "table", "table" },
}
local INTS = {
	columns = true,
	rows = true,
	align = true,
	expandX = true,
	expandY = true,
	colspan = true,
	column = true,
	row = true,
	cellAboveIndex = true,
}

-- What each object's fields were, by the vectors' names.
local states: { [any]: { [string]: any } } = {}

local NONE = {}

local function put(out: { string }, state: any, name: string, v: any)
	if v == nil or (type(v) == "table" and v.ordinal == nil and ids[v] == nil) then
		v = NONE
	end
	local old = state[name]
	if old == v and (v ~= 0 or 1 / v == 1 / old) then
		return
	end
	state[name] = v
	local text: string
	if v == NONE then
		text = "-1"
	elseif type(v) == "number" and not INTS[name] then
		text = bits(v)
	elseif type(v) == "table" then
		text = if v.ordinal ~= nil then v.name else tostring(id(v))
	else
		text = tostring(v)
	end
	table.insert(out, name)
	table.insert(out, text)
end

local function fields(out: { string }, state: any, on: any, list: { { string } })
	for _, pair in list do
		put(out, state, pair[1], on[pair[2]])
	end
end

local function changed(): { string }
	local lines = {}
	for i, e in elements do
		local out = { `e{i - 1}` }
		local state = states[e] or {}
		states[e] = state
		fields(out, state, e, ELEMENT)
		put(out, state, "layout", e:needsLayout())
		put(out, state, "parent", e.parent)
		put(out, state, "touchable", e.touchableField)
		put(out, state, "visible", e.visibleField)
		if e.cellDefaults ~= nil then
			fields(out, state, e, TABLE)
		end
		if e.collapseAction ~= nil then
			fields(out, state, e, COLLAPSER)
		end
		if #out > 1 then
			table.insert(lines, table.concat(out, " "))
		end
	end
	for i, c in cells do
		local out = { `c{i - 1}` }
		local state = states[c] or {}
		states[c] = state
		fields(out, state, c, CELL)
		if #out > 1 then
			table.insert(lines, table.concat(out, " "))
		end
	end
	return lines
end

local function replay(script: any, number: number)
	scenes.hosted(function()
		Table.cellPool:clear()
		elements, cells, ids, states = {}, {}, {}, {}
		for i = 1, 4 do
			amounts[i] = 10
			flags[i] = true
		end
		Scl.setProduct(float(script[1]))
		local scene = Scene.new()
		Core.scene = scene
		local root = made(if script[2] then WrapTable.new() else Table.new())
		scene:add(root)
		root:setBounds(10, 20, 500, 400)
		root:setRound(script[3])
		assert.equal(table.concat(changed(), "\n"), table.concat(script[4], "\n"), `script {number}`)
		for k = 5, #script do
			local step = script[k]
			local op, isElement, at, n, want = step[1], step[2], step[3], step[5], step[6]
			local a = {}
			for i, v in step[4] do
				a[i] = float(v)
			end
			local o: Step = {
				e = if isElement then elements[at + 1] else nil,
				c = nil,
				a = a,
				k = n[1],
				m = n[2],
				n3 = n[3],
				n4 = n[4],
			}
			if not isElement then
				local owner = elements[n[5] + 1]
				o.c = if n[6] == -1 then owner:defaults() else owner:getCells():get(n[6])
				assert.equal(cellId(o.c), at, `script {number}, step {k - 4}, which cell`)
			end
			local where = `script {number}, step {k - 4}, {op} on {if isElement then "e" else "c"}{at}`
			scenes.log = {}
			local function run(): any
				return if isElement then ops[op](o) else cellOp(op, o)
			end
			if want == "out of bounds" then
				assert.errors(run, nil, where)
				return
			end
			local got: any
			if string.find(want, "Exception", 1, true) then
				assert.errors(run, want)
				got = want
			else
				got = run()
			end
			assert.equal(tostring(got), want, where)
			assert.equal(table.concat(scenes.log, ";"), step[7], where)
			assert.equal(table.concat(changed(), "\n"), table.concat(step[8], "\n"), where)
		end
	end)
end

return {
	["scripts of calls on tables and cells do what Java's do, to the bit"] = function()
		local scripts = json.decode(fs.readFile("data/upstream/vectors/scene-layout.json"))
		assert.equal(#scripts, 70)
		for i, script in scripts do
			local ok, e = pcall(replay, script, i - 1)
			Cell.defaults():pad(0)
			Scl.setProduct(1)
			if not ok then
				error(e, 0)
			end
		end
	end,

	["what a table or a cell can't do says so"] = function()
		scenes.hosted(function()
			local t = Table.new()
			local c = t:add(Element.new())
			for _, make in
				{
					"label",
					"labelWrap",
					"labelWrapString",
					"check",
					"field",
					"fieldFilter",
					"area",
					"buttonRow",
					"buttonCenter",
				}
			do
				assert.errors(function()
					t[make](t, "text")
				end, `Table: not yet ported ({make}, which needs `)
			end
			assert.errors(function()
				t:button("text", function() end)
			end, "Table: not yet ported (button(text), which needs TextButton)")
			assert.errors(function()
				t:add("text")
			end, "Table: not yet ported (add(text), which needs Label)")
			for _, call in { "valid", "maxTextLength", "wrap", "ellipsis", "labelAlign", "wrapLabel", "fontScale" } do
				assert.errors(function()
					c[call](c, 1)
				end, `Cell: not yet ported ({call}, which needs `)
			end
			assert.errors(function()
				ButtonGroup.new():setChecked("text")
			end, "ButtonGroup: not yet ported (setChecked, which needs TextButton)")
			assert.errors(function()
				t:table(function() end)
			end, "table(cons) is tableCons(cons)")
			assert.errors(function()
				c.minWidth = 4
			end, "minWidth is a method. Its field is minWidthField.")
			t:validate()
			assert.equal(t:getRowHeight(0), 0)
			assert.errors(function()
				t:getRowHeight(1)
			end, "ArrayIndexOutOfBoundsException: 1")
			t:clearChildren()
			assert.equal(string.match(c:toString(), "^arc%.scene%.ui%.layout%.Cell@%x+$") ~= nil, true)
		end)
	end,

	["Group.fill and Scene.table fill their parent"] = function()
		scenes.hosted(function()
			local scene = Scene.new()
			local background = Back.new()
			local inner: any
			local outer = scene:table(background, function(t: any)
				inner = t
			end)
			assert.equal(outer, inner)
			assert.equal(outer:getBackground(), background)
			assert.equal(outer.fillParent, true)
			local group = Group.new()
			group:setSize(120, 80)
			group:fill(function(t: any)
				inner = t
			end)
			assert.equal(inner.parent, group)
			inner:validate()
			assert.equal(inner.width, 120)
			assert.equal(inner.height, 80)
		end)
	end,
}
