--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/layout/Collapser.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: setCollapsed(Boolp) is setCollapsedBoolp.

-- A group that holds one table, which it can fold away, at once or over a while.
--
-- The translation: setCollapsed(Boolp) and setCollapsed(boolean, Boolp) are setCollapsedBoolp. The two constructors are one.
local Action = require("../../Action")
local Class = require("../../../../java/Class")
local Draw = require("../../../graphics/g2d/Draw")
local Element = require("../../Element")
local Num = require("../../../../java/Num")
local Touchable = require("../../event/Touchable")
local WidgetGroup = require("./WidgetGroup")

local f32 = Num.f32

local Collapser: any = setmetatable({}, WidgetGroup)
Collapser.__index = Collapser
Collapser.__newindex = Element.__newindex

export type Collapser = any

local CollapseAction: any = setmetatable({}, Action)
CollapseAction.__index = CollapseAction

function CollapseAction.act(self: any, delta: number): boolean
	local c = self.collapser
	local step = f32(f32(delta * c.table:getPrefHeight()) / c.seconds)
	if c.collapsed then
		c.currentHeight = f32(c.currentHeight - step)
		if c.currentHeight <= 0 then
			c.currentHeight = 0
			c.actionRunning = false
		end
	else
		c.currentHeight = f32(c.currentHeight + step)
		if c.currentHeight > c.table:getPrefHeight() then
			c.currentHeight = c.table:getPrefHeight()
			c.actionRunning = false
		end
	end

	c:invalidateHierarchy()
	return not c.actionRunning
end

local function updateTouchable(self: Collapser)
	self.touchableField = if self.collapsed then Touchable.disabled else Touchable.enabled
end

function Collapser.construct(self: any, content: any, collapsed: boolean)
	WidgetGroup.construct(self)
	self.collapsedFunc = nil
	self.autoAnimate = false
	self.enforceMinSize = false
	self.actionRunning = false
	self.currentHeight = 0
	self.seconds = f32(0.4)
	self.collapseAction = setmetatable({ collapser = self }, CollapseAction) :: any
	Action.construct(self.collapseAction)

	local cons: any = nil
	if type(content) == "function" then
		-- Required here, since Table's module needs this one's to be there first.
		cons = content
		content = (require :: any)("./Table").new()
	end
	self.table = content
	self.collapsed = collapsed
	self:setTransform(true)

	updateTouchable(self)
	self:addChild(content)
	if cons ~= nil then
		cons(content)
	end
end

-- new(cons, collapsed): a table for cons to fill. new(table, collapsed).
function Collapser.new(content: any, collapsed: boolean): Collapser
	local self = setmetatable({}, Collapser)
	Collapser.construct(self, content, collapsed)
	return self
end

function Collapser.setDuration(self: Collapser, seconds: number): Collapser
	self.seconds = f32(seconds)
	return self
end

-- setCollapsedBoolp(collapsed), and setCollapsedBoolp(autoAnimate, collapsed): folds whenever the function says so.
function Collapser.setCollapsedBoolp(self: Collapser, a: any, b: (() -> boolean)?): Collapser
	if b == nil then
		self.collapsedFunc = a
	else
		self.collapsedFunc = b
		self.autoAnimate = a
	end
	return self
end

-- With no argument, animated, as setCollapsed(boolean) is.
function Collapser.toggle(self: Collapser, animated: boolean?)
	self:setCollapsed(not self:isCollapsed(), animated)
end

-- Animated, if withAnimation is left out.
function Collapser.setCollapsed(self: Collapser, collapse: boolean, withAnimation: boolean?)
	self.collapsed = collapse
	updateTouchable(self)

	if self.table == nil then
		return
	end

	self.actionRunning = true

	if withAnimation == nil or withAnimation then
		self:addAction(self.collapseAction)
	else
		if collapse then
			self.currentHeight = 0
			self.collapsed = true
		else
			self.currentHeight = self.table:getPrefHeight()
			self.collapsed = false
		end

		self.actionRunning = false
		self:invalidateHierarchy()
	end
end

function Collapser.isCollapsed(self: Collapser): boolean
	return self.collapsed
end

function Collapser.setEnforceMinSize(self: Collapser, enforceMinSize: boolean): Collapser
	self.enforceMinSize = enforceMinSize
	return self
end

function Collapser.draw(self: Collapser)
	if self.currentHeight > 1 then
		Draw.flush()
		if self:clipBegin(self.x, self.y, self:getWidth(), self.currentHeight) then
			WidgetGroup.draw(self)
			Draw.flush()
			self:clipEnd()
		end
	end
end

function Collapser.act(self: Collapser, delta: number)
	WidgetGroup.act(self, delta)

	if self.collapsedFunc ~= nil then
		local col = self.collapsedFunc()
		if col ~= self.collapsed then
			self:setCollapsed(col, self.autoAnimate)
		end
	end
end

function Collapser.layout(self: Collapser)
	if self.table == nil then
		return
	end

	self.table:setBounds(0, 0, self:getWidth(), self:getHeight())

	if not self.actionRunning then
		if self.collapsed then
			self.currentHeight = 0
		else
			self.currentHeight = self.table:getPrefHeight()
		end
	end
end

function Collapser.getPrefWidth(self: Collapser): number
	return if self.table == nil then 0 else self.table:getPrefWidth()
end

function Collapser.getPrefHeight(self: Collapser): number
	if self.table == nil then
		return 0
	end

	if not self.actionRunning then
		if self.collapsed then
			return 0
		else
			return self.table:getPrefHeight()
		end
	end

	return self.currentHeight
end

function Collapser.setTable(self: Collapser, content: any)
	self.table = content
	self:clearChildren()
	self:addChild(content)
end

function Collapser.getMinWidth(self: Collapser): number
	return if self.enforceMinSize then WidgetGroup.getMinWidth(self) else 0
end

function Collapser.getMinHeight(self: Collapser): number
	return if self.enforceMinSize then WidgetGroup.getMinHeight(self) else 0
end

function Collapser.childrenChanged(self: Collapser)
	WidgetGroup.childrenChanged(self)
	if self:getChildren().size > 1 then
		error("ArcRuntimeException: Only one actor can be added to CollapsibleWidget", 0)
	end
end

Class.define(Collapser, {
	name = "arc.scene.ui.layout.Collapser",
	kind = "class",
	super = "arc.scene.ui.layout.WidgetGroup",
	opaque = true,
})

return table.freeze(Collapser) :: any
