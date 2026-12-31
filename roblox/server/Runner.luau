--!strict
-- Rodustry: original file (GPL-3.0).
-- Runs a simulation on Heartbeat at upstream's 60 ticks a second. A server that is late takes the ticks that are due as one
-- longer step, as upstream's does, one that can't keep up has even steps of two ticks or more (Beats), and it goes back to a tick at a
-- time once it keeps up. A step that errors stops the runner and says why: going on from a half-done one would hide the fault and spoil the
-- world.
local RunService = game:GetService("RunService")

local Beats = require("./Beats")

local Runner = {}
Runner.__index = Runner

export type Runner = typeof(setmetatable(
	{} :: {
		beats: Beats.Beats,
		-- Its steps, to see how many were dropped.
		step: any,
		clock: () -> number,
		tick: (ticks: number) -> number?,
		connection: RBXScriptConnection?,
		-- Why it stopped, when a tick errored, and who hears of that.
		failure: string?,
		failed: ((problem: string) -> ())?,
	},
	Runner
))

-- A runner that calls tick for every step, with how many ticks it is, and failed if one errors. It isn't started. tick may return how many
-- seconds of it could as well have waited, which don't make a server slow. clock is os.clock, if nil.
function Runner.new(
	tick: (ticks: number) -> number?,
	failed: ((problem: string) -> ())?,
	clock: (() -> number)?
): Runner
	local beats = Beats.new()
	return setmetatable({
		beats = beats,
		step = beats.step,
		clock = clock or os.clock,
		tick = tick,
		connection = nil :: RBXScriptConnection?,
		failure = nil :: string?,
		failed = failed,
	}, Runner)
end

function Runner.start(self: Runner)
	if self.connection ~= nil then
		return
	end
	self.failure = nil
	self.connection = RunService.Heartbeat:Connect(function(seconds: number)
		local beats, clock = self.beats, self.clock
		local count, length = beats:advance(seconds)
		for _ = 1, count do
			if self.connection == nil then
				-- The tick before this one had it stopped.
				return
			end
			local began = clock()
			local ok, err = xpcall(self.tick :: (ticks: number) -> any, debug.traceback, length)
			if not ok then
				self.failure = tostring(err)
				self:stop()
				warn(`Rodustry: the simulation stopped: {err}`)
				if self.failed ~= nil then
					self.failed(self.failure :: string)
				end
				return
			end
			beats:took(clock() - began - (if type(err) == "number" then err else 0))
		end
	end)
end

function Runner.stop(self: Runner)
	if self.connection ~= nil then
		self.connection:Disconnect()
		self.connection = nil
	end
end

return Runner
