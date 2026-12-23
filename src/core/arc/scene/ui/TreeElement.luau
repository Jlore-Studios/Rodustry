--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/TreeElement.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a node's fields with a method's name have the suffix Field.

-- A tree element where each node has an icon, element, and child nodes.
--
-- The preferred size of the tree is determined by the preferred size of the elements for the expanded nodes.
--
-- ChangeEvent is fired when the selected node changes.
-- @author Nathan Sweet
--
-- The translation:
-- - The statics that go through a Seq of nodes share their names with methods, so they are functions of this module's.
-- - A node's children and hoverable are childrenField and hoverableField. remove(node) and remove() are one, the tree's too:
--   without a node it's Element's, which removes the tree itself.
local Class = require("../../../java/Class")
local ClickListener = require("../event/ClickListener")
local Color = require("../../graphics/Color")
local Core = require("../../Core")
local Draw = require("../../graphics/g2d/Draw")
local Element = require("../Element")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Selection = require("../utils/Selection")
local Seq = require("../../struct/Seq")
local WidgetGroup = require("./layout/WidgetGroup")

local f32, max, toInt = Num.f32, Num.max, Num.toInt
local floor = math.floor

local TreeElement: any = setmetatable({}, WidgetGroup)
TreeElement.__index = TreeElement
TreeElement.__newindex = Element.__newindex

export type TreeElement = any

local TreeElementNode: any = {}
TreeElementNode.__index = TreeElementNode
TreeElementNode.__newindex = Element.__newindex
TreeElement.TreeElementNode = TreeElementNode

export type TreeElementNode = any

-- The style for a TreeElement: the drawables plus and minus, and over, selection and background, which may be nil.
-- @author Nathan Sweet
local TreeStyle: any = {}
TreeStyle.__index = TreeStyle
TreeElement.TreeStyle = TreeStyle

-- new(), new(plus, minus, selection), and new(style), which copies those three alone, as upstream's.
function TreeStyle.new(plus: any, minus: any, selection: any): any
	local self: any = setmetatable({}, TreeStyle)
	if plus ~= nil and getmetatable(plus) == TreeStyle then
		self.plus = plus.plus
		self.minus = plus.minus
		self.selection = plus.selection
	else
		self.plus = plus
		self.minus = minus
		self.selection = selection
	end
	return self
end
Class.define(TreeStyle, {
	name = "arc.scene.ui.TreeElement$TreeStyle",
	kind = "class",
	make = "0",
	opaque = true,
})
table.freeze(TreeStyle)

local function raise(message: string): never
	error(`IllegalArgumentException: {message}`, 0)
end

-- (float)Math.round(float).
local function round(x: number): number
	return f32(toInt(floor(x + 0.5)))
end

-- Upstream's always answers false, so an expanded node is added whatever is expanded in it.
local function findExpandedObjects(nodes: any, objects: any): boolean
	for i = 0, nodes.size - 1 do
		local node = nodes:get(i)
		if node.expanded and not findExpandedObjects(node.childrenField, objects) then
			objects:add(node.object)
		end
	end
	return false
end

local function findNode(nodes: any, object: any): any
	for i = 0, nodes.size - 1 do
		local node = nodes:get(i)
		if Obj.equals(object, node.object) then
			return node
		end
	end
	for i = 0, nodes.size - 1 do
		local found = findNode(nodes:get(i).childrenField, object)
		if found ~= nil then
			return found
		end
	end
	return nil
end

local function collapseAll(nodes: any)
	for i = 0, nodes.size - 1 do
		local node = nodes:get(i)
		node:setExpanded(false)
		collapseAll(node.childrenField)
	end
end

local function expandAll(nodes: any)
	for i = 0, nodes.size - 1 do
		nodes:get(i):expandAll()
	end
end

