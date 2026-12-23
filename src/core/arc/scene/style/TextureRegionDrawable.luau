--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/TextureRegionDrawable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field tint is tintField.

-- Drawable for a TextureRegion.
-- @author Nathan Sweet
--
-- A copy, new(drawable), has the other's region at a scale of 1 and no tint, as upstream's does.
local BaseDrawable = require("./BaseDrawable")
local Color = require("../../graphics/Color")
local Draw = require("../../graphics/g2d/Draw")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Scl = require("../ui/layout/Scl")
local Tmp = require("../../util/Tmp")

local f32 = Num.f32

local TextureRegionDrawable = setmetatable({}, BaseDrawable)
TextureRegionDrawable.__index = TextureRegionDrawable

export type TextureRegionDrawable = any

TextureRegionDrawable.className = "TextureRegionDrawable"
TextureRegionDrawable.isTransformDrawable = true

-- Creates an uninitialized TextureRegionDrawable. The texture region must be set before use. The others are new(region),
-- new(region, scale) and new(drawable).
function TextureRegionDrawable.construct(self: TextureRegionDrawable, a: any?, scale: number?)
	local copied = Obj.instanceOf(a, TextureRegionDrawable)
	BaseDrawable.construct(self, if copied then a else nil)
	self.region = nil
	self.tintField = Color.new(1, 1, 1)
	self.scale = f32(scale or 1)
	if a ~= nil then
		self:setRegion(if copied then a.region else a)
	end
end

function TextureRegionDrawable.new(a: any?, scale: number?): TextureRegionDrawable
	local self = setmetatable({}, TextureRegionDrawable)
	TextureRegionDrawable.construct(self, a, scale)
	return self
end

function TextureRegionDrawable.imageSize(self: TextureRegionDrawable): number
	return self.region.width
end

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
		f32(w * scaleX :: number),
		f32(h * scaleY :: number),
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

-- tint(r, g, b, a) and tint(color): creates a new drawable that renders the same as this drawable tinted the specified
-- color.
function TextureRegionDrawable.tint(
	self: TextureRegionDrawable,
	r: any,
	g: number?,
	b: number?,
	a: number?
): TextureRegionDrawable
	local drawable = TextureRegionDrawable.new(self.region)
	drawable.tintField:set(if g == nil then r else Tmp.c1:set(r, g, b, a))
	return drawable
end

return TextureRegionDrawable
