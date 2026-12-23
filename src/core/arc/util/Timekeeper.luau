--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Timekeeper.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: times are numbers.

-- Keeps track of a time interval. The time is Time.millis(), which the simulation's own clock gives.
local Num = require("../../java/Num")
local Time = require("./Time")

local f32 = Num.f32

local Timekeeper = {}
Timekeeper.__index = Timekeeper

export type Timekeeper = typeof(setmetatable({} :: { intervalMs: number, lastTime: number }, Timekeeper))

function Timekeeper.ofMillis(ms: number): Timekeeper
	return setmetatable({ intervalMs = ms, lastTime = 0 }, Timekeeper)
end

function Timekeeper.ofTicks(ticks: number): Timekeeper
	return Timekeeper.ofSeconds(f32(ticks / 60))
end

function Timekeeper.ofSeconds(seconds: number): Timekeeper
	local ms = f32(seconds * 1000)
	return Timekeeper.ofMillis((if ms < 0 then math.ceil(ms) else math.floor(ms)) + 0)
end

-- Whether the interval has passed since the last reset(); resets the timer if so.
function Timekeeper.poll(self: Timekeeper): boolean
	local result = self:get()
	if result then
		self:reset()
	end
	return result
end

-- Whether the interval has passed since the last reset().
function Timekeeper.get(self: Timekeeper): boolean
	return Time.timeSinceMillis(self.lastTime) > self.intervalMs
end

-- Resets the timer; the interval will need to pass until get() returns true again.
function Timekeeper.reset(self: Timekeeper)
	self.lastTime = Time.millis()
end

return Timekeeper
