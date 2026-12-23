--!strict
-- Rodustry: original file (GPL-3.0).
-- Runs a simulation on Heartbeat at upstream's 60 ticks a second. A server that is late takes the ticks that are due as one
-- longer step, as upstream's does, and goes back to a tick at a time once it keeps up. A step that errors stops the runner
-- and says why: going on from a half-done one would hide the fault and spoil the world.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FixedStep = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("FixedStep")) :: any

local Runner = {}
Runner.__index = Runner

Runner.TICKS_PER_SECOND = 60
-- The most ticks one Heartbeat runs, which is the longest step there is (docs/API.md). Time past them is dropped.
Runner.LONGEST = 4
-- A Heartbeat is late when this many ticks have passed since the last one. Those of a server that keeps up are never quite
-- a tick apart, so now and then none is due and then two: these run one by one, and the game is as if on time.
Runner.LATE = 1.25

export type Runner = typeof(setmetatable(
	{} :: {
		step: any,
		tick: (ticks: number) -> (),
		connection: RBXScriptConnection?,
		-- Why it stopped, when a tick errored, and who hears of that.
		failure: string?,
		failed: ((problem: string) -> ())?,
	},
	Runner
))

-- A runner that calls tick for every step, with how many ticks it is, and failed if one errors. It isn't started.
function Runner.new(tick: (ticks: number) -> (), failed: ((problem: string) -> ())?): Runner
	return setmetatable({
		step = FixedStep.new(Runner.TICKS_PER_SECOND, Runner.LONGEST),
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
		local due = self.step:advance(seconds)
		local length = if seconds * Runner.TICKS_PER_SECOND >= Runner.LATE then due else 1
		for _ = 1, due, math.max(length, 1) do
			if self.connection == nil then
				-- The tick before this one had it stopped.
				return
			end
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
