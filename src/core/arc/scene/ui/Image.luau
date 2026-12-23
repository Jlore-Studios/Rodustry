--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/ui/Image.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, which looks at its arguments.

-- Displays a Drawable, scaled various way within the widgets bounds. The preferred size is the min size of the drawable.
-- Only when using a TextureRegionDrawable will the actor's scale, rotation, and origin be used when drawing.
-- @author Nathan Sweet
local Align = require("../../util/Align")
local Class = require("../../../java/Class")
local Color = require("../../graphics/Color")
local Core = require("../../Core")
local Draw = require("../../graphics/g2d/Draw")
local Element = require("../Element")
local NinePatch = require("../../graphics/g2d/NinePatch")
local NinePatchDrawable = require("../style/NinePatchDrawable")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Scaling = require("../../util/Scaling")
local Texture = require("../../graphics/Texture")
local TextureRegion = require("../../graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../style/TextureRegionDrawable")
local TransformDrawable = require("../style/TransformDrawable")

local band = bit32.band
local f32, toInt = Num.f32, Num.toInt
local LEFT, RIGHT, TOP, BOTTOM = Align.left, Align.right, Align.top, Align.bottom

local Image: any = setmetatable({}, Element)
Image.__index = Image
Image.__newindex = Element.__newindex

export type Image = any

-- What an image shows, given a Drawable, or what one is made of.
local function drawableOf(from: any): any
	if from == nil then
		return nil
	elseif Texture.instanceOf(from) then
		return TextureRegionDrawable.new(TextureRegion.new(from))
	elseif Obj.instanceOf(from, TextureRegion) then
		return TextureRegionDrawable.new(from)
	elseif Obj.instanceOf(from, NinePatch) then
		return NinePatchDrawable.new(from)
	end
	return from
end

-- (self): with no region or patch, stretched, and aligned center. (self, from): from is a Drawable, a TextureRegion, a
-- NinePatch or a Texture, and may be nil. (self, drawable, color). (self, drawable, scaling, align), aligned center if
-- it's left out.
function Image.construct(self: any, ...: any)
	local from, b, align = ...
	if select("#", ...) == 0 then
		local atlas = Core.atlas :: any
		from = if atlas:has("whiteui") then atlas:find("whiteui") else atlas:find("white")
	end
	local tinted = b ~= nil and Obj.instanceOf(b, Color)

	Element.construct(self)
	self.imageX = 0
	self.imageY = 0
	self.imageWidth = 0
	self.imageHeight = 0
	self.drawable = nil

	self:setDrawable(drawableOf(from))
	self.scaling = if b == nil or tinted then Scaling.stretch else b
	self.align = align or Align.center
	self:setSize(self:getPrefWidth(), self:getPrefHeight())

	if tinted then
		self:setColor(b)
	end
end

function Image.new(...: any): Image
	local self = setmetatable({}, Image)
	Image.construct(self, ...)
	return self
end

function Image.layout(self: Image)
	local drawable = self.drawable
	if drawable == nil then
		return
	end

	local regionWidth = drawable:getMinWidth()
	local regionHeight = drawable:getMinHeight()
	local width = self:getWidth()
	local height = self:getHeight()

	local size = self.scaling:apply(regionWidth, regionHeight, width, height)
	local imageWidth, imageHeight = size.x, size.y
	self.imageWidth = imageWidth
	self.imageHeight = imageHeight

	local align = self.align
	if band(align, LEFT) ~= 0 then
		self.imageX = 0
	elseif band(align, RIGHT) ~= 0 then
		self.imageX = f32(toInt(f32(width - imageWidth)))
	else
		self.imageX = f32(toInt(f32(f32(width / 2) - f32(imageWidth / 2))))
	end

	if band(align, TOP) ~= 0 then
		self.imageY = f32(toInt(f32(height - imageHeight)))
	elseif band(align, BOTTOM) ~= 0 then
		self.imageY = 0
	else
		self.imageY = f32(toInt(f32(f32(height / 2) - f32(imageHeight / 2))))
	end
end

function Image.draw(self: Image)
	self:validate()

	local x, y = self.x, self.y
	local scaleX, scaleY = self.scaleX, self.scaleY
	local imageX, imageY = self.imageX, self.imageY
	local color = self.color
	Draw.color(color)
	Draw.alpha(f32(self.parentAlpha * color.a))

	local drawable = self.drawable
	if TransformDrawable.instanceOf(drawable) then
		local rotation = self:getRotation()
		if scaleX ~= 1 or scaleY ~= 1 or rotation ~= 0 then
			drawable:draw(
				f32(x + imageX),
				f32(y + imageY),
				f32(self.originX - imageX),
				f32(self.originY - imageY),
				self.imageWidth,
				self.imageHeight,
				scaleX,
				scaleY,
				rotation
			)
			return
		end
	end
	if drawable ~= nil then
		drawable:draw(f32(x + imageX), f32(y + imageY), f32(self.imageWidth * scaleX), f32(self.imageHeight * scaleY))
	end
end

function Image.getRegion(self: Image): any
	return self.drawable:getRegion()
end

-- May be nil.
function Image.getDrawable(self: Image): any
	return self.drawable
end

-- A Drawable, which may be nil, or a TextureRegion.
function Image.setDrawable(self: Image, drawable: any)
	if drawable ~= nil and Obj.instanceOf(drawable, TextureRegion) then
		drawable = TextureRegionDrawable.new(drawable)
	end
	if self.drawable == drawable then
		return
	end
	if drawable ~= nil then
		if self:getPrefWidth() ~= drawable:getMinWidth() or self:getPrefHeight() ~= drawable:getMinHeight() then
			self:invalidateHierarchy()
		end
	else
		self:invalidateHierarchy()
	end
	self.drawable = drawable
end

function Image.setScaling(self: Image, scaling: any): Image
	if scaling == nil then
		error("IllegalArgumentException: scaling cannot be null.", 0)
	end
	self.scaling = scaling
	self:invalidate()

	return self
end

function Image.setAlign(self: Image, align: number)
	self.align = align
	self:invalidate()
end

function Image.getMinWidth(_self: Image): number
	return 0
end

function Image.getMinHeight(_self: Image): number
	return 0
end

function Image.getPrefWidth(self: Image): number
	local drawable = self.drawable
	return if drawable ~= nil then drawable:getMinWidth() else 0
end

function Image.getPrefHeight(self: Image): number
	local drawable = self.drawable
	return if drawable ~= nil then drawable:getMinHeight() else 0
end

function Image.getImageX(self: Image): number
	return self.imageX
end

function Image.getImageY(self: Image): number
	return self.imageY
end

function Image.getImageWidth(self: Image): number
	return self.imageWidth
end

function Image.getImageHeight(self: Image): number
	return self.imageHeight
end

Class.define(Image, {
	name = "arc.scene.ui.Image",
	kind = "class",
	super = "arc.scene.Element",
	make = "0",
	opaque = true,
})
return table.freeze(Image) :: any
