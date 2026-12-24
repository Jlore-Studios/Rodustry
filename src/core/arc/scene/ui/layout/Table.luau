--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/layout/Table.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads that take a function are renamed.

-- A group that sizes and positions children using table constraints. By default, touchable is Touchable.childrenOnly.
--
-- The preferred and minimum sizes are that of the children when laid out in columns and rows.
-- @author Nathan Sweet
--
-- The translation:
-- - A field with a method's name has the suffix Field: alignField, backgroundField, marginTopField. Its margin at the bottom
--   is marginBot, as upstream's.
-- - The constructors are one, as are the overloads that differ in how many arguments they take. table(Cons) is tableCons,
--   collapser(Cons, ...) collapserCons, pane(Cons) paneCons, button(Cons, ...) buttonCons, image(Prov) imageProv,
--   labelWrap(String) labelWrapString and field(String, TextFieldFilter, Cons) fieldFilter. add(Element...) is addElements,
--   which takes an array.
-- - layout(float, float, float, float) is layoutIn.
-- - A DrawRect is a function.
local Align = require("../../../util/Align")
local Cell = require("./Cell")
local Collapser = require("./Collapser")
local Color = require("../../../graphics/Color")
local Core = require("../../../Core")
local Draw = require("../../../graphics/g2d/Draw")
local Element = require("../../Element")
local Num = require("../../../../java/Num")
local Obj = require("../../../../java/Obj")
local Pools = require("../../../util/pooling/Pools")
local Scl = require("./Scl")
local Seq = require("../../../struct/Seq")
local Spacer = require("./Spacer")
local Stack = require("./Stack")
local Touchable = require("../../event/Touchable")
local WidgetGroup = require("./WidgetGroup")

local band, bnot, bor = bit32.band, bit32.bnot, bit32.bor
local f32 = Num.f32
local max, min = Num.max, Num.min
local floor = math.floor
local unset = Cell.unset
local LEFT, RIGHT, TOP, BOTTOM = Align.left, Align.right, Align.top, Align.bottom

local Table: any = setmetatable({}, WidgetGroup)
Table.__index = Table
Table.__newindex = Element.__newindex

export type Table = any

local weightedWidth: { number }, weightedHeight: { number } = {}, {}
local cellPool = Pools.get(Cell, Cell.new)
Table.cellPool = cellPool

-- (float)Math.round(float).
local function round(x: number): number
	return f32(Num.toInt(floor(x + 0.5)))
end

-- background: may be nil. cons fills the table.
function Table.construct(self: any, background: any, cons: ((any) -> ())?)
	WidgetGroup.construct(self)
	local class = getmetatable(self)
	setmetatable(self, nil)
	self.cells = Seq.new(true, 4)
	self.marginTopField = unset
	self.marginLeftField = unset
	self.marginBot = unset
	self.marginRightField = unset
	self.alignField = Align.center
	self.backgroundField = nil
	self.round = true
	self.columns = 0
	self.rows = 0
	self.implicitEndRow = false
	self.rowDefaults = nil
	self.sizeInvalid = true
	self.columnMinWidth = nil
	self.rowMinHeight = nil
	self.columnPrefWidth = nil
	self.rowPrefHeight = nil
	self.tableMinWidth = 0
	self.tableMinHeight = 0
	self.tablePrefWidth = 0
	self.tablePrefHeight = 0
	self.columnWidth = nil
	self.rowHeight = nil
	self.expandWidth = nil
	self.expandHeight = nil
	self.clip = false
	setmetatable(self, class)

	self.cellDefaults = self:obtainCell()

	self:setTransform(false)
	self.touchableField = Touchable.childrenOnly

	if type(background) == "function" then
		cons = background
	elseif background ~= nil then
		self:background(background)
	end
	if cons ~= nil then
		cons(self)
	end
end

-- new(), new(background), new(cons) and new(background, cons).
function Table.new(background: any, cons: ((any) -> ())?): Table
	local self = setmetatable({}, Table)
	Table.construct(self, background, cons)
	return self
end

function Table.obtainCell(self: Table): any
	local cell = cellPool:obtain()
	cell:setLayout(self)
	return cell
end

-- fill(): adds and fills a new table within this one. With arguments, Group's.
function Table.fill(self: Table, a: any, cons: ((any) -> ())?): any
	if a ~= nil or cons ~= nil then
		return WidgetGroup.fill(self, a, cons)
	end
	local filling = Table.new()
	filling:setFillParent(true)
	self:add(filling)
	return filling
end

function Table.draw(self: Table)
	self:validate()
	if self:isTransform() then
		self:applyTransform(self:computeTransform())
		self:drawBackground(0, 0)
		if self.clip then
			Draw.flush()
			local padLeft, padBottom = self:getMarginLeft(), self:getMarginBottom()
			if
				self:clipBegin(
					padLeft,
					padBottom,
					f32(f32(self:getWidth() - padLeft) - self:getMarginRight()),
					f32(f32(self:getHeight() - padBottom) - self:getMarginTop())
				)
			then
				self:drawChildren()
				Draw.flush()
				self:clipEnd()
			end
		else
			self:drawChildren()
		end
		self:resetTransform()
	else
		self:drawBackground(self.x, self.y)
		WidgetGroup.draw(self)
	end
end

-- Called to draw the background, before clipping is applied (if enabled). Default implementation draws the background
-- drawable.
function Table.drawBackground(self: Table, x: number, y: number)
	local background = self.backgroundField
	if background == nil then
		return
	end
	local color = self.color
	Draw.color(color.r, color.g, color.b, f32(color.a * self.parentAlpha))
	background:draw(x, y, self.width, self.height)
end

-- setBackground, that returns the table.
function Table.background(self: Table, background: any): Table
	self:setBackground(background)
	return self
end

function Table.getBackground(self: Table): any
	return self.backgroundField
end

