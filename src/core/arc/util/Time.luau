--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/util/Time.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: the clocks read simulated time; the default delta is 1.

-- Game time, in ticks (60 a second). The simulation advances it with update(); the host sets the delta.
--
-- The pure core never reads a clock (CLAUDE.md, rule 2), so nanos and millis tell simulated time: what updateGlobal()
-- has counted, at 60 ticks a second. Both start thirty days past 0, so that a "time of the last ..." field that starts at
-- 0 reads as long ago, as it does in Java. A host that wants real dates calls setMillis once, as it starts, with the time
-- then. Everything timed by them (a Ratekeeper, a Timer, fog, block flashes) so runs the same on every replay of the same
-- steps, as long as the host calls updateGlobal() each frame, as upstream's backends do through Application.defaultUpdate.
-- The clock stands still within a frame, so a loop upstream stops after some milliseconds runs to its end here; the parity
-- harness holds Java's clock to the same (tools/parity/ParityRun.java). They're longs in Java and plain numbers here,
-- exact for seventy days of nanos.
--
-- Upstream's default delta provider reads the frame time from Core.graphics; here it is a fixed 1, and a host that steps
-- at another rate calls setDeltaProvider. Runs are plain tables rather than pooled objects.
local Num = require("../../java/Num")

local f32 = Num.f32

local Time = {}

Time.toSeconds = 60
Time.toMinutes = 60 * 60
Time.toHours = 60 * 60 * 60
Time.nanosPerMilli = 1000000

-- Delta time in ticks, a float.
Time.delta = 1
-- Game time in ticks, a float.
Time.time = 0
-- Like time, but never stops: menus included.
Time.globalTime = 0

type DelayRun = { delay: number, finish: () -> () }

local timeRaw = 0
local globalTimeRaw = 0
local runs: { DelayRun } = {}
local marks: { number } = {}

-- Where nanos() and millis() start.
local ORIGIN_MILLIS = 30 * 24 * 60 * 60 * 1000
local ORIGIN_NANOS = ORIGIN_MILLIS * 1000000
local epochMillis = ORIGIN_MILLIS
local deltaimpl: () -> number = function()
	return 1
end

function Time.getRuns(): { DelayRun }
	return runs
end

function Time.setRuns(value: { DelayRun })
	runs = value
end

-- Runs a task after a delay in ticks, counted by update(). (Upstream's parameter is `delay`, which is also a Roblox
-- global the purity scan bans by name.)
function Time.run(delayTicks: number, r: () -> ())
	table.insert(runs, { delay = f32(delayTicks), finish = r })
end

-- Runs a task with a delay of several ticks, by the Timer. Unless the application is closed, this task will always
-- complete.
function Time.runTask(delayTicks: number, r: () -> ()): any
	return (require :: any)("./Timer").schedule(r, f32(delayTicks / 60))
end

function Time.mark()
	table.insert(marks, Time.nanos())
end

-- The milliseconds since the last mark(), which it takes. A value of -1 means mark() wasn't called beforehand.
function Time.elapsed(): number
	local mark = table.remove(marks)
	if mark == nil then
		return -1
	end
	return f32(f32(Time.timeSinceNanos(mark)) / 1000000)
end

-- Advances globalTime by the frame and takes the next delta from the provider. Upstream's frame is the real time since
-- the last frame, and its provider caps that at 3 ticks; here both are the provider's value.
function Time.updateGlobal()
	local frame = deltaimpl()
	globalTimeRaw += frame
	Time.delta = f32(frame)

	if timeRaw ~= timeRaw or timeRaw == math.huge or timeRaw == -math.huge then
		timeRaw = 0
	end

	Time.time = f32(timeRaw)
	Time.globalTime = f32(globalTimeRaw)
end

-- Moves the clocks that never stop on to a whole minute, a minute or more from now, so that nothing timed before is
-- still recent and milliseconds round the same way after each call: a host's, as it starts a new game. Not upstream's.
function Time.nextMinute()
	globalTimeRaw = (globalTimeRaw // Time.toMinutes + 2) * Time.toMinutes
	Time.globalTime = f32(globalTimeRaw)
end

-- Advances game time by delta and runs every task whose delay is up.
function Time.update()
	timeRaw += Time.delta

	if timeRaw ~= timeRaw or timeRaw == math.huge or timeRaw == -math.huge then
		timeRaw = 0
	end

	Time.time = f32(timeRaw)
	Time.globalTime = f32(globalTimeRaw)

	-- Java iterates the Seq live, so a run a task adds is counted down in the same update, and goes on with the same Seq
	-- when a task sets another (setRuns), which is then the one the finished are removed from. Finished runs are then
	-- removed in one pass, the rest keeping their order, as Seq.removeAll leaves them.
	local finished: { [DelayRun]: true } = {}
	local anyFinished = false
	local current = runs
	local i = 1
	while i <= #current do
		local run = current[i]
		run.delay = f32(run.delay - Time.delta)

		if run.delay <= 0 then
			run.finish()
			finished[run] = true
			anyFinished = true
		end
		i += 1
	end

	if anyFinished then
		local kept = 0
		for j = 1, #runs do
			local run = runs[j]
			if not finished[run] then
				kept += 1
				runs[kept] = run
			end
		end
		for j = #runs, kept + 1, -1 do
			runs[j] = nil
		end
	end
end

-- The game time as a double.
function Time.getInternalTime(): number
	return timeRaw
end

function Time.setInternalTime(timeInternal: number)
	timeRaw = timeInternal
	Time.time = f32(timeInternal)
end

-- Clears all delayed tasks.
function Time.clear()
	table.clear(runs)
end

function Time.setDeltaProvider(impl: () -> number)
	deltaimpl = impl
	Time.delta = f32(impl())
end

-- The current value of the simulation's timer, in nanoseconds.
function Time.nanos(): number
	return ORIGIN_NANOS + math.floor(globalTimeRaw * 1e9 / 60)
end

-- The simulation's date: the milliseconds since midnight, January 1, 1970 UTC, if the host set it.
function Time.millis(): number
	return epochMillis + math.floor(globalTimeRaw * 1000 / 60)
end

-- Sets what millis() reads now: a host's to call, once, as it starts. Not upstream's.
function Time.setMillis(millis: number)
	epochMillis = millis - math.floor(globalTimeRaw * 1000 / 60)
end

-- Convert nanoseconds time to milliseconds.
function Time.nanosToMillis(nanos: number): number
	return Num.idiv(nanos, Time.nanosPerMilli)
end

-- Convert milliseconds time to nanoseconds.
function Time.millisToNanos(millis: number): number
	return millis * Time.nanosPerMilli
end

-- Get the time in nanos passed since a previous time.
function Time.timeSinceNanos(prevTime: number): number
	return Time.nanos() - prevTime
end

-- Get the time in millis passed since a previous time.
function Time.timeSinceMillis(prevTime: number): number
	return Time.millis() - prevTime
end

return Time