local function initialize(self: any)
	local clickListener = ClickListener.new()
	self.clickListener = clickListener

	function clickListener.clicked(own: any, _event: any, x: number, y: number)
		local selection = self.selection
		local node = self:getNodeAt(y)
		if node == nil then
			return
		end
		if node ~= self:getNodeAt(own:getTouchDownY()) then
			return
		end
		if selection:getMultiple() and selection:hasItems() and Core.input:shift() then
			-- Select range (shift).
			if self.rangeStart == nil then
				self.rangeStart = node
			end
			local rangeStart = self.rangeStart
			if not Core.input:ctrl() then
				selection:clear()
			end
			local start, finish = rangeStart.element.y, node.element.y
			if start > finish then
				self:selectNodes(self.rootNodes, finish, start)
			else
				self:selectNodes(self.rootNodes, start, finish)
				selection:items():orderedItems():reverse()
			end

			selection:fireChangeEvent()
			self.rangeStart = rangeStart
			return
		end
		if node:hasChildren() and (not selection:getMultiple() or not Core.input:ctrl()) then
			-- Toggle expanded.
			local rowX = node.element.x
			if node.icon ~= nil then
				rowX = f32(rowX - f32(self.iconSpacingRight + node.icon:getMinWidth()))
			end
			if x < rowX then
				node:setExpanded(not node.expanded)
				return
			end
		end
		if not node:isSelectable() then
			return
		end
		selection:choose(node)
		if not selection:isEmpty() then
			self.rangeStart = node
		end
	end

	function clickListener.mouseMoved(_: any, _event: any, _x: number, y: number): boolean
		self:setOverNode(self:getNodeAt(y))
		return false
	end

	function clickListener.exit(own: any, event: any, x: number, y: number, pointer: number, toActor: any)
		ClickListener.exit(own, event, x, y, pointer, toActor)
		if toActor == nil or not toActor:isDescendantOf(self) then
			self:setOverNode(nil)
		end
	end

	self:addListener(clickListener)
end

-- style: the scene's if it's left out.
function TreeElement.construct(self: any, style: any)
	WidgetGroup.construct(self)
	self.rootNodes = Seq.new()
	self.ySpacing, self.iconSpacingLeft, self.iconSpacingRight, self.padding = 4, 2, 2, 0
	self.indentSpacing = 0
	self.overNode, self.rangeStart = nil, nil
	self.leftColumnWidth, self.prefWidth, self.prefHeight = 0, 0, 0
	self.sizeInvalid = true
	self.foundNode = nil

	local selection = Selection.new()
	function selection.changed(own: any)
		local size = own:size()
		if size == 0 then
			self.rangeStart = nil
		elseif size == 1 then
			self.rangeStart = own:first()
		end
	end
	self.selection = selection
	selection:setActor(self)
	selection:setMultiple(true)
	self:setStyle(if style == nil then Core.scene:getStyle(TreeStyle) else style)
	initialize(self)
end

function TreeElement.new(style: any): TreeElement
	local self = setmetatable({}, TreeElement)
	TreeElement.construct(self, style)
	return self
end

function TreeElement.add(self: TreeElement, node: TreeElementNode)
	self:insert(self.rootNodes.size, node)
end

function TreeElement.insert(self: TreeElement, index: number, node: TreeElementNode)
	self:remove(node)
	node.parent = nil
	self.rootNodes:insert(index, node)
	node:addToTree(self)
	self:invalidateHierarchy()
end

-- remove(node). remove() is Element's: removes this tree from its parent.
function TreeElement.remove(self: TreeElement, node: TreeElementNode?): boolean?
	if node == nil then
		return WidgetGroup.remove(self)
	end
	if node.parent ~= nil then
		node.parent:remove(node)
		return nil
	end
	self.rootNodes:remove(node, true)
	node:removeFromTree(self)
	self:invalidateHierarchy()
	return nil
end

-- Removes all tree nodes.
function TreeElement.clearChildren(self: TreeElement)
	WidgetGroup.clearChildren(self)
	self:setOverNode(nil)
	self.rootNodes:clear()
	self.selection:clear()
end

function TreeElement.getNodes(self: TreeElement): any
	return self.rootNodes
end

function TreeElement.invalidate(self: TreeElement)
	WidgetGroup.invalidate(self)
	self.sizeInvalid = true
end

