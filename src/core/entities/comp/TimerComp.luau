--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/TimerComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: the timer field is timerField.

-- An entity's timers (docs/ENTITY_COMPONENTS.md): one Interval with the timer method. Upstream's time parameter is
-- ticks (the purity scan bans time); Float.isInfinite(time) is time == math.huge or time == -math.huge.
--
-- The field shares its name with the method, so it takes a Field suffix (CLAUDE.md, rule 3). Each instance has its own
-- Interval, as Java's initializer gives it.
local EntityComp = require("./EntityComp")
local Interval = require("../../arc/util/Interval")
local Time = require("../../arc/util/Time")

local TimerComp = {}

export type Fields = {
	timerField: Interval.Interval,
}

TimerComp.fields = {}

TimerComp.component = {
	name = "TimerComp",
	depends = { EntityComp } :: { any },
	fresh = {
		{
			name = "timerField",
			make = function()
				return Interval.new(6)
			end,
		},
	},
}

function TimerComp.timer(entity: any, index: number, ticks: number): boolean
	if ticks == math.huge or ticks == -math.huge then
		return false
	end
	local timers = entity.timerField
	if timers == nil then
		-- a building that doesn't update has none until it asks (Building.construct)
		timers = Interval.new(entity.block.timers)
		entity.timerField = timers
	end
	-- Interval.get, without its calls: buildings ask thousands of times a tick
	local times = timers.times
	local last = times[index + 1]
	if last == nil then
		return timers:get(index, ticks)
	end
	local now = Time.time
	if vector.create(now - last, 0, 0).x >= ticks or now < last then
		times[index + 1] = now
		return true
	end
	return false
end

return TimerComp
