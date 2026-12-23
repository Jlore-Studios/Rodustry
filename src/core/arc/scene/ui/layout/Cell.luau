--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/layout/Cell.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads that take a function are renamed.

-- A cell for a Table.
-- @author Nathan Sweet
--
-- The translation:
-- - A field with a method's name has the suffix Field: minWidthField, padTopField, fillXField, alignField, colspanField,
--   rowField.
-- - minWidth() and minWidth(value) are one method, as are the other overloads that differ in how many arguments they take.
-- - fill(boolean) and fill(boolean, boolean) are fillBool, and expand(boolean, boolean) is expandBool. The overloads that
--   take a function are disabledBoolf, touchableProv, visibleBoolp, checkedBoolf and tooltipCons.
local Align = require("../../../util/Align")
local Class = require("../../../../java/Class")
local Disableable = require("../../utils/Disableable")
local Element = require("../../Element")
local Num = require("../../../../java/Num")
local Obj = require("../../../../java/Obj")
local Pool = require("../../../util/pooling/Pool")
local Scl = require("./Scl")

local band, bnot, bor = bit32.band, bit32.bnot, bit32.bor
local f32 = Num.f32
local scl = Scl.scl

local unset = -math.huge

local Cell: any = {}
Cell.__index = Cell
Cell.__newindex = Element.__newindex
Cell[Pool.Poolable] = true

export type Cell = any

Cell.unset = unset

local dset = false
local defaults: any = nil

-- A widget's module, and whether an element is one. It's required where it's used, since it needs this one to be there
-- first.
local function widget(name: string): any
	return (require :: any)(`../{name}`)
end
local function isA(element: any, name: string): boolean
	return element ~= nil and Obj.instanceOf(element, widget(name))
end

-- element instanceof Table.
local function isTable(element: any): boolean
	-- Required here, since Table's module needs this one's to be there first.
	return element ~= nil and Obj.instanceOf(element, (require :: any)("./Table"))
end

function Cell.new(): Cell
	local self: any = setmetatable({}, Cell)
	self.elementX = 0
	self.elementY = 0
	self.elementWidth = 0
	self.elementHeight = 0
	self.column = 0
	self.rowField = 0
	self.computedPadTop = 0
	self.computedPadLeft = 0
	self.computedPadBottom = 0
	self.computedPadRight = 0
	self:clear()
	self:reset()
	return self
end

-- Returns the defaults to use for all cells. This can be used to avoid needing to set the same defaults for every table (eg,
-- for spacing).
function Cell.defaults(): Cell
	if not dset then
		dset = true
		-- Its own reset() finds no defaults yet, and leaves it as clear() did.
		defaults = Cell.new()
	end
	return defaults
end

function Cell.setLayout(self: Cell, layout: any)
	self.table = layout
end

-- Sets the element in this cell and adds the element to the cell's table. If nil, removes any current element.
function Cell.setElement(self: Cell, newElement: any): Cell
	if self.element ~= newElement then
		if self.element ~= nil then
			self.element:remove()
		end
		self.element = newElement
		if newElement ~= nil then
			self.table:addChild(newElement)
		end
	end
	return self
end

-- Removes the current element for the cell, if any.
function Cell.clearElement(self: Cell): Cell
	self:setElement(nil)
	return self
end

function Cell.with(self: Cell, c: (any) -> ()): Cell
	c(self.element)
	return self
end

function Cell.self(self: Cell, c: (Cell) -> ()): Cell
	c(self)
	return self
end

-- getElement shortcut
function Cell.get(self: Cell): any
	return self.element
end

-- Returns true if the cell's element is not nil.
function Cell.hasElement(self: Cell): boolean
	return self.element ~= nil
end

function Cell.prefWidth(self: Cell): number
	local element = self.element
	return if element == nil then 0 else element:getPrefWidth()
end

function Cell.prefHeight(self: Cell): number
	local element = self.element
	return if element == nil then 0 else element:getPrefHeight()
end

