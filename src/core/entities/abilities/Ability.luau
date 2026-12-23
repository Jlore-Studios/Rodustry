--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/Ability.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: its method display is displayTable, as the field keeps the name.

-- A unit ability: a behavior that updates each frame, with one synced float (data).
--
-- The translation:
--   - The field display keeps its name, which the content dump uses, so the method display(Table) that shares
--     it is displayTable (CLAUDE.md, rule 3, as Weapon's bulletUnit).
--   - copy() is Java's clone: a shallow copy of the fields under the same class, as Weapon.copy does it.
--   - abilityStat's Object... is a Luau array (CLAUDE.md, rule 3).
local Class = require("../../java/Class")
local Core = require("../../arc/Core")
local Styles = require("../../ui/Styles")

local Ability = {}
Ability.__index = Ability

export type Ability = any

Ability.descriptionWidth = 350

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

function Ability.displayTable(self: Ability, t: any)
	t:table(Styles.grayPanel, function(a: any)
		a:add("[accent]" .. self:localized()):padBottom(4):center():top():expandX()
		a:row()
		a:left():top():defaults():left()
		self:addStats(a)
	end)
		:pad(5)
		:margin(10)
		:growX()
		:top()
		:uniformX()
end

function Ability.addStats(self: Ability, t: any)
	if Core.bundle:has(self:getBundle() .. ".description") then
		t:add(Core.bundle:get(self:getBundle() .. ".description")):wrap():width(Ability.descriptionWidth)
		t:row()
	end
end

function Ability.abilityStat(_self: Ability, stat: string, values: { any }): string
	return Core.bundle:format("ability.stat." .. stat, values)
end

function Ability.copy(self: Ability): Ability
	local out: any = setmetatable({}, getmetatable(self))
	for key, value in self do
		out[key] = value
	end
	return out
end

-- Localized ability name; mods should override this.
function Ability.localized(self: Ability): string
	return Core.bundle:get(self:getBundle())
end

-- An ability made in place has its class's own name here, which upstream takes from the superclass.
function Ability.getBundle(self: Ability): string
	local class = Class.of(self) :: any
	return "ability." .. string.lower((string.gsub(class:getSimpleName(), "Ability", "")))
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
