--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.Threads and java.util.concurrent's executors: tasks run where they're submitted, and nothing starts a thread.

local assert = require("../../../assert")
local Core = require("../../../../src/core/arc/Core")
local Log = require("../../../../src/core/arc/util/Log")
local MockApplication = require("../../../../src/core/arc/mock/MockApplication")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Threads = require("../../../../src/core/arc/util/Threads")

return {
	["an executor runs a task as it's submitted"] = function()
		for _, executor in
			{ Threads.executor("x", 2), Threads.unboundedExecutor(), Threads.boundedExecutor("y", 1), Core.executor }
		do
			local ran = false
			local future = executor:submit(function()
				ran = true
				return 5
			end)
			assert.truthy(ran)
			assert.truthy(future:isDone())
			assert.truthy(not future:cancel(true))
			assert.truthy(not future:isCancelled())
			assert.equal(future:get(), 5)
			assert.equal(Threads.await(future), 5)
		end
	end,

	["a submitted task's error waits for get"] = function()
		local executor = Threads.executor()
		local bad = executor:submit(function()
			error("oops", 0)
		end)
		assert.errors(function()
			bad:get()
		end, "oops")
		local good = executor:submit(function()
			return nil
		end)
		Threads.awaitAll(Seq.with(good, good))
		assert.errors(function()
			Threads.awaitAll(Seq.with(good, bad))
		end, "oops")
	end,

	["an executed task's error is logged"] = function()
		local lines = {}
		local logger = Log.logger
		Log.logger = function(level: any, text: string)
			table.insert(lines, `{level.name} {text}`)
		end :: any
		local ok = pcall(function()
			Threads.executor():execute(function()
				error("oops", 0)
			end)
		end)
		Log.logger = logger
		assert.truthy(ok)
		assert.equal(#lines, 1)
		assert.truthy(string.find(lines[1], "err .*oops") ~= nil, lines[1])
	end,

	["an executor shuts down"] = function()
		local executor = Threads.executor()
		assert.truthy(not executor:isShutdown())
		Threads.await(executor)
		assert.truthy(executor:isShutdown())
		assert.truthy(executor:isTerminated())
		assert.errors(function()
			executor:submit(function() end :: any)
		end, "RejectedExecutionException")
		assert.errors(function()
			executor:execute(function() end)
		end, "RejectedExecutionException")
	end,

	["a thread local makes its value once"] = function()
		local count = 0
		local value = Threads.localProv(function()
			count += 1
			return count
		end)
		assert.equal(value:get(), 1)
		assert.equal(value:get(), 1)
		value:set(7)
		assert.equal(value:get(), 7)
		value:remove()
		assert.equal(value:get(), 2)
		-- nil is a value too
		value:set(nil)
		assert.equal(value:get(), nil)
	end,

	["an application's exception is raised on its loop"] = function()
		local app = Core.app
		Core.app = MockApplication.new()
		local ok, e = pcall(Threads.throwAppException :: (any) -> any, "oops")
		Core.app = app
		assert.truthy(not ok)
		assert.equal(e, "oops")
	end,

	["there are no threads"] = function()
		for _, start in { Threads.thread, Threads.daemon } do
			assert.errors(function()
				start("name", function() end)
			end, "no threads")
		end
		assert.errors(function()
			Threads.sleep(1)
		end, "can't wait")
	end,
}