-- maxWidth(): the element's, unless it's set. maxWidth(value) sets it.
function Cell.maxWidth(self: Cell, value: number?): any
	if value ~= nil then
		self.maxWidthField = scl(value)
		return self
	end
	if self.maxWidthField == unset then
		local element = self.element
		return if element == nil then 0 else element:getMaxWidth()
	end
	return self.maxWidthField
end

-- maxHeight(): the element's, unless it's set. maxHeight(value) sets it.
function Cell.maxHeight(self: Cell, value: number?): any
	if value ~= nil then
		self.maxHeightField = scl(value)
		return self
	end
	if self.maxHeightField == unset then
		local element = self.element
		return if element == nil then 0 else element:getMaxHeight()
	end
	return self.maxHeightField
end

-- minWidth(): the element's, unless it's set. minWidth(value) sets it.
function Cell.minWidth(self: Cell, value: number?): any
	if value ~= nil then
		self.minWidthField = scl(value)
		return self
	end
	if self.minWidthField == unset then
		local element = self.element
		return if element == nil then 0 else element:getMinWidth()
	end
	return self.minWidthField
end

-- minHeight(): the element's, unless it's set. minHeight(value) sets it.
function Cell.minHeight(self: Cell, value: number?): any
	if value ~= nil then
		self.minHeightField = scl(value)
		return self
	end
	if self.minHeightField == unset then
		local element = self.element
		return if element == nil then 0 else element:getMinHeight()
	end
	return self.minHeightField
end

function Cell.name(self: Cell, name: string?): Cell
	self:get().name = name
	return self
end

function Cell.update(self: Cell, updater: (any) -> ()): Cell
	local t = self:get()
	t:update(function()
		updater(t)
	end)
	return self
end

function Cell.disabled(self: Cell, disabled: boolean): Cell
	if Disableable.instanceOf(self:get()) then
		self:get():setDisabled(disabled)
	end
	return self
end

function Cell.disabledBoolf(self: Cell, vis: (any) -> boolean): Cell
	local element = self.element
	if isA(element, "Button") then
		element:setDisabledBoolp(function(): boolean
			return vis(element)
		end)
	elseif Disableable.instanceOf(element) then
		element:update(function()
			self.element:setDisabled(vis(element))
		end)
	end
	return self
end

function Cell.touchable(self: Cell, touchable: any): Cell
	self:get().touchableField = touchable
	return self
end

function Cell.touchableProv(self: Cell, touchable: () -> any): Cell
	self:get():touchable(touchable)
	return self
end

function Cell.visible(self: Cell, visible: boolean): Cell
	self:get().visibleField = visible
	return self
end

function Cell.visibleBoolp(self: Cell, prov: () -> boolean): Cell
	self:get():visible(prov)
	return self
end

function Cell.color(self: Cell, color: any): Cell
	self:get():setColor(color)
	return self
end

-- tooltip(text), and tooltip(text, mobile).
function Cell.tooltip(self: Cell, text: string, mobile: boolean?): Cell
	self.element:addListener(widget("Tooltip").Tooltips.getInstance():create(text, mobile == true))
	return self
end

-- tooltipCons(builder), and tooltipCons(mobile, builder).
function Cell.tooltipCons(self: Cell, a: any, builder: ((any) -> ())?): Cell
	local tooltip = widget("Tooltip").new(builder or a)
	if builder ~= nil then
		tooltip.allowMobile = a
	end
	self.element:addListener(tooltip)
	return self
end

function Cell.scrollX(self: Cell, allowScrollX: boolean): Cell
	if isA(self.element, "ScrollPane") then
		self.element:setScrollingDisabledX(not allowScrollX)
	end
	return self
end

function Cell.scrollY(self: Cell, allowScrollY: boolean): Cell
	if isA(self.element, "ScrollPane") then
		self.element:setScrollingDisabledY(not allowScrollY)
	end
	return self
end

function Cell.scaling(self: Cell, scaling: any): Cell
	if isA(self.element, "Image") then
		self.element:setScaling(scaling)
	end
	return self
end

-- For text fields.
function Cell.valid(self: Cell, val: any): Cell
	if isA(self.element, "TextField") then
		self.element:setValidator(val)
	end
	return self
