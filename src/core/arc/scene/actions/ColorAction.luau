--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/ColorAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field end is endField.

-- Sets the actor's color (or a specified color), from the current to the new color. Note this action transitions from the
-- color at the time the action starts to the specified color.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Color = require("../../graphics/Color")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

local ColorAction: any = setmetatable({}, TemporalAction)
ColorAction.__index = ColorAction

export type ColorAction = any

function ColorAction.construct(self: any)
	TemporalAction.construct(self)
	self.endField = Color.new()
	self.startR = 0
	self.startG = 0
	self.startB = 0
	self.startA = 0
	self.color = nil
end

function ColorAction.new(): ColorAction
	local self = setmetatable({}, ColorAction)
	ColorAction.construct(self)
	return self
end

function ColorAction.begin(self: ColorAction)
	if self.color == nil then
		self.color = self.target.color
	end
	local color = self.color
	self.startR = color.r
	self.startG = color.g
	self.startB = color.b
	self.startA = color.a
end

function ColorAction.update(self: ColorAction, percent: number)
	local to = self.endField
	local r = f32(self.startR + f32(f32(to.r - self.startR) * percent))
	local g = f32(self.startG + f32(f32(to.g - self.startG) * percent))
	local b = f32(self.startB + f32(f32(to.b - self.startB) * percent))
	local a = f32(self.startA + f32(f32(to.a - self.startA) * percent))
	self.color:set(r, g, b, a)
end

function ColorAction.reset(self: ColorAction)
	TemporalAction.reset(self)
	self.color = nil
end

function ColorAction.getColor(self: ColorAction): any
	return self.color
end

-- Sets the color to modify. If nil (the default), the actor's color will be used.
function ColorAction.setColor(self: ColorAction, color: any)
	self.color = color
end

function ColorAction.getEndColor(self: ColorAction): any
	return self.endField
end

-- Sets the color to transition to. Required.
function ColorAction.setEndColor(self: ColorAction, color: any)
	self.endField:set(color)
end

Class.define(ColorAction, {
	name = "arc.scene.actions.ColorAction",
	kind = "class",
	super = "arc.scene.actions.TemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(ColorAction) :: any
