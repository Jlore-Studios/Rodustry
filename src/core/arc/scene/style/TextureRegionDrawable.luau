--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/TextureRegionDrawable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one, and the field tint is tintField.

-- Drawable for a TextureRegion.
-- @author Nathan Sweet
--
-- As upstream's, a copy has neither the tint nor the scale of what it copies.
local BaseDrawable = require("./BaseDrawable")
local Class = require("../../../java/Class")
local Color = require("../../graphics/Color")
local Draw = require("../../graphics/g2d/Draw")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Scl = require("../ui/layout/Scl")
local Tmp = require("../../util/Tmp")
local TransformDrawable = require("./TransformDrawable")

local f32 = Num.f32

local TextureRegionDrawable: any = setmetatable({}, BaseDrawable)
TextureRegionDrawable.__index = TextureRegionDrawable
TextureRegionDrawable[TransformDrawable] = true

export type TextureRegionDrawable = any

function TextureRegionDrawable.construct(self: any, from: any, scale: number?)
	local copies = from ~= nil and Obj.instanceOf(from, TextureRegionDrawable)
	BaseDrawable.construct(self, if copies then from else nil)
	self.region = nil
	self.tintField = Color.new(1, 1, 1)
	self.scale = scale or 1
	if copies then
		self:setRegion(from.region)
	elseif from ~= nil then
		self:setRegion(from)
	end
end

-- new(): an uninitialized TextureRegionDrawable. The texture region must be set before use. new(region, scale), the scale
-- 1 if left out. new(textureRegionDrawable).
function TextureRegionDrawable.new(from: any, scale: number?): TextureRegionDrawable
	local self = setmetatable({}, TextureRegionDrawable)
	TextureRegionDrawable.construct(self, from, scale)
	return self
end

function TextureRegionDrawable.imageSize(self: TextureRegionDrawable): number
	return self.region.width
end

-- draw(x, y, width, height), and draw(x, y, originX, originY, width, height, scaleX, scaleY, rotation).
function TextureRegionDrawable.draw(
	self: TextureRegionDrawable,
	x: number,
	y: number,
	a: number,
	b: number,
	width: number?,
	height: number?,
	scaleX: number?,
	scaleY: number?,
	rotation: number?
)
	Draw.color(Tmp.c1:set(self.tintField):mul(Draw.getColor()):toFloatBits())
	if width == nil then
		Draw.rect(self.region, f32(x + f32(a / 2)), f32(y + f32(b / 2)), a, b)
		return
	end
	local w, h = width :: number, height :: number
	Draw.rect(
		self.region,
		f32(x + f32(w / 2)),
		f32(y + f32(h / 2)),
		f32(w * (scaleX :: number)),
		f32(h * (scaleY :: number)),
		a,
		b,
		rotation
	)
end

function TextureRegionDrawable.set(self: TextureRegionDrawable, region: any): TextureRegionDrawable
	self:setRegion(region)
	return self
end

function TextureRegionDrawable.getRegion(self: TextureRegionDrawable): any
	return self.region
end

function TextureRegionDrawable.setRegion(self: TextureRegionDrawable, region: any)
	self.region = region
	self:setMinWidth(Scl.scl(f32(self.scale * region.width)))
	self:setMinHeight(Scl.scl(f32(self.scale * region.height)))
end

-- tint(color), and tint(r, g, b, a). Creates a new drawable that renders the same as this drawable tinted the specified
-- color.
function TextureRegionDrawable.tint(self: TextureRegionDrawable, tint: any, g: number?, b: number?, a: number?): any
	if g ~= nil then
		return self:tint(Tmp.c1:set(tint, g, b, a))
	end
	local drawable = TextureRegionDrawable.new(self.region)
	drawable.tintField:set(tint)
	return drawable
end

Class.define(TextureRegionDrawable, {
	name = "arc.scene.style.TextureRegionDrawable",
	kind = "class",
	super = "arc.scene.style.BaseDrawable",
	interfaces = { "arc.scene.style.TransformDrawable" },
	make = "0",
	opaque = true,
})

return table.freeze(TextureRegionDrawable) :: any
