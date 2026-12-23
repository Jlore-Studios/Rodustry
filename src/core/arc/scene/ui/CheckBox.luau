--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/CheckBox.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, and the field image is imageField.

-- A checkbox is a button that contains an image indicating the checked or unchecked state and a label.
-- @author Nathan Sweet
--
-- Upstream's has a style of its own beside TextButton's private one. They are always the same, so they are one here.
local Align = require("../../util/Align")
local Class = require("../../../java/Class")
local Core = require("../../Core")
local Element = require("../Element")
local Image = require("./Image")
local Obj = require("../../../java/Obj")
local Scaling = require("../../util/Scaling")
local TextButton = require("./TextButton")

local TextButtonStyle = TextButton.TextButtonStyle

local CheckBox: any = setmetatable({}, TextButton)
CheckBox.__index = CheckBox
CheckBox.__newindex = Element.__newindex

export type CheckBox = any

-- The style for a select box, see CheckBox.
-- @author Nathan Sweet
--
-- Its fields are the drawables checkboxOn and checkboxOff, and checkboxOver, checkboxOnDisabled, checkboxOffDisabled and
-- checkboxOnOver, which may be nil.
local CheckBoxStyle: any = setmetatable({}, TextButtonStyle)
CheckBoxStyle.__index = CheckBoxStyle
CheckBox.CheckBoxStyle = CheckBoxStyle

function CheckBoxStyle.new(): any
	local self = setmetatable({}, CheckBoxStyle)
	TextButtonStyle.construct(self)
	return self
end
Class.define(CheckBoxStyle, {
	name = "arc.scene.ui.CheckBox$CheckBoxStyle",
	kind = "class",
	super = "arc.scene.ui.TextButton$TextButtonStyle",
	make = "0",
	opaque = true,
})
table.freeze(CheckBoxStyle)

-- (self, text), in the scene's style, and (self, text, style).
function CheckBox.construct(self: any, text: string?, style: any)
	if style == nil then
		style = Core.scene:getStyle(CheckBoxStyle)
	end
	TextButton.construct(self, text, style)
	self:clearChildren()
	local label = self:getLabel()
	self.imageField = Image.new(style.checkboxOff, Scaling.stretch)
	self.imageCell = self:add(self.imageField)
	self:add(label):padLeft(4):get():setWrap(false)
	label:setAlignment(Align.left)
	self:setSize(self:getPrefWidth(), self:getPrefHeight())
end

function CheckBox.new(text: string?, style: any): CheckBox
	local self = setmetatable({}, CheckBox)
	CheckBox.construct(self, text, style)
	return self
end

function CheckBox.setStyle(self: CheckBox, style: any)
	if style == nil or not Obj.instanceOf(style, CheckBoxStyle) then
		error("IllegalArgumentException: style must be a CheckBoxStyle.", 0)
	end
	TextButton.setStyle(self, style)
end

function CheckBox.draw(self: CheckBox)
	local style = self.textStyle
	local checked = self.isCheckedField
	local checkbox = nil
	if self:isDisabled() then
		if checked and style.checkboxOnDisabled ~= nil then
			checkbox = style.checkboxOnDisabled
		else
			checkbox = style.checkboxOffDisabled
		end
	end
	if checkbox == nil then
		if checked and self:isOver() and style.checkboxOnOver ~= nil then
			checkbox = style.checkboxOnOver
		elseif checked and style.checkboxOn ~= nil then
			checkbox = style.checkboxOn
		elseif self:isOver() and style.checkboxOver ~= nil and not self:isDisabled() then
			checkbox = style.checkboxOver
		else
			checkbox = style.checkboxOff
		end
	end
	self.imageField:setDrawable(checkbox)
	TextButton.draw(self)
end

function CheckBox.getImage(self: CheckBox): any
	return self.imageField
end

function CheckBox.getImageCell(self: CheckBox): any
	return self.imageCell
end

Class.define(CheckBox, {
	name = "arc.scene.ui.CheckBox",
	kind = "class",
	super = "arc.scene.ui.TextButton",
	opaque = true,
})
return table.freeze(CheckBox) :: any
