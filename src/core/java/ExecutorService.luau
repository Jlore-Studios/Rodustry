--!strict
-- Rodustry: original file (GPL-3.0).
-- A stand-in for java.util.concurrent's ExecutorService and Future, for Arc's Threads and Core.executor. There are no
-- threads: a task runs to its end where it's submitted. That's a schedule Java allows, so code that is right on Java's
-- executors is right here, and the simulation doesn't depend on a scheduler.
--
-- - submit(task) returns a Future of what the function returns. If it errors, the Future holds the error, and get()
--   raises it: Java's wraps it in an ExecutionException, whose cause it is.
-- - execute(task) hands an error to the executor's uncaught exception handler, or raises it if there is none.
-- - After shutdown(), both refuse a task, as Java's do.
local ExecutorService = {}
ExecutorService.__index = ExecutorService

local Future = {}
Future.__index = Future
ExecutorService.Future = Future

export type Future = typeof(setmetatable({} :: { ok: boolean, result: any }, Future))
export type ExecutorService = typeof(setmetatable({} :: { handler: ((e: any) -> ())?, down: boolean }, ExecutorService))

function Future.instanceOf(x: any): boolean
	return type(x) == "table" and getmetatable(x) == Future
end

-- The task's result. Raises the task's error if it had one.
function Future.get(self: Future): any
	if not self.ok then
		error(self.result, 0)
	end
	return self.result
end

function Future.isDone(_self: Future): boolean
	return true
end

-- Whether it was cancelled: never, since the task is done.
function Future.cancel(_self: Future, _mayInterruptIfRunning: boolean): boolean
	return false
end

function Future.isCancelled(_self: Future): boolean
	return false
end

-- An executor whose execute() gives handler a task's error.
function ExecutorService.new(handler: ((e: any) -> ())?): ExecutorService
	return setmetatable({ handler = handler, down = false }, ExecutorService)
end

local function checkUp(self: ExecutorService)
	if self.down then
		error("RejectedExecutionException: the executor is shut down", 0)
	end
end

function ExecutorService.submit(self: ExecutorService, callable: () -> any): Future
	checkUp(self)
	local ok, result = pcall(callable)
	return setmetatable({ ok = ok, result = result }, Future)
end

function ExecutorService.execute(self: ExecutorService, runnable: () -> ())
	checkUp(self)
	local handler = self.handler
	if handler == nil then
		runnable()
		return
	end
	local ok, e = pcall(runnable :: () -> any)
	if not ok then
		handler(e)
	end
end

function ExecutorService.shutdown(self: ExecutorService)
	self.down = true
end

function ExecutorService.isShutdown(self: ExecutorService): boolean
	return self.down
end

function ExecutorService.isTerminated(self: ExecutorService): boolean
	return self.down
end

return table.freeze(ExecutorService)
