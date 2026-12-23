--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Difficulty.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: no bundle; constants share a metatable for methods.

-- How hard the campaign is.
--
-- The translation: a difficulty is a JavaEnum constant (name, ordinal) with its multipliers as fields, and the enum's
-- methods through its metatable. Difficulty.all holds them in order. Java lets a mod change a multiplier, so the
-- constants aren't frozen.
--
-- Partial (port/status.json): info and localized need Core.bundle, and error "not yet ported".
local Num = require("../java/Num")

local f32, toInt = Num.f32, Num.toInt

local Value = {}
Value.__index = Value

export type Difficulty = typeof(setmetatable(
	{} :: {
		name: string,
		ordinal: number,
		enemyHealthMultiplier: number,
		enemySpawnMultiplier: number,
		waveTimeMultiplier: number,
	},
	Value
))

function Value.info(_self: Difficulty): string
	error("Difficulty: not yet ported (the bundle)", 2)
end

function Value.localized(_self: Difficulty): string
	error("Difficulty: not yet ported (the bundle)", 2)
end

function Value.toString(self: Difficulty): string
	return self.name
end

local all: { Difficulty } = {}

local function difficulty(
	name: string,
	enemyHealthMultiplier: number,
	enemySpawnMultiplier: number,
	waveTimeMultiplier: number
): Difficulty
	local made = setmetatable({
		name = name,
		ordinal = #all,
		enemyHealthMultiplier = f32(enemyHealthMultiplier),
		enemySpawnMultiplier = f32(enemySpawnMultiplier),
		waveTimeMultiplier = f32(waveTimeMultiplier),
	}, Value)
	table.insert(all, made)
	return made
end

local Difficulty = {}

Difficulty.casual = difficulty("casual", 0.5, 0.5, 2)
Difficulty.easy = difficulty("easy", 1, 0.75, 1.5)
Difficulty.normal = difficulty("normal", 1, 1, 1)
Difficulty.hard = difficulty("hard", 1.25, 1.5, 0.8)
Difficulty.eradication = difficulty("eradication", 1.5, 2, 0.6)

Difficulty.all = table.freeze(all)

-- (int)(val * 100 - 100).
local function percent(val: number): number
	return toInt(f32(f32(val * 100) - 100))
end

function Difficulty.percentStat(val: number): string
	return (if percent(val) > 0 then "[negstat]+" else "[stat]") .. `{percent(val)}%[]`
end

function Difficulty.percentStatNeg(val: number): string
	return (if percent(val) > 0 then "[stat]+" else "[negstat]") .. `{percent(val)}%[]`
end

return table.freeze(Difficulty)
