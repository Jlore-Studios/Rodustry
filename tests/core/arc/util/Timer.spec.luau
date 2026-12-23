--!strict
-- Rodustry: original file (GPL-3.0).
-- arc.util.Timer. The scripts of data/upstream/vectors/timer.json schedule, cancel, clear, delay and update one Timer's
-- tasks at made-up times; after each step the port's tasks, their times and order, and what was posted are Java's. The
-- rest is the application driving it, by the simulation's clock.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Application = require("../../../../src/core/arc/Application")
local Core = require("../../../../src/core/arc/Core")
local MockApplication = require("../../../../src/core/arc/mock/MockApplication")
local Seq = require("../../../../src/core/arc/struct/Seq")
local Time = require("../../../../src/core/arc/util/Time")
local Timer = require("../../../../src/core/arc/util/Timer")

local scripts = json.decode(fs.readFile("data/upstream/vectors/timer.json"))

local scratch = buffer.create(4)
local function float(bits: number): number
	buffer.writeu32(scratch, 0, bits)
	return buffer.readf32(scratch, 0)
end

-- An application whose listeners and posts are kept, as a real one's are: frame() is one of its frames.
local function makeApp(kind: any): any
	local TestApp: any = setmetatable({}, MockApplication)
	TestApp.__index = TestApp
	local app: any = setmetatable({ listeners = Seq.new(), posted = {} }, TestApp)
	function TestApp.getListeners(self: any): any
		return self.listeners
	end
	function TestApp.getType(_self: any): any
		return kind
	end
	function TestApp.post(self: any, runnable: () -> ())
		table.insert(self.posted, runnable)
	end
	function app.frame(self: any)
		Time.updateGlobal()
		for _, listener in self.listeners:copy() do
			listener:update()
		end
		local posted = self.posted
		self.posted = {}
		for _, runnable in posted do
			runnable()
		end
	end
	return app
end

local function withApp(kind: any, run: (app: any) -> ())
	local app, files = Core.app, Core.files
	Core.app = makeApp(kind)
	Core.files = {}
	local ok, e = pcall(run :: (any) -> any, Core.app)
	Core.app, Core.files = app, files
	if not ok then
		error(e, 0)
	end
end

local ApplicationType = Application.ApplicationType

return {
	["schedules, cancels, delays and updates are Java's"] = function()
		withApp(ApplicationType.desktop, function(app)
			for s, script in scripts do
				local timer = Timer.new()
				timer:stop()
				local tasks: { any } = {}
				local ids: { [any]: number } = {}
				for i, step in script do
					local where = `script {s}, step {i}, {step.op}`
					local args = step.args
					local result = nil
					app.posted = {}
					if step.op == "schedule" then
						-- it uses a local of the step, or Luau would make every task the one function
						local task = Timer.Task.new(function()
							return step
						end :: any)
						ids[task] = #tasks
						ids[task.run] = #tasks
						table.insert(tasks, task)
						local before = Time.nanos() // 1000000
						assert.truthy(timer:scheduleTask(task, float(args[1]), float(args[2]), args[3]) == task)
						-- as if the script's time were the clock's
						task.executeTimeMillis += step.now - before
					elseif step.op == "cancel" then
						tasks[args[1] + 1]:cancel()
					elseif step.op == "clear" then
						timer:clear()
					elseif step.op == "delay" then
						timer:delay(args[1])
					else
						result = timer:update(args[1], 5000)
					end

					assert.equal(result, step.result, where)
					local posted = {}
					for p, runnable in app.posted do
						posted[p] = ids[runnable]
					end
					assert.equal(posted, step.posted, where)
					assert.equal(timer:isEmpty(), step.empty, where)
					local state: { any } = {}
					for t, task in tasks do
						state[t] = {
							task:isScheduled(),
							task:getExecuteTimeMillis(),
							task.intervalMillis,
							task.repeatCount,
						} :: { any }
					end
					assert.equal(state, step.tasks, where)
					local order = {}
					for _, task in timer.tasks do
						table.insert(order, ids[task])
					end
					assert.equal(order, step.order, where)
				end
			end
		end)
	end,

	["the application's frames run tasks when they're due"] = function()
		withApp(ApplicationType.headless, function(app)
			local log = {}
			local frame = 0
			local function note(name: string): () -> ()
				return function()
					table.insert(log, `{name}{frame}`)
				end
			end
			-- 0.1 seconds is 100 ms: six ticks. The first of the repeats waits no time.
			Timer.schedule(note("once"), 0.1)
			local forever = Timer.schedule(note("every"), 0, 0.05)
			Timer.schedule(note("twice"), 0.05, 0.05, 1)
			Timer.post(Timer.Task.new(note("post")))
			Time.runTask(8, note("ticks"))
			for _ = 1, 10 do
				frame += 1
				app:frame()
			end
			assert.equal(table.concat(log, " "), "every1 post1 twice3 every4 once6 twice6 every7 ticks8 every10")
			assert.truthy(forever:isScheduled())
			forever:cancel()
			assert.truthy(not forever:isScheduled())
			assert.equal(forever:getExecuteTimeMillis(), 0)
			assert.truthy(Timer.instance():isEmpty())
		end)
	end,

	["a task can't be scheduled twice, but can from its own run"] = function()
		withApp(ApplicationType.headless, function(app)
			local count = 0
			local task: any
			task = Timer.Task.new(function()
				count += 1
				if count < 3 then
					Timer.schedule(task, 0)
				end
			end)
			Timer.schedule(task, 0)
			assert.errors(function()
				Timer.schedule(task, 0)
			end, "IllegalArgumentException: The same task may not be scheduled twice.")
			for _ = 1, 5 do
				app:frame()
			end
			assert.equal(count, 3)
		end)
	end,

	["pausing holds tasks back except on desktop"] = function()
		for _, kind in { ApplicationType.headless, ApplicationType.desktop } do
			withApp(kind, function(app)
				local ran: number? = nil
				local frame = 0
				Timer.schedule(function()
					ran = frame
				end, 0.1)
				local listener = app.listeners:first()
				listener:pause()
				for _ = 1, 30 do
					frame += 1
					app:frame()
				end
				assert.equal(ran, if kind == ApplicationType.desktop then 6 else nil)
				listener:resume()
				for _ = 1, 10 do
					frame += 1
					app:frame()
				end
				assert.equal(ran, if kind == ApplicationType.desktop then 6 else 36)
			end)
		end
	end,

	["another application's files end the timer thread"] = function()
		withApp(ApplicationType.headless, function(app)
			local first = Timer.instance()
			assert.truthy(Timer.instance() == first)
			assert.equal(app.listeners.size, 1)
			Core.files = {}
			assert.truthy(Timer.instance() ~= first)
			app:frame()
			assert.equal(app.listeners.size, 1)
			-- it ends by itself too, on its next update
			Core.files = {}
			app:frame()
			assert.equal(app.listeners.size, 0)
		end)
	end,

	["a stopped timer runs nothing, and a task needs an application"] = function()
		withApp(ApplicationType.headless, function(app)
			local count = 0
			local timer = Timer.new()
			timer:postTask(Timer.Task.new(function()
				count += 1
			end))
			timer:stop()
			app:frame()
			assert.equal(count, 0)
			timer:start()
			timer:start()
			app:frame()
			app:frame()
			assert.equal(count, 1)
			Core.app = nil
			assert.errors(function()
				Timer.Task.new(function() end)
			end, "IllegalStateException: Core.app not available.")
		end)
	end,
}
