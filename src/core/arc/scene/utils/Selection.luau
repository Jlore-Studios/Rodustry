--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/utils/Selection.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Manages selected objects. Optionally fires a ChangeEvent on an element. Selection changes can be vetoed via the event's
-- cancel().
-- @author Nathan Sweet
--
-- The translation:
-- - The field isDisabled is isDisabledField, as a method has its name.
-- - Upstream's changed() is what a subclass overrides: a function of the instance's here.
-- - choose() clears its snapshot in a finally there. Here an error in a listener leaves it to the next snapshot.
local ChangeListener = require("../event/ChangeListener")
local Class = require("../../../java/Class")
local Core = require("../../Core")
local OrderedSet = require("../../struct/OrderedSet")
local Pools = require("../../util/pooling/Pools")

local ChangeEvent = ChangeListener.ChangeEvent

local Selection: any = {}
Selection.__index = Selection

export type Selection = any

local function check(item: any)
	if item == nil then
		error("IllegalArgumentException: item cannot be null.", 0)
	end
end

function Selection.construct(self: any)
	self.selected = OrderedSet.new()
	self.old = OrderedSet.new()
	self.isDisabledField = false
	self.multiple = false
	self.required = false
	self.lastSelected = nil
	self.element = nil
	self.toggle = false
	self.programmaticChangeEvents = true
end

function Selection.new(): Selection
	local self = setmetatable({}, Selection)
	Selection.construct(self)
	return self
end

-- element: an element to fire ChangeEvent on when the selection changes, or nil.
function Selection.setActor(self: Selection, element: any)
	self.element = element
end

-- What choose() does between its snapshot and its cleanup.
local function choose(self: any, item: any)
	local selected = self.selected
	if (self.toggle or (not self.required and selected.size == 1) or Core.input:ctrl()) and selected:contains(item) then
		if self.required and selected.size == 1 then
			return
		end
		selected:remove(item)
		self.lastSelected = nil
	else
		local modified = false
		if not self.multiple or (not self.toggle and not Core.input:ctrl()) then
			if selected.size == 1 and selected:contains(item) then
				return
			end
			modified = selected.size > 0
			selected:clear()
		end
		if not selected:add(item) and not modified then
			return
		end
		self.lastSelected = item
	end
	if self:fireChangeEvent() then
		self:revert()
	else
		self:changed()
	end
end

-- Selects or deselects the specified item based on how the selection is configured, whether ctrl is currently pressed, etc.
-- This is typically invoked by user interaction.
function Selection.choose(self: Selection, item: any)
	check(item)
	if self.isDisabledField then
		return
	end
	self:snapshot()
	choose(self, item)
	self:cleanup()
end

function Selection.hasItems(self: Selection): boolean
	return self.selected.size > 0
end

function Selection.isEmpty(self: Selection): boolean
	return self.selected.size == 0
end

function Selection.size(self: Selection): number
	return self.selected.size
end

function Selection.items(self: Selection): any
	return self.selected
end

-- Returns the first selected item, or nil.
function Selection.first(self: Selection): any
	return if self.selected.size == 0 then nil else self.selected:first()
end

function Selection.snapshot(self: Selection)
	self.old:clear()
	self.old:addAllOrderedSet(self.selected)
end

function Selection.revert(self: Selection)
	self.selected:clear()
	self.selected:addAllOrderedSet(self.old)
end

function Selection.cleanup(self: Selection)
	self.old:clear(32)
end

-- Sets the selection to only the specified item.
function Selection.set(self: Selection, item: any)
	check(item)
	local selected = self.selected
	if selected.size == 1 and selected:first() == item then
		return
	end
	self:snapshot()
	selected:clear()
	selected:add(item)
	if self.programmaticChangeEvents and self:fireChangeEvent() then
		self:revert()
	else
		self.lastSelected = item
		self:changed()
	end
	self:cleanup()
end

function Selection.setAll(self: Selection, items: any)
	local selected = self.selected
	local added = false
	self:snapshot()
	self.lastSelected = nil
	selected:clear()
	for i = 0, items.size - 1 do
		local item = items:get(i)
		check(item)
		if selected:add(item) then
			added = true
		end
	end
	if added then
		if self.programmaticChangeEvents and self:fireChangeEvent() then
			self:revert()
		elseif items.size > 0 then
			self.lastSelected = items:peek()
			self:changed()
		end
	end
	self:cleanup()
end

