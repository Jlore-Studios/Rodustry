--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.Ratekeeper, Timekeeper and TaskQueue, on the simulation's clock.

local assert = require("../../../assert")
local Ratekeeper = require("../../../../src/core/arc/util/Ratekeeper")
local TaskQueue = require("../../../../src/core/arc/util/TaskQueue")
local Threads = require("../../../../src/core/arc/util/Threads")
local Time = require("../../../../src/core/arc/util/Time")
local Timekeeper = require("../../../../src/core/arc/util/Timekeeper")

-- Advances the clock by whole tenths of a second, so that a count of milliseconds is exact.
local function passTenths(tenths: number)
	local from = Time.millis()
	repeat
		Time.updateGlobal()
	until Time.timeSinceMillis(from) >= tenths * 100
end

return {
	["a rate keeper allows cap uses until more than its spacing passes"] = function()
		local keeper = Ratekeeper.new()
		local function uses(n: number): string
			local out = {}
			for i = 1, n do
				out[i] = if keeper:allow(1000, 3) then "y" else "n"
			end
			return table.concat(out)
		end
		assert.equal(uses(5), "yyynn")
		assert.equal(keeper.occurences, 5)
		passTenths(5)
		assert.equal(uses(2), "nn")
		passTenths(6)
		assert.equal(uses(4), "yyyn")
		keeper:reset()
		assert.equal(uses(4), "yyyn")
	end,

	["a spacing isn't up until more than all of it has passed"] = function()
		local keeper = Ratekeeper.new()
		assert.truthy(keeper:allow(0, 1))
		assert.truthy(not keeper:allow(0, 1))
		keeper.lastTime = Time.millis() - 10
		assert.truthy(not keeper:allow(10, 1))
		assert.truthy(keeper:allow(9, 1))
	end,

	["a time keeper is ready at first, and again after its interval"] = function()
		for _, keeper in { Timekeeper.ofMillis(500), Timekeeper.ofTicks(30), Timekeeper.ofSeconds(0.5) } do
			assert.equal(keeper.intervalMs, 500)
			assert.truthy(keeper:get())
			assert.truthy(keeper:poll())
			assert.truthy(not keeper:poll())
			passTenths(4)
			assert.truthy(not keeper:get())
			passTenths(2)
			assert.truthy(keeper:get())
			assert.truthy(keeper:get())
			keeper:reset()
			assert.truthy(not keeper:get())
			keeper.lastTime = Time.millis() - 500
			assert.truthy(not keeper:get())
			keeper.lastTime -= 1
			assert.truthy(keeper:get())
		end
		-- (long)(1.1f / 60 * 1000), cut short
		assert.equal(Timekeeper.ofTicks(1.1).intervalMs, 18)
	end,

	["a task queue runs what was posted before the run, in order"] = function()
		local queue = TaskQueue.new()
		local log = {}
		queue:post(function()
			table.insert(log, "a")
			queue:post(function()
				table.insert(log, "later")
			end)
		end)
		queue:post(function()
			table.insert(log, "b")
		end)
		assert.equal(queue:size(), 2)
		queue:run()
		assert.equal(table.concat(log, " "), "a b")
		assert.equal(queue:size(), 1)
		queue:run()
		assert.equal(table.concat(log, " "), "a b later")
		queue:post(function()
			table.insert(log, "cleared")
		end)
		queue:clear()
		queue:run()
		assert.equal(#log, 3)
	end,

	["a task queue can wait before each, and what is posted meanwhile is for the next run"] = function()
		local queue = TaskQueue.new()
		local log = {}
		for i = 1, 3 do
			queue:post(function()
				table.insert(log, tostring(i))
			end)
		end
		Threads.setSlice(coroutine.yield :: any)
		local thread = coroutine.create(function()
			queue:run()
		end)
		local waits = -1
		repeat
			local ok, why = coroutine.resume(thread)
			assert.truthy(ok, tostring(why))
			waits += 1
			if waits == 1 then
				queue:post(function()
					table.insert(log, "later")
				end)
			end
		until coroutine.status(thread) == "dead"
		Threads.setSlice(nil)
		assert.equal(waits, 3)
		assert.equal(table.concat(log, " "), "1 2 3")
		queue:run()
		assert.equal(table.concat(log, " "), "1 2 3 later")
	end,
}