-- background: may be nil to clear the background.
function Table.setBackground(self: Table, background: any)
	if self.backgroundField == background then
		return
	end
	local padTopOld, padLeftOld = self:getMarginTop(), self:getMarginLeft()
	local padBottomOld, padRightOld = self:getMarginBottom(), self:getMarginRight()
	self.backgroundField = background -- The default margin values use the background's padding.
	local padTopNew, padLeftNew = self:getMarginTop(), self:getMarginLeft()
	local padBottomNew, padRightNew = self:getMarginBottom(), self:getMarginRight()
	if
		f32(padTopOld + padBottomOld) ~= f32(padTopNew + padBottomNew)
		or f32(padLeftOld + padRightOld) ~= f32(padLeftNew + padRightNew)
	then
		self:invalidateHierarchy()
	elseif
		padTopOld ~= padTopNew
		or padLeftOld ~= padLeftNew
		or padBottomOld ~= padBottomNew
		or padRightOld ~= padRightNew
	then
		self:invalidate()
	end
end

function Table.hit(self: Table, x: number, y: number, touchable: boolean): any
	if self.clip then
		if touchable and self.touchableField == Touchable.disabled then
			return nil
		end
		if x < 0 or x >= self:getWidth() or y < 0 or y >= self:getHeight() then
			return nil
		end
	end
	return WidgetGroup.hit(self, x, y, touchable)
end

function Table.getClip(self: Table): boolean
	return self.clip
end

-- Causes the contents to be clipped if they exceed the table element's bounds. Enabling clipping will set
-- setTransform(boolean) to true.
function Table.setClip(self: Table, enabled: boolean)
	self.clip = enabled
	self:setTransform(enabled)
	self:invalidate()
end

function Table.invalidate(self: Table)
	self.sizeInvalid = true
	WidgetGroup.invalidate(self)
end

-- Which of the cells before it is above a cell: the last one that covers its column.
local function above(cells: any, column: number): number?
	for i = cells.size - 1, 0, -1 do
		local other = cells:get(i)
		if column >= other.column and column < other.column + other.colspanField then
			return i
		end
	end
	return nil
end

-- A widget's module. It's required where it's used, since it needs this one to be there first.
local function widget(name: string): any
	return (require :: any)(`../{name}`)
end

-- The label of add(text, ...).
local function newLabel(text: string, a: any, scl: number?): any
	local Label = widget("Label")
	local label
	if a ~= nil and Obj.instanceOf(a, Label.LabelStyle) then
		label = Label.new(text, a)
	elseif type(a) == "table" and scl == nil then
		return Label.new(text, Label.LabelStyle.new(Core.scene:getStyle(Label.LabelStyle).font, a))
	else
		label = Label.new(text)
		if type(a) == "table" then
			label:setColor(a)
		end
	end
	local scale = if type(a) == "number" then a else scl
	if scale ~= nil then
		label:setFontScale(scale)
	end
	return label
end

-- add(element): adds a new cell to the table with the specified element. add(): a cell without an element. add(text),
-- add(text, scl), add(text, labelStyle), add(text, labelStyle, scl), add(text, color) and add(text, color, scl): a cell
-- with a label.
function Table.add(self: Table, element: any, a: any, scl: number?): any
	if type(element) == "string" then
		element = newLabel(element, a, scl)
	end
	local cell = self:obtainCell()
	cell.element = element

	local cells = self.cells
	-- The row was ended for layout, not by the user, so revert it.
	if self.implicitEndRow then
		self.implicitEndRow = false
		self.rows -= 1
		cells:peek().endRow = false
	end

	if cells.size > 0 then
		-- Set cell column and row.
		local lastCell = cells:peek()
		if not lastCell.endRow then
			cell.column = lastCell.column + lastCell.colspanField
			cell.rowField = lastCell.rowField
		else
			cell.column = 0
			cell.rowField = lastCell.rowField + 1
		end
		-- Set the index of the cell above.
		if cell.rowField > 0 then
			cell.cellAboveIndex = above(cells, cell.column) or cell.cellAboveIndex
		end
	else
		cell.column = 0
		cell.rowField = 0
	end
	cells:add(cell)

	cell:set(self.cellDefaults)

	if element ~= nil then
		self:addChild(element)
	end

	return cell
end

-- Java's add(Element...).
function Table.addElements(self: Table, elements: { any })
	for _, element in elements do
		self:add(element)
	end
end

-- collapser(table, shown), and collapser(table, animate, shown).
function Table.collapser(self: Table, content: any, a: any, b: (() -> boolean)?): any
	local animate: boolean, shown: () -> boolean = a, b :: any
	if b == nil then
		animate, shown = false, a
	end
	local col = Collapser.new(content, not shown())
	col:setCollapsedBoolp(animate, function(): boolean
		return not shown()
	end)
	return self:add(col)
end

-- collapserCons(cons, shown), and collapserCons(cons, animate, shown).
Table.collapserCons = Table.collapser

-- table(), table(background), table(background, cons), and table(background, align, cons).
function Table.table(self: Table, background: any, a: any, cons: ((any) -> ())?): any
	if type(background) == "function" then
		error("Table: table(cons) is tableCons(cons)", 2)
	end
	local inner = Table.new(background)
	if a ~= nil then
		inner:align(if cons == nil then Align.center else a)
		local fill = cons or a
		fill(inner)
	end
	return self:add(inner)
end

function Table.tableCons(self: Table, cons: (any) -> ()): any
	local inner = Table.new()
	cons(inner)
	return self:add(inner)
end

function Table.wrapTable(self: Table, cons: (any) -> ()): any
	-- Required here, since WrapTable's module needs this one's to be there first.
	local inner = (require :: any)("./WrapTable").new()
	cons(inner)
	return self:add(inner)
end

-- Adds a new cell to the table with the specified elements in a Stack. elements: may be nil to add a stack without any
-- elements.
function Table.stack(self: Table, elements: { any }?): any
	return self:add(Stack.new(elements))
