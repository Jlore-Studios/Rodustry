--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Timer.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the application's update runs it, not a thread; simulation time.

-- Executes tasks in the future on the main loop.
-- @author Nathan Sweet
--
-- The translation:
-- - Java's timer thread, a listener of the application, wakes when a task is due and posts it to the application. Here
--   the listener's update() does what the thread does each time it wakes, so a due task is posted on the frame that
--   reaches its time, and runs when the application next runs what was posted.
-- - The time is Time.nanos(), the simulation's own clock, so the same steps run the same tasks at the same ticks. A
--   millisecond count, a long in Java, is a number.
-- - Task.new(run) makes a task of a function, Java's anonymous subclass. post, schedule and Java's other statics take a
--   Task or a function. The overloads by arity are one function each: schedule(timerTask, delaySeconds, intervalSeconds?,
--   repeatCount?), and scheduleTask the same.
-- - A task that errors does so where the application runs it, as in Java.
local ApplicationListener = require("../ApplicationListener")
local Num = require("../../java/Num")
local Seq = require("../struct/Seq")
local Time = require("./Time")

local f32 = Num.f32
local TWO63 = 2 ^ 63

local Timer = {}
Timer.__index = Timer

export type Timer = typeof(setmetatable({} :: { tasks: Seq.Seq }, Timer))

-- Core requires this module's users, so it's required on first use.
local Core: any
local function getCore(): any
	Core = Core or (require :: any)("../Core")
	return Core
end

-- System.nanoTime() / 1000000.
local function nowMillis(): number
	return Time.nanos() // Time.nanosPerMilli
end

-- (long)(seconds * 1000).
local function toMillis(seconds: number): number
	local ms = f32(seconds * 1000)
	if ms ~= ms then
		return 0
	end
	return math.clamp(if ms < 0 then math.ceil(ms) else math.floor(ms), -TWO63, TWO63) + 0
end

-- now + millis, where a long wraps: a delay longer than a long holds (an infinite one, say) is due at once.
local function later(now: number, millis: number): number
	local at = now + millis
	return if at >= TWO63 then at - 2 * TWO63 else at
end

-- Runnable that can be scheduled on a Timer.
-- @author Nathan Sweet
local Task = {}
Task.__index = Task
Timer.Task = Task

export type Task = typeof(setmetatable(
	{} :: {
		app: any,
		executeTimeMillis: number,
		intervalMillis: number,
		repeatCount: number,
		timer: Timer?,
		-- What the task does. If this is the last time the task will be ran or the task is first cancelled, it may be
		-- scheduled again in this function.
		run: () -> (),
	},
	Task
))

function Task.new(run: () -> ()): Task
	local app = getCore().app -- Store which app to post
	if app == nil then
		error("IllegalStateException: Core.app not available.", 0)
	end
	return setmetatable({
		app = app,
		executeTimeMillis = 0,
		intervalMillis = 0,
		repeatCount = 0,
		timer = nil :: Timer?,
		run = run,
	}, Task)
end

-- Cancels the task. It will not be executed until it is scheduled again. This method can be called at any time.
function Task.cancel(self: Task)
	local timer = self.timer
	self.executeTimeMillis = 0
	self.timer = nil
	if timer ~= nil then
		timer.tasks:remove(self, true)
	end
end

-- Returns true if this task is scheduled to be executed in the future by a timer.
function Task.isScheduled(self: Task): boolean
	return self.timer ~= nil
end

-- Returns the time in milliseconds when this task will be executed next.
function Task.getExecuteTimeMillis(self: Task): number
	return self.executeTimeMillis
end

-- Runs the timers on the application's updates; pauses, resumes and disposes them with it.
local TimerThread = setmetatable({}, ApplicationListener :: any)
TimerThread.__index = TimerThread

local thread: any = nil

function TimerThread.new(): any
	local self: any = setmetatable({}, TimerThread)
	self.files = getCore().files
	self.instances = Seq.new(1)
	self.instance = nil
	self.pauseMillis = 0
	getCore().app:addListener(self)
	self:resume()
	return self
end

function TimerThread.update(self: any)
	if thread ~= self or self.files ~= getCore().files then
		self:dispose()
		return
	end
	if self.pauseMillis == 0 then
		local timeMillis = nowMillis()
		local waitMillis = 5000
		for i = 0, self.instances.size - 1 do
			waitMillis = self.instances:get(i):update(timeMillis, waitMillis)
		end
	end
end

function TimerThread.resume(self: any)
	if getCore().app:isDesktop() then
		return
	end
	local delayMillis = nowMillis() - self.pauseMillis
	for i = 0, self.instances.size - 1 do
		self.instances:get(i):delay(delayMillis)
	end
	self.pauseMillis = 0
