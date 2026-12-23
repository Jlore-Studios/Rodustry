--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/meta/StatValues.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: partial: the values that are plain text, and statusText; the other displays need the UI's elements.

-- Utilities for displaying certain stats in a table.
--
-- A StatValue is a function (StatValue's header), so each factory returns one. It takes the table it fills: an object
-- with upstream's Table's add(text), which returns a cell with left().
--
-- Partial (port/status.json): the values that are plain text are whole (string, bool, squared, number and the two
-- modifiers), and so are fixValue and statusText. The others put images, stacks and tables of arc's scene in the
-- table: displaying one errors "not yet ported", as do the helpers that return such an element (displayLiquid,
-- displayItem, stack, withTooltip).
--
-- Overloads by class or arity are one function telling its arguments apart as it runs; a varargs stack list is a
-- Luau array, so items(stacks), items(displayName, stacks), items(timePeriod, stacks) and items(filter) are the
-- one `items`, and liquids, content, blocks and ammo likewise.
local Core = require("../../arc/Core")
local Num = require("../../java/Num")
local StatUnit = require("./StatUnit")
local Strings = require("../../arc/util/Strings")

local f32 = Num.f32

local StatValues = {}

local function notPorted(what: string): never
	error(`StatValues: not yet ported ({what})`, 3)
end

local function displayFn(): (any) -> ()
	return function(_table: any)
		notPorted("UI")
	end
end

local function ammoStat(val: number): string
	return (if val > 0 then "[stat]+" else "[negstat]") .. Strings.autoFixed(val, 1)
end

local function multStat(val: number): string
	return (if val >= 1 then "[stat]" else "[negstat]") .. Strings.autoFixed(val, 2)
end

-- The unit's text after a value.
local function unitText(unit: StatUnit.StatUnit): string
	return (if unit.space then " " else "") .. unit:localized()
end

-- What number() and the modifiers share: the unit's icon and the value, then the unit, as one text or two.
local function valueFn(text: () -> string, unit: StatUnit.StatUnit, merge: boolean): (any) -> ()
	return function(table_: any)
		local l1, l2 = (if unit.icon == nil then "" else unit.icon .. " ") .. text(), unitText(unit)

		if merge then
			table_:add(l1 .. l2):left()
		else
			table_:add(l1):left()
			table_:add(l2):left()
		end
	end
end

function StatValues.string(value: string, args: { any }?): (any) -> ()
	local result = Strings.format(value, args)
	return function(table_: any)
		table_:add(result)
	end
end

function StatValues.bool(value: boolean): (any) -> ()
	return function(table_: any)
		table_:add(if not value then "@no" else "@yes")
	end
end

function StatValues.fixValue(value: number): string
	return Strings.autoFixed(value, 3)
end

function StatValues.squared(value: number, unit: StatUnit.StatUnit): (any) -> ()
	return function(table_: any)
		local fixed = StatValues.fixValue(value)
		table_:add(fixed .. "x" .. fixed)
		table_:add(unitText(unit))
	end
end

function StatValues.number(value: number, unit: StatUnit.StatUnit, merge: boolean?): (any) -> ()
	return valueFn(function()
		return StatValues.fixValue(value)
	end, unit, merge == true)
end

function StatValues.multiplierModifier(value: number, unit: StatUnit.StatUnit?, merge: boolean?): (any) -> ()
	return valueFn(function()
		return multStat(value)
	end, unit or StatUnit.multiplier, merge ~= false)
end

function StatValues.percentModifier(value: number, unit: StatUnit.StatUnit?, merge: boolean?): (any) -> ()
	return valueFn(function()
		return ammoStat(f32(f32(value - 1) * 100))
	end, unit or StatUnit.percent, merge ~= false)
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

-- Displays the chance for status effects
function StatValues.statusText(status: any, duration: number, chance: number): string
	return (if chance < 1 then Core.bundle:format("stat.chance", { Strings.autoFixed(f32(chance * 100), 4) }) else "")
		.. (if status:hasEmoji() then status:emoji() .. " " else "")
		.. "[stat]"
		.. status.localizedName
		.. (
			if status.reactive
				then ""
				else "[lightgray] ~ [stat]"
					.. Strings.autoFixed(f32(duration / 60), 1)
					.. "[lightgray] "
					.. Core.bundle:get("unit.seconds")
		)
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
