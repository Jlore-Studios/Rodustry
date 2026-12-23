--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/comp/TimerComp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: translated to Luau.

-- An entity's timers (docs/ENTITY_COMPONENTS.md): one Interval with the timer method. Upstream's time parameter is
-- ticks (the purity scan bans time); Float.isInfinite(time) is time == math.huge or time == -math.huge.
--
-- The field shares its name with the method, so it takes a Field suffix (CLAUDE.md, rule 3).
-- timerField is per-instance: Java's new Interval(6) runs per instance, so an entity's constructor assigns
-- Interval.new(6) itself; no shared Interval here could serve as its default. fields stays empty.
local TimerComp = {}

export type Fields = {}

TimerComp.fields = {} :: Fields

function TimerComp.timer(entity: any, index: number, ticks: number): boolean
	if ticks == math.huge or ticks == -math.huge then
		return false
	end
	return entity.timerField:get(index, ticks)
end

return TimerComp
