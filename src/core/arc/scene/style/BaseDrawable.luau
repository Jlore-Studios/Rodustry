--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/style/BaseDrawable.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Drawable that stores the size information but doesn't draw anything.
-- @author Nathan Sweet
--
-- A subclass's metatable is this one, and its new() calls BaseDrawable.construct(self, drawable).
local Class = require("../../../java/Class")
local Drawable = require("./Drawable")
local Obj = require("../../../java/Obj")

local BaseDrawable: any = {}
BaseDrawable.__index = BaseDrawable

export type BaseDrawable = any

function BaseDrawable.construct(self: any, drawable: any)
	self.name = nil
	self.leftWidth = 0
	self.rightWidth = 0
	self.topHeight = 0
	self.bottomHeight = 0
	self.minWidth = 0
	self.minHeight = 0
	if drawable ~= nil then
		if Obj.instanceOf(drawable, BaseDrawable) then
			self.name = drawable:getName()
		end
		self.leftWidth = drawable:getLeftWidth()
		self.rightWidth = drawable:getRightWidth()
		self.topHeight = drawable:getTopHeight()
		self.bottomHeight = drawable:getBottomHeight()
		self.minWidth = drawable:getMinWidth()
		self.minHeight = drawable:getMinHeight()
	end
end

-- new(). new(drawable): a new empty drawable with the same sizing information as the specified drawable.
function BaseDrawable.new(drawable: any): BaseDrawable
	local self = setmetatable({}, BaseDrawable)
	BaseDrawable.construct(self, drawable)
	return self
end

function BaseDrawable.draw(
	_self: BaseDrawable,
	_x: number,
	_y: number,
	_a: number,
	_b: number,
	_width: number?,
	_height: number?,
	_scaleX: number?,
	_scaleY: number?,
	_rotation: number?
)
end

BaseDrawable.imageSize = Drawable.imageSize

function BaseDrawable.getLeftWidth(self: BaseDrawable): number
	return self.leftWidth
end

function BaseDrawable.setLeftWidth(self: BaseDrawable, leftWidth: number)
	self.leftWidth = leftWidth
end

function BaseDrawable.getRightWidth(self: BaseDrawable): number
	return self.rightWidth
end

function BaseDrawable.setRightWidth(self: BaseDrawable, rightWidth: number)
	self.rightWidth = rightWidth
end

function BaseDrawable.getTopHeight(self: BaseDrawable): number
	return self.topHeight
end

function BaseDrawable.setTopHeight(self: BaseDrawable, topHeight: number)
	self.topHeight = topHeight
end

function BaseDrawable.getBottomHeight(self: BaseDrawable): number
	return self.bottomHeight
end

function BaseDrawable.setBottomHeight(self: BaseDrawable, bottomHeight: number)
	self.bottomHeight = bottomHeight
end

function BaseDrawable.getMinWidth(self: BaseDrawable): number
	return self.minWidth
end

function BaseDrawable.setMinWidth(self: BaseDrawable, minWidth: number)
	self.minWidth = minWidth
end

function BaseDrawable.getMinHeight(self: BaseDrawable): number
	return self.minHeight
end

function BaseDrawable.setMinHeight(self: BaseDrawable, minHeight: number)
	self.minHeight = minHeight
end

function BaseDrawable.getName(self: BaseDrawable): string?
	return self.name
end

function BaseDrawable.setName(self: BaseDrawable, name: string?)
	self.name = name
end

function BaseDrawable.toString(self: BaseDrawable): string
	local name = self.name
	if name == nil then
		local class = Class.of(self)
		name = if class ~= nil then Class.toString(class) else "BaseDrawable"
	end
	return name
end

Class.define(BaseDrawable, {
	name = "arc.scene.style.BaseDrawable",
	kind = "class",
	interfaces = { "arc.scene.style.Drawable" },
	make = "0",
	opaque = true,
})

return table.freeze(BaseDrawable) :: any