-- Adds the item to the selection.
function Selection.add(self: Selection, item: any)
	check(item)
	if not self.selected:add(item) then
		return
	end
	if self.programmaticChangeEvents and self:fireChangeEvent() then
		self.selected:remove(item)
	else
		self.lastSelected = item
		self:changed()
	end
end

function Selection.addAll(self: Selection, items: any)
	local added = false
	self:snapshot()
	for i = 0, items.size - 1 do
		local item = items:get(i)
		check(item)
		if self.selected:add(item) then
			added = true
		end
	end
	if added then
		if self.programmaticChangeEvents and self:fireChangeEvent() then
			self:revert()
		else
			self.lastSelected = items:peek()
			self:changed()
		end
	end
	self:cleanup()
end

function Selection.remove(self: Selection, item: any)
	check(item)
	if not self.selected:remove(item) then
		return
	end
	if self.programmaticChangeEvents and self:fireChangeEvent() then
		self.selected:add(item)
	else
		self.lastSelected = nil
		self:changed()
	end
end

function Selection.removeAll(self: Selection, items: any)
	local removed = false
	self:snapshot()
	for i = 0, items.size - 1 do
		local item = items:get(i)
		check(item)
		if self.selected:remove(item) then
			removed = true
		end
	end
	if removed then
		if self.programmaticChangeEvents and self:fireChangeEvent() then
			self:revert()
		else
			self.lastSelected = nil
			self:changed()
		end
	end
	self:cleanup()
end

function Selection.clear(self: Selection)
	if self.selected.size == 0 then
		return
	end
	self:snapshot()
	self.selected:clear()
	if self.programmaticChangeEvents and self:fireChangeEvent() then
		self:revert()
	else
		self.lastSelected = nil
		self:changed()
	end
	self:cleanup()
end

-- Called after the selection changes. The default implementation does nothing.
function Selection.changed(_self: Selection) end

-- Fires a change event on the selection's element, if any. Called internally when the selection changes, depending on
-- setProgrammaticChangeEvents().
-- Returns true if the change should be undone.
function Selection.fireChangeEvent(self: Selection): boolean
	if self.element == nil then
		return false
	end
	local changeEvent = Pools.obtain(ChangeEvent, ChangeEvent.new)
	local cancelled = self.element:fire(changeEvent)
	Pools.free(changeEvent)
	return cancelled
end

function Selection.contains(self: Selection, item: any): boolean
	return item ~= nil and self.selected:contains(item)
end

-- Makes a best effort to return the last item selected, else returns an arbitrary item or nil if the selection is empty.
function Selection.getLastSelected(self: Selection): any
	if self.lastSelected ~= nil then
		return self.lastSelected
	elseif self.selected.size > 0 then
		return self.selected:first()
	end
	return nil
end

function Selection.iterator(self: Selection): any
	return self.selected:iterator()
end

function Selection.__iter(self: Selection): any
	return self.selected:__iter()
end

-- A Seq of what's selected, or array with it added.
function Selection.toArray(self: Selection, array: any?): any
	return self.selected:iterator():toSeq(array)
end

function Selection.isDisabled(self: Selection): boolean
	return self.isDisabledField
end

-- If true, prevents choose() from changing the selection. Default is false.
function Selection.setDisabled(self: Selection, isDisabled: boolean)
	self.isDisabledField = isDisabled
end

function Selection.getToggle(self: Selection): boolean
	return self.toggle
end

-- If true, prevents choose() from clearing the selection. Default is false.
function Selection.setToggle(self: Selection, toggle: boolean)
	self.toggle = toggle
end

function Selection.getMultiple(self: Selection): boolean
	return self.multiple
end

-- If true, allows choose() to select multiple items. Default is false.
function Selection.setMultiple(self: Selection, multiple: boolean)
	self.multiple = multiple
end

function Selection.getRequired(self: Selection): boolean
	return self.required
end

-- If true, prevents choose() from selecting none. Default is false.
function Selection.setRequired(self: Selection, required: boolean)
	self.required = required
end

-- If false, only choose() will fire a change event. Default is true.
function Selection.setProgrammaticChangeEvents(self: Selection, programmaticChangeEvents: boolean)
	self.programmaticChangeEvents = programmaticChangeEvents
end

function Selection.toString(self: Selection): string
	return self.selected:toString()
end

Class.define(Selection, {
	name = "arc.scene.utils.Selection",
	kind = "class",
	interfaces = { "arc.scene.utils.Disableable", "java.lang.Iterable" },
	make = "0",
	opaque = true,
})
return table.freeze(Selection) :: any