local function computeNodes(self: any, nodes: any, indent: number)
	local ySpacing = self.ySpacing
	local spacing = f32(self.iconSpacingLeft + self.iconSpacingRight)
	for i = 0, nodes.size - 1 do
		local node = nodes:get(i)
		local rowWidth = f32(indent + self.iconSpacingRight)
		local element = node.element
		rowWidth = f32(rowWidth + element:getPrefWidth())
		node.height = element:getPrefHeight()
		element:pack()
		if node.icon ~= nil then
			rowWidth = f32(rowWidth + f32(spacing + node.icon:getMinWidth()))
			node.height = max(node.height, node.icon:getMinHeight())
		end
		self.prefWidth = max(self.prefWidth, rowWidth)
		self.prefHeight = f32(self.prefHeight - f32(node.height + ySpacing))
		if node.expanded then
			computeNodes(self, node.childrenField, f32(indent + self.indentSpacing))
		end
	end
end

local function computeSize(self: any)
	local style = self.style
	self.sizeInvalid = false
	self.prefWidth = max(style.plus:getMinWidth(), style.minus:getMinWidth())
	self.prefHeight = self:getHeight()
	self.leftColumnWidth = 0
	computeNodes(self, self.rootNodes, self.indentSpacing)
	self.leftColumnWidth = f32(self.leftColumnWidth + f32(self.iconSpacingLeft + self.padding))
	self.prefWidth = f32(self.prefWidth + f32(self.leftColumnWidth + self.padding))
	self.prefHeight = f32(self:getHeight() - self.prefHeight)
end

local function layoutNodes(self: any, nodes: any, indent: number, y: number): number
	local ySpacing = self.ySpacing
	for i = 0, nodes.size - 1 do
		local node = nodes:get(i)
		local x = indent
		if node.icon ~= nil then
			x = f32(x + node.icon:getMinWidth())
		end
		y = f32(y - node:getHeight())
		node.element:setPosition(x, y)
		y = f32(y - ySpacing)
		if node.expanded then
			y = layoutNodes(self, node.childrenField, f32(indent + self.indentSpacing), y)
		end
	end
	return y
end

function TreeElement.layout(self: TreeElement)
	if self.sizeInvalid then
		computeSize(self)
	end
	layoutNodes(
		self,
		self.rootNodes,
		f32(f32(self.leftColumnWidth + self.indentSpacing) + self.iconSpacingRight),
		f32(self:getHeight() - f32(self.ySpacing / 2))
	)
end

-- Draws selection, icons, and expand icons.
local function drawNodes(self: any, nodes: any, indent: number)
	local style = self.style
	local x, y = self.x, self.y
	local ySpacing = self.ySpacing
	for i = 0, nodes.size - 1 do
		local node = nodes:get(i)
		local element = node.element

		local over = nil
		if self.selection:contains(node) and style.selection ~= nil then
			over = style.selection
		elseif node == self.overNode and style.over ~= nil and node.hoverableField then
			over = style.over
		end
		if over ~= nil then
			over:draw(x, f32(f32(y + element.y) - f32(ySpacing / 2)), self:getWidth(), f32(node.height + ySpacing))
		end

		local icon = node.icon
		if icon ~= nil then
			local iconY = f32(element.y + round(f32(f32(node.height - icon:getMinHeight()) / 2)))
			Draw.color(element.color)
			icon:draw(
				f32(f32(f32(x + element.x) - self.iconSpacingRight) - icon:getMinWidth()),
				f32(y + iconY),
				icon:getMinWidth(),
				icon:getMinHeight()
			)
			Draw.color(Color.white)
		end

		if not node:hasChildren() then
			continue
		end

		Draw.color(self.color)
		local expandIcon = if node.expanded then style.minus else style.plus
		local iconY = f32(element.y + round(f32(f32(node.height - expandIcon:getMinHeight()) / 2)))
		expandIcon:draw(
			f32(f32(x + indent) - self.iconSpacingLeft),
			f32(y + iconY),
			expandIcon:getMinWidth(),
			expandIcon:getMinHeight()
		)
		if node.expanded then
			drawNodes(self, node.childrenField, f32(indent + self.indentSpacing))
		end
	end
end

function TreeElement.draw(self: TreeElement)
	self:drawBackground()
	local color = self.color
	Draw.color(color.r, color.g, color.b, f32(color.a * self.parentAlpha))
	drawNodes(self, self.rootNodes, self.leftColumnWidth)
	WidgetGroup.draw(self) -- Draw elements.