end

-- For text fields.
function Cell.maxTextLength(self: Cell, length: number): Cell
	if isA(self.element, "TextField") then
		self.element:setMaxLength(length)
	end
	return self
end

-- An element that is a Label, or a TextButton's, or nil.
local function labelOf(element: any): any
	if isA(element, "Label") then
		return element
	end
	return if isA(element, "TextButton") then element:getLabel() else nil
end

-- wrapFit: if true, labels will have a prefWidth of 0, and need to have an explicit wrap size set. if false, the default,
-- they will occupy all horizontal space unless an explicit size is set.
function Cell.wrap(self: Cell, wrapFit: boolean?): Cell
	local label = labelOf(self:get())
	if label ~= nil then
		label:setWrap(true, wrapFit)
	end
	return self
end

function Cell.ellipsis(self: Cell, ellipsis: boolean): Cell
	local label = labelOf(self:get())
	if label ~= nil then
		label:setEllipsisBool(ellipsis)
	end
	return self
end

function Cell.labelAlign(self: Cell, label: number, line: number?): Cell
	if isA(self:get(), "Label") then
		self:get():setAlignment(label, line)
	end
	return self
end

function Cell.group(self: Cell, group: any): Cell
	if isA(self:get(), "Button") then
		group:add(self:get())
	end
	return self
end

function Cell.wrapLabel(self: Cell, toggle: boolean): Cell
	if isA(self:get(), "TextButton") then
		self:get():getLabel():setWrap(toggle)
	end
	return self
end

function Cell.checked(self: Cell, toggle: boolean): Cell
	if isA(self:get(), "Button") then
		self:get():setChecked(toggle)
	end
	return self
end

function Cell.checkedBoolf(self: Cell, toggle: (any) -> boolean): Cell
	local t = self:get()
	if isA(t, "Button") then
		t:update(function()
			t:setChecked(toggle(t))
		end)
	end
	return self
end

function Cell.fontScale(self: Cell, scale: number): Cell
	if isA(self.element, "Label") then
		self.element:setFontScale(scale)
	end
	return self
end

-- Sets the button or label style.
function Cell.style(self: Cell, style: any): Cell
	if style == nil then
		return self
	end
	-- Copy styles to prevent extra mutation.
	local element = self.element
	if isA(element, "Label") then
		element:setStyle(widget("Label").LabelStyle.new(style))
	elseif isA(element, "Button") then
		element:setStyle(widget("Button").ButtonStyle.new(style))
	elseif isA(element, "ScrollPane") then
		element:setStyle(widget("ScrollPane").ScrollPaneStyle.new(style))
	end
	return self
end

function Cell.margin(self: Cell, margin: number): Cell
	if isTable(self.element) then
		self.element:margin(margin)
	end
	return self
end

function Cell.marginTop(self: Cell, margin: number): Cell
	if isTable(self.element) then
		self.element:marginTop(margin)
	end
	return self
end

function Cell.marginBottom(self: Cell, margin: number): Cell
	if isTable(self.element) then
		self.element:marginBottom(margin)
	end
	return self
end

function Cell.marginLeft(self: Cell, margin: number): Cell
	if isTable(self.element) then
		self.element:marginLeft(margin)
	end
	return self
end

function Cell.marginRight(self: Cell, margin: number): Cell
	if isTable(self.element) then
		self.element:marginRight(margin)
	end
	return self
end

-- Sets the minWidth, prefWidth, maxWidth, minHeight, prefHeight, and maxHeight to the specified values. The height is the
-- width if it's left out.
function Cell.size(self: Cell, width: number, height: number?): Cell
	self.minWidthField = scl(width)
	self.maxWidthField = self.minWidthField
	self.minHeightField = scl(height or width)
	self.maxHeightField = self.minHeightField
	return self
end

-- Sets the minWidth, prefWidth, and maxWidth to the specified value.
function Cell.width(self: Cell, width: number): Cell
	self.minWidthField = scl(width)
	self.maxWidthField = self.minWidthField
	return self
