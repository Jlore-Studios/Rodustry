--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/StatUnit.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: the constructor's overloads are one.

-- Defines a unit of measurement for block stats.
--
-- The two-argument constructor is two Java overloads, by the second argument's type: new(name, space: boolean)
-- and new(name, icon: string), told apart as it runs.
local Core = require("../../arc/Core")
local Iconc = require("../../gen/Iconc")

local StatUnit = {}
StatUnit.__index = StatUnit

type Fields = { space: boolean, name: string, icon: string? }
export type StatUnit = typeof(setmetatable({} :: Fields, StatUnit))

function StatUnit.new(name: string, spaceOrIcon: any?): StatUnit
	local self = setmetatable({ space = true, name = name, icon = nil } :: Fields, StatUnit)
	if type(spaceOrIcon) == "boolean" then
		self.space = spaceOrIcon
	elseif type(spaceOrIcon) == "string" then
		self.icon = spaceOrIcon
	end
	return self
end

function StatUnit.localized(self: StatUnit): string
	if self == StatUnit.none then
		return ""
	end
	return Core.bundle:get("unit." .. string.lower(self.name))
end

StatUnit.blocks = StatUnit.new("blocks")
StatUnit.blocksSquared = StatUnit.new("blocksSquared")
StatUnit.worldUnits = StatUnit.new("worldUnits")
StatUnit.tilesSecond = StatUnit.new("tilesSecond")
StatUnit.powerSecond = StatUnit.new("powerSecond", "[accent]" .. utf8.char(Iconc.codes.power) .. "[]")
StatUnit.liquidSecond = StatUnit.new("liquidSecond", "[sky]" .. utf8.char(Iconc.codes.liquid) .. "[]")
StatUnit.itemsSecond = StatUnit.new("itemsSecond")
StatUnit.liquidUnits = StatUnit.new("liquidUnits", "[sky]" .. utf8.char(Iconc.codes.liquid) .. "[]")
StatUnit.powerUnits = StatUnit.new("powerUnits", "[accent]" .. utf8.char(Iconc.codes.power) .. "[]")
StatUnit.powerEquilibrium = StatUnit.new("powerEquilibrium")
StatUnit.heatUnits = StatUnit.new("heatUnits", "[red]" .. utf8.char(Iconc.codes.waves) .. "[]")
StatUnit.degrees = StatUnit.new("degrees")
StatUnit.seconds = StatUnit.new("seconds")
StatUnit.minutes = StatUnit.new("minutes")
StatUnit.shots = StatUnit.new("shots")
StatUnit.perSecond = StatUnit.new("perSecond", false)
StatUnit.perMinute = StatUnit.new("perMinute", false)
StatUnit.perShot = StatUnit.new("perShot", false)
StatUnit.perLeg = StatUnit.new("perLeg")
StatUnit.perSide = StatUnit.new("perSide")
StatUnit.timesSpeed = StatUnit.new("timesSpeed", false)
StatUnit.multiplier = StatUnit.new("multiplier", false)
StatUnit.percent = StatUnit.new("percent", false)
StatUnit.shieldHealth = StatUnit.new("shieldHealth")
StatUnit.none = StatUnit.new("none")
StatUnit.items = StatUnit.new("items")
StatUnit.instant = StatUnit.new("instant")

return StatUnit
