--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/ColorAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Sets the actor's color (or a specified color), from the current to the new color. Note this action transitions from the
-- color at the time the action starts to the specified color.
-- @author Nathan Sweet
--
-- The field end is endField, since end is a Luau keyword.
local Color = require("../../graphics/Color")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

-- start + (end - start) * percent, in floats.
local function mix(start: number, finish: number, percent: number): number
	return f32(start + f32(f32(finish - start) * percent))
end

local ColorAction = setmetatable({}, TemporalAction)
ColorAction.__index = ColorAction

export type ColorAction = any

ColorAction.className = "ColorAction"

function ColorAction.construct(self: ColorAction)
	TemporalAction.construct(self)
	self.endField = Color.new()
	self.startR = 0
	self.startG = 0
	self.startB = 0
	self.startA = 0
	self.color = nil
end

function ColorAction.new(): ColorAction
	local self: any = setmetatable({}, ColorAction)
	ColorAction.construct(self)
	return self
end

function ColorAction.begin(self: ColorAction)
	if self.color == nil then
		self.color = self.target.color
	end
	self.startR = self.color.r
	self.startG = self.color.g
	self.startB = self.color.b
	self.startA = self.color.a
end

function ColorAction.update(self: ColorAction, percent: number)
	local finish = self.endField
	self.color:set(
		mix(self.startR, finish.r, percent),
		mix(self.startG, finish.g, percent),
		mix(self.startB, finish.b, percent),
		mix(self.startA, finish.a, percent)
	)
end

function ColorAction.reset(self: ColorAction)
	TemporalAction.reset(self)
	self.color = nil
end

function ColorAction.getColor(self: ColorAction): any
	return self.color
end

-- Sets the color to modify. If null (the default), the actor's color will be used.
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

return ColorAction
