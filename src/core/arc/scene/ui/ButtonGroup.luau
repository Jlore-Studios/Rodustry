--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/ButtonGroup.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads that take arrays are renamed.

-- Manages a group of buttons to enforce a minimum and maximum number of checked buttons. This enables "radio button"
-- functionality and more. A button may only be in one group at a time.
--
-- The canCheck() method can be overridden to control if a button check or uncheck is allowed.
-- @author Nathan Sweet
--
-- The translation: add(T...) is addAll(buttons), and remove(T...) removeAll(buttons).
local Class = require("../../../java/Class")
local Obj = require("../../../java/Obj")
local Seq = require("../../struct/Seq")
local TextButton = require("./TextButton")

local ButtonGroup: any = {}
ButtonGroup.__index = ButtonGroup

export type ButtonGroup = any

local function raise(message: string): never
	error(`IllegalArgumentException: {message}`, 0)
end

-- new(), and new(buttons).
function ButtonGroup.new(buttons: { any }?): ButtonGroup
	local self: any = setmetatable({}, ButtonGroup)
	self.buttons = Seq.new()
	self.checkedButtons = Seq.new(1)
	self.minCheckCount = 0
	self.maxCheckCount = 1
	self.uncheckLast = true
	self.lastChecked = nil
	if buttons ~= nil then
		self:addAll(buttons)
	end
	self.minCheckCount = 1
	return self
end

function ButtonGroup.add(self: ButtonGroup, button: any)
	if button == nil then
		raise("button cannot be null.")
	end
	button.buttonGroup = nil
	local shouldCheck = button:isChecked() or self.buttons.size < self.minCheckCount
	button:setChecked(false)
	button.buttonGroup = self
	self.buttons:add(button)
	button:setChecked(shouldCheck)
end

function ButtonGroup.addAll(self: ButtonGroup, buttons: { any })
	if buttons == nil then
		raise("buttons cannot be null.")
	end
	for _, button in buttons do
		self:add(button)
	end
end

function ButtonGroup.remove(self: ButtonGroup, button: any)
	if button == nil then
		raise("button cannot be null.")
	end
	button.buttonGroup = nil
	self.buttons:remove(button, true)
	self.checkedButtons:remove(button, true)
end

function ButtonGroup.removeAll(self: ButtonGroup, buttons: { any })
	if buttons == nil then
		raise("buttons cannot be null.")
	end
	for _, button in buttons do
		self:remove(button)
	end
end

function ButtonGroup.clear(self: ButtonGroup)
	self.buttons:clear()
	self.checkedButtons:clear()
end

-- Called when a button is checked or unchecked. If overridden, generally changing button checked states should not be done
-- from within this method.
-- Returns true if the new state should be allowed.
function ButtonGroup.canCheck(self: ButtonGroup, button: any, newState: boolean): boolean
	if button.isCheckedField == newState then
		return false
	end

	local checkedButtons = self.checkedButtons
	if not newState then
		-- Keep button checked to enforce minCheckCount.
		if checkedButtons.size <= self.minCheckCount then
			return false
		end
		checkedButtons:remove(button, true)
	else
		-- Keep button unchecked to enforce maxCheckCount.
		if self.maxCheckCount ~= -1 and checkedButtons.size >= self.maxCheckCount then
			if self.uncheckLast then
				local old = self.minCheckCount
				self.minCheckCount = 0
				self.lastChecked:setChecked(false)
				self.minCheckCount = old
			else
				return false
			end
		end
		checkedButtons:add(button)
		self.lastChecked = button
	end

	return true
end

-- Sets all buttons' isChecked() to false, regardless of setMinCheckCount().
function ButtonGroup.uncheckAll(self: ButtonGroup)
	local old = self.minCheckCount
	self.minCheckCount = 0
	local buttons = self.buttons
	for i = 0, buttons.size - 1 do
		buttons:get(i):setChecked(false)
	end
	self.minCheckCount = old
end

-- The first checked button, or nil.
function ButtonGroup.getChecked(self: ButtonGroup): any
	if self.checkedButtons.size > 0 then
		return self.checkedButtons:get(0)
	end
	return nil
end

-- Sets the first TextButton with the specified text to checked.
function ButtonGroup.setChecked(self: ButtonGroup, text: string)
	if text == nil then
		raise("text cannot be null.")
	end
	local buttons = self.buttons
	for i = 0, buttons.size - 1 do
		local button = buttons:get(i)
		if Obj.instanceOf(button, TextButton) and button:getText() == text then
			button:setChecked(true)
			return
		end
	end
end

-- The first checked button index, or -1.
function ButtonGroup.getCheckedIndex(self: ButtonGroup): number
	if self.checkedButtons.size > 0 then
		return self.buttons:indexOf(self.checkedButtons:get(0), true)
	end
	return -1
end

function ButtonGroup.getAllChecked(self: ButtonGroup): any
	return self.checkedButtons
end

function ButtonGroup.getButtons(self: ButtonGroup): any
	return self.buttons
end

-- Sets the minimum number of buttons that must be checked. Default is 1.
function ButtonGroup.setMinCheckCount(self: ButtonGroup, minCheckCount: number)
	self.minCheckCount = minCheckCount
end

-- Sets the maximum number of buttons that can be checked. Set to -1 for no maximum. Default is 1.
function ButtonGroup.setMaxCheckCount(self: ButtonGroup, maxCheckCount: number)
	self.maxCheckCount = if maxCheckCount == 0 then -1 else maxCheckCount
end

-- If true, when the maximum number of buttons are checked and an additional button is checked, the last button to be
-- checked is unchecked so that the maximum is not exceeded. If false, additional buttons beyond the maximum are not allowed
-- to be checked. Default is true.
function ButtonGroup.setUncheckLast(self: ButtonGroup, uncheckLast: boolean)
	self.uncheckLast = uncheckLast
end

Class.define(ButtonGroup, {
	name = "arc.scene.ui.ButtonGroup",
	kind = "class",
	make = "0",
	opaque = true,
})
return table.freeze(ButtonGroup) :: any
