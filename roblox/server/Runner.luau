--!strict
-- Rodustry: original file (GPL-3.0).
-- Runs a simulation on Heartbeat at upstream's 60 ticks a second. A tick that errors stops the runner and says why:
-- going on from a half-done tick would hide the fault and spoil the world.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FixedStep = require(ReplicatedStorage:WaitForChild("RodustryShared"):WaitForChild("FixedStep")) :: any

local Runner = {}
Runner.__index = Runner

Runner.TICKS_PER_SECOND = 60
-- The most ticks one Heartbeat runs.
Runner.CATCH_UP = 5

export type Runner = typeof(setmetatable(
	{} :: {
		step: any,
		tick: () -> (),
		connection: RBXScriptConnection?,
		-- Why it stopped, when a tick errored.
		failure: string?,
	},
	Runner
))

-- A runner that calls tick for every step. It isn't started.
function Runner.new(tick: () -> ()): Runner
	return setmetatable({
		step = FixedStep.new(Runner.TICKS_PER_SECOND, Runner.CATCH_UP),
		tick = tick,
		connection = nil :: RBXScriptConnection?,
		failure = nil :: string?,
	}, Runner)
end

function Runner.start(self: Runner)
	if self.connection ~= nil then
		return
	end
	self.failure = nil
	self.connection = RunService.Heartbeat:Connect(function(seconds: number)
		for _ = 1, self.step:advance(seconds) do
			local ok, err = xpcall(self.tick :: () -> any, debug.traceback)
			if not ok then
				self.failure = tostring(err)
				self:stop()
				warn(`Rodustry: the simulation stopped: {err}`)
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
