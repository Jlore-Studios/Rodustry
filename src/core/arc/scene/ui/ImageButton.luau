--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/ImageButton.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, which looks at its arguments.

-- A button with a child Image to display an image. This is useful when the button must be larger than the image and the
-- image centered on the button. If the image is the size of the button, a Button without any children can be used, where
-- the ButtonStyle's up, down, and checked nine patches define the image.
-- @author Nathan Sweet
--
-- The translation: upstream's has a style of its own beside Button's private one. They are always the same, so they are one
-- here.
local Button = require("./Button")
local Class = require("../../../java/Class")
local Core = require("../../Core")
local Element = require("../Element")
local Image = require("./Image")
local Obj = require("../../../java/Obj")
local Scaling = require("../../util/Scaling")
local TextureRegion = require("../../graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../style/TextureRegionDrawable")

local ImageButton: any = setmetatable({}, Button)
ImageButton.__index = ImageButton
ImageButton.__newindex = Element.__newindex

export type ImageButton = any

-- The style for an image button, see ImageButton.
-- @author Nathan Sweet
--
-- Its fields may all be nil: imageUp, imageDown, imageOver, imageChecked, imageCheckedOver and imageDisabled, drawables, and
-- imageUpColor, imageCheckedColor, imageDownColor, imageOverColor and imageDisabledColor.
local ButtonStyle = Button.ButtonStyle
local ImageButtonStyle: any = setmetatable({}, ButtonStyle)
ImageButtonStyle.__index = ImageButtonStyle
ImageButton.ImageButtonStyle = ImageButtonStyle

-- (self), (self, up, down, checked, imageUp, imageDown, imageChecked), and (self, style), which copies it.
function ImageButtonStyle.construct(
	self: any,
	up: any,
	down: any,
	checked: any,
	imageUp: any,
	imageDown: any,
	imageChecked: any
)
	ButtonStyle.construct(self, up, down, checked)
	if up ~= nil and Obj.instanceOf(up, ImageButtonStyle) then
		local style = up
		self.imageUp = style.imageUp
		self.imageDown = style.imageDown
		self.imageOver = style.imageOver
		self.imageChecked = style.imageChecked
		self.imageCheckedOver = style.imageCheckedOver
		self.imageDisabled = style.imageDisabled
		self.imageUpColor = style.imageUpColor
		self.imageDownColor = style.imageDownColor
		self.imageOverColor = style.imageOverColor
		self.imageCheckedColor = style.imageCheckedColor
		self.imageDisabledColor = style.imageDisabledColor
	else
		self.imageUp = imageUp
		self.imageDown = imageDown
		self.imageChecked = imageChecked
	end
end

function ImageButtonStyle.new(...: any): any
	local self = setmetatable({}, ImageButtonStyle)
	ImageButtonStyle.construct(self, ...)
	return self
end
Class.define(ImageButtonStyle, {
	name = "arc.scene.ui.ImageButton$ImageButtonStyle",
	kind = "class",
	super = "arc.scene.ui.Button$ButtonStyle",
	make = "0",
	opaque = true,
})
table.freeze(ImageButtonStyle)

-- With a style alone.
local function construct(self: any, style: any)
	Button.construct(self, style)
	local image = Image.new()
	self.imageField = image
	image:setScaling(Scaling.fit)
	self:add(image)
	self:setStyle(style)
	self:setSize(self:getPrefWidth(), self:getPrefHeight())
end

-- A copy of a style with this image up.
local function showing(style: any, imageUp: any): any
	local copy = ImageButtonStyle.new(style)
	copy.imageUp = imageUp
	return copy
end

-- (self): the scene's style. (self, style). (self, icon, style), and (self, icon), in the scene's style: icon is a Drawable
-- or a TextureRegion. (self, imageUp, imageDown, imageChecked): drawables, without a background.
function ImageButton.construct(self: any, ...: any)
	local a, b, c = ...
	local count = select("#", ...)
	if count == 0 then
		construct(self, Core.scene:getStyle(ImageButtonStyle))
	elseif a ~= nil and Obj.instanceOf(a, ImageButtonStyle) then
		construct(self, a)
	elseif b ~= nil and Obj.instanceOf(b, ImageButtonStyle) then
		construct(self, b)
		self:setStyle(showing(b, if Obj.instanceOf(a, TextureRegion) then TextureRegionDrawable.new(a) else a))
	elseif count == 1 and Obj.instanceOf(a, TextureRegion) then
		local style = Core.scene:getStyle(ImageButtonStyle)
		construct(self, style)
		self:setStyle(showing(style, TextureRegionDrawable.new(a)))
	elseif count == 1 then
		construct(self, ImageButtonStyle.new(nil, nil, nil, a))
		self:setStyle(showing(Core.scene:getStyle(ImageButtonStyle), a))
	else
		construct(self, ImageButtonStyle.new(nil, nil, nil, a, b, c))
	end
end

function ImageButton.new(...: any): ImageButton
	local self = setmetatable({}, ImageButton)
	ImageButton.construct(self, ...)
	return self
end

function ImageButton.setStyle(self: ImageButton, style: any)
	if style == nil or not Obj.instanceOf(style, ImageButtonStyle) then
		error("IllegalArgumentException: style must be an ImageButtonStyle.", 0)
	end
	Button.setStyle(self, style)
	if self.imageField ~= nil then
		self:updateImage()
	end
end

function ImageButton.replaceImage(self: ImageButton, element: any)
	self:getImageCell():setElement(element)
	self:addChild(element)
	self.imageField:remove()
end

-- Updates the Image with the appropriate Drawable from the style before it is drawn.
function ImageButton.updateImage(self: ImageButton)
	local style = self.style
	local image = self.imageField
	local drawable = nil
	if self:isDisabled() and style.imageDisabled ~= nil then
		drawable = style.imageDisabled
	elseif self:isPressed() and style.imageDown ~= nil then
		drawable = style.imageDown
	elseif self.isCheckedField and style.imageChecked ~= nil then
		drawable = if style.imageCheckedOver ~= nil and self:isOver()
			then style.imageCheckedOver
			else style.imageChecked
	elseif self:isOver() and style.imageOver ~= nil then
		drawable = style.imageOver
	elseif style.imageUp ~= nil then
		drawable = style.imageUp
	end

	local color = image.color

	if self.isDisabledField and style.imageDisabledColor ~= nil then
		color = style.imageDisabledColor
	elseif self:isPressed() and style.imageDownColor ~= nil then
		color = style.imageDownColor
	elseif self:isChecked() and style.imageCheckedColor ~= nil then
		color = style.imageCheckedColor
	elseif self:isOver() and style.imageOverColor ~= nil then
		color = style.imageOverColor
	elseif style.imageUpColor ~= nil then
		color = style.imageUpColor
	end

	image:setDrawable(drawable)
	image:setColor(color)
end

function ImageButton.draw(self: ImageButton)
	self:updateImage()
	Button.draw(self)
end

function ImageButton.getImage(self: ImageButton): any
	return self.imageField
end

function ImageButton.getImageCell(self: ImageButton): any
	return self:getCell(self.imageField) or self:getCells():first()
end

function ImageButton.resizeImage(self: ImageButton, size: number)
	self:getImageCell():size(size)
end

Class.define(ImageButton, {
	name = "arc.scene.ui.ImageButton",
	kind = "class",
	super = "arc.scene.ui.Button",
	make = "0",
	opaque = true,
})
return table.freeze(ImageButton) :: any
