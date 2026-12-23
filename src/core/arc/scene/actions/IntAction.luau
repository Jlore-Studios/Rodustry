--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/IntAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field end is endField.

-- An action that has an int, whose value is transitioned over time.
--
-- new(): from 0 to 1. new(start, end).
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

local IntAction: any = setmetatable({}, TemporalAction)
IntAction.__index = IntAction

export type IntAction = any

function IntAction.construct(self: any, start: number?, end_: number?)
	TemporalAction.construct(self)
	self.start = start or 0
	self.endField = end_ or 1
	self.value = 0
end

function IntAction.new(start: number?, end_: number?): IntAction
	local self = setmetatable({}, IntAction)
	IntAction.construct(self, start, end_)
	return self
end

function IntAction.begin(self: IntAction)
	self.value = self.start
end

function IntAction.update(self: IntAction, percent: number)
	self.value = Num.toInt(f32(f32(self.start) + f32(f32(Num.int32(self.endField - self.start)) * percent)))
end

-- Gets the current int value.
function IntAction.getValue(self: IntAction): number
	return self.value
end

-- Sets the current int value.
function IntAction.setValue(self: IntAction, value: number)
	self.value = value
end

function IntAction.getStart(self: IntAction): number
	return self.start
end

-- Sets the value to transition from.
function IntAction.setStart(self: IntAction, start: number)
	self.start = start
end

function IntAction.getEnd(self: IntAction): number
	return self.endField
end

-- Sets the value to transition to.
function IntAction.setEnd(self: IntAction, value: number)
	self.endField = value
end

Class.define(IntAction, {
	name = "arc.scene.actions.IntAction",
	kind = "class",
	super = "arc.scene.actions.TemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(IntAction) :: any