end

-- Sets the minHeight, prefHeight, and maxHeight to the specified value.
function Cell.height(self: Cell, height: number): Cell
	self.minHeightField = scl(height)
	self.maxHeightField = self.minHeightField
	return self
end

-- Sets the minWidth and minHeight to the specified values. The height is the width if it's left out.
function Cell.minSize(self: Cell, width: number, height: number?): Cell
	self.minWidthField = scl(width)
	self.minHeightField = scl(height or width)
	return self
end

-- Sets the maxWidth and maxHeight to the specified values. The height is the width if it's left out.
function Cell.maxSize(self: Cell, width: number, height: number?): Cell
	self.maxWidthField = scl(width)
	self.maxHeightField = scl(height or width)
	return self
end

-- pad(pad): the same on each side. pad(top, left, bottom, right).
function Cell.pad(self: Cell, top: number, left: number?, bottom: number?, right: number?): Cell
	self.padTopField = scl(top)
	self.padLeftField = scl(left or top)
	self.padBottomField = scl(bottom or top)
	self.padRightField = scl(right or top)
	return self
end

function Cell.padTop(self: Cell, padTop: number): Cell
	self.padTopField = scl(padTop)
	return self
end

function Cell.padLeft(self: Cell, padLeft: number): Cell
	self.padLeftField = scl(padLeft)
	return self
end

function Cell.padBottom(self: Cell, padBottom: number): Cell
	self.padBottomField = scl(padBottom)
	return self
end

function Cell.padRight(self: Cell, padRight: number): Cell
	self.padRightField = scl(padRight)
	return self
end

-- Sets fillX and fillY, to 1 if left out.
function Cell.fill(self: Cell, x: number?, y: number?): Cell
	self.fillXField = f32(x or 1)
	self.fillYField = f32(y or 1)
	return self
end

-- Sets fillX to 1.
function Cell.fillX(self: Cell): Cell
	self.fillXField = 1
	return self
end

-- Sets fillY to 1.
function Cell.fillY(self: Cell): Cell
	self.fillYField = 1
	return self
end

-- Sets fillX and fillY to 1 if true, 0 if false. y is x if it's left out.
function Cell.fillBool(self: Cell, x: boolean, y: boolean?): Cell
	self.fillXField = if x then 1 else 0
	self.fillYField = if y == nil then self.fillXField elseif y then 1 else 0
	return self
end

-- Sets the alignment of the element within the cell. Set to Align.center, Align.top, Align.bottom, Align.left,
-- Align.right, or any combination of those.
function Cell.align(self: Cell, align: number): Cell
	self.alignField = align
	return self
end

-- Sets the alignment of the element within the cell to Align.center. This clears any other alignment.
function Cell.center(self: Cell): Cell
	self.alignField = Align.center
	return self
end

-- Adds Align.top and clears Align.bottom for the alignment of the element within the cell.
function Cell.top(self: Cell): Cell
	self.alignField = band(bor(self.alignField, Align.top), bnot(Align.bottom))
	return self
end

-- Adds Align.left and clears Align.right for the alignment of the element within the cell.
function Cell.left(self: Cell): Cell
	self.alignField = band(bor(self.alignField, Align.left), bnot(Align.right))
	return self
end

-- Adds Align.bottom and clears Align.top for the alignment of the element within the cell.
function Cell.bottom(self: Cell): Cell
	self.alignField = band(bor(self.alignField, Align.bottom), bnot(Align.top))
	return self
end

-- Adds Align.right and clears Align.left for the alignment of the element within the cell.
function Cell.right(self: Cell): Cell
	self.alignField = band(bor(self.alignField, Align.right), bnot(Align.left))
	return self
end

-- Sets expandX, expandY, fillX, and fillY to 1.
function Cell.grow(self: Cell): Cell
	self.expandXField = 1
	self.expandYField = 1
	self.fillXField = 1
	self.fillYField = 1
	return self
end

-- Sets expandX and fillX to 1.
function Cell.growX(self: Cell): Cell
	self.expandXField = 1
	self.fillXField = 1
	return self
