--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/DelayAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: translated to Luau.

-- Delays execution of an action or inserts a pause in a SequenceAction.
-- @author Nathan Sweet
local Class = require("../../../java/Class")
local DelegateAction = require("./DelegateAction")
local Num = require("../../../java/Num")

local f32 = Num.f32

local DelayAction: any = setmetatable({}, DelegateAction)
DelayAction.__index = DelayAction

export type DelayAction = any

function DelayAction.construct(self: any, duration: number?)
	DelegateAction.construct(self)
	self.duration = f32(duration or 0)
	self.time = 0
end

function DelayAction.new(duration: number?): DelayAction
	local self = setmetatable({}, DelayAction)
	DelayAction.construct(self, duration)
	return self
end

function DelayAction.delegate(self: DelayAction, delta: number): boolean
	if self.time < self.duration then
		self.time = f32(self.time + delta)
		if self.time < self.duration then
			return false
		end
		delta = f32(self.time - self.duration)
	end
	return self.action == nil or self.action:act(delta)
end

-- Causes the delay to be complete.
function DelayAction.finish(self: DelayAction)
	self.time = self.duration
end

function DelayAction.restart(self: DelayAction)
	DelegateAction.restart(self)
	self.time = 0
end

-- Gets the time spent waiting for the delay.
function DelayAction.getTime(self: DelayAction): number
	return self.time
end

-- Sets the time spent waiting for the delay.
function DelayAction.setTime(self: DelayAction, seconds: number)
	self.time = seconds
end

function DelayAction.getDuration(self: DelayAction): number
	return self.duration
end

-- Sets the length of the delay in seconds.
function DelayAction.setDuration(self: DelayAction, duration: number)
	self.duration = f32(duration)
end

Class.define(DelayAction, {
	name = "arc.scene.actions.DelayAction",
	kind = "class",
	super = "arc.scene.actions.DelegateAction",
	make = "0",
	opaque = true,
})

return table.freeze(DelayAction) :: any