end

function TimerThread.pause(self: any)
	-- allow tasks to run in the background on desktop
	if getCore().app:isDesktop() then
		return
	end
	self.pauseMillis = nowMillis()
end

function TimerThread.dispose(self: any) -- OK to call multiple times.
	if thread == self then
		thread = nil
	end
	self.instances:clear()
	getCore().app:removeListener(self)
end

local function getThread(): any
	if thread == nil or thread.files ~= getCore().files then
		if thread ~= nil then
			thread:dispose()
		end
		thread = TimerThread.new()
	end
	return thread
end

function Timer.new(): Timer
	local self = setmetatable({ tasks = Seq.new(false, 8) }, Timer)
	self:start()
	return self
end

-- Timer instance singleton for general application wide usage. Static methods on Timer make convenient use of this
-- instance.
function Timer.instance(): Timer
	local current = getThread()
	if current.instance == nil then
		current.instance = Timer.new()
	end
	return current.instance
end

local function asTask(timerTask: Task | () -> ()): Task
	return if type(timerTask) == "function" then Task.new(timerTask) else timerTask
end

-- Schedules a task on Timer.instance(). See postTask.
function Timer.post(timerTask: Task | () -> ()): Task
	local timer = Timer.instance()
	return timer:postTask(asTask(timerTask))
end

-- Schedules a task on Timer.instance(). See scheduleTask.
function Timer.schedule(
	timerTask: Task | () -> (),
	delaySeconds: number,
	intervalSeconds: number?,
	repeatCount: number?
): Task
	local timer = Timer.instance()
	return timer:scheduleTask(asTask(timerTask), delaySeconds, intervalSeconds, repeatCount)
end

-- Schedules a task to occur once as soon as possible, but not sooner than the start of the next frame.
function Timer.postTask(self: Timer, timerTask: Task): Task
	return self:scheduleTask(timerTask, 0, 0, 0)
end

-- Schedules a task to occur after the delay: once if there is no interval, and with one, again at that interval, repeatCount
-- more times, or until cancelled if repeatCount is negative (the default with an interval).
function Timer.scheduleTask(
	self: Timer,
	timerTask: Task,
	delaySeconds: number,
	intervalSeconds: number?,
	repeatCount: number?
): Task
	if timerTask.timer ~= nil then
		error("IllegalArgumentException: The same task may not be scheduled twice.", 0)
	end
	timerTask.timer = self
	timerTask.executeTimeMillis = later(nowMillis(), toMillis(delaySeconds))
	timerTask.intervalMillis = toMillis(intervalSeconds or 0)
	timerTask.repeatCount = repeatCount or (if intervalSeconds == nil then 0 else -1)
	self.tasks:add(timerTask)
	return timerTask
end

-- Stops the timer, tasks will not be executed and time that passes will not be applied to the task delays.
function Timer.stop(self: Timer)
	getThread().instances:remove(self, true)
end

-- Starts the timer if it was stopped.
function Timer.start(self: Timer)
	local instances = getThread().instances
	if instances:contains(self, true) then
		return
	end
	instances:add(self)
end

-- Cancels all tasks.
function Timer.clear(self: Timer)
	for i = 0, self.tasks.size - 1 do
		local timerTask = self.tasks:get(i)
		timerTask.executeTimeMillis = 0
		timerTask.timer = nil
	end
	self.tasks:clear()
end

-- Returns true if the timer has no tasks in the queue.
function Timer.isEmpty(self: Timer): boolean
	return self.tasks.size == 0
end

-- Posts every task due at timeMillis. Returns how long until the next is due, waitMillis at most.
function Timer.update(self: Timer, timeMillis: number, waitMillis: number): number
	local i, n = 0, self.tasks.size
	while i < n do
		local timerTask: Task = self.tasks:get(i)
		if timerTask.executeTimeMillis > timeMillis then
			waitMillis = math.min(waitMillis, timerTask.executeTimeMillis - timeMillis)
			i += 1
			continue
		end
		if timerTask.repeatCount == 0 then
			timerTask.timer = nil
			self.tasks:removeInt(i)
			i -= 1
			n -= 1
		else
			timerTask.executeTimeMillis = later(timeMillis, timerTask.intervalMillis)
			waitMillis = math.min(waitMillis, timerTask.intervalMillis)
			if timerTask.repeatCount > 0 then
				timerTask.repeatCount -= 1
			end
		end
		timerTask.app:post(timerTask.run)
		i += 1
	end
	return waitMillis
end

-- Adds the specified delay to all tasks.
function Timer.delay(self: Timer, delayMillis: number)
	for i = 0, self.tasks.size - 1 do
		self.tasks:get(i).executeTimeMillis += delayMillis
	end
end

return Timer