end

local function zero(): number
	return 0
end

function Table.spacer(self: Table, width: () -> number, height: () -> number): any
	return self:add(Spacer.new(width, height))
end

function Table.spacerX(self: Table, width: () -> number): any
	return self:add(Spacer.new(width, zero))
end

function Table.spacerY(self: Table, height: () -> number): any
	return self:add(Spacer.new(zero, height))
end

function Table.rect(self: Table, draw: (number, number, number, number) -> ()): any
	local element = Element.new()
	function element.draw(e: any)
		draw(e.x, e.y, e:getWidth(), e:getHeight())
	end
	return self:add(element)
end

-- text: gives the label's text at every update.
function Table.label(self: Table, text: () -> any): any
	return self:add(widget("Label").new(text))
end

-- text: gives the label's text at every update.
function Table.labelWrap(self: Table, text: () -> any): any
	local label = widget("Label").new(text)
	label:setWrap(true)
	return self:add(label)
end

function Table.labelWrapString(self: Table, text: string): any
	local label = widget("Label").new(text)
	label:setWrap(true)
	return self:add(label)
end

-- pane(element), and pane(style, element).
function Table.pane(self: Table, a: any, element: any): any
	local ScrollPane = widget("ScrollPane")
	if Obj.instanceOf(a, ScrollPane.ScrollPaneStyle) then
		return self:add(ScrollPane.new(element, a))
	end
	return self:add(ScrollPane.new(a, Core.scene:getStyle(ScrollPane.ScrollPaneStyle)))
end

-- paneCons(consumer), and paneCons(style, consumer).
function Table.paneCons(self: Table, a: any, consumer: ((any) -> ())?): any
	local ScrollPane = widget("ScrollPane")
	local style = if consumer == nil then Core.scene:getStyle(ScrollPane.ScrollPaneStyle) else a
	local inner = Table.new()
	local fill = consumer or a
	fill(inner)
	return self:add(ScrollPane.new(inner, style))
end

-- image(), image(drawable), image(region) and image(drawable, color).
function Table.image(self: Table, ...: any): any
	local name, color = ...
	local Image = widget("Image")
	if select("#", ...) == 0 then
		return self:add(Image.new())
	end
	local image = Image.new(name)
	if color ~= nil then
		image:setColor(color)
	end
	return self:add(image)
end

function Table.imageProv(self: Table, reg: () -> any): any
	return self:add(widget("Image").new(reg())):update(function(i: any)
		i:getDrawable():setRegion(reg())
		i:layout()
	end)
end

function Table.imageDraw(self: Table, reg: () -> any): any
	return self:add(widget("Image").new(reg())):update(function(i: any)
		i:setDrawable(reg())
		i:layout()
	end)
end

-- Elem, which is required where it's used, as a widget's module is.
local function elem(): any
	return (require :: any)("../../utils/Elem")
end

-- check(text, listener), check(text, checked, listener) and check(text, imagesize, checked, listener).
function Table.check(self: Table, text: string, a: any, b: any, c: any): any
	local size, checked, listener = nil, nil, a
	if type(a) == "number" then
		size, checked, listener = a, b, c
	elseif type(a) == "boolean" then
		checked, listener = a, b
	end
	local button = elem().newCheck(text, listener)
	if size ~= nil then
		button:getImageCell():size(size)
	end
	if checked ~= nil then
		button:setChecked(checked)
	end
	return self:add(button)
end

-- The button of button(text, ...) and buttonCenter(text, ...) with an image before its text.
local function newImageTextButton(text: string, image: any, a: any, b: any, c: any): (any, number)
	local TextButton = widget("TextButton")
	local style, size, clicked = nil, nil, a
	if type(a) == "table" then
		style, clicked = a, b
		if type(b) == "number" then
			size, clicked = b, c
		end
	elseif type(a) == "number" then
		size, clicked = a, b
	end
	size = size or image:imageSize()
	local button = TextButton.new(text, style or Core.scene:getStyle(TextButton.TextButtonStyle))
	button:add(widget("Image").new(image)):size(size)
	button:getCells():reverse()
	button:clicked(clicked)
	return button, size
end

-- button(icon, listener), button(icon, size, listener), button(icon, style, size, listener) and button(icon, style,
-- listener), where icon is a Drawable.
--
-- With a text: button(text, listener) and button(text, style, listener), and with an image, a Drawable, before the text,
-- button(text, image, clicked), button(text, image, imagesize, clicked), button(text, image, style, clicked) and
-- button(text, image, style, imagesize, clicked).
function Table.button(self: Table, icon: any, a: any, b: any, c: any, d: any): any
	if type(icon) == "string" then
		if type(a) == "table" and not Obj.instanceOf(a, widget("TextButton").TextButtonStyle) then
			local button = newImageTextButton(icon, a, b, c, d)
			return self:add(button)
		end
		return self:add(elem().newButton(icon, a, b))
	end
	local ImageButton = widget("ImageButton")
	local button
	if type(a) == "table" then
		button = ImageButton.new(icon, a)
		local sized = type(b) == "number"
		button:clicked(if sized then c else b)
		button:resizeImage(if sized then b else icon:imageSize())
	else
		button = ImageButton.new(icon)
		local sized = type(a) == "number"
		local listener = if sized then b else a
		if listener ~= nil then
			button:changed(listener)
		end
		if sized then
			button:resizeImage(a)
		end
	end
	return self:add(button)
end

-- buttonCons(cons, listener), and buttonCons(cons, style, listener).
function Table.buttonCons(self: Table, cons: (any) -> (), a: any, listener: (() -> ())?): any
	local Button = widget("Button")
	local styled = type(a) == "table"
	local button = if styled then Button.new(a) else Button.new()
	button:clearChildren()
	button:clicked(if styled then listener else a)
	cons(button)
	return self:add(button)
