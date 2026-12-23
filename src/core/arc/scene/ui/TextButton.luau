--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/TextButton.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, and two fields are renamed.

-- A button with a child Label to display text.
-- @author Nathan Sweet
--
-- The translation:
-- - The field label is labelField, as Table has a method of that name.
-- - Upstream's has a style of its own beside Button's private one, here textStyle: the one it was made with, where
--   Button's is a copy, until setStyle gives both the same.
local Align = require("../../util/Align")
local Button = require("./Button")
local Class = require("../../../java/Class")
local Color = require("../../graphics/Color")
local Core = require("../../Core")
local Element = require("../Element")
local Label = require("./Label")
local Obj = require("../../../java/Obj")

local ButtonStyle = Button.ButtonStyle
local LabelStyle = Label.LabelStyle

local TextButton: any = setmetatable({}, Button)
TextButton.__index = TextButton
TextButton.__newindex = Element.__newindex

export type TextButton = any

-- The style for a text button, see TextButton.
-- @author Nathan Sweet
--
-- Its colors may all be nil: fontColor, downFontColor, overFontColor, checkedFontColor, checkedOverFontColor and
-- disabledFontColor.
local TextButtonStyle: any = setmetatable({}, ButtonStyle)
TextButtonStyle.__index = TextButtonStyle
TextButton.TextButtonStyle = TextButtonStyle

local function copied(color: any): any
	return if color == nil then nil else Color.new(color)
end

-- (self), (self, up, down, checked, font), and (self, style), which copies it: its checkedOverFontColor becomes the copy's
-- checkedFontColor, as upstream's does.
function TextButtonStyle.construct(self: any, up: any, down: any, checked: any, font: any)
	ButtonStyle.construct(self, up, down, checked)
	if up ~= nil and Obj.instanceOf(up, TextButtonStyle) then
		local style = up
		self.font = style.font
		self.fontColor = copied(style.fontColor)
		self.downFontColor = copied(style.downFontColor)
		self.overFontColor = copied(style.overFontColor)
		self.checkedFontColor = copied(style.checkedOverFontColor or style.checkedFontColor)
		self.disabledFontColor = copied(style.disabledFontColor)
	else
		self.font = font
	end
end

function TextButtonStyle.new(...: any): any
	local self = setmetatable({}, TextButtonStyle)
	TextButtonStyle.construct(self, ...)
	return self
end
Class.define(TextButtonStyle, {
	name = "arc.scene.ui.TextButton$TextButtonStyle",
	kind = "class",
	super = "arc.scene.ui.Button$ButtonStyle",
	make = "0",
	opaque = true,
})
table.freeze(TextButtonStyle)

-- Whether the style is a CheckBox's. Required here, since CheckBox's module needs this one's to be there first.
local function isCheckBoxStyle(style: any): boolean
	return Obj.instanceOf(style, (require :: any)("./CheckBox").CheckBoxStyle)
end

-- (self, text), in the scene's style, and (self, text, style).
function TextButton.construct(self: any, text: string?, style: any)
	if style == nil then
		style = Core.scene:getStyle(TextButtonStyle)
	end
	Button.construct(self)
	self:setStyle(if isCheckBoxStyle(style) then style else TextButtonStyle.new(style))
	self.textStyle = style
	local label = Label.new(text, LabelStyle.new(style.font, style.fontColor))
	self.labelField = label
	label:setAlignment(Align.center)
	self:add(label):grow():wrap()
	self:setSize(self:getPrefWidth(), self:getPrefHeight())
end

function TextButton.new(text: string?, style: any): TextButton
	local self = setmetatable({}, TextButton)
	TextButton.construct(self, text, style)
	return self
end

function TextButton.getStyle(self: TextButton): any
	return self.textStyle
end

function TextButton.setStyle(self: TextButton, style: any)
	if style == nil then
		error("NullPointerException: style cannot be null", 0)
	elseif not Obj.instanceOf(style, TextButtonStyle) then
		error("IllegalArgumentException: style must be a TextButtonStyle.", 0)
	end
	Button.setStyle(self, style)
	self.textStyle = style
	local label = self.labelField
	if label ~= nil then
		local labelStyle = label:getStyle()
		labelStyle.font = style.font
		labelStyle.fontColor = style.fontColor
		label:setStyle(labelStyle)
	end
end

function TextButton.draw(self: TextButton)
	local style = self.textStyle
	local fontColor
	if self:isDisabled() and style.disabledFontColor ~= nil then
		fontColor = style.disabledFontColor
	elseif self:isPressed() and style.downFontColor ~= nil then
		fontColor = style.downFontColor
	elseif self.isCheckedField and style.checkedFontColor ~= nil then
		fontColor = if self:isOver() and style.checkedOverFontColor ~= nil
			then style.checkedOverFontColor
			else style.checkedFontColor
	elseif self:isOver() and style.overFontColor ~= nil then
		fontColor = style.overFontColor
	else
		fontColor = style.fontColor
	end
	if fontColor ~= nil then
		self.labelField:getStyle().fontColor = fontColor
	end
	Button.draw(self)
end

function TextButton.getLabel(self: TextButton): any
	return self.labelField
end

function TextButton.getLabelCell(self: TextButton): any
	return self:getCell(self.labelField)
end

function TextButton.getText(self: TextButton): string
	return self.labelField:getText()
end

function TextButton.setText(self: TextButton, text: string?)
	self.labelField:setText(text)
end

Class.define(TextButton, {
	name = "arc.scene.ui.TextButton",
	kind = "class",
	super = "arc.scene.ui.Button",
	opaque = true,
})
return table.freeze(TextButton) :: any
