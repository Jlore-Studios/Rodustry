--!strict
-- Rodustry: original file (GPL-3.0).
-- Time's clock, which counts frames where Arc's reads the system's (src/core/arc/util/Time.luau): the clock the parity
-- harness gives Java. Its game time is upstream's own tests, in tests/upstream/mindustry/ApplicationTests.spec.luau.

local assert = require("../../../assert")
local Time = require("../../../../src/core/arc/util/Time")

local function frames(count: number)
	for _ = 1, count do
		Time.updateGlobal()
	end
end

return {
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
