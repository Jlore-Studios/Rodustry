--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/TimeScaleAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none but the language.

-- Multiplies the delta of an action.
-- @author Nathan Sweet
local DelegateAction = require("./DelegateAction")
local Num = require("../../../java/Num")

local f32 = Num.f32

local TimeScaleAction = setmetatable({}, DelegateAction)
TimeScaleAction.__index = TimeScaleAction

export type TimeScaleAction = any

TimeScaleAction.className = "TimeScaleAction"

function TimeScaleAction.construct(self: TimeScaleAction)
	DelegateAction.construct(self)
	self.scale = 0
end

function TimeScaleAction.new(): TimeScaleAction
	local self: any = setmetatable({}, TimeScaleAction)
	TimeScaleAction.construct(self)
	return self
end

function TimeScaleAction.delegate(self: TimeScaleAction, delta: number): boolean
	return self.action == nil or self.action:act(f32(delta * self.scale))
end

function TimeScaleAction.getScale(self: TimeScaleAction): number
	return self.scale
end

function TimeScaleAction.setScale(self: TimeScaleAction, value: number)
	self.scale = f32(value)
end

return TimeScaleAction
