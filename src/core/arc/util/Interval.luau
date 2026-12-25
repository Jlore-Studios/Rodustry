--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/util/Interval.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: get(time) and get(id, time) are one method; time is ticks; times is a Luau array.

-- Timers in game ticks (Time.time), each an index into times, Java's from 0: get(id, ticks) is true once that many
-- ticks have passed since that timer last went off, and restarts it. get(ticks) is timer 0. Upstream's parameter is
-- time, a Roblox global the purity scan bans by name.

local Time = require("./Time")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local Interval = {}
Interval.__index = Interval

export type Interval = typeof(setmetatable({} :: { times: { number } }, Interval))

-- times[id] as Java indexes it: errors, as Java's array does, outside 0 to length - 1.
local function slot(self: Interval, id: number): number
	local length = #self.times
	if id < 0 or id >= length then
		error(`Index {id} out of bounds for length {length}`, 3)
	end
	return id + 1
end

-- Interval(capacity), 1 timer if not given.
function Interval.new(capacity: number?): Interval
	local times = table.create(capacity or 1, 0)
	return setmetatable({ times = times }, Interval)
end

-- get(ticks) is get(0, ticks).
function Interval.get(self: Interval, id: number, ticks: number?): boolean
	if ticks == nil then
		return self:get(0, id)
	end
	local times = self.times
	if id >= #times then
		error(`Out of bounds! Max timer size is {#times}!`, 2)
	end
	-- check(id, ticks), in place: every unit asks its timers in each tick
	local now, last = Time.time, times[id + 1]
	if last == nil then
		return self:check(id, ticks)
	end
	if f32(now - last) >= ticks or now < last then
		times[id + 1] = now
		return true
	end
	return false
end

function Interval.check(self: Interval, id: number, ticks: number): boolean
	local last = self.times[slot(self, id)]
	return f32(Time.time - last) >= ticks or Time.time < last
end

function Interval.reset(self: Interval, id: number, ticks: number)
	self.times[slot(self, id)] = f32(Time.time - ticks)
end

function Interval.clear(self: Interval)
	for i = 1, #self.times do
		self.times[i] = 0
	end
end

function Interval.getTime(self: Interval, id: number): number
	return f32(Time.time - self.times[slot(self, id)])
end

function Interval.getTimes(self: Interval): { number }
	return self.times
end

return Interval
