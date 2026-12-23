--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/TimeScaleAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Multiplies the delta of an action.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local DelegateAction = require("./DelegateAction")
local Num = require("../../../java/Num")

local f32 = Num.f32

local TimeScaleAction: any = setmetatable({}, DelegateAction)
TimeScaleAction.__index = TimeScaleAction

export type TimeScaleAction = any

function TimeScaleAction.construct(self: any)
	DelegateAction.construct(self)
	self.scale = 0
end

function TimeScaleAction.new(): TimeScaleAction
	local self = setmetatable({}, TimeScaleAction)
	TimeScaleAction.construct(self)
	return self
end

function TimeScaleAction.delegate(self: TimeScaleAction, delta: number): boolean
	return self.action == nil or self.action:act(f32(delta * self.scale))
end

function TimeScaleAction.getScale(self: TimeScaleAction): number
	return self.scale
end

function TimeScaleAction.setScale(self: TimeScaleAction, scale: number)
	self.scale = scale
end

Class.define(TimeScaleAction, {
	name = "arc.scene.actions.TimeScaleAction",
	kind = "class",
	super = "arc.scene.actions.DelegateAction",
	make = "0",
	opaque = true,
})

return table.freeze(TimeScaleAction) :: any
