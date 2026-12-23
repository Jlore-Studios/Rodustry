--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RotateToAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Sets the actor's rotation from its current value to a specific value.
--
-- By default, the rotation will take you from the starting value to the specified value via simple subtraction. For
-- example, setting the start at 350 and the target at 10 will result in 340 degrees of movement.
--
-- If the action is instead set to useShortestDirection instead, it will rotate straight to the target angle, regardless of
-- where the angle starts and stops. For example, starting at 350 and rotating to 10 will cause 20 degrees of rotation.
-- @author Nathan Sweet
--
-- The field end is endField, since end is a Luau keyword.
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

local RotateToAction = setmetatable({}, TemporalAction)
RotateToAction.__index = RotateToAction

export type RotateToAction = any

RotateToAction.className = "RotateToAction"

function RotateToAction.construct(self: RotateToAction)
	TemporalAction.construct(self)
	self.start = 0
	self.endField = 0
	self.useShortestDirection = false
end

function RotateToAction.new(useShortestDirection: boolean?): RotateToAction
	local self: any = setmetatable({}, RotateToAction)
	RotateToAction.construct(self)
	self.useShortestDirection = useShortestDirection or false
	return self
end

function RotateToAction.begin(self: RotateToAction)
	self.start = self.target:getRotation()
end

function RotateToAction.update(self: RotateToAction, percent: number)
	if self.useShortestDirection then
		self.target:setRotation(Mathf.slerp(self.start, self.endField, percent))
	else
		self.target:setRotation(f32(self.start + f32(f32(self.endField - self.start) * percent)))
	end
end

function RotateToAction.getRotation(self: RotateToAction): number
	return self.endField
end

function RotateToAction.setRotation(self: RotateToAction, value: number)
	self.endField = f32(value)
end

function RotateToAction.isUseShortestDirection(self: RotateToAction): boolean
	return self.useShortestDirection
end

function RotateToAction.setUseShortestDirection(self: RotateToAction, useShortestDirection: boolean)
	self.useShortestDirection = useShortestDirection
end

return RotateToAction
