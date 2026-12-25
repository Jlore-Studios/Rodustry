--!strict
-- Rodustry: original file (GPL-3.0).
-- The worlds that a server has written for players and that have yet to be made packets of (WorldPack). To write one is a matter of one moment
-- of the game, but to pack it only takes the bytes that were written. That is most of what a player's coming stops a server for, so a host can
-- have a part of it done in each of its updates.
--
-- They are done in the order they came: what those of one round have alike, the first of them makes.
local Threads = require("../core/arc/util/Threads")

local WorldJobs = {}
WorldJobs.__index = WorldJobs

-- One world. data is its packet, once it is done.
export type Job = { data: buffer?, thread: thread?, problem: any }

export type WorldJobs = typeof(setmetatable({} :: { queue: { Job } }, WorldJobs))

function WorldJobs.new(): WorldJobs
	return setmetatable({ queue = {} }, WorldJobs)
end

-- `pack` gives the packet. It may ask nothing of the game, which goes on meanwhile, and calls Threads.rest where it can wait.
function WorldJobs.add(self: WorldJobs, pack: () -> buffer): Job
	local job: Job = { data = nil, thread = nil, problem = nil }
	job.thread = coroutine.create(function()
		job.data = pack()
	end)
	table.insert(self.queue, job)
	return job
end

-- Goes on until this one is done, or `enough` says that this is enough for now. Without it, it is done. Returns whether it is.
function WorldJobs.finish(self: WorldJobs, job: Job, enough: (() -> boolean)?): boolean
	local thread = nil
	local rest = if enough == nil
		then nil
		else function()
			-- Not in a thread that the work might have of its own.
			if coroutine.running() == thread and enough() then
				coroutine.yield()
			end
		end
	while job.data == nil do
		local first = self.queue[1]
		if first == nil then
			error(`WorldJobs: {job.problem or "it was dropped"}`, 0)
		end
		thread = first.thread :: thread
		local ok, problem = Threads.restingBy(rest, function(): (boolean, any)
			return coroutine.resume(thread :: thread)
		end)
		if ok and first.data == nil then
			return false
		end
		-- What it holds goes with its thread.
		first.thread = nil
		first.problem = if ok then nil else problem
		table.remove(self.queue, 1)
	end
	return true
end

-- Nobody waits for this one any more.
function WorldJobs.drop(self: WorldJobs, job: Job)
	local at = table.find(self.queue, job)
	if at ~= nil then
		table.remove(self.queue, at)
		job.thread = nil
	end
end

function WorldJobs.clear(self: WorldJobs)
	table.clear(self.queue)
end

return table.freeze(WorldJobs)
