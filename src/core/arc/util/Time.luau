--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Time.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: the clock is the frames'; no Timer; the default delta is 1.

-- Game time, in ticks (60 a second). The simulation advances it with update(); the host sets the delta.
--
-- The pure core never reads a clock (CLAUDE.md, rule 2), so nanos() and millis() give the frames' time: a sixtieth of a
-- second for each tick updateGlobal() has counted. The clock stands still within a frame, so a loop upstream stops after
-- some milliseconds runs to its end here, and an interval upstream measures in milliseconds is as many ticks on every
-- machine. The parity harness holds Java's clock to the same (tools/parity/ParityRun.java).
--
-- Left out: mark and elapsed (profiling), and runTask (a real-time Timer). Upstream's default delta provider reads the
-- frame time from Core.graphics; here it is a fixed 1, and a host that steps at another rate calls setDeltaProvider.
-- Runs are plain tables rather than pooled objects.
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

-- Advances game time by delta and runs every task whose delay is up.
function Time.update()
	timeRaw += Time.delta

	if timeRaw ~= timeRaw or timeRaw == math.huge or timeRaw == -math.huge then
		timeRaw = 0
	end

	Time.time = f32(timeRaw)
	Time.globalTime = f32(globalTimeRaw)

	-- Java iterates the Seq live, so a run a task adds is counted down in the same update. Finished runs are then
	-- removed in one pass, the rest keeping their order, as Seq.removeAll leaves them.
	local finished: { [DelayRun]: true } = {}
	local anyFinished = false
	local i = 1
	while i <= #runs do
		local run = runs[i]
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

-- The frames' time in nanoseconds: good to a nanosecond for a hundred days of play. Java's is the system's timer.
function Time.nanos(): number
	return math.floor(globalTimeRaw * 1e9 / 60)
end

-- The frames' time in milliseconds. Java's is the time since 1970.
function Time.millis(): number
	return math.floor(globalTimeRaw * 1000 / 60)
end

function Time.nanosToMillis(nanos: number): number
	-- Java's long division, which truncates.
	local millis = nanos / Time.nanosPerMilli
	return if millis < 0 then math.ceil(millis) else math.floor(millis)
end

function Time.millisToNanos(millis: number): number
	return millis * Time.nanosPerMilli
end

function Time.timeSinceNanos(prevTime: number): number
	return Time.nanos() - prevTime
end

function Time.timeSinceMillis(prevTime: number): number
	return Time.millis() - prevTime
end

-- Clears all delayed tasks.
function Time.clear()
	table.clear(runs)
end

function Time.setDeltaProvider(impl: () -> number)
	deltaimpl = impl
	Time.delta = f32(impl())
end

return Time
