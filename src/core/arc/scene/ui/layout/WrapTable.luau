--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/layout/WrapTable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: layout(float, float, float, float) is layoutIn.

-- A table that autowraps instead of using standard table layout.
local Align = require("../../../util/Align")
local Class = require("../../../../java/Class")
local Element = require("../../Element")
local Num = require("../../../../java/Num")
local Table = require("./Table")

local band = bit32.band
local f32 = Num.f32
local max = Num.max

local WrapTable: any = setmetatable({}, Table)
WrapTable.__index = WrapTable
WrapTable.__newindex = Element.__newindex

export type WrapTable = any

function WrapTable.construct(self: any, background: any, cons: ((any) -> ())?)
	-- Java sets a field's first value after the parent's constructor, so cons finds 0 there, and what it changes is lost.
	self.lastComputeWidth = 0
	Table.construct(self, background, cons)
	self.lastComputeWidth = -1
end

-- new(), new(background), new(cons) and new(background, cons).
function WrapTable.new(background: any, cons: ((any) -> ())?): WrapTable
	local self = setmetatable({}, WrapTable)
	WrapTable.construct(self, background, cons)
	return self
end

local function cellWidth(c: any): number
	return f32(f32(c.elementWidth + c.computedPadLeft) + c.computedPadRight)
end

local function cellHeight(c: any): number
	return f32(f32(c.elementHeight + c.computedPadTop) + c.computedPadBottom)
end

local function wrapHeight(self: WrapTable, maxRowWidth: number): number
	local cells = self.cells

	local currentX, currentY, rowHeight = 0, 0, 0
	for i = 0, cells.size - 1 do
		local c = cells:get(i)
		local width = cellWidth(c)

		if currentX > 0 and f32(currentX + width) > maxRowWidth then
			currentY = f32(currentY + rowHeight)
			currentX = 0
			rowHeight = 0
		end

		currentX = f32(currentX + width)
		rowHeight = max(rowHeight, cellHeight(c))
	end
	return f32(currentY + rowHeight)
end

function WrapTable.computeSize(self: WrapTable)
	self.sizeInvalid = false

	local cells = self.cells
	local maxCellWidth, totalWidth = 0, 0

	for i = 0, cells.size - 1 do
		local c = cells:get(i)

		c.computedPadLeft = c.padLeftField
		c.computedPadTop = c.padTopField
		c.computedPadRight = c.padRightField
		c.computedPadBottom = c.padBottomField

		local prefWidth, prefHeight = c:prefWidth(), c:prefHeight()
		local minWidth, minHeight = c:minWidth(), c:minHeight()
		local maxWidth, maxHeight = c:maxWidth(), c:maxHeight()
		if prefWidth < minWidth then
			prefWidth = minWidth
		end
		if prefHeight < minHeight then
			prefHeight = minHeight
		end
		if maxWidth > 0 and prefWidth > maxWidth then
			prefWidth = maxWidth
		end
		if maxHeight > 0 and prefHeight > maxHeight then
			prefHeight = maxHeight
		end

		c.elementWidth = prefWidth
		c.elementHeight = prefHeight

		local width = cellWidth(c)

		maxCellWidth = max(maxCellWidth, width)
		totalWidth = f32(totalWidth + width)
	end

	local hpadding = f32(self:getMarginLeft() + self:getMarginRight())
	local vpadding = f32(self:getMarginTop() + self:getMarginBottom())

	self.tableMinWidth = f32(maxCellWidth + hpadding)
	self.tablePrefWidth = f32(totalWidth + hpadding)

	local maxRowWidth = if self.lastComputeWidth >= 0 then max(maxCellWidth, self.lastComputeWidth) else maxCellWidth

	local contentHeight = wrapHeight(self, maxRowWidth)
	self.tableMinHeight = f32(contentHeight + vpadding)
	self.tablePrefHeight = self.tableMinHeight
end

function WrapTable.layoutIn(
	self: WrapTable,
	layoutX: number,
	layoutY: number,
	layoutWidth: number,
	layoutHeight: number
)
	local cells = self.cells
	local cellCount = cells.size

	if self.sizeInvalid then
		self:computeSize()
	end

	local padLeft = self:getMarginLeft()
	local hpadding = f32(padLeft + self:getMarginRight())
	local padTop = self:getMarginTop()
	local vpadding = f32(padTop + self:getMarginBottom())

	local maxRowWidth = max(0, f32(layoutWidth - hpadding))

	-- Recheck height against the real width, since computeSize may have guessed before width was set.
	if math.abs(f32(maxRowWidth - self.lastComputeWidth)) > f32(0.001) then
		self.lastComputeWidth = maxRowWidth
		local newMinHeight = f32(wrapHeight(self, maxRowWidth) + vpadding)
		if math.abs(f32(newMinHeight - self.tableMinHeight)) > f32(0.001) then
			self.tableMinHeight = newMinHeight
			self.tablePrefHeight = newMinHeight
			self:invalidateHierarchy()
		end
	end

	-- Upstream keeps these two between calls. Nothing reads them after one.
	local rowHeights: { number } = {}
	local cellRow: { number } = {}

	local currentX, rowHeight, contentWidth = 0, 0, 0
	for i = 0, cellCount - 1 do
		local c = cells:get(i)
		local width = cellWidth(c)

		if currentX > 0 and f32(currentX + width) > maxRowWidth then
			table.insert(rowHeights, rowHeight)
			contentWidth = max(contentWidth, currentX)
			currentX = 0
			rowHeight = 0
		end

		cellRow[i + 1] = #rowHeights + 1
		currentX = f32(currentX + width)
		rowHeight = max(rowHeight, cellHeight(c))
	end
	table.insert(rowHeights, rowHeight)
	contentWidth = max(contentWidth, currentX)

	local contentHeight = 0
	for _, height in rowHeights do
		contentHeight = f32(contentHeight + height)
	end

	local tableWidth = f32(contentWidth + hpadding)
	local tableHeight = f32(contentHeight + vpadding)

	local align = self.alignField
	local x = f32(layoutX + padLeft)
	if band(align, Align.right) ~= 0 then
		x = f32(x + f32(layoutWidth - tableWidth))
	elseif band(align, Align.left) == 0 then -- Center
		x = f32(x + f32(f32(layoutWidth - tableWidth) / 2))
	end

	local y = f32(layoutY + padTop)
	if band(align, Align.bottom) ~= 0 then
		y = f32(y + f32(layoutHeight - tableHeight))
	elseif band(align, Align.top) == 0 then -- Center
		y = f32(y + f32(f32(layoutHeight - tableHeight) / 2))
	end

	currentX = 0
	local currentY = y
	local row = 1
	for i = 0, cellCount - 1 do
		local c = cells:get(i)

		if cellRow[i + 1] ~= row then
			currentY = f32(currentY + rowHeights[row])
			currentX = 0
			row = cellRow[i + 1]
		end

		c.elementX = f32(f32(x + currentX) + c.computedPadLeft)
		c.elementY = f32(
			currentY
				+ f32(f32(f32(f32(rowHeights[row] - c.elementHeight) + c.computedPadTop) - c.computedPadBottom) / 2)
		)

		currentX = f32(currentX + cellWidth(c))
	end
end

Class.define(WrapTable, {
	name = "arc.scene.ui.layout.WrapTable",
	kind = "class",
	super = "arc.scene.ui.layout.Table",
	make = "0",
	opaque = true,
})

return table.freeze(WrapTable) :: any
