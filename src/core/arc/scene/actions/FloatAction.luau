--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/FloatAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field end is endField.

-- An action that has a float, whose value is transitioned over time.
--
-- new(): from 0 to 1. new(start, end).
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

local FloatAction: any = setmetatable({}, TemporalAction)
FloatAction.__index = FloatAction

export type FloatAction = any

function FloatAction.construct(self: any, start: number?, end_: number?)
	TemporalAction.construct(self)
	self.start = start or 0
	self.endField = end_ or 1
	self.value = 0
end

function FloatAction.new(start: number?, end_: number?): FloatAction
	local self = setmetatable({}, FloatAction)
	FloatAction.construct(self, start, end_)
	return self
end

function FloatAction.begin(self: FloatAction)
	self.value = self.start
end

function FloatAction.update(self: FloatAction, percent: number)
	self.value = f32(self.start + f32(f32(self.endField - self.start) * percent))
end

-- Gets the current float value.
function FloatAction.getValue(self: FloatAction): number
	return self.value
end

-- Sets the current float value.
function FloatAction.setValue(self: FloatAction, value: number)
	self.value = value
end

function FloatAction.getStart(self: FloatAction): number
	return self.start
end

-- Sets the value to transition from.
function FloatAction.setStart(self: FloatAction, start: number)
	self.start = start
end

function FloatAction.getEnd(self: FloatAction): number
	return self.endField
end

-- Sets the value to transition to.
function FloatAction.setEnd(self: FloatAction, value: number)
	self.endField = value
end

Class.define(FloatAction, {
	name = "arc.scene.actions.FloatAction",
	kind = "class",
	super = "arc.scene.actions.TemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(FloatAction) :: any
