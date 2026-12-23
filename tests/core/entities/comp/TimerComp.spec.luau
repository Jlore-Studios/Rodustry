--!strict
-- Rodustry: original file (GPL-3.0).
-- TimerComp (src/core/entities/comp/TimerComp.luau): the Interval timer. An infinite time never fires, as
-- Float.isInfinite does; otherwise the call reaches Interval.get, which runs against Time.time here.

local assert = require("../../../assert")
local Interval = require("../../../../src/core/arc/util/Interval")
local Time = require("../../../../src/core/arc/util/Time")
local TimerComp = require("../../../../src/core/entities/comp/TimerComp")

return {
	["an infinite time never fires"] = function()
		local entity = { timerField = Interval.new(6) }
		assert.truthy(not (TimerComp.timer(entity, 0, math.huge)))
		assert.truthy(not (TimerComp.timer(entity, 0, -math.huge)))
	end,

	["a finite time runs the Interval"] = function()
		local saved = Time.time
		Time.time = 0
		local entity = { timerField = Interval.new(6) }
		assert.truthy(not (TimerComp.timer(entity, 1, 10)))
		Time.time = 10
		assert.truthy(TimerComp.timer(entity, 1, 10))
		Time.time = 15
		assert.truthy(not (TimerComp.timer(entity, 1, 10)))
		Time.time = 20
		assert.truthy(TimerComp.timer(entity, 1, 10))
		Time.time = saved
	end,
}
