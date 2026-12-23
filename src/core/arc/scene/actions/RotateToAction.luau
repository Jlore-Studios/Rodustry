--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/RotateToAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the field end is endField.

-- Sets the actor's rotation from its current value to a specific value.
--
-- By default, the rotation will take you from the starting value to the specified value via simple subtraction. For example,
-- setting the start at 350 and the target at 10 will result in 340 degrees of movement.
--
-- If the action is instead set to useShortestDirection instead, it will rotate straight to the target angle, regardless of
-- where the angle starts and stops. For example, starting at 350 and rotating to 10 will cause 20 degrees of rotation.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")
local TemporalAction = require("./TemporalAction")

local f32 = Num.f32

local RotateToAction: any = setmetatable({}, TemporalAction)
RotateToAction.__index = RotateToAction

export type RotateToAction = any

function RotateToAction.construct(self: any, useShortestDirection: boolean?)
	TemporalAction.construct(self)
	self.start = 0
	self.endField = 0
	self.useShortestDirection = useShortestDirection == true
end

function RotateToAction.new(useShortestDirection: boolean?): RotateToAction
	local self = setmetatable({}, RotateToAction)
	RotateToAction.construct(self, useShortestDirection)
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

function RotateToAction.setRotation(self: RotateToAction, rotation: number)
	self.endField = rotation
end

function RotateToAction.isUseShortestDirection(self: RotateToAction): boolean
	return self.useShortestDirection
end

function RotateToAction.setUseShortestDirection(self: RotateToAction, useShortestDirection: boolean)
	self.useShortestDirection = useShortestDirection
end

Class.define(RotateToAction, {
	name = "arc.scene.actions.RotateToAction",
	kind = "class",
	super = "arc.scene.actions.TemporalAction",
	make = "0",
	opaque = true,
})

return table.freeze(RotateToAction) :: any