end

-- Called to draw the background. Default implementation draws the style background drawable.
function TreeElement.drawBackground(self: TreeElement)
	local background = self.style.background
	if background ~= nil then
		local color = self.color
		Draw.color(color.r, color.g, color.b, f32(color.a * self.parentAlpha))
		background:draw(self.x, self.y, self:getWidth(), self:getHeight())
	end
end

local function nodeAt(self: any, nodes: any, y: number, rowY: number): number
	local ySpacing = self.ySpacing
	for i = 0, nodes.size - 1 do
		local node = nodes:get(i)
		local height = node.height
		rowY = f32(rowY - f32(node:getHeight() - height)) -- Node subclass may increase getHeight.
		if y >= f32(f32(rowY - height) - ySpacing) and y < rowY then
			self.foundNode = node
			return -1
		end
		rowY = f32(rowY - f32(height + ySpacing))
		if node.expanded then
			rowY = nodeAt(self, node.childrenField, y, rowY)
			if rowY == -1 then
				return -1
			end
		end
	end
	return rowY
end

-- May be nil.
function TreeElement.getNodeAt(self: TreeElement, y: number): TreeElementNode?
	self.foundNode = nil
	nodeAt(self, self.rootNodes, y, self:getHeight())
	return self.foundNode
end

function TreeElement.selectNodes(self: TreeElement, nodes: any, low: number, high: number)
	local i = 0
	local n = nodes.size
	while i < n do
		local node = nodes:get(i)
		i += 1
		if node.element.y < low then
			break
		end
		if not node:isSelectable() then
			continue
		end
		if node.element.y <= high then
			self.selection:add(node)
		end
		if node.expanded then
			self:selectNodes(node.childrenField, low, high)
		end
	end
end

function TreeElement.getSelection(self: TreeElement): any
	return self.selection
end

function TreeElement.getStyle(self: TreeElement): any
	return self.style
end

function TreeElement.setStyle(self: TreeElement, style: any)
	self.style = style
	self.indentSpacing = f32(max(style.plus:getMinWidth(), style.minus:getMinWidth()) + self.iconSpacingLeft)
end

function TreeElement.getRootNodes(self: TreeElement): any
	return self.rootNodes
end

-- May be nil.
function TreeElement.getOverNode(self: TreeElement): TreeElementNode?
	return self.overNode
end

-- overNode: may be nil.
function TreeElement.setOverNode(self: TreeElement, overNode: TreeElementNode?)
	self.overNode = overNode
end

-- May be nil.
function TreeElement.getOverObject(self: TreeElement): any
	if self.overNode == nil then
		return nil
	end
	return self.overNode:getObject()
end

-- Sets the amount of horizontal space between the nodes and the left/right edges of the tree.
function TreeElement.setPadding(self: TreeElement, padding: number)
	self.padding = padding
end

-- Returns the amount of horizontal space for indentation level.
function TreeElement.getIndentSpacing(self: TreeElement): number
	return self.indentSpacing
end

function TreeElement.getYSpacing(self: TreeElement): number
	return self.ySpacing
end

-- Sets the amount of vertical space between nodes.
function TreeElement.setYSpacing(self: TreeElement, ySpacing: number)
	self.ySpacing = ySpacing
end

-- Sets the amount of horizontal space between the node elements and icons.
function TreeElement.setIconSpacing(self: TreeElement, left: number, right: number)
	self.iconSpacingLeft = left
	self.iconSpacingRight = right
end

function TreeElement.getPrefWidth(self: TreeElement): number
	if self.sizeInvalid then
		computeSize(self)
	end
	return self.prefWidth
end

function TreeElement.getPrefHeight(self: TreeElement): number
	if self.sizeInvalid then
		computeSize(self)
	end
	return self.prefHeight
end

function TreeElement.findExpandedObjects(self: TreeElement, objects: any)
	findExpandedObjects(self.rootNodes, objects)
end

-- TreeElement's and a node's.
local function restoreExpandedObjects(self: any, objects: any)
	for i = 0, objects.size - 1 do
		local node = self:findNode(objects:get(i))
		if node ~= nil then
			node:setExpanded(true)
			node:expandTo()
		end
	end
