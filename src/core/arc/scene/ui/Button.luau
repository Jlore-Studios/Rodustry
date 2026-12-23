--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/Button.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, and overloads are renamed.

-- A button is a Table with a checked state and additional style fields for pressed, unpressed, and checked. Each time a
-- button is clicked, the checked state is toggled. Being a table, a button can contain any other actors.
--
-- The button's padding is set to the background drawable's padding when the background changes, overwriting any padding
-- set manually. Padding can still be set on the button's table cells.
--
-- ChangeEvent is fired when the button is clicked. Cancelling the event will restore the checked button state to what is
-- was previously.
--
-- The preferred size of the button is determined by the background and the button contents.
-- @author Nathan Sweet
--
-- The translation:
-- - The fields isChecked and isDisabled are isCheckedField and isDisabledField, as methods have their names.
-- - setDisabled(Boolp) is setDisabledBoolp, and setChecked(boolean, boolean) setChecked with its second argument.
-- - ButtonStyle's fields may all be nil but the offsets.
local ChangeListener = require("../event/ChangeListener")
local Class = require("../../../java/Class")
local ClickListener = require("../event/ClickListener")
local Core = require("../../Core")
local Element = require("../Element")
local HandCursorListener = require("../event/HandCursorListener")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Pools = require("../../util/pooling/Pools")
local Style = require("../style/Style")
local Table = require("./layout/Table")
local Touchable = require("../event/Touchable")
local Vec2 = require("../../math/geom/Vec2")

local max = Num.max
local ChangeEvent = ChangeListener.ChangeEvent

local Button: any = setmetatable({}, Table)
Button.__index = Button
Button.__newindex = Element.__newindex

export type Button = any

-- The style for a button, see Button.
-- @author mzechner
local ButtonStyle: any = setmetatable({}, Style)
ButtonStyle.__index = ButtonStyle
Button.ButtonStyle = ButtonStyle

-- (self), (self, up, down, checked), and (self, style), which copies it.
function ButtonStyle.construct(self: any, up: any, down: any, checked: any)
	self.pressedOffsetX, self.pressedOffsetY = 0, 0
	self.unpressedOffsetX, self.unpressedOffsetY = 0, 0
	self.checkedOffsetX, self.checkedOffsetY = 0, 0
	if up ~= nil and Obj.instanceOf(up, ButtonStyle) then
		local style = up
		self.up = style.up
		self.down = style.down
		self.over = style.over
		self.checked = style.checked
		self.checkedOver = style.checkedOver
		self.disabled = style.disabled
		self.pressedOffsetX = style.pressedOffsetX
		self.pressedOffsetY = style.pressedOffsetY
		self.unpressedOffsetX = style.unpressedOffsetX
		self.unpressedOffsetY = style.unpressedOffsetY
		self.checkedOffsetX = style.checkedOffsetX
		self.checkedOffsetY = style.checkedOffsetY
	else
		self.up = up
		self.down = down
		self.checked = checked
	end
end

function ButtonStyle.new(up: any, down: any, checked: any): any
	local self = setmetatable({}, ButtonStyle)
	ButtonStyle.construct(self, up, down, checked)
	return self
end
Class.define(ButtonStyle, {
	name = "arc.scene.ui.Button$ButtonStyle",
	kind = "class",
	super = "arc.scene.style.Style",
	make = "0",
	opaque = true,
})
table.freeze(ButtonStyle)

local function initialize(self: any)
	self.isCheckedField = false
	self.isDisabledField = false
	self.buttonGroup = nil
	self.disabledProvider = nil
	self.programmaticChangeEvents = false

	self.touchableField = Touchable.enabled
	local clickListener = ClickListener.new()
	self.clickListener = clickListener
	function clickListener.clicked()
		if self:isDisabled() then
			return
		end
		self:setChecked(not self.isCheckedField, true)
	end
	self:addListener(clickListener)
	self:addListener(HandCursorListener.new())
end

-- Sets the background to the style's, for the button's state.
local function setStyleBackground(self: any)
	local style = self.style
	local background
	if self:isPressed() and not self:isDisabled() then
		background = if style.down == nil then style.up else style.down
	else
		if self:isDisabled() and style.disabled ~= nil then
			background = style.disabled
		elseif self.isCheckedField and style.checked ~= nil then
			background = if self:isOver() and style.checkedOver ~= nil then style.checkedOver else style.checked
		elseif self:isOver() and style.over ~= nil then
			background = style.over
		else
			background = style.up
		end
	end
	self:setBackground(background)
end

-- (self): a button without setting the style or size. At least a style must be set before using this button. (self,
-- style). (self, up, down, checked): drawables, of which any may be left out but the first.
function Button.construct(self: any, a: any, down: any, checked: any)
	Table.construct(self)
	initialize(self)
	if a == nil and down == nil and checked == nil then
		self.style = Core.scene:getStyle(ButtonStyle)
		setStyleBackground(self)
		return
	end
	self:setStyle(if Obj.instanceOf(a, ButtonStyle) then a else ButtonStyle.new(a, down, checked))
	self:setSize(self:getPrefWidth(), self:getPrefHeight())
end

function Button.new(a: any, down: any, checked: any): Button
	local self = setmetatable({}, Button)
	Button.construct(self, a, down, checked)
	return self
end

function Button.act(self: Button, delta: number)
	Table.act(self, delta)

	if self.disabledProvider ~= nil then
		self:setDisabled(self.disabledProvider())
	end
end

