--!strict
-- Rodustry: derived from Mindustry tests/src/test/java/ApplicationTests.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: the timer tests so far.

-- Upstream's main test class. Each test keeps its Java name; the rest come with the systems they test.
local assert = require("../../assert")
local Events = require("../../../src/core/arc/Events")
local Num = require("../../../src/core/java/Num")
local Logic = require("../../../src/core/core/Logic")
local Time = require("../../../src/core/arc/util/Time")
local Vars = require("../../../src/core/Vars")
local GameState = require("../../../src/core/core/GameState")

local f32 = Num.f32

-- ApplicationTests.resetWorld(), the @BeforeEach. Its Logic listens to nothing here: the timers don't ask it to, and a
-- later spec's events are none of its business.
local function resetWorld()
	local logic: any = nil
	Events.collect(function()
		logic = Logic.new()
	end)()
	Time.setDeltaProvider(function()
		return 1
	end)
	logic:reset()
	Vars.state:set(GameState.State.menu)
end

return {
	timers = function()
		resetWorld()
		local ran = false
		Time.run(1.9999, function()
			ran = true
		end)

		Time.update()
		assert.equal(ran, false)
		Time.update()
		assert.equal(ran, true)
	end,

	manyTimers = function()
		resetWorld()
		local runs = 100000
		local total = 0
		for _ = 1, runs do
			Time.run(0.999, function()
				total += 1
			end)
		end
		assert.equal(total, 0)
		Time.update()
		assert.equal(total, runs)
	end,

	longTimers = function()
		resetWorld()
		Time.setDeltaProvider(function()
			return 3.4028234663852886e38 -- Float.MAX_VALUE
		end)
		Time.update()
		local steps = 100
		local delay = 100000
		Time.setDeltaProvider(function()
			return f32(f32(delay / steps) + f32(0.01))
		end)
		local runs = 100000
		local total = 0
		for _ = 1, runs do
			Time.run(delay, function()
				total += 1
			end)
		end
		assert.equal(total, 0)
		for _ = 1, steps do
			Time.update()
		end
		assert.equal(total, runs)
	end,
}