end
TreeElement.restoreExpandedObjects = restoreExpandedObjects

-- Returns the node with the specified object, or nil.
function TreeElement.findNode(self: TreeElement, object: any): TreeElementNode?
	if object == nil then
		raise("object cannot be null.")
	end
	return findNode(self.rootNodes, object)
end

function TreeElement.collapseAll(self: TreeElement)
	collapseAll(self.rootNodes)
end

function TreeElement.expandAll(self: TreeElement)
	expandAll(self.rootNodes)
end

-- Returns the click listener the tree uses for clicking on nodes and the over node.
function TreeElement.getClickListener(self: TreeElement): any
	return self.clickListener
end

function TreeElementNode.construct(self: any, element: any)
	if element == nil then
		raise("element cannot be null.")
	end
	self.childrenField = Seq.new(0)
	self.childProvider = nil
	self.element = element
	self.parent = nil
	self.selectable = true
	self.hoverableField = true
	self.expanded = false
	self.icon = nil
	self.height = 0
	self.object = nil
end

function TreeElementNode.new(element: any): TreeElementNode
	local self = setmetatable({}, TreeElementNode)
	TreeElementNode.construct(self, element)
	return self
end

-- Asks the provider for the children it hasn't given yet.
local function provide(self: any)
	if self.childProvider ~= nil then
		self.childProvider(function(node: any)
			self:add(node)
		end)
		self.childProvider = nil
	end
end

-- Adds a child node provider that only gets called on-demand: it's given a function that adds a node.
-- Returns this.
function TreeElementNode.children(self: TreeElementNode, provider: ((TreeElementNode) -> ()) -> ()): TreeElementNode
	self.childProvider = provider
	return self
end

function TreeElementNode.hoverable(self: TreeElementNode, hover: boolean): TreeElementNode
	self.hoverableField = hover
	return self
end

function TreeElementNode.hasChildren(self: TreeElementNode): boolean
	return self.childProvider ~= nil or self.childrenField.size > 0
end

-- Called to add the element to the tree when the node's parent is expanded.
function TreeElementNode.addToTree(self: TreeElementNode, tree: TreeElement)
	tree:addChild(self.element)
	if not self.expanded then
		return
	end

	provide(self)

	local children = self.childrenField
	for i = 0, children.size - 1 do
		children:get(i):addToTree(tree)
	end
end

-- Called to remove the element from the tree when the node's parent is collapsed.
function TreeElementNode.removeFromTree(self: TreeElementNode, tree: TreeElement)
	tree:removeChild(self.element)
	if not self.expanded then
		return
	end
	local children = self.childrenField
	for i = 0, children.size - 1 do
		children:get(i):removeFromTree(tree)
	end
end

function TreeElementNode.add(self: TreeElementNode, node: TreeElementNode): TreeElementNode
	self:insert(self.childrenField.size, node)
	return self
end

function TreeElementNode.addAll(self: TreeElementNode, nodes: any): TreeElementNode
	for i = 0, nodes.size - 1 do
		self:insert(self.childrenField.size, nodes:get(i))
	end
	return self
end

function TreeElementNode.insert(self: TreeElementNode, index: number, node: TreeElementNode)
	node.parent = self
	self.childrenField:insert(index, node)
	self:updateChildren()
end

-- remove(): removes this node from its tree or its parent. remove(node): removes a child.
function TreeElementNode.remove(self: TreeElementNode, node: TreeElementNode?)
	if node == nil then
		local tree = self:getTree()
		if tree ~= nil then
			tree:remove(self)
		elseif self.parent ~= nil then
			self.parent:remove(self)
		end
		return
	end
	self.childrenField:remove(node, true)
	if not self.expanded then
		return
	end
	local tree = self:getTree()
	if tree == nil then
		return
	end
	node:removeFromTree(tree)
	if self.childrenField.size == 0 then
		self.expanded = false
	end
end

function TreeElementNode.removeAll(self: TreeElementNode)
	local tree = self:getTree()
	local children = self.childrenField
	if tree ~= nil then
		for i = 0, children.size - 1 do
			children:get(i):removeFromTree(tree)
		end
	end
	children:clear()
end

