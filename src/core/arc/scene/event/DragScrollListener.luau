--!strict
-- Rodustry: derived from Arc arc-core/src/arc/scene/event/DragScrollListener.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the milliseconds are the simulation's.

-- Causes a scroll pane to scroll when a drag goes outside the bounds of the scroll pane.
-- @author Nathan Sweet
local DragListener = require("./DragListener")
local Interp = require("../../math/Interp")
local Num = require("../../../java/Num")
local Time = require("../../util/Time")
local Timer = require("../../util/Timer")

local f32 = Num.f32

local DragScrollListener: any = setmetatable({}, DragListener)
DragScrollListener.__index = DragScrollListener

function DragScrollListener.new(scroll: any): any
	local self: any = setmetatable({}, DragScrollListener)
	DragListener.construct(self)
	self.interpolation = Interp.exp5In
	self.minSpeed = 15
	self.maxSpeed = 75
	self.tickSecs = f32(0.05)
	self.startTime = 0
	self.rampTime = 1750
	self.scroll = scroll
	self.scrollUp = Timer.Task.new(function()
		scroll:setScrollY(f32(scroll:getScrollY() - self:getScrollPixels()))
	end)
	self.scrollDown = Timer.Task.new(function()
		scroll:setScrollY(f32(scroll:getScrollY() + self:getScrollPixels()))
	end)
	return self
end

function DragScrollListener.setup(
	self: any,
	minSpeedPixels: number,
	maxSpeedPixels: number,
	tickSecs: number,
	rampSecs: number
)
	self.minSpeed = minSpeedPixels
	self.maxSpeed = maxSpeedPixels
	self.tickSecs = tickSecs
	self.rampTime = (math.modf(f32(rampSecs * 1000)))
end

function DragScrollListener.getScrollPixels(self: any): number
	return Interp.apply(
		self.interpolation,
		self.minSpeed,
		self.maxSpeed,
		Num.min(1, f32(f32(Time.millis() - self.startTime) / f32(self.rampTime)))
	)
end

function DragScrollListener.drag(self: any, _event: any, x: number, y: number, _pointer: number)
	if x >= 0 and x < self.scroll:getWidth() then
		if y >= self.scroll:getHeight() then
			self.scrollDown:cancel()
			if not self.scrollUp:isScheduled() then
				self.startTime = Time.millis()
				Timer.schedule(self.scrollUp, self.tickSecs, self.tickSecs)
			end
			return
		elseif y < 0 then
			self.scrollUp:cancel()
			if not self.scrollDown:isScheduled() then
				self.startTime = Time.millis()
				Timer.schedule(self.scrollDown, self.tickSecs, self.tickSecs)
			end
			return
		end
	end
	self.scrollUp:cancel()
	self.scrollDown:cancel()
end

function DragScrollListener.dragStop(self: any, _event: any, _x: number, _y: number, _pointer: number)
	self.scrollUp:cancel()
	self.scrollDown:cancel()
end

return table.freeze(DragScrollListener) :: any
