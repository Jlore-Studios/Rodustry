--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/NinePatchDrawable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the constructors are one.

-- Drawable for a NinePatch.
--
-- The drawable sizes are set when the ninepatch is set, but they are separate values. Eg, Drawable:getLeftWidth() could be
-- set to more than NinePatch:getLeftWidth() in order to provide more space on the left than actually exists in the
-- ninepatch.
--
-- The min size is set to the ninepatch total size by default. It could be set to the left+right and top+bottom, excluding
-- the middle size, to allow the drawable to be sized down as small as possible.
-- @author Nathan Sweet
local BaseDrawable = require("./BaseDrawable")
local Class = require("../../../java/Class")
local NinePatch = require("../../graphics/g2d/NinePatch")
local Obj = require("../../../java/Obj")
local TransformDrawable = require("./TransformDrawable")

local NinePatchDrawable: any = setmetatable({}, BaseDrawable)
NinePatchDrawable.__index = NinePatchDrawable
NinePatchDrawable[TransformDrawable] = true

export type NinePatchDrawable = any

function NinePatchDrawable.construct(self: any, from: any)
	self.patch = nil
	if from ~= nil and Obj.instanceOf(from, NinePatchDrawable) then
		BaseDrawable.construct(self, from)
		self:setPatch(from.patch)
	else
		BaseDrawable.construct(self)
		if from ~= nil then
			self:setPatch(from)
		end
	end
end

-- new(): an uninitialized NinePatchDrawable. The ninepatch must be set before use. new(patch). new(ninePatchDrawable).
function NinePatchDrawable.new(from: any): NinePatchDrawable
	local self = setmetatable({}, NinePatchDrawable)
	NinePatchDrawable.construct(self, from)
	return self
end

-- draw(x, y, width, height), and draw(x, y, originX, originY, width, height, scaleX, scaleY, rotation).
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

Class.define(NinePatchDrawable, {
	name = "arc.scene.style.NinePatchDrawable",
	kind = "class",
	super = "arc.scene.style.BaseDrawable",
	interfaces = { "arc.scene.style.TransformDrawable" },
	make = "0",
	opaque = true,
})

return table.freeze(NinePatchDrawable) :: any
