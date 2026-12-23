--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/ScaledNinePatchDrawable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the three constructors are one.

-- A NinePatchDrawable drawn at the UI's scale.
--
-- One made from another drawable has a least size of 0 until its patch is set again, as upstream's does: Java sets the
-- patch before the scale has its value.
local NinePatchDrawable = require("./NinePatchDrawable")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Scl = require("../ui/layout/Scl")

local f32 = Num.f32

local ScaledNinePatchDrawable = setmetatable({}, NinePatchDrawable)
ScaledNinePatchDrawable.__index = ScaledNinePatchDrawable

export type ScaledNinePatchDrawable = any

ScaledNinePatchDrawable.className = "ScaledNinePatchDrawable"

-- new(patch), new(patch, multiplier) and new(drawable).
function ScaledNinePatchDrawable.new(a: any, multiplier: number?): ScaledNinePatchDrawable
	local self: any = setmetatable({}, ScaledNinePatchDrawable)
	self.scale = 0
	if Obj.instanceOf(a, NinePatchDrawable) then
		NinePatchDrawable.construct(self, a)
		self.scale = Scl.scl(1)
	else
		NinePatchDrawable.construct(self)
		self.scale = Scl.scl(multiplier or 1)
		self:setPatch(a)
	end
	return self
end

-- draw(x, y, width, height) at the scale. The form with an origin is NinePatchDrawable's.
function ScaledNinePatchDrawable.draw(
	self: ScaledNinePatchDrawable,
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
	if width ~= nil then
		NinePatchDrawable.draw(self, x, y, a, b, width, height, scaleX, scaleY, rotation)
		return
	end
	local scale = self.scale
	self:getPatch():draw(x, y, 0, 0, f32(a / scale), f32(b / scale), scale, scale, 0)
end

function ScaledNinePatchDrawable.setPatch(self: ScaledNinePatchDrawable, patch: any)
	NinePatchDrawable.setPatch(self, patch)
	self:setMinWidth(f32(patch:getTotalWidth() * self.scale))
	self:setMinHeight(f32(patch:getTotalHeight() * self.scale))
end

function ScaledNinePatchDrawable.getLeftWidth(self: ScaledNinePatchDrawable): number
	return f32(self.patch:getPadLeft() * self.scale)
end

function ScaledNinePatchDrawable.getRightWidth(self: ScaledNinePatchDrawable): number
	return f32(self.patch:getPadRight() * self.scale)
end

function ScaledNinePatchDrawable.getTopHeight(self: ScaledNinePatchDrawable): number
	return f32(self.patch:getPadTop() * self.scale)
end

function ScaledNinePatchDrawable.getBottomHeight(self: ScaledNinePatchDrawable): number
	return f32(self.patch:getPadBottom() * self.scale)
end

return ScaledNinePatchDrawable
