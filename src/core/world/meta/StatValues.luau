--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/StatValues.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: partial: every display() needs the UI tables.

-- Utilities for displaying certain stats in a table.
--
-- A StatValue is a function (StatValue's header), so each factory returns one. Upstream's factories only build
-- the display closure (string() formats its text at once, as here); everything a display does needs arc's scene
-- tables, so calling one errors "not yet ported", as a block's bar functions do. The Table-returning helpers
-- (displayLiquid, displayItem, stack, withTooltip) error the same way, and statusText on the bundle. fixValue,
-- the one pure helper, is live.
--
-- Overloads by class or arity are one function telling its arguments apart as it runs; a varargs stack list is a
-- Luau array, so items(stacks), items(displayName, stacks), items(timePeriod, stacks) and items(filter) are the
-- one `items`, and liquids, content, blocks and ammo likewise.
local Strings = require("../../arc/util/Strings")

local StatValues = {}

local function notPorted(what: string): never
	error(`StatValues: not yet ported ({what})`, 3)
end

local function displayFn(): (any) -> ()
	return function(_table: any)
		notPorted("UI")
	end
end

function StatValues.string(value: string, args: { any }?): (any) -> ()
	local _result = Strings.format(value, args)
	return displayFn()
end

function StatValues.bool(_value: boolean): (any) -> ()
	return displayFn()
end

function StatValues.fixValue(value: number): string
	return Strings.autoFixed(value, 3)
end

function StatValues.squared(_value: number, _unit: any): (any) -> ()
	return displayFn()
end

function StatValues.number(_value: number, _unit: any, _merge: boolean?): (any) -> ()
	return displayFn()
end

function StatValues.multiplierModifier(_value: number, _unit: any?, _merge: boolean?): (any) -> ()
	return displayFn()
end

function StatValues.percentModifier(_value: number, _unit: any?, _merge: boolean?): (any) -> ()
	return displayFn()
end

function StatValues.liquid(_liquid: any, _amount: number, _perSecond: boolean): (any) -> ()
	return displayFn()
end

function StatValues.liquids(_a: any, _b: any, _c: any?): (any) -> ()
	return displayFn()
end

function StatValues.items(_a: any?, _b: any?): (any) -> ()
	return displayFn()
end

function StatValues.displayLiquid(_liquid: any, _amount: number, _perSecond: boolean): any
	return notPorted("UI")
end

function StatValues.withTooltip(_element: any, _content: any, _tooltip: boolean?): any
	return notPorted("UI")
end

function StatValues.statusText(_status: any, _duration: number, _chance: number): string
	return notPorted("Core.bundle")
end

function StatValues.stack(_a: any, _b: any?, _c: any?): any
	return notPorted("UI")
end

function StatValues.displayItem(_item: any, _amount: any?, _a: any?, _b: any?): any
	return notPorted("UI")
end

function StatValues.displayItemPercent(_item: any, _percent: number, _showName: boolean): any
	return notPorted("UI")
end

function StatValues.content(_a: any, _check: any?, _noneText: string?): (any) -> ()
	return displayFn()
end

function StatValues.blockEfficiency(_floor: any, _multiplier: number, _startZero: boolean): (any) -> ()
	return displayFn()
end

function StatValues.blocks(_a: any, _b: any?, _c: any?, _d: any?, _e: any?, _f: any?, _g: any?, _h: any?): (any) -> ()
	return displayFn()
end

function StatValues.statusEffects(_list: any): (any) -> ()
	return displayFn()
end

function StatValues.drillables(_a: number, _b: number, _c: number, _d: any, _e: any): (any) -> ()
	return displayFn()
end

function StatValues.boosters(_a: number, _b: number, _c: number, _d: boolean, _e: any): (any) -> ()
	return displayFn()
end

function StatValues.itemEffMultiplier(_a: any, _b: number, _c: any, _d: any?): (any) -> ()
	return displayFn()
end

function StatValues.liquidEffMultiplier(_a: any, _b: number, _c: any): (any) -> ()
	return displayFn()
end

function StatValues.speedBoosters(_a: string, _b: number, _c: number, _d: boolean, _e: any): (any) -> ()
	return displayFn()
end

function StatValues.itemBoosters(_a: string, _b: number, _c: number, _d: number, _e: any): (any) -> ()
	return displayFn()
end

function StatValues.weapons(_unit: any, _weapons: any): (any) -> ()
	return displayFn()
end

function StatValues.abilities(_abilities: any): (any) -> ()
	return displayFn()
end

function StatValues.ammo(_map: any, _a: any?, _b: any?, _c: any?): (any) -> ()
	return displayFn()
end

return StatValues
