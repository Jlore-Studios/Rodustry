--!strict
-- Rodustry: original file (GPL-3.0).

-- The part of Arc's scene (arc.scene and arc.scene.ui) that the logic editor builds its statements with, as plain
-- data: which labels, fields and buttons there are, in which cells, and what using one does. LStatements' build(Table)
-- fills these Tables as upstream's fills Arc's, and whatever shows the editor reads them. Nothing here draws or lays out.
--
-- - An Element has a kind ("label", "field", "area", "image", "button", "textButton", "imageButton", "table", "stack"
--   or "element"), a color and a parent. A Group has children.
-- - A Table has cells, each with an element (or none), its size, padding and alignment, and endRow. wrapping is
--   true for Arc's WrapTable. button(cons) is a Table to fill in, button(text) and button(icon) have a text or icon.
-- - A style is the name of the field of upstream's Styles that holds it. An icon is the name of a field of Icon, or the
--   content whose uiIcon it is.
-- - A Label's text follows its function, if it has one: read it with getText(). So does an ImageButton's icon: getIcon(). text that starts with @ or $ names the
--   bundle's.
-- - What a player does is a call: Button:click(), and TextField:typed(text) with the field's whole new text.
-- - Names follow upstream's, but for methods a field's name takes: Element.tip is a tooltip's text.
local Align = require("../arc/util/Align")
local Color = require("../arc/graphics/Color")
local Core = require("../arc/Core")
local Scl = require("../arc/scene/ui/layout/Scl")
local Seq = require("../arc/struct/Seq")

local scl = Scl.scl

local EditorUi = {}

-- A class, its metatable its parent class.
local function class(parent: any?): any
	local result: any = {}
	result.__index = result
	if parent ~= nil then
		setmetatable(result, parent)
	end
	return result
end

-- Element and Group

local Element = class()
EditorUi.Element = Element

function Element.construct(self: any, kind: string): any
	self.kind = kind
	self.color = Color.new(1, 1, 1, 1)
	self.parent = nil
	self.name = nil
	self.tip = nil
	self.style = nil
	-- True while the element is part of a scene, as every element under a canvas is.
	self.scene = false
	-- Listeners for a click, in the order they were added, and for the touch that begins one.
	self.clicks = {}
	self.taps = {}
	return self
end

function Element.new(kind: string?): any
	return Element.construct(setmetatable({}, Element), kind or "element")
end

function Element.setColor(self: any, color: any): any
	self.color:set(color)
	return self
end

function Element.setScene(self: any, scene: boolean)
	self.scene = scene
end

function Element.remove(self: any): boolean
	return self.parent ~= nil and self.parent:removeChild(self)
end

-- Moves this element after its siblings.
function Element.toFront(self: any)
	local parent = self.parent
	if parent == nil then
		return
	end
	local children = parent.children
	if children.size == 1 or children:peek() == self then
		return
	end
	children:remove(self, true)
	children:add(self)
end

function Element.isDescendantOf(self: any, actor: any): boolean
	local parent: any = self
	while parent ~= nil do
		if parent == actor then
			return true
		end
		parent = parent.parent
	end
	return false
end

function Element.clicked(self: any, listener: () -> ())
	table.insert(self.clicks, listener)
end

-- A touch that begins a click. Unlike a click, a button that is disabled has it too.
function Element.tapped(self: any, listener: () -> ())
	table.insert(self.taps, listener)
end

function Element.isDisabled(_self: any): boolean
	return false
end

-- A player's click.
function Element.click(self: any)
	for _, listener: any in table.clone(self.taps) do
		listener()
	end
	for _, listener: any in table.clone(self.clicks) do
		if not self:isDisabled() then
			listener()
		end
	end
end

local Group = class(Element)
EditorUi.Group = Group

function Group.construct(self: any, kind: string): any
	Element.construct(self, kind)
	self.children = Seq.new()
	return self
end

function Group.new(kind: string?): any
	return Group.construct(setmetatable({}, Group), kind or "group")
end

function Group.getChildren(self: any): any
	return self.children