end

-- field(text, listener), and field(text, style, listener). The listener may be nil.
function Table.field(self: Table, text: string, a: any, listener: ((string) -> ())?): any
	local styled = type(a) == "table"
	local field = elem().newField(text, if styled then listener else a)
	if styled then
		field:setStyle(a)
	end
	return self:add(field)
end

function Table.fieldFilter(
	self: Table,
	text: string,
	filter: (any, number) -> boolean,
	listener: ((string) -> ())?
): any
	local field = elem().newField(text, listener)
	field:setFilter(filter)
	return self:add(field)
end

-- area(text, listener), and area(text, style, listener).
function Table.area(self: Table, text: string, a: any, b: ((string) -> ())?): any
	local TextArea = widget("TextArea")
	local styled = type(a) == "table"
	local area = if styled then TextArea.new(text, a) else TextArea.new(text)
	local listener: (string) -> () = if styled then b else a
	area:changed(function()
		listener(area:getText())
	end)
	return self:add(area)
end

function Table.buttonRow(self: Table, text: string, image: any, clicked: () -> ()): any
	local button = widget("TextButton").new(text)
	button:clearChildren()
	button:add(widget("Image").new(image)):update(function(i: any)
		i:setColor(if button:isDisabled() then Color.gray else Color.white)
	end)
	button:row()
	button:add(button:getLabel()):padTop(4):padLeft(4):padRight(4):wrap():growX()
	button:clicked(clicked)
	return self:add(button)
end

-- buttonCenter(text, image, clicked), buttonCenter(text, image, imagesize, clicked) and buttonCenter(text, image, style,
-- imagesize, clicked).
function Table.buttonCenter(self: Table, text: string, image: any, a: any, b: any, c: any): any
	local button, size = newImageTextButton(text, image, a, b, c)
	button:getLabelCell():padLeft(-size)
	return self:add(button)
end

-- slider(min, max, step, listener), slider(min, max, step, value, listener) and slider(min, max, step, value, onUp,
-- listener). The listener may be nil.
function Table.slider(self: Table, least: number, most: number, step: number, a: any, b: any, c: any): any
	local value, onUp, listener = 0, false, a
	if type(a) == "number" then
		value, listener = a, b
		if type(b) == "boolean" then
			onUp, listener = b, c
		end
	end
	local slider = widget("Slider").new(least, most, step, false)
	slider:setValue(value)
	if listener ~= nil then
		if onUp then
			slider:released(function()
				listener(slider:getValue())
			end)
		else
			slider:moved(listener)
		end
	end
	return self:add(slider)
end

function Table.removeChild(self: Table, element: any, unfocus: boolean?): boolean
	if not WidgetGroup.removeChild(self, element, unfocus ~= false) then
		return false
	end
	local cell = self:getCell(element)
	if cell ~= nil then
		cell.element = nil
	end
	return true
end

-- Removes all actors and cells from the table.
function Table.clearChildren(self: Table)
	local cells = self.cells
	for i = cells.size - 1, 0, -1 do
		local actor = cells:get(i).element
		if actor ~= nil then
			actor:remove()
		end
	end
	cellPool:freeAll(cells)
	cells:clear()
	self.rows = 0
	self.columns = 0
	if self.rowDefaults ~= nil then
		cellPool:free(self.rowDefaults)
	end
	self.rowDefaults = nil
	self.implicitEndRow = false

	WidgetGroup.clearChildren(self)
end

-- Removes all actors and cells from the table (same as clearChildren()) and additionally resets all table properties and
-- cell, column, and row defaults.
function Table.reset(self: Table)
	self:clearChildren()
	self.marginTopField = unset
	self.marginLeftField = unset
	self.marginBot = unset
	self.marginRightField = unset
	self.alignField = Align.center
	self.cellDefaults:reset()
end

local function endRow(self: Table)
	local cells = self.cells
	local rowColumns = 0
	for i = cells.size - 1, 0, -1 do
		local cell = cells:get(i)
		if cell.endRow then
			break
		end
		rowColumns += cell.colspanField
	end
	self.columns = math.max(self.columns, rowColumns)
	self.rows += 1
	cells:peek().endRow = true
end

-- Indicates that subsequent cells should be added to a new row and returns this table.
function Table.row(self: Table): Table
	if self.cells.size > 0 then
		if not self.implicitEndRow then
			endRow(self)
		end
		self:invalidate()
	end
	self.implicitEndRow = false
	if self.rowDefaults ~= nil then
		cellPool:free(self.rowDefaults)
	end
	self.rowDefaults = self:obtainCell()
	self.rowDefaults:clear()
	return self
end

-- Returns the cell for the specified actor in this table, or nil.
function Table.getCell(self: Table, actor: any): any
	local cells = self.cells
	for i = 0, cells.size - 1 do
		local c = cells:get(i)
		if c.element == actor then
			return c
		end
	end
	return nil
end

-- Returns the cells for this table.
function Table.getCells(self: Table): any
	return self.cells
end

function Table.getPrefWidth(self: Table): number
	if self.sizeInvalid then
		self:computeSize()
	end
	local width = self.tablePrefWidth
	local background = self.backgroundField
	return if background ~= nil then max(width, background:getMinWidth()) else width
end

function Table.getPrefHeight(self: Table): number
	if self.sizeInvalid then
		self:computeSize()
	end
	local height = self.tablePrefHeight
	local background = self.backgroundField
	return if background ~= nil then max(height, background:getMinHeight()) else height
end

function Table.getMinWidth(self: Table): number
	if self.sizeInvalid then
		self:computeSize()
	end
	return self.tableMinWidth
end

function Table.getMinHeight(self: Table): number
	if self.sizeInvalid then
		self:computeSize()
	end
	return self.tableMinHeight
end

-- The cell values that will be used as the defaults for all cells.
function Table.defaults(self: Table): any
	return self.cellDefaults