-- Returns the tree this node is currently in, or nil.
function TreeElementNode.getTree(self: TreeElementNode): TreeElement?
	local parent = self.element.parent
	return if Obj.instanceOf(parent, TreeElement) then parent else nil
end

function TreeElementNode.isExpanded(self: TreeElementNode): boolean
	return self.expanded
end

function TreeElementNode.setExpanded(self: TreeElementNode, expanded: boolean)
	if expanded == self.expanded then
		return
	end
	if expanded then
		provide(self)
	end
	self.expanded = expanded
	local children = self.childrenField
	if children.size == 0 then
		return
	end
	local tree = self:getTree()
	if tree == nil then
		return
	end
	for i = 0, children.size - 1 do
		if expanded then
			children:get(i):addToTree(tree)
		else
			children:get(i):removeFromTree(tree)
		end
	end
	tree:invalidateHierarchy()
end

-- If the children order is changed, updateChildren() must be called.
function TreeElementNode.getChildren(self: TreeElementNode): any
	return self.childrenField
end

function TreeElementNode.updateChildren(self: TreeElementNode)
	if not self.expanded then
		return
	end
	local tree = self:getTree()
	if tree == nil then
		return
	end
	local children = self.childrenField
	for i = 0, children.size - 1 do
		children:get(i):addToTree(tree)
	end
end

-- May be nil.
function TreeElementNode.getParent(self: TreeElementNode): TreeElementNode?
	return self.parent
end

function TreeElementNode.getObject(self: TreeElementNode): any
	return self.object
end

-- Sets an application specific object for this node.
function TreeElementNode.setObject(self: TreeElementNode, object: any)
	self.object = object
end

function TreeElementNode.getIcon(self: TreeElementNode): any
	return self.icon
end

-- Sets an icon that will be drawn to the left of the element.
function TreeElementNode.setIcon(self: TreeElementNode, icon: any)
	self.icon = icon
end

function TreeElementNode.getLevel(self: TreeElementNode): number
	local level = 0
	local current = self
	repeat
		level += 1
		current = current:getParent()
	until current == nil
	return level
end

-- Returns this node or the child node with the specified object, or nil.
function TreeElementNode.findNode(self: TreeElementNode, object: any): TreeElementNode?
	if object == nil then
		raise("object cannot be null.")
	end
	if Obj.equals(object, self.object) then
		return self
	end
	return findNode(self.childrenField, object)
end

-- Collapses all nodes under and including this node.
function TreeElementNode.collapseAll(self: TreeElementNode)
	self:setExpanded(false)
	collapseAll(self.childrenField)
end

-- Expands all nodes under and including this node.
function TreeElementNode.expandAll(self: TreeElementNode)
	self:setExpanded(true)
	if self.childrenField.size > 0 then
		expandAll(self.childrenField)
	end
end

-- Expands all parent nodes of this node.
function TreeElementNode.expandTo(self: TreeElementNode)
	local node = self.parent
	while node ~= nil do
		node:setExpanded(true)
		node = node.parent
	end
end

function TreeElementNode.isSelectable(self: TreeElementNode): boolean
	return self.selectable
end

function TreeElementNode.setSelectable(self: TreeElementNode, selectable: boolean)
	self.selectable = selectable
end

function TreeElementNode.findExpandedObjects(self: TreeElementNode, objects: any)
	if self.expanded and not findExpandedObjects(self.childrenField, objects) then
		objects:add(self.object)
	end
end

TreeElementNode.restoreExpandedObjects = restoreExpandedObjects

-- Returns the height of the node as calculated for layout. A subclass may override and increase the returned height to
-- create a blank space in the tree above the node, eg for a separator.
function TreeElementNode.getHeight(self: TreeElementNode): number
	return self.height
end
Class.define(TreeElementNode, {
	name = "arc.scene.ui.TreeElement$TreeElementNode",
	kind = "class",
	opaque = true,
})
table.freeze(TreeElementNode)

Class.define(TreeElement, {
	name = "arc.scene.ui.TreeElement",
	kind = "class",
	super = "arc.scene.ui.layout.WidgetGroup",
	make = "0",
	opaque = true,
})
return table.freeze(TreeElement) :: any
