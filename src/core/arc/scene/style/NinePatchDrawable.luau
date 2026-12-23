--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/NinePatchDrawable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the three constructors are one.

-- Drawable for a NinePatch.
--
-- The drawable sizes are set when the ninepatch is set, but they are separate values. Eg, setLeftWidth(leftWidth) could be
-- set to more than NinePatch:getLeftWidth() in order to provide more space on the left than actually exists in the
-- ninepatch.
--
-- The min size is set to the ninepatch total size by default. It could be set to the left+right and top+bottom, excluding
-- the middle size, to allow the drawable to be sized down as small as possible.
-- @author Nathan Sweet
local BaseDrawable = require("./BaseDrawable")
local NinePatch = require("../../graphics/g2d/NinePatch")
local Obj = require("../../../java/Obj")

local NinePatchDrawable = setmetatable({}, BaseDrawable)
NinePatchDrawable.__index = NinePatchDrawable

export type NinePatchDrawable = any

NinePatchDrawable.className = "NinePatchDrawable"
NinePatchDrawable.isTransformDrawable = true

-- Creates an uninitialized NinePatchDrawable. The ninepatch must be set before use. With a NinePatch, that is set, and with
-- another drawable, its sizes and then its patch.
function NinePatchDrawable.construct(self: NinePatchDrawable, a: any?)
	self.patch = nil
	if a == nil then
		BaseDrawable.construct(self)
	elseif Obj.instanceOf(a, NinePatchDrawable) then
		BaseDrawable.construct(self, a)
		self:setPatch(a.patch)
	else
		BaseDrawable.construct(self)
		self:setPatch(a)
	end
end

function NinePatchDrawable.new(a: any?): NinePatchDrawable
	local self = setmetatable({}, NinePatchDrawable)
	NinePatchDrawable.construct(self, a)
	return self
end

function NinePatchDrawable.draw(
	self: NinePatchDrawable,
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
	self.patch:draw(x, y, a, b, width, height, scaleX, scaleY, rotation)
end

function NinePatchDrawable.getPatch(self: NinePatchDrawable): any
	return self.patch
end

-- Sets this drawable's ninepatch and set the min width, min height, top height, right width, bottom height, and left width
-- to the patch's padding.
function NinePatchDrawable.setPatch(self: NinePatchDrawable, patch: any)
	self.patch = patch
	self:setMinWidth(patch:getTotalWidth())
	self:setMinHeight(patch:getTotalHeight())
	self:setTopHeight(patch:getPadTop())
	self:setRightWidth(patch:getPadRight())
	self:setBottomHeight(patch:getPadBottom())
	self:setLeftWidth(patch:getPadLeft())
end

-- Creates a new drawable that renders the same as this drawable tinted the specified color.
function NinePatchDrawable.tint(self: NinePatchDrawable, tint: any): NinePatchDrawable
	local drawable = NinePatchDrawable.new(self)
	drawable:setPatch(NinePatch.new(drawable:getPatch(), tint))
	return drawable
end

return NinePatchDrawable
