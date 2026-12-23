--!strict
-- Rodustry: original file (GPL-3.0).
-- Turns frames of any length into fixed steps: the server's 60 Hz simulation on Heartbeat. A frame that took too long
-- runs at most maxSteps, and the time past them is dropped, so a slow server slows down instead of falling behind for
-- good.
local FixedStep = {}
FixedStep.__index = FixedStep

export type FixedStep = typeof(setmetatable(
	{} :: {
		-- One step's length, in seconds.
		length: number,
		maxSteps: number,
		-- Time that hasn't become a step yet, in seconds.
		pending: number,
		-- Steps dropped so far, whole ones, for a performance readout.
		dropped: number,
	},
	FixedStep
))

-- Rounding in a sum of frames must not hold back a step that is due.
local EPSILON = 1e-9

function FixedStep.new(rate: number, maxSteps: number): FixedStep
	if rate <= 0 or maxSteps < 1 then
		error("FixedStep: the rate and maxSteps must be positive", 2)
	end
	return setmetatable({ length = 1 / rate, maxSteps = maxSteps, pending = 0, dropped = 0 }, FixedStep)
end

-- How many steps to run after a frame of so many seconds.
function FixedStep.advance(self: FixedStep, seconds: number): number
	self.pending += math.max(0, seconds)
	local steps = math.floor(self.pending / self.length + EPSILON)
	self.pending = math.max(0, self.pending - steps * self.length)
	if steps > self.maxSteps then
		self.dropped += steps - self.maxSteps
		steps = self.maxSteps
	end
	return steps
end

-- How far the time is between the last step and the next, from 0 to 1.
function FixedStep.alpha(self: FixedStep): number
	return math.min(1, self.pending / self.length)
end

return FixedStep
