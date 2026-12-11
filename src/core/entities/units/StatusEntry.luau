--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/units/StatusEntry.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: translated to Luau.

-- A status effect on a unit, and how long it has left. set(effect, time) names its float parameter duration.
local StatusEntry = {}
StatusEntry.__index = StatusEntry

type Fields = {
	effect: any,
	time: number,
	-- for interval damage
	damageTime: number,
	-- all of these are for the dynamic effect only!
	damageMultiplier: number,
	healthMultiplier: number,
	speedMultiplier: number,
	reloadMultiplier: number,
	buildSpeedMultiplier: number,
	dragMultiplier: number,
	armorOverride: number,
}

export type StatusEntry = typeof(setmetatable({} :: Fields, StatusEntry))

function StatusEntry.new(): StatusEntry
	return setmetatable({
		effect = nil,
		time = 0,
		damageTime = 0,
		damageMultiplier = 1,
		healthMultiplier = 1,
		speedMultiplier = 1,
		reloadMultiplier = 1,
		buildSpeedMultiplier = 1,
		dragMultiplier = 1,
		armorOverride = -1,
	}, StatusEntry)
end

function StatusEntry.set(self: StatusEntry, effect: any, duration: number): StatusEntry
	self.effect = effect
	self.time = duration
	return self
end

return StatusEntry