end

-- Sets expandY and fillY to 1.
function Cell.growY(self: Cell): Cell
	self.expandYField = 1
	self.fillYField = 1
	return self
end

-- Sets expandX and expandY, whole numbers, to 1 if left out.
function Cell.expand(self: Cell, x: number?, y: number?): Cell
	self.expandXField = x or 1
	self.expandYField = y or 1
	return self
end

-- Sets expandX to 1.
function Cell.expandX(self: Cell): Cell
	self.expandXField = 1
	return self
end

-- Sets expandY to 1.
function Cell.expandY(self: Cell): Cell
	self.expandYField = 1
	return self
end

-- Sets expandX and expandY to 1 if true, 0 if false.
function Cell.expandBool(self: Cell, x: boolean, y: boolean): Cell
	self.expandXField = if x then 1 else 0
	self.expandYField = if y then 1 else 0
	return self
end

function Cell.colspan(self: Cell, colspan: number): Cell
	self.colspanField = colspan
	return self
end

-- Sets uniformX and uniformY, to true if left out.
function Cell.uniform(self: Cell, x: boolean?, y: boolean?): Cell
	self.uniformXField = x == nil or x
	self.uniformYField = y == nil or y
	return self
end

-- Sets uniformX to true.
function Cell.uniformX(self: Cell): Cell
	self.uniformXField = true
	return self
end

-- Sets uniformY to true.
function Cell.uniformY(self: Cell): Cell
	self.uniformYField = true
	return self
end

function Cell.setBounds(self: Cell, x: number, y: number, width: number, height: number)
	self.elementX = x
	self.elementY = y
	self.elementWidth = width
	self.elementHeight = height
end

function Cell.isEndRow(self: Cell): boolean
	return self.endRow
end

function Cell.row(self: Cell)
	self.table:row()
end

function Cell.getTable(self: Cell): any
	return self.table
end

-- Sets all constraint fields to nil.
function Cell.clear(cell: Cell)
	cell.minWidthField = unset
	cell.minHeightField = unset
	cell.maxWidthField = unset
	cell.maxHeightField = unset
	cell.padTopField = 0
	cell.padLeftField = 0
	cell.padBottomField = 0
	cell.padRightField = 0
	cell.fillXField = 0
	cell.fillYField = 0
	cell.alignField = 0
	cell.expandXField = 0
	cell.expandYField = 0
	cell.colspanField = 1
	cell.uniformXField = false
	cell.uniformYField = false
end

-- Reset state so the cell can be reused, setting all constraints to their defaults() values.
function Cell.reset(self: Cell)
	self.element = nil
	self.table = nil
	self.endRow = false
	self.cellAboveIndex = -1

	local from = Cell.defaults()
	if from ~= nil then
		self:set(from)
	end
end

function Cell.set(self: Cell, cell: Cell): Cell
	self.minWidthField = cell.minWidthField
	self.minHeightField = cell.minHeightField
	self.maxWidthField = cell.maxWidthField
	self.maxHeightField = cell.maxHeightField
	self.padTopField = cell.padTopField
	self.padLeftField = cell.padLeftField
	self.padBottomField = cell.padBottomField
	self.padRightField = cell.padRightField
	self.fillXField = cell.fillXField
	self.fillYField = cell.fillYField
	self.alignField = cell.alignField
	self.expandXField = cell.expandXField
	self.expandYField = cell.expandYField
	self.colspanField = cell.colspanField
	self.uniformXField = cell.uniformXField
	self.uniformYField = cell.uniformYField
	return self
end

function Cell.toString(self: Cell): string
	if self.element ~= nil then
		return self.element:toString()
	end
	return string.format("arc.scene.ui.layout.Cell@%x", Obj.identityHashCode(self) % 4294967296)
end

Class.define(Cell, {
	name = "arc.scene.ui.layout.Cell",
	kind = "class",
	interfaces = { "arc.util.pooling.Pool$Poolable" },
	make = "0",
	opaque = true,
})

return table.freeze(Cell) :: any