end

-- margin(pad): the same on each side. margin(top, left, bottom, right). Around the table.
function Table.margin(self: Table, top: number, left: number?, bottom: number?, right: number?): Table
	self.marginTopField = Scl.scl(top)
	self.marginLeftField = Scl.scl(left or top)
	self.marginBot = Scl.scl(bottom or top)
	self.marginRightField = Scl.scl(right or top)
	self.sizeInvalid = true
	return self
end

-- Padding at the top edge of the table.
function Table.marginTop(self: Table, padTop: number): Table
	self.marginTopField = Scl.scl(padTop)
	self.sizeInvalid = true
	return self
end

-- Padding at the left edge of the table.
function Table.marginLeft(self: Table, padLeft: number): Table
	self.marginLeftField = Scl.scl(padLeft)
	self.sizeInvalid = true
	return self
end

-- Padding at the bottom edge of the table.
function Table.marginBottom(self: Table, padBottom: number): Table
	self.marginBot = Scl.scl(padBottom)
	self.sizeInvalid = true
	return self
end

-- Padding at the right edge of the table.
function Table.marginRight(self: Table, padRight: number): Table
	self.marginRightField = Scl.scl(padRight)
	self.sizeInvalid = true
	return self
end

-- Alignment of the logical table within the table actor. Set to Align.center, Align.top, Align.bottom, Align.left,
-- Align.right, or any combination of those.
function Table.align(self: Table, align: number): Table
	self.alignField = align
	return self
end

-- Sets the alignment of the logical table within the table actor to Align.center. This clears any other alignment.
function Table.center(self: Table): Table
	self.alignField = Align.center
	return self
end

-- Adds Align.top and clears Align.bottom for the alignment of the logical table within the table actor.
function Table.top(self: Table): Table
	self.alignField = band(bor(self.alignField, Align.top), bnot(Align.bottom))
	return self
end

-- Adds Align.left and clears Align.right for the alignment of the logical table within the table actor.
function Table.left(self: Table): Table
	self.alignField = band(bor(self.alignField, Align.left), bnot(Align.right))
	return self
end

-- Adds Align.bottom and clears Align.top for the alignment of the logical table within the table actor.
function Table.bottom(self: Table): Table
	self.alignField = band(bor(self.alignField, Align.bottom), bnot(Align.top))
	return self
end

-- Adds Align.right and clears Align.left for the alignment of the logical table within the table actor.
function Table.right(self: Table): Table
	self.alignField = band(bor(self.alignField, Align.right), bnot(Align.left))
	return self
end

function Table.getMarginTop(self: Table): number
	if self.marginTopField ~= unset then
		return self.marginTopField
	end
	local background = self.backgroundField
	return if background == nil then 0 else background:getTopHeight()
end

function Table.getMarginLeft(self: Table): number
	if self.marginLeftField ~= unset then
		return self.marginLeftField
	end
	local background = self.backgroundField
	return if background == nil then 0 else background:getLeftWidth()
end

function Table.getMarginBottom(self: Table): number
	if self.marginBot ~= unset then
		return self.marginBot
	end
	local background = self.backgroundField
	return if background == nil then 0 else background:getBottomHeight()
end

function Table.getMarginRight(self: Table): number
	if self.marginRightField ~= unset then
		return self.marginRightField
	end
	local background = self.backgroundField
	return if background == nil then 0 else background:getRightWidth()
end

function Table.getAlign(self: Table): number
	return self.alignField
end

-- Returns the row index for the y coordinate, or -1 if there are no cells.
-- y: the y coordinate, where 0 is the top of the table.
function Table.getRow(self: Table, y: number): number
	local cells = self.cells
	local row = 0
	y = f32(y + self:getMarginTop())
	local n = cells.size
	if n == 0 then
		return -1
	end
	if n == 1 then
		return 0
	end
	for i = 0, n - 1 do
		local c = cells:get(i)
		if f32(c.elementY + c.computedPadTop) < y then
			break
		end
		if c.endRow then
			row += 1
		end
	end
	return row
end

-- If true (the default), positions and sizes are rounded to integers.
function Table.setRound(self: Table, rounds: boolean)
	self.round = rounds
end

function Table.getRows(self: Table): number
	return self.rows
end

function Table.getColumns(self: Table): number
	return self.columns
end

local function item(array: { number }, index: number): number
	return array[index + 1] or error(`ArrayIndexOutOfBoundsException: {index}`, 0)
end

-- Returns the height of the specified row.
function Table.getRowHeight(self: Table, rowIndex: number): number
	return item(self.rowHeight, rowIndex)
end

-- Returns the width of the specified column.
function Table.getColumnWidth(self: Table, columnIndex: number): number
	return item(self.columnWidth, columnIndex)
end

local function ensureSize(array: { number }?, size: number): { number }
	if array == nil or #array < size then
		return table.create(size, 0)
	end
	for i = 1, #array do
		array[i] = 0
	end
	return array
end

function Table.layout(self: Table)
	local width, height = self:getWidth(), self:getHeight()

	self:layoutIn(0, 0, width, height)

	local cells = self.cells
	if self.round then
		for i = 0, cells.size - 1 do
			local c = cells:get(i)
			local actorWidth = round(c.elementWidth)
			local actorHeight = round(c.elementHeight)
			local actorX = round(c.elementX)
			local actorY = f32(f32(height - round(c.elementY)) - actorHeight)
			c:setBounds(actorX, actorY, actorWidth, actorHeight)
			local actor = c.element
			if actor ~= nil then
				actor:setBounds(actorX, actorY, actorWidth, actorHeight)
			end
		end
	else
		for i = 0, cells.size - 1 do
			local c = cells:get(i)
			local actorHeight = c.elementHeight
			local actorY = f32(f32(height - c.elementY) - actorHeight)
			c.elementY = actorY
			local actor = c.element
			if actor ~= nil then
				actor:setBounds(c.elementX, actorY, c.elementWidth, actorHeight)
			end
		end
	end
	-- Validate children separately from sizing actors to ensure actors without a cell are validated.
	local children = self:getChildren()
	local i, n = 0, children.size
	while i < n do
		children:get(i):validate()
		i += 1
	end
