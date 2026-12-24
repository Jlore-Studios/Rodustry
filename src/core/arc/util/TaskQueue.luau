--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/TaskQueue.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: one thread, so no locks, and a place to wait between two (Threads.slice).

-- Functions to run later, in the order they were posted. One posted by another as it runs waits for the next run().
local Seq = require("../struct/Seq")
local Threads = require("./Threads")

local TaskQueue = {}
TaskQueue.__index = TaskQueue

export type TaskQueue = typeof(setmetatable({} :: { runnables: Seq.Seq, executedRunnables: Seq.Seq }, TaskQueue))

function TaskQueue.new(): TaskQueue
	return setmetatable({ runnables = Seq.new(), executedRunnables = Seq.new() }, TaskQueue)
end

function TaskQueue.run(self: TaskQueue)
	self.executedRunnables:clear()
	self.executedRunnables:addAll(self.runnables)
	self.runnables:clear()

	for _, runnable in self.executedRunnables do
		Threads.slice()
		runnable()
	end
end

function TaskQueue.size(self: TaskQueue): number
	return self.runnables.size
end

function TaskQueue.clear(self: TaskQueue)
	self.runnables:clear()
end

function TaskQueue.post(self: TaskQueue, runnable: () -> ())
	self.runnables:add(runnable)
end

return TaskQueue