-- Toggles the checked state. This method changes the checked state, which fires a ChangeEvent (if programmatic change
-- events are enabled), so can be used to simulate a button click.
function Button.toggle(self: Button)
	self:setChecked(not self.isCheckedField)
end

function Button.isChecked(self: Button): boolean
	return self.isCheckedField
end

-- fireEvent: whether to fire a ChangeEvent, and programmaticChangeEvents if left out.
function Button.setChecked(self: Button, isChecked: boolean, fireEvent: boolean?)
	if fireEvent == nil then
		fireEvent = self.programmaticChangeEvents
	end
	if self.isCheckedField == isChecked then
		return
	end
	local buttonGroup = self.buttonGroup
	if buttonGroup ~= nil and not buttonGroup:canCheck(self, isChecked) then
		return
	end
	self.isCheckedField = isChecked

	if fireEvent then
		local changeEvent = Pools.obtain(ChangeEvent, ChangeEvent.new)
		if self:fire(changeEvent) then
			self.isCheckedField = not isChecked
		end
		Pools.free(changeEvent)
	end
end

function Button.isPressed(self: Button): boolean
	return self.clickListener:isVisualPressed()
end

function Button.isOver(self: Button): boolean
	return self.clickListener:isOver()
end

function Button.getClickListener(self: Button): any
	return self.clickListener
end

function Button.isDisabled(self: Button): boolean
	return self.isDisabledField
end

function Button.setDisabledBoolp(self: Button, prov: (() -> boolean)?)
	self.disabledProvider = prov
end

-- When true, the button will not toggle isChecked() when clicked and will not fire a ChangeEvent.
function Button.setDisabled(self: Button, isDisabled: boolean)
	self.isDisabledField = isDisabled
end

function Button.childrenPressed(self: Button): boolean
	local b = false
	local v = Vec2.new()

	self:forEach(function(element)
		element:stageToLocalCoordinates(v:set(Core.input:mouseX(), Core.input:mouseY()))
		if Obj.instanceOf(element, Button) and element:getClickListener():isOver(element, v.x, v.y) then
			b = true
		end
	end)

	return b
end

-- If false, setChecked(boolean) and toggle() will not fire ChangeEvent, event will be fired only when user clicked the
-- button.
function Button.setProgrammaticChangeEvents(self: Button, programmaticChangeEvents: boolean)
	self.programmaticChangeEvents = programmaticChangeEvents
end

-- Returns the button's style. Modifying the returned style may not have an effect until setStyle() is called.
function Button.getStyle(self: Button): any
	return self.style
end

function Button.setStyle(self: Button, style: any)
	if style == nil then
		error("IllegalArgumentException: style cannot be null.", 0)
	end
	self.style = style

	setStyleBackground(self)
end

-- May be nil.
function Button.getButtonGroup(self: Button): any
	return self.buttonGroup
end

function Button.draw(self: Button)
	self:validate()

	local isDisabled = self:isDisabled()
	local isPressed = self:isPressed()
	local isChecked = self:isChecked()
	local isOver = self:isOver()

	local style = self.style
	local background = nil
	if isDisabled and style.disabled ~= nil then
		background = style.disabled
	elseif isPressed and style.down ~= nil then
		background = style.down
	elseif isChecked and style.checked ~= nil then
		background = if style.checkedOver ~= nil and isOver then style.checkedOver else style.checked
	elseif isOver and style.over ~= nil then
		background = style.over
	elseif style.up ~= nil then
		background = style.up
	end

	self:setBackground(background)

	local offsetX, offsetY
	if isPressed and not isDisabled then
		offsetX = style.pressedOffsetX
		offsetY = style.pressedOffsetY
	elseif isChecked and not isDisabled then
		offsetX = style.checkedOffsetX
		offsetY = style.checkedOffsetY
	else
		offsetX = style.unpressedOffsetX
		offsetY = style.unpressedOffsetY
	end

	local children = self:getChildren()
	local i = 0
	while i < children.size do
		children:get(i):moveBy(offsetX, offsetY)
		i += 1
	end
	Table.draw(self)
	i = 0
	while i < children.size do
		children:get(i):moveBy(-offsetX, -offsetY)
		i += 1
	end

	local stage = self:getScene()
	if stage ~= nil and stage:getActionsRequestRendering() and isPressed ~= self.clickListener:isPressed() then
		Core.graphics:requestRendering()
	end
end

function Button.getPrefWidth(self: Button): number
	local width = Table.getPrefWidth(self)
	local style = self.style
	if style.up ~= nil then
		width = max(width, style.up:getMinWidth())
	end
	if style.down ~= nil then
		width = max(width, style.down:getMinWidth())
	end
	if style.checked ~= nil then
		width = max(width, style.checked:getMinWidth())
	end
	return width
end

function Button.getPrefHeight(self: Button): number
	local height = Table.getPrefHeight(self)
	local style = self.style
	if style.up ~= nil then
		height = max(height, style.up:getMinHeight())
	end
	if style.down ~= nil then
		height = max(height, style.down:getMinHeight())
	end
	if style.checked ~= nil then
		height = max(height, style.checked:getMinHeight())
	end
	return height
end

function Button.getMinWidth(self: Button): number
	return self:getPrefWidth()
end

function Button.getMinHeight(self: Button): number
	return self:getPrefHeight()
end

Class.define(Button, {
	name = "arc.scene.ui.Button",
	kind = "class",
	super = "arc.scene.ui.layout.Table",
	interfaces = { "arc.scene.utils.Disableable" },
	make = "0",
	opaque = true,
})
return table.freeze(Button) :: any
