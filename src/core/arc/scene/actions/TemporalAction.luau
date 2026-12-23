--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/TemporalAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: an error in the action leaves it without its pool.

-- Base class for actions that transition over time using the percent complete.
-- @author Nathan Sweet
--
-- end() is end_(), since end is a Luau keyword. update(percent) is abstract. It is called each frame, with the percentage
-- of completion for this action, growing from 0 to 1 over the duration. If reversed, this will shrink from 1 to 0.
local Action = require("../Action")
local Interp = require("../../math/Interp")
local Num = require("../../../java/Num")

local f32 = Num.f32

local TemporalAction = setmetatable({}, Action)
TemporalAction.__index = TemporalAction

export type TemporalAction = any

TemporalAction.className = "TemporalAction"

function TemporalAction.construct(self: TemporalAction)
	Action.construct(self)
	self.duration = 0
	self.time = 0
	self.interpolation = nil
	self.reverse = false
	self.began = false
	self.complete = false
end

function TemporalAction.new(duration: number?, interpolation: Interp.Interp?): TemporalAction
	local self: any = setmetatable({}, TemporalAction)
	TemporalAction.construct(self)
	if duration ~= nil then
		self.duration = f32(duration)
	end
	self.interpolation = interpolation
	return self
end

function TemporalAction.act(self: TemporalAction, delta: number): boolean
	if self.complete then
		return true
	end
	local pool = self:getPool()
	self:setPool(nil) -- Ensure this action can't be returned to the pool while executing.
	if not self.began then
		self:begin()
		self.began = true
	end
	self.time = f32(self.time + delta)
	self.complete = self.time >= self.duration
	local percent
	if self.complete then
		percent = 1
	else
		percent = f32(self.time / self.duration)
		if self.interpolation ~= nil then
			percent = self.interpolation(percent)
		end
	end
	self:update(if self.reverse then f32(1 - percent) else percent)
	if self.complete then
		self:end_()
	end
	self:setPool(pool)
	return self.complete
end

-- Called the first time act(delta) is called. This is a good place to query the actor's starting state.
function TemporalAction.begin(_self: TemporalAction) end

-- Called the last time act(delta) is called.
function TemporalAction.end_(_self: TemporalAction) end

-- Skips to the end of the transition.
function TemporalAction.finish(self: TemporalAction)
	self.time = self.duration
end

function TemporalAction.restart(self: TemporalAction)
	self.time = 0
	self.began = false
	self.complete = false
end

function TemporalAction.reset(self: TemporalAction)
	Action.reset(self)
	self.reverse = false
	self.interpolation = nil
end

-- Gets the transition time so far.
function TemporalAction.getTime(self: TemporalAction): number
	return self.time
end

-- Sets the transition time so far.
function TemporalAction.setTime(self: TemporalAction, value: number)
	self.time = f32(value)
end

function TemporalAction.getDuration(self: TemporalAction): number
	return self.duration
end

-- Sets the length of the transition in seconds.
function TemporalAction.setDuration(self: TemporalAction, value: number)
	self.duration = f32(value)
end

function TemporalAction.getInterpolation(self: TemporalAction): Interp.Interp?
	return self.interpolation
end

function TemporalAction.setInterpolation(self: TemporalAction, value: Interp.Interp?)
	self.interpolation = value
end

function TemporalAction.isReverse(self: TemporalAction): boolean
	return self.reverse
end

-- When true, the action's progress will go from 100% to 0%.
function TemporalAction.setReverse(self: TemporalAction, reverse: boolean)
	self.reverse = reverse
end

return TemporalAction
