--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Threads.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: one thread: an executor runs a task where it's submitted.

-- Utilities for threaded programming, in one thread: the simulation has no other, so that the same steps always give the
-- same state.
--
-- The translation:
-- - An executor (src/core/java/ExecutorService.luau) runs each task to its end as it's submitted, whatever its thread
--   count, so every Future is done.
-- - await takes a Future, whose task's error it raises (Java wraps it in an ArcRuntimeException), or an executor to shut
--   down.
-- - `local` is a Luau keyword, so local(Prov) is localProv. Its ThreadLocal has get, set and remove.
-- - thread and daemon start a thread that runs beside its caller, usually in a loop, and sleep blocks: none can be done
--   here, so they error.
local Core: any -- it requires this module, so on first use
local ExecutorService = require("../../java/ExecutorService")
local Log = require("./Log")
local Throwable = require("../../java/Throwable")

local Threads = {}

local resting: ((long: boolean?) -> ())? = nil
local slicing: (() -> ())? = nil
local besides: ((() -> (), number?, (() -> number)?) -> ())? = nil

local ThreadLocal = {}
ThreadLocal.__index = ThreadLocal

export type ThreadLocal = typeof(setmetatable({} :: { prov: () -> any, set_: boolean, value: any }, ThreadLocal))

function ThreadLocal.get(self: ThreadLocal): any
	if not self.set_ then
		self.value = self.prov()
		self.set_ = true
	end
	return self.value
end

function ThreadLocal.set(self: ThreadLocal, value: any)
	self.value = value
	self.set_ = true
end

function ThreadLocal.remove(self: ThreadLocal)
	self.value = nil
	self.set_ = false
end

function Threads.localProv(prov: () -> any): ThreadLocal
	return setmetatable({ prov = prov, set_ = false, value = nil }, ThreadLocal)
end

-- The Future's result, or nothing for an executor, which it shuts down, waiting for its termination indefinitely.
function Threads.await(x: any): any
	if ExecutorService.Future.instanceOf(x) then
		return x:get()
	end
	x:shutdown()
	return nil
end

function Threads.awaitAll(futures: any)
	for _, f in futures do
		f:get()
	end
end

-- newThread's uncaught exception handler.
local function uncaught(e: any)
	Log.err("@", { tostring(e) })
end

-- Returns an executor with a fixed number of threads which do not expire: executor(name?, threads?) or
-- executor(threads).
function Threads.executor(_name: (string | number)?, _threads: number?): ExecutorService.ExecutorService
	return ExecutorService.new(uncaught)
end

-- Returns an executor with no max thread count. Threads expire after 1 minute of inactivity. min is the number of threads
-- to keep alive at all times after they are first started.
function Threads.unboundedExecutor(_name: string?, _min: number?): ExecutorService.ExecutorService
	return ExecutorService.new(uncaught)
end

-- Returns an executor with a max thread count. Threads expire after 1 minute of inactivity.
function Threads.boundedExecutor(_name: string?, _max: number): ExecutorService.ExecutorService
	return ExecutorService.new(uncaught)
end

function Threads.sleep(_ms: number, _ns: number?)
	error("Threads.sleep: the simulation can't wait", 2)
end

-- Not upstream's: work that takes long calls this where a host can stop for a moment to show something. Without such a
-- host it goes straight on. long: what comes next can't be cut into pieces and takes some ms, so a host does better to stop
-- here, if it has done anything since it last did.
function Threads.rest(long: boolean?)
	if resting ~= nil then
		resting(long)
	end
end

-- Not upstream's: a place within a frame of a game that is played, where a host whose frames are too long can go on in the next
-- one of its screen. Nothing is half done there. It is asked for each unit and each building, so it has to cost next to nothing.
function Threads.slice()
	if slicing ~= nil then
		slicing()
	end
end

-- What slice() does: a host's to say, or nil. Not upstream's.
function Threads.setSlice(run: (() -> ())?)
	slicing = run
end

-- What rest() does: a host's to say, or nil. Not upstream's.
function Threads.setRest(run: ((long: boolean?) -> ())?)
	resting = run
end

-- Not upstream's: rest() does this while `work` runs, and afterwards what it did before. Returns what `work` does.
function Threads.restingBy(run: ((long: boolean?) -> ())?, work: () -> ...any): ...any
	local before = resting
	resting = run
	local results = table.pack(pcall(work))
	resting = before
	if not results[1] then
		error(results[2], 0)
	end
	return table.unpack(results, 2, results.n)
end

-- Not upstream's: a task that Java gives another thread, and whose result the game takes whenever it comes. A host can run
-- it beside its frames, a bit in each, where it rests. Without such a host it is Core.executor's, which runs it here.
-- share: how many seconds of a frame it may take, for work that the player waits for. The host's own measure without it.
-- worth: says what it is worth just now, for work of which the most worthy is to be next.
function Threads.beside(run: () -> (), share: number?, worth: (() -> number)?)
	if besides ~= nil then
		besides(run, share, worth)
		return
	end
	Core = Core or (require :: any)("../Core")
	Core.executor:submit(run)
end

-- What beside(run, share, worth) does: a host's to say, or nil. Not upstream's.
function Threads.setBeside(run: ((() -> (), number?, (() -> number)?) -> ())?)
	besides = run
end

-- Throws an exception in the main game thread: a RuntimeException as it is, and any other, which here is an IOException or
-- an Error, as the cause of one.
function Threads.throwAppException(t: any)
	Core = Core or (require :: any)("../Core")
	Core.app:post(function()
		local thrown = Throwable.of(t)
		if Throwable.isIOException(thrown) or string.find(thrown.className, "Error$") then
			error(Throwable.new("java.lang.RuntimeException", thrown:toString(), thrown), 0)
		end
		error(t, 0)
	end)
end

-- Starts a new non-daemon thread: thread(runnable) or thread(name, runnable).
function Threads.thread(_name: any, _runnable: (() -> ())?): any
	return error("Threads.thread: there are no threads here; run it from the main loop", 2)
end

-- Starts a new daemon thread: daemon(runnable) or daemon(name, runnable).
function Threads.daemon(_name: any, _runnable: (() -> ())?): any
	return error("Threads.daemon: there are no threads here; run it from the main loop", 2)
end

return table.freeze(Threads)