end

-- A cell's preferred size, no less than its minimum and no more than its maximum if it has one.
local function clampPref(pref: number, least: number, most: number): number
	if pref < least then
		pref = least
	end
	if most > 0 and pref > most then
		pref = most
	end
	return pref
end

function Table.computeSize(self: Table)
	self.sizeInvalid = false

	local cells = self.cells
	local cellCount = cells.size

	-- Implicitly End the row for layout purposes.
	if cellCount > 0 and not cells:peek().endRow then
		endRow(self)
		self.implicitEndRow = true
	end

	local columns, rows = self.columns, self.rows
	local columnMinWidth = ensureSize(self.columnMinWidth, columns)
	local rowMinHeight = ensureSize(self.rowMinHeight, rows)
	local columnPrefWidth = ensureSize(self.columnPrefWidth, columns)
	local rowPrefHeight = ensureSize(self.rowPrefHeight, rows)
	local expandWidth = ensureSize(self.expandWidth, columns)
	local expandHeight = ensureSize(self.expandHeight, rows)
	self.columnMinWidth = columnMinWidth
	self.rowMinHeight = rowMinHeight
	self.columnPrefWidth = columnPrefWidth
	self.rowPrefHeight = rowPrefHeight
	self.columnWidth = ensureSize(self.columnWidth, columns)
	self.rowHeight = ensureSize(self.rowHeight, rows)
	self.expandWidth = expandWidth
	self.expandHeight = expandHeight

	for i = 0, cellCount - 1 do
		local c = cells:get(i)
		local column, row, colspan = c.column + 1, c.rowField + 1, c.colspanField

		-- Collect rows that expand and colspan=1 columns that expand.
		if c.expandYField ~= 0 and expandHeight[row] == 0 then
			expandHeight[row] = c.expandYField
		end
		if colspan == 1 and c.expandXField ~= 0 and expandWidth[column] == 0 then
			expandWidth[column] = c.expandXField
		end

		-- Compute padding for cells.
		c.computedPadLeft = c.padLeftField
		c.computedPadTop = c.padTopField
		c.computedPadRight = c.padRightField
		c.computedPadBottom = c.padBottomField

		-- Determine minimum and preferred cell sizes.
		local prefWidth, prefHeight = c:prefWidth(), c:prefHeight()
		local minWidth, minHeight = c:minWidth(), c:minHeight()
		local maxWidth, maxHeight = c:maxWidth(), c:maxHeight()
		prefWidth = clampPref(prefWidth, minWidth, maxWidth)
		prefHeight = clampPref(prefHeight, minHeight, maxHeight)

		if colspan == 1 then -- Spanned column min and pref width is added later.
			local hpadding = f32(c.computedPadLeft + c.computedPadRight)
			columnPrefWidth[column] = max(columnPrefWidth[column], f32(prefWidth + hpadding))
			columnMinWidth[column] = max(columnMinWidth[column], f32(minWidth + hpadding))
		end
		local vpadding = f32(c.computedPadTop + c.computedPadBottom)
		rowPrefHeight[row] = max(rowPrefHeight[row], f32(prefHeight + vpadding))
		rowMinHeight[row] = max(rowMinHeight[row], f32(minHeight + vpadding))
	end

	local uniformMinWidth, uniformMinHeight = 0, 0
	local uniformPrefWidth, uniformPrefHeight = 0, 0
	for i = 0, cellCount - 1 do
		local c = cells:get(i)
		local column = c.column + 1

		-- Colspan with expand will expand all spanned columns if none of the spanned columns have expand.
		local expandX = c.expandXField
		if expandX ~= 0 then
			local last = c.column + c.colspanField
			local expands = false
			for ii = column, last do
				-- A colspan past the columns is an error, as Java's index is.
				if item(expandWidth, ii - 1) ~= 0 then
					expands = true
					break
				end
			end
			if not expands then
				for ii = column, last do
					expandWidth[ii] = expandX
				end
			end
		end

		-- Collect uniform sizes.
		if c.uniformXField and c.colspanField == 1 then
			local hpadding = f32(c.computedPadLeft + c.computedPadRight)
			uniformMinWidth = max(uniformMinWidth, f32(columnMinWidth[column] - hpadding))
			uniformPrefWidth = max(uniformPrefWidth, f32(columnPrefWidth[column] - hpadding))
		end
		if c.uniformYField then
			local vpadding = f32(c.computedPadTop + c.computedPadBottom)
			local row = c.rowField + 1
			uniformMinHeight = max(uniformMinHeight, f32(rowMinHeight[row] - vpadding))
			uniformPrefHeight = max(uniformPrefHeight, f32(rowPrefHeight[row] - vpadding))
		end
	end

	-- Size uniform cells to the same width/height.
	if uniformPrefWidth > 0 or uniformPrefHeight > 0 then
		for i = 0, cellCount - 1 do
			local c = cells:get(i)
			if uniformPrefWidth > 0 and c.uniformXField and c.colspanField == 1 then
				local hpadding = f32(c.computedPadLeft + c.computedPadRight)
				columnMinWidth[c.column + 1] = f32(uniformMinWidth + hpadding)
				columnPrefWidth[c.column + 1] = f32(uniformPrefWidth + hpadding)
			end
			if uniformPrefHeight > 0 and c.uniformYField then
				local vpadding = f32(c.computedPadTop + c.computedPadBottom)
				rowMinHeight[c.rowField + 1] = f32(uniformMinHeight + vpadding)
				rowPrefHeight[c.rowField + 1] = f32(uniformPrefHeight + vpadding)
			end
		end
	end

	-- Distribute any additional min and pref width added by colspanned cells to the columns spanned.
	for i = 0, cellCount - 1 do
		local c = cells:get(i)
		local colspan = c.colspanField
		if colspan == 1 then
			continue
		end
		local first, last = c.column + 1, c.column + colspan

		local minWidth = c:minWidth()
		local prefWidth = c:prefWidth()
		prefWidth = clampPref(prefWidth, minWidth, c:maxWidth())

		local spannedMinWidth = -f32(c.computedPadLeft + c.computedPadRight)
		local spannedPrefWidth = spannedMinWidth
		local totalExpandWidth = 0
		for ii = first, last do
			spannedMinWidth = f32(spannedMinWidth + columnMinWidth[ii])
			spannedPrefWidth = f32(spannedPrefWidth + columnPrefWidth[ii])
			-- Distribute extra space using expand, if any columns have expand.
			totalExpandWidth = f32(totalExpandWidth + expandWidth[ii])
		end

		local extraMinWidth = max(0, f32(minWidth - spannedMinWidth))
		local extraPrefWidth = max(0, f32(prefWidth - spannedPrefWidth))
		for ii = first, last do
			local ratio = if totalExpandWidth == 0 then f32(1 / colspan) else f32(expandWidth[ii] / totalExpandWidth)
			columnMinWidth[ii] = f32(columnMinWidth[ii] + f32(extraMinWidth * ratio))
			columnPrefWidth[ii] = f32(columnPrefWidth[ii] + f32(extraPrefWidth * ratio))
		end
	end

	-- Determine table min and pref size.
	local minWidth, minHeight, prefWidth, prefHeight = 0, 0, 0, 0
	for i = 1, columns do
		minWidth = f32(minWidth + columnMinWidth[i])
		prefWidth = f32(prefWidth + columnPrefWidth[i])
	end
	for i = 1, rows do
		minHeight = f32(minHeight + rowMinHeight[i])
		prefHeight = f32(prefHeight + max(rowMinHeight[i], rowPrefHeight[i]))
	end
	local hpadding = f32(self:getMarginLeft() + self:getMarginRight())
	local vpadding = f32(self:getMarginTop() + self:getMarginBottom())
	self.tableMinWidth = f32(minWidth + hpadding)
	self.tableMinHeight = f32(minHeight + vpadding)
	self.tablePrefWidth = max(f32(prefWidth + hpadding), self.tableMinWidth)
	self.tablePrefHeight = max(f32(prefHeight + vpadding), self.tableMinHeight)
