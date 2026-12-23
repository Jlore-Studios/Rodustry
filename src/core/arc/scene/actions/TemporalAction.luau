--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/actions/TemporalAction.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: end() is end_().

-- Base class for actions that transition over time using the percent complete.
--
-- A subclass has the method update(percent), called each frame. percent is the percentage of completion for this action,
-- growing from 0 to 1 over the duration. If reversed, this will shrink from 1 to 0. Java's end() is end_().
-- @author Nathan Sweet
local Action = require("../Action")
local Class = require("../../../java/Class")
local Num = require("../../../java/Num")

local f32 = Num.f32

local TemporalAction: any = setmetatable({}, Action)
TemporalAction.__index = TemporalAction

export type TemporalAction = any

function TemporalAction.construct(self: any, duration: number?, interpolation: any)
	Action.construct(self)
	self.duration = f32(duration or 0)
	self.time = 0
	self.interpolation = interpolation
	self.reverse = false
	self.began = false
	self.complete = false
end

local function run(self: TemporalAction, delta: number): boolean
	if not self.began then
		self:begin()
		self.began = true
	end
	self.time = f32(self.time + delta)
	self.complete = self.time >= self.duration
	local percent: number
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
	return self.complete
end

function TemporalAction.act(self: TemporalAction, delta: number): boolean
	if self.complete then
		return true
	end
	-- Ensure this action can't be returned to the pool while executing.
	return self:unpooled(run, delta)
end

-- Called the first time act() is called. This is a good place to query the actor's starting state.
function TemporalAction.begin(_self: TemporalAction) end

-- Called the last time act() is called.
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
function TemporalAction.setTime(self: TemporalAction, seconds: number)
	self.time = seconds
end

function TemporalAction.getDuration(self: TemporalAction): number
	return self.duration
end

-- Sets the length of the transition in seconds.
function TemporalAction.setDuration(self: TemporalAction, duration: number)
	self.duration = f32(duration)
end

function TemporalAction.getInterpolation(self: TemporalAction): any
	return self.interpolation
end

function TemporalAction.setInterpolation(self: TemporalAction, interpolation: any)
	self.interpolation = interpolation
end

function TemporalAction.isReverse(self: TemporalAction): boolean
	return self.reverse
end

-- When true, the action's progress will go from 100% to 0%.
function TemporalAction.setReverse(self: TemporalAction, reverse: boolean)
	self.reverse = reverse
end

Class.define(TemporalAction, {
	name = "arc.scene.actions.TemporalAction",
	kind = "abstract",
	super = "arc.scene.Action",
	make = "0",
	opaque = true,
})

return table.freeze(TemporalAction) :: any