end

function Group.childrenChanged(_self: any) end

function Group.setScene(self: any, scene: boolean)
	Element.setScene(self, scene)
	for _, child in self.children do
		child:setScene(scene)
	end
end

function Group.addChild(self: any, actor: any)
	self:addChildAt(self.children.size, actor)
end

-- index may be greater than the number of children.
function Group.addChildAt(self: any, index: number, actor: any)
	if actor.parent ~= nil then
		if actor.parent == self then
			return
		end
		actor.parent:removeChild(actor)
	end
	if index >= self.children.size then
		self.children:add(actor)
	else
		self.children:insert(index, actor)
	end
	actor.parent = self
	actor:setScene(self.scene)
	self:childrenChanged()
end

function Group.addChildAfter(self: any, actorAfter: any, actor: any)
	self:addChildAt(self.children:indexOf(actorAfter, true) + 1, actor)
end

function Group.removeChild(self: any, actor: any): boolean
	if not self.children:remove(actor, true) then
		return false
	end
	actor.parent = nil
	actor:setScene(false)
	self:childrenChanged()
	return true
end

function Group.clearChildren(self: any)
	local children = self.children
	self.children = Seq.new()
	for _, child in children do
		child:setScene(false)
		child.parent = nil
	end
	self:childrenChanged()
end

-- Label, Image and TextField

local Label = class(Element)
EditorUi.Label = Label

function Label.new(text: any): any
	local self = Element.construct(setmetatable({}, Label), "label")
	self.text = text
	self.wrap = false
	self.labelAlign = Align.left
	return self
end

-- A label's text as it shows: text that starts with @ or $ names the bundle's.
local function shown(text: string): string
	local first = string.sub(text, 1, 1)
	if first == "@" or first == "$" then
		return Core.bundle:get(string.sub(text, 2), text)
	end
	return text
end

function Label.getText(self: any): string
	local text = self.text
	return shown(if type(text) == "function" then text() else text)
end

local Image = class(Element)
EditorUi.Image = Image

function Image.new(icon: any): any
	local self = Element.construct(setmetatable({}, Image), "image")
	self.icon = icon
	return self
end

local TextField = class(Element)
EditorUi.TextField = TextField

function TextField.new(kind: string, text: string, style: string, listener: (string) -> ()): any
	local self = Element.construct(setmetatable({}, TextField), kind)
	self.text = text
	self.style = style
	self.listener = listener
	return self
end

function TextField.getText(self: any): string
	return self.text
end

-- Sets the text without telling the listener, as upstream's does.
function TextField.setText(self: any, text: string)
	self.text = text
end

-- A player's edit, which leaves the field with this text.
function TextField.typed(self: any, text: string)
	if self.text ~= text then
		self.text = text
		self.listener(text)
	end
end

-- Cell

local Cell = class()
EditorUi.Cell = Cell

function Cell.new(owner: any, element: any): any
	local self: any = setmetatable({}, Cell)
	self.table = owner
	self.element = element
	self.endRow = false
	-- Sizes are nil until set.
	self.minWidth = nil
	self.minHeight = nil
	self.maxWidth = nil
	self.maxHeight = nil
	self.padTopField = 0
	self.padLeftField = 0
	self.padBottomField = 0
	self.padRightField = 0
	self.fillX = 0
	self.fillY = 0
	self.expandX = 0
	self.expandY = 0
	self.alignField = 0
	self.colspanField = 1
	self.uniformXField = false
	return self
end

-- Takes another cell's layout.
function Cell.set(self: any, cell: any)
	self.minWidth = cell.minWidth
	self.minHeight = cell.minHeight
	self.maxWidth = cell.maxWidth
	self.maxHeight = cell.maxHeight
	self.padTopField = cell.padTopField
	self.padLeftField = cell.padLeftField
	self.padBottomField = cell.padBottomField
	self.padRightField = cell.padRightField
	self.fillX = cell.fillX
	self.fillY = cell.fillY
	self.expandX = cell.expandX
	self.expandY = cell.expandY
	self.alignField = cell.alignField
	self.colspanField = cell.colspanField
	self.uniformXField = cell.uniformXField