end

-- Positions and sizes children of the table using the cell associated with each child. The values given are the position
-- within the parent and size of the table.
function Table.layoutIn(self: Table, layoutX: number, layoutY: number, layoutWidth: number, layoutHeight: number)
	local cells = self.cells
	local cellCount = cells.size

	if self.sizeInvalid then
		self:computeSize()
	end

	local padLeft = self:getMarginLeft()
	local hpadding = f32(padLeft + self:getMarginRight())
	local padTop = self:getMarginTop()
	local vpadding = f32(padTop + self:getMarginBottom())

	local columns, rows = self.columns, self.rows
	local expandWidth, expandHeight = self.expandWidth, self.expandHeight
	local columnWidth, rowHeight = self.columnWidth, self.rowHeight

	local totalExpandWidth, totalExpandHeight = 0, 0
	for i = 1, columns do
		totalExpandWidth = f32(totalExpandWidth + expandWidth[i])
	end
	for i = 1, rows do
		totalExpandHeight = f32(totalExpandHeight + expandHeight[i])
	end

	-- Size columns and rows between min and pref size using (preferred - min) size to weight distribution of extra space.
	local columnWeightedWidth: { number }
	local totalGrowWidth = f32(self.tablePrefWidth - self.tableMinWidth)
	if totalGrowWidth == 0 then
		columnWeightedWidth = self.columnMinWidth
	else
		local extraWidth = min(totalGrowWidth, max(0, f32(layoutWidth - self.tableMinWidth)))
		weightedWidth = ensureSize(weightedWidth, columns)
		columnWeightedWidth = weightedWidth
		local mins, prefs = self.columnMinWidth, self.columnPrefWidth
		for i = 1, columns do
			local growRatio = f32(f32(prefs[i] - mins[i]) / totalGrowWidth)
			columnWeightedWidth[i] = f32(mins[i] + f32(extraWidth * growRatio))
		end
	end

	local rowWeightedHeight: { number }
	local totalGrowHeight = f32(self.tablePrefHeight - self.tableMinHeight)
	if totalGrowHeight == 0 then
		rowWeightedHeight = self.rowMinHeight
	else
		local extraHeight = min(totalGrowHeight, max(0, f32(layoutHeight - self.tableMinHeight)))
		weightedHeight = ensureSize(weightedHeight, rows)
		rowWeightedHeight = weightedHeight
		local mins, prefs = self.rowMinHeight, self.rowPrefHeight
		for i = 1, rows do
			local growRatio = f32(f32(prefs[i] - mins[i]) / totalGrowHeight)
			rowWeightedHeight[i] = f32(mins[i] + f32(extraHeight * growRatio))
		end
	end

	-- Determine actor and cell sizes (before expand or fill).
	for i = 0, cellCount - 1 do
		local c = cells:get(i)
		local column, row = c.column + 1, c.rowField + 1

		local spannedWeightedWidth = 0
		local colspan = c.colspanField
		for ii = column, c.column + colspan do
			spannedWeightedWidth = f32(spannedWeightedWidth + columnWeightedWidth[ii])
		end
		local cellHeight = rowWeightedHeight[row]

		local prefWidth, prefHeight = c:prefWidth(), c:prefHeight()
		local minWidth, minHeight = c:minWidth(), c:minHeight()
		local maxWidth, maxHeight = c:maxWidth(), c:maxHeight()
		prefWidth = clampPref(prefWidth, minWidth, maxWidth)
		prefHeight = clampPref(prefHeight, minHeight, maxHeight)

		c.elementWidth = min(f32(f32(spannedWeightedWidth - c.computedPadLeft) - c.computedPadRight), prefWidth)
		c.elementHeight = min(f32(f32(cellHeight - c.computedPadTop) - c.computedPadBottom), prefHeight)

		if colspan == 1 then
			columnWidth[column] = max(columnWidth[column], spannedWeightedWidth)
		end
		rowHeight[row] = max(rowHeight[row], cellHeight)
	end

	-- Distribute remaining space to any expanding columns/rows.
	if totalExpandWidth > 0 then
		local extra = f32(layoutWidth - hpadding)
		for i = 1, columns do
			extra = f32(extra - columnWidth[i])
		end
		local used = 0
		local lastIndex = 1
		for i = 1, columns do
			if expandWidth[i] ~= 0 then
				local amount = f32(f32(extra * expandWidth[i]) / totalExpandWidth)
				columnWidth[i] = f32(columnWidth[i] + amount)
				used = f32(used + amount)
				lastIndex = i
			end
		end
		columnWidth[lastIndex] = f32(columnWidth[lastIndex] + f32(extra - used))
	end
	if totalExpandHeight > 0 then
		local extra = f32(layoutHeight - vpadding)
		for i = 1, rows do
			extra = f32(extra - rowHeight[i])
		end
		local used = 0
		local lastIndex = 1
		for i = 1, rows do
			if expandHeight[i] ~= 0 then
				local amount = f32(f32(extra * expandHeight[i]) / totalExpandHeight)
				rowHeight[i] = f32(rowHeight[i] + amount)
				used = f32(used + amount)
				lastIndex = i
			end
		end
		rowHeight[lastIndex] = f32(rowHeight[lastIndex] + f32(extra - used))
	end

	-- Distribute any additional width added by colspanned cells to the columns spanned.
	for i = 0, cellCount - 1 do
		local c = cells:get(i)
		local colspan = c.colspanField
		if colspan == 1 then
			continue
		end
		local first, last = c.column + 1, c.column + colspan

		local extraWidth = 0
		for column = first, last do
			extraWidth = f32(extraWidth + f32(columnWeightedWidth[column] - columnWidth[column]))
		end
		extraWidth = f32(extraWidth - max(0, f32(c.computedPadLeft + c.computedPadRight)))

		extraWidth = f32(extraWidth / colspan)
		if extraWidth > 0 then
			for column = first, last do
				columnWidth[column] = f32(columnWidth[column] + extraWidth)
			end
		end
	end

	-- Determine table size.
	local tableWidth, tableHeight = hpadding, vpadding
	for i = 1, columns do
		tableWidth = f32(tableWidth + columnWidth[i])
	end
	for i = 1, rows do
		tableHeight = f32(tableHeight + rowHeight[i])
	end

	-- Position table within the container.
	local align = self.alignField
	local x = f32(layoutX + padLeft)
	if band(align, RIGHT) ~= 0 then
		x = f32(x + f32(layoutWidth - tableWidth))
	elseif band(align, LEFT) == 0 then -- Center
		x = f32(x + f32(f32(layoutWidth - tableWidth) / 2))
	end

	local y = f32(layoutY + padTop)
	if band(align, BOTTOM) ~= 0 then
		y = f32(y + f32(layoutHeight - tableHeight))
	elseif band(align, TOP) == 0 then -- Center
		y = f32(y + f32(f32(layoutHeight - tableHeight) / 2))
	end

	-- Position actors within cells.
	local currentX, currentY = x, y
	for i = 0, cellCount - 1 do
		local c = cells:get(i)
		local height = rowHeight[c.rowField + 1]

		local spannedCellWidth = 0
		for column = c.column + 1, c.column + c.colspanField do
			spannedCellWidth = f32(spannedCellWidth + columnWidth[column])
		end
		spannedCellWidth = f32(spannedCellWidth - f32(c.computedPadLeft + c.computedPadRight))

		currentX = f32(currentX + c.computedPadLeft)

		local fillX, fillY = c.fillXField, c.fillYField
		if fillX > 0 then
			c.elementWidth = max(f32(spannedCellWidth * fillX), c:minWidth())
			-- The field, where the height below asks the method, as upstream's do.
			local maxWidth = c.maxWidthField
			if maxWidth > 0 then
				c.elementWidth = min(c.elementWidth, maxWidth)
			end
		end
		if fillY > 0 then
			c.elementHeight = max(f32(f32(f32(height * fillY) - c.computedPadTop) - c.computedPadBottom), c:minHeight())
			local maxHeight = c:maxHeight()
			if maxHeight > 0 then
				c.elementHeight = min(c.elementHeight, maxHeight)
			end
		end

		align = c.alignField
		if band(align, LEFT) ~= 0 then
			c.elementX = currentX
		elseif band(align, RIGHT) ~= 0 then
			c.elementX = f32(f32(currentX + spannedCellWidth) - c.elementWidth)
		else
			c.elementX = f32(currentX + f32(f32(spannedCellWidth - c.elementWidth) / 2))
		end

		if band(align, TOP) ~= 0 then
			c.elementY = f32(currentY + c.computedPadTop)
		elseif band(align, BOTTOM) ~= 0 then
			c.elementY = f32(f32(f32(currentY + height) - c.elementHeight) - c.computedPadBottom)
		else
			c.elementY = f32(
				currentY + f32(f32(f32(f32(height - c.elementHeight) + c.computedPadTop) - c.computedPadBottom) / 2)
			)
		end

		if c.endRow then
			currentX = x
			currentY = f32(currentY + height)
		else
			currentX = f32(currentX + f32(spannedCellWidth + c.computedPadRight))
		end
	end
end

return table.freeze(Table) :: any
