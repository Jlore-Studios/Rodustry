--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ui/BorderImage.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, which looks at its arguments.

-- An image with a border.
local Class = require("../java/Class")
local Color = require("../arc/graphics/Color")
local Draw = require("../arc/graphics/g2d/Draw")
local Element = require("../arc/scene/Element")
local Image = require("../arc/scene/ui/Image")
local Lines = require("../arc/graphics/g2d/Lines")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Pal = require("../graphics/Pal")
local Scl = require("../arc/scene/ui/layout/Scl")
local Tex = require("../gen/Tex")
local Texture = require("../arc/graphics/Texture")
local TextureRegionDrawable = require("../arc/scene/style/TextureRegionDrawable")
local Tmp = require("../arc/util/Tmp")

local f32 = Num.f32
local TextureFilter = Texture.TextureFilter

local BorderImage: any = setmetatable({}, Image)
BorderImage.__index = BorderImage
BorderImage.__newindex = Element.__newindex

export type BorderImage = any

-- (self), or (self, from) and (self, from, thick), where from is a Texture, a TextureRegion or a Drawable.
function BorderImage.construct(self: any, ...: any)
	if select("#", ...) == 0 then
		Image.construct(self)
	else
		Image.construct(self, (...))
	end
	local _, thick = ...
	self.thickness = if thick == nil then 4 else f32(thick)
	self.pad = 0
	self.borderColor = Pal.gray
	self.forceNearest = false
	self.drawAlpha = false
	self.alphaColor = Color.gray:cpy()
end

function BorderImage.new(...: any): BorderImage
	local self = setmetatable({}, BorderImage)
	BorderImage.construct(self, ...)
	return self
end

function BorderImage.border(self: BorderImage, color: any): BorderImage
	self.borderColor = color
	return self
end

function BorderImage.draw(self: BorderImage)
	local prevMin, prevMag = TextureFilter.linear, TextureFilter.linear

	local drawable = self:getDrawable()
	local nearest = self.forceNearest and Obj.instanceOf(drawable, TextureRegionDrawable)
	if nearest then
		local texture = drawable:getRegion().texture
		prevMin = texture:getMinFilter()
		prevMag = texture:getMagFilter()
		texture:setFilter(TextureFilter.nearest)
	end
	if self.drawAlpha then
		Draw.color(self.alphaColor, self.parentAlpha)
		local v = self.scaling
			:apply(self.imageWidth, self.imageHeight, self.width, self.height)
			:scl(f32(1 / self.width), f32(1 / self.height))
		local region = Tex.alphaBg:getRegion()
		Tmp.tr1:set(region.texture)
		Tmp.tr1:set(region.u, region.v, Mathf.lerp(region.u, region.u2, v.x), Mathf.lerp(region.v, region.v2, v.y))
		local width, height = self.imageWidth * self.scaleX, self.imageHeight * self.scaleY
		Draw.rect(Tmp.tr1, self.x + self.imageX + width / 2, self.y + self.imageY + height / 2, width, height)
	end

	Image.draw(self)

	Draw.color(self.borderColor)
	Draw.alpha(self.parentAlpha)
	Lines.stroke(Scl.scl(self.thickness))
	local pad = self.pad
	Lines.rect(
		self.x + self.imageX - pad,
		self.y + self.imageY - pad,
		self.imageWidth * self.scaleX + pad * 2,
		self.imageHeight * self.scaleY + pad * 2
	)
	Draw.reset()

	if nearest then
		drawable:getRegion().texture:setFilter(prevMin, prevMag)
	end
end

Class.define(BorderImage, {
	name = "mindustry.ui.BorderImage",
	kind = "class",
	super = "arc.scene.ui.Image",
	make = "0",
	opaque = true,
})

return table.freeze(BorderImage) :: any