end

function Cell.get(self: any): any
	return self.element
end

function Cell.with(self: any, cons: (any) -> ()): any
	cons(self.element)
	return self
end

-- Upstream's self(Cons<Cell>).
function Cell.self(self: any, cons: (any) -> ()): any
	cons(self)
	return self
end

function Cell.name(self: any, name: string): any
	self.element.name = name
	return self
end

function Cell.size(self: any, width: number, height: number?): any
	return self:width(width):height(height or width)
end

function Cell.width(self: any, width: number): any
	self.minWidth = scl(width)
	self.maxWidth = self.minWidth
	return self
end

function Cell.height(self: any, height: number): any
	self.minHeight = scl(height)
	self.maxHeight = self.minHeight
	return self
end

function Cell.pad(self: any, pad: number): any
	return self:padTop(pad):padLeft(pad):padBottom(pad):padRight(pad)
end

function Cell.padTop(self: any, pad: number): any
	self.padTopField = scl(pad)
	return self
end

function Cell.padLeft(self: any, pad: number): any
	self.padLeftField = scl(pad)
	return self
end

function Cell.padBottom(self: any, pad: number): any
	self.padBottomField = scl(pad)
	return self
end

function Cell.padRight(self: any, pad: number): any
	self.padRightField = scl(pad)
	return self
end

function Cell.top(self: any): any
	self.alignField = bit32.band(bit32.bor(self.alignField, Align.top), bit32.bnot(Align.bottom))
	return self
end

function Cell.left(self: any): any
	self.alignField = bit32.band(bit32.bor(self.alignField, Align.left), bit32.bnot(Align.right))
	return self
end

function Cell.right(self: any): any
	self.alignField = bit32.band(bit32.bor(self.alignField, Align.right), bit32.bnot(Align.left))
	return self
end

function Cell.growX(self: any): any
	self.expandX = 1
	self.fillX = 1
	return self
end

function Cell.grow(self: any): any
	self.expandY = 1
	self.fillY = 1
	return self:growX()
end

function Cell.colspan(self: any, colspan: number): any
	self.colspanField = colspan
	return self
end

function Cell.uniformX(self: any): any
	self.uniformXField = true
	return self
end

function Cell.color(self: any, color: any): any
	self.element:setColor(color)
	return self
end

-- The margins of a Table's element, a button among them.
function Cell.margin(self: any, margin: number): any
	if self.element.cells ~= nil then
		self.element:margin(margin)
	end
	return self
end

function Cell.marginLeft(self: any, margin: number): any
	if self.element.cells ~= nil then
		self.element:marginLeft(margin)
	end
	return self
end

function Cell.wrap(self: any): any
	if self.element.kind == "label" or self.element.kind == "textButton" then
		self.element.wrap = true
	end
	return self
end

function Cell.wrapLabel(self: any, wrap: boolean): any
	if self.element.kind == "textButton" then
		self.element.wrap = wrap
	end
	return self
end

function Cell.labelAlign(self: any, align: number): any
	if self.element.kind == "label" then
		self.element.labelAlign = align
	end
	return self
end

function Cell.disabled(self: any, disabled: (any) -> boolean): any
	self.element.disabled = disabled
	return self
end

function Cell.checked(self: any, checked: boolean): any
	self.element:setChecked(checked)
	return self
end

function Cell.group(self: any, group: any): any
	group:add(self.element)
	return self
end

function Cell.row(self: any)
	self.table:row()
end

-- Table

local Table = class(Group)
EditorUi.Table = Table

function Table.construct(self: any, kind: string): any
	Group.construct(self, kind)
	self.cells = {}
	self.cellDefaults = Cell.new(self, nil)
	self.align = Align.center
	self.wrapping = false
	self.backgroundField = nil
	-- Margins are nil until set: the background's own.
	self.marginTopField = nil
	self.marginLeftField = nil
	self.marginBottomField = nil
	self.marginRightField = nil
	return self
