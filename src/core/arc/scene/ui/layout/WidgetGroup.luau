--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/layout/WidgetGroup.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the two constructors are one.

-- A Group that participates in layout and provides a minimum, preferred, and maximum size.
--
-- The default preferred size of a widget group is 0 and this is almost always overridden by a subclass. The default
-- minimum size returns the preferred size, so a subclass may choose to return 0 for minimum size if it wants to allow
-- itself to be sized smaller than the preferred size. The default maximum size is 0, which means no maximum size.
--
-- A widget group's mutator methods should call invalidate() or invalidateHierarchy() as needed. By default,
-- invalidateHierarchy is called when child widgets are added and removed.
-- @author Nathan Sweet
--
-- The translation: upstream's has a needsLayout and a layoutEnabled of its own beside Element's. It overrides every method
-- that reads Element's, so they are one here.
local Element = require("../../Element")
local Group = require("../../Group")

local WidgetGroup: any = setmetatable({}, Group)
WidgetGroup.__index = WidgetGroup
WidgetGroup.__newindex = Element.__newindex

export type WidgetGroup = any

function WidgetGroup.construct(self: any, actors: { any }?)
	Group.construct(self)
	if actors ~= nil then
		for _, actor in actors do
			self:addChild(actor)
		end
	end
end

-- new(), and new(actors): a widget group containing the specified actors.
function WidgetGroup.new(actors: { any }?): WidgetGroup
	local self = setmetatable({}, WidgetGroup)
	WidgetGroup.construct(self, actors)
	return self
end

function WidgetGroup.getMinWidth(self: WidgetGroup): number
	return self:getPrefWidth()
end

function WidgetGroup.getMinHeight(self: WidgetGroup): number
	return self:getPrefHeight()
end

function WidgetGroup.getPrefWidth(_self: WidgetGroup): number
	return 0
end

function WidgetGroup.getPrefHeight(_self: WidgetGroup): number
	return 0
end

function WidgetGroup.setLayoutEnabled(self: WidgetGroup, enabled: boolean)
	if self.layoutEnabled == enabled then
		return
	end
	self.layoutEnabled = enabled
	local children = self:getChildren()
	local i, n = 0, children.size
	while i < n do
		children:get(i):setLayoutEnabled(enabled)
		i += 1
	end
end

function WidgetGroup.validate(self: WidgetGroup)
	if not self.layoutEnabled then
		return
	end

	local parent = self.parent
	if self.fillParent and parent ~= nil then
		local parentWidth = parent:getWidth()
		local parentHeight = parent:getHeight()

		if self:getWidth() ~= parentWidth or self:getHeight() ~= parentHeight then
			self:setWidth(parentWidth)
			self:setHeight(parentHeight)
			self:invalidate()
		end
	end

	if not self.needsLayoutField then
		return
	end
	self.needsLayoutField = false
	self:layout()
end

-- Returns true if the widget's layout has been invalidated.
function WidgetGroup.needsLayout(self: WidgetGroup): boolean
	return self.needsLayoutField
end

function WidgetGroup.invalidate(self: WidgetGroup)
	self.needsLayoutField = true
end

function WidgetGroup.invalidateHierarchy(self: WidgetGroup)
	self:invalidate()
	local parent = self.parent
	if parent ~= nil then
		parent:invalidateHierarchy()
	end
end

function WidgetGroup.childrenChanged(self: WidgetGroup)
	self:invalidateHierarchy()
end

function WidgetGroup.sizeChanged(self: WidgetGroup)
	self:invalidate()
end

function WidgetGroup.pack(self: WidgetGroup)
	self:setSize(self:getPrefWidth(), self:getPrefHeight())
	self:validate()
	-- Some situations require another layout. Eg, a wrapped label doesn't know its pref height until it knows its width, so
	-- it calls invalidateHierarchy() in layout() if its pref height has changed.
	if self.needsLayoutField then
		self:setSize(self:getPrefWidth(), self:getPrefHeight())
		self:validate()
	end
end

function WidgetGroup.setFillParent(self: WidgetGroup, fillParent: boolean)
	self.fillParent = fillParent
end

function WidgetGroup.layout(_self: WidgetGroup) end

-- If this method is overridden, the super method or validate() should be called to ensure the widget group is laid out.
function WidgetGroup.draw(self: WidgetGroup)
	self:validate()
	Group.draw(self)
end

return table.freeze(WidgetGroup) :: any
