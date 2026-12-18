--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/Ability.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, copy and the empty hooks; no units, drawing or stats.

-- A unit ability: a behavior that updates each frame, with one synced float (data).
--
-- The translation:
--   - The field display keeps its name, which the content dump uses, so the method display(Table) that shares
--     it is displayTable (CLAUDE.md, rule 3, as Weapon's bulletUnit).
--   - copy() is Java's clone: a shallow copy of the fields under the same class, as Weapon.copy does it.
--   - abilityStat's Object... is a Luau array (CLAUDE.md, rule 3).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Stats: displayTable, addStats, abilityStat, localized and getBundle (the bundle, the UI tables).
--   A subclass's unit behavior (update, draw, death, created) waits for the units (M9), as each subclass
--   says; the hooks upstream leaves empty here stay empty.
local Ability = {}
Ability.__index = Ability

export type Ability = any

Ability.descriptionWidth = 350

local function notPorted(what: string): never
	error(`Ability: not yet ported ({what})`, 3)
end

function Ability.construct(self: Ability)
	-- If false, this ability does not show in unit stats.
	self.display = true
	-- the one and only data variable that is synced.
	self.data = 0
end

function Ability.new(): Ability
	local self = setmetatable({}, Ability)
	Ability.construct(self)
	return self
end

function Ability.update(_self: Ability, _unit: any) end

function Ability.draw(_self: Ability, _unit: any) end

function Ability.death(_self: Ability, _unit: any) end

function Ability.created(_self: Ability, _unit: any) end

function Ability.init(_self: Ability, _type: any) end

function Ability.displayBars(_self: Ability, _unit: any, _bars: any) end

function Ability.displayTable(_self: Ability, _t: any)
	notPorted("stats")
end

function Ability.addStats(_self: Ability, _t: any)
	notPorted("stats")
end

function Ability.abilityStat(_self: Ability, _stat: string, _values: { any }): string
	return notPorted("the bundle")
end

function Ability.copy(self: Ability): Ability
	local out: any = setmetatable({}, getmetatable(self))
	for key, value in self do
		out[key] = value
	end
	return out
end

-- Localized ability name; mods should override this.
function Ability.localized(_self: Ability): string
	return notPorted("the bundle")
end

function Ability.getBundle(_self: Ability): string
	return notPorted("the bundle")
end

function Ability.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Ability then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Ability