end

function Table.new(cons: ((any) -> ())?): any
	local self = Table.construct(setmetatable({}, Table), "table")
	if cons ~= nil then
		cons(self)
	end
	return self
end

-- Arc's WrapTable, whose cells go on to the next line where they don't fit.
function Table.newWrapping(): any
	local self = Table.new()
	self.wrapping = true
	return self
end

function Table.removeChild(self: any, actor: any): boolean
	if not Group.removeChild(self, actor) then
		return false
	end
	for _, cell in self.cells do
		if cell.element == actor then
			cell.element = nil
			break
		end
	end
	return true
end

function Table.clearChildren(self: any)
	self.cells = {}
	Group.clearChildren(self)
end

-- A text for a label, an element, or nil for an empty cell.
function Table.add(self: any, element: any?): any
	local actor = if type(element) == "string" then Label.new(element) else element
	local cell = Cell.new(self, actor)
	table.insert(self.cells, cell)
	cell:set(self.cellDefaults)
	if actor ~= nil then
		self:addChild(actor)
	end
	return cell
end

function Table.row(self: any): any
	local last = self.cells[#self.cells]
	if last ~= nil then
		last.endRow = true
	end
	return self
end

function Table.defaults(self: any): any
	return self.cellDefaults
end

function Table.background(self: any, background: string): any
	self.backgroundField = background
	return self
end

function Table.top(self: any): any
	self.align = bit32.band(bit32.bor(self.align, Align.top), bit32.bnot(Align.bottom))
	return self
end

function Table.left(self: any): any
	self.align = bit32.band(bit32.bor(self.align, Align.left), bit32.bnot(Align.right))
	return self
end

function Table.margin(self: any, margin: number): any
	self.marginTopField = scl(margin)
	self.marginLeftField = scl(margin)
	self.marginBottomField = scl(margin)
	self.marginRightField = scl(margin)
	return self
end

function Table.marginLeft(self: any, margin: number): any
	self.marginLeftField = scl(margin)
	return self
end

function Table.marginRight(self: any, margin: number): any
	self.marginRightField = scl(margin)
	return self
end

function Table.marginBottom(self: any, margin: number): any
	self.marginBottomField = scl(margin)
	return self
end

-- table(Cons<Table>), with upstream's table(Drawable, Cons<Table>) taking the background's name second.
function Table.table(self: any, cons: (any) -> (), background: string?): any
	local result = Table.new()
	result.backgroundField = background
	cons(result)
	return self:add(result)
end

function Table.label(self: any, text: () -> string): any
	return self:add(Label.new(text))
end

function Table.image(self: any, icon: any): any
	return self:add(Image.new(icon))
end

function Table.field(self: any, text: string, style: string, listener: (string) -> ()): any
	return self:add(TextField.new("field", text, style, listener))
end

function Table.area(self: any, text: string, style: string, listener: (string) -> ()): any
	return self:add(TextField.new("area", text, style, listener))
end

function Table.stack(self: any, stack: any): any
	return self:add(stack)
end

-- Button

local Button = class(Table)
EditorUi.Button = Button

function Button.construct(self: any, kind: string, style: string): any
	Table.construct(self, kind)
	self.style = style
	self.isChecked = false
	self.buttonGroup = nil
	self.disabled = nil
	-- Listeners for a change of isChecked that a click makes.
	self.changes = {}
	return self
end

function Button.isDisabled(self: any): boolean
	return self.disabled ~= nil and self.disabled(self)
end

function Button.setChecked(self: any, checked: boolean, fireEvent: boolean?)
	if self.isChecked == checked then
		return
	end
	if self.buttonGroup ~= nil and not self.buttonGroup:canCheck(self, checked) then
		return
	end
	self.isChecked = checked
	if fireEvent then
		for _, listener in self.changes do
			listener()
		end
	end
end

-- A click toggles the button first: one that is checked in a group stays so, and then nothing changed.
function Button.click(self: any)
	if not self:isDisabled() then
		self:setChecked(not self.isChecked, true)
	end
	Element.click(self)
end

-- button(Cons<Button>, style, listener)
function Table.button(self: any, cons: (any) -> (), style: string, listener: (() -> ())?): any
	local button = Button.construct(setmetatable({}, Button), "button", style)
	if listener ~= nil then
		button:clicked(listener)
	end
	cons(button)
	return self:add(button)
end

function EditorUi.newTextButton(text: string, style: string, listener: () -> ()): any
	local button = Button.construct(setmetatable({}, Button), "textButton", style)
	button.text = text
	button.wrap = true
	button.changes = { listener }
	return button
end

-- Upstream's getLabelCell().left().labelAlign(left).padLeft(pad): the text at the left of the button, not in its middle.
function Button.labelLeft(self: any, pad: number)
	self.labelAlign = Align.left
	self.labelPadLeft = scl(pad)
end

-- An ImageButton's icon, which follows its function if it has one.
function Button.getIcon(self: any): any
	return if type(self.icon) == "function" then self.icon() else self.icon
end

-- button(String, style, listener): a TextButton.
function Table.textButton(self: any, text: string, style: string, listener: () -> ()): any
	return self:add(EditorUi.newTextButton(shown(text), style, listener))
end

-- button(String, Drawable, style, imagesize, listener): a TextButton with an icon before its text.
function Table.textButtonIcon(self: any, text: string, icon: any, style: string, size: number, listener: () -> ()): any
	local button = EditorUi.newTextButton(shown(text), style, listener)
	button.changes, button.clicks = {}, { listener }
	button.icon = icon
	button.iconSize = scl(size)
	return self:add(button)
end

-- button(Drawable, style, isize, listener): an ImageButton. Without a size, the icon's own. An icon that upstream sets in
-- the button's update is a function.
function Table.imageButton(self: any, icon: any, style: string, size: number?, listener: () -> ()): any
	local button = Button.construct(setmetatable({}, Button), "imageButton", style)
	button.icon = icon
	button.iconSize = if size == nil then nil else scl(size)
	button:clicked(listener)
	return self:add(button)
end

-- ButtonGroup: buttons of which one is checked.

local ButtonGroup = class()
EditorUi.ButtonGroup = ButtonGroup

function ButtonGroup.new(): any
	local self: any = setmetatable({}, ButtonGroup)
	self.buttons = {}
	self.checkedButtons = {}
	self.minCheckCount = 1
	self.maxCheckCount = 1
	self.lastChecked = nil
	return self
end

function ButtonGroup.add(self: any, button: any)
	button.buttonGroup = nil
	local shouldCheck = button.isChecked or #self.buttons < self.minCheckCount
	button:setChecked(false)
	button.buttonGroup = self
	table.insert(self.buttons, button)
	button:setChecked(shouldCheck)
end

function ButtonGroup.canCheck(self: any, button: any, newState: boolean): boolean
	if button.isChecked == newState then
		return false
	end

	local checked = self.checkedButtons
	if not newState then
		-- Keep button checked to enforce minCheckCount.
		if #checked <= self.minCheckCount then
			return false
		end
		table.remove(checked, table.find(checked, button))
	else
		-- Keep button unchecked to enforce maxCheckCount.
		if #checked >= self.maxCheckCount then
			local old = self.minCheckCount
			self.minCheckCount = 0
			self.lastChecked:setChecked(false)
			self.minCheckCount = old
		end
		table.insert(checked, button)
		self.lastChecked = button
	end

	return true
end

-- What a button opens over the editor: showSelectTable's popup.
--
-- button is the button it belongs to, content the Table inside its pane, and hidden true once it has gone. hide()
-- closes it, which a click outside it does too.
local Popup = class()
EditorUi.Popup = Popup

function Popup.new(button: any, hideCallback: () -> ()): any
	local self: any = setmetatable({}, Popup)
	self.button = button
	self.content = Table.new()
	self.hidden = false
	self.hideCallback = hideCallback
	return self
end

function Popup.hide(self: any)
	self.hidden = true
	self.hideCallback()
end

return EditorUi
