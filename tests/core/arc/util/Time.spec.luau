--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.Time: ticks, delayed runs, and the clocks that tell simulated time.

local assert = require("../../../assert")
local Num = require("../../../../src/core/java/Num")
local Time = require("../../../../src/core/arc/util/Time")

local function frames(count: number)
	for _ = 1, count do
		Time.updateGlobal()
	end
end

return {
	["updateGlobal moves the clocks a tick at a time, and update doesn't"] = function()
		local nanos, millis = Time.nanos(), Time.millis()
		-- from an origin of thirty days: a clock near 0 would make a "time of the last ..." of 0 look recent
		assert.near(nanos - Time.globalTime / 60 * 1e9, 2.592e15, 1e6)
		for _ = 1, 60 do
			Time.updateGlobal()
			Time.update()
		end
		assert.truthy(math.abs(Time.timeSinceNanos(nanos) - 1e9) <= 1)
		assert.equal(Time.timeSinceMillis(millis), 1000)
		nanos = Time.nanos()
		Time.update()
		assert.equal(Time.nanos(), nanos)
		assert.equal(Time.nanos() % 1, 0)
		assert.equal(Time.millis() % 1, 0)
	end,

	["the clocks follow the delta provider"] = function()
		Time.setDeltaProvider(function()
			return 2.5
		end)
		local millis = Time.millis()
		for _ = 1, 24 do
			Time.updateGlobal()
		end
		Time.setDeltaProvider(function()
			return 1
		end)
		assert.equal(Time.timeSinceMillis(millis), 1000)
	end,

	["a host sets the date once, and it goes on from there"] = function()
		Time.updateGlobal()
		local before = Time.millis()
		assert.near(before - Time.globalTime / 60 * 1000, 2.592e9, 2)
		Time.setMillis(1.7e12)
		assert.equal(Time.millis(), 1.7e12)
		for _ = 1, 3 do
			Time.updateGlobal()
		end
		assert.truthy(math.abs(Time.timeSinceMillis(1.7e12) - 50) <= 1)
		-- back to where it would be, for the specs after this
		Time.setMillis(before + Time.timeSinceMillis(1.7e12))
	end,

	["elapsed is the time since the last mark, or -1 without one"] = function()
		assert.equal(Time.elapsed(), -1)
		Time.mark()
		for _ = 1, 6 do
			Time.updateGlobal()
		end
		Time.mark()
		assert.equal(Time.elapsed(), 0)
		assert.near(Time.elapsed(), 100, 1e-4)
		assert.equal(Time.elapsed(), -1)
	end,

	["nextMinute goes on to a whole minute, one away or more, and leaves the game's time"] = function()
		for _ = 1, 5 do
			Time.updateGlobal()
		end
		local time, millis = Time.time, Time.millis()
		Time.nextMinute()
		local passed = Time.timeSinceMillis(millis)
		assert.truthy(passed >= 60000 and passed <= 120000)
		assert.equal(Time.globalTime % 3600, 0)
		assert.equal(Time.time, time)
		millis = Time.millis()
		Time.nextMinute()
		assert.equal(Time.timeSinceMillis(millis), 120000)
	end,

	["nanos and millis convert as Java's longs do"] = function()
		assert.equal(Time.nanosToMillis(1999999), 1)
		assert.equal(Time.nanosToMillis(-1999999), -1)
		assert.equal(Time.millisToNanos(3), 3000000)
	end,

	["update runs what's due, and clear drops the rest"] = function()
		local log = {}
		Time.run(2, function()
			table.insert(log, "two")
		end)
		Time.run(1, function()
			table.insert(log, "one")
			-- added during the update, so counted down in it
			Time.run(1, function()
				table.insert(log, "now")
			end)
		end)
		Time.run(5, function()
			table.insert(log, "never")
		end)
		Time.update()
		assert.equal(table.concat(log, " "), "one now")
		Time.update()
		assert.equal(table.concat(log, " "), "one now two")
		Time.clear()
		for _ = 1, 5 do
			Time.update()
		end
		assert.equal(#log, 3)
	end,

	["the internal time is a double, and its infinities and NaN start over"] = function()
		local before = Time.getInternalTime()
		Time.setInternalTime(0.1)
		assert.equal(Time.getInternalTime(), 0.1)
		assert.equal(Time.time, Num.f32(0.1))
		for _, bad in { math.huge, -math.huge, 0 / 0 } do
			Time.setInternalTime(bad)
			Time.updateGlobal()
			assert.equal(Time.getInternalTime(), 0)
			Time.setInternalTime(bad)
			Time.update()
			assert.equal(Time.getInternalTime(), 0)
		end
		Time.setInternalTime(before)
	end,

	["the clock moves a sixtieth of a second a tick, and stands still within a frame"] = function()
		Time.setDeltaProvider(function()
			return 1
		end)
		-- Another spec may have left a part of a tick, so this one counts from where it starts, over whole seconds, and from
		-- a time past 0.
		frames(7)
		local nanos, millis = Time.nanos(), Time.millis()
		assert.equal(Time.timeSinceMillis(millis), 0)
		Time.update()
		assert.equal(Time.millis(), millis, "only updateGlobal moves it")
		frames(60)
		assert.equal(Time.timeSinceNanos(nanos), 1e9)
		assert.equal(Time.timeSinceMillis(millis), 1000)
		frames(3)
		assert.equal(Time.timeSinceMillis(millis), 1050)
		frames(1)
		-- 1066.67 ms, cut to whole ones as Java's clock is; within one of it, from wherever this started.
		assert.truthy(math.abs(Time.timeSinceMillis(millis) - 1066.5) < 1)
		for _ = 1, 3 do
			assert.equal(Time.millis() % 1, 0, "whole milliseconds")
			assert.equal(Time.nanos() % 1, 0, "whole nanoseconds")
			assert.truthy(math.abs(Time.nanosToMillis(Time.nanos()) - Time.millis()) <= 1)
			frames(1)
		end
	end,

	["conversions truncate, as Java's long division does"] = function()
		assert.equal(Time.nanosToMillis(16666666), 16)
		assert.equal(Time.nanosToMillis(-16666666), -16)
		assert.equal(Time.millisToNanos(8), 8000000)
	end,
}
