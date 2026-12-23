--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Difficulty.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: constants share a metatable for methods.

-- How hard the campaign is.
--
-- The translation: a difficulty is a JavaEnum constant (name, ordinal) with its multipliers as fields, and the enum's
-- methods through its metatable. Difficulty.all holds them in order. Java lets a mod change a multiplier, so the
-- constants aren't frozen.
local Core = require("../arc/Core")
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

local Difficulty = {}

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

function Value.info(self: Difficulty): string
	local health, spawns, waveTime = self.enemyHealthMultiplier, self.enemySpawnMultiplier, self.waveTimeMultiplier
	local res = ""
	if health ~= 1 then
		res ..= Core.bundle:format("difficulty.enemyHealthMultiplier", { Difficulty.percentStat(health) }) .. "\n"
	end
	if spawns ~= 1 then
		res ..= Core.bundle:format("difficulty.enemySpawnMultiplier", { Difficulty.percentStat(spawns) }) .. "\n"
	end
	if waveTime ~= 1 then
		res ..= Core.bundle:format("difficulty.waveTimeMultiplier", { Difficulty.percentStatNeg(waveTime) }) .. "\n"
	end

	return if res == "" then Core.bundle:get("difficulty.nomodifiers") else res
end

function Value.localized(self: Difficulty): string
	return Core.bundle:get("difficulty." .. self.name)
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

Difficulty.casual = difficulty("casual", 0.5, 0.5, 2)
Difficulty.easy = difficulty("easy", 1, 0.75, 1.5)
Difficulty.normal = difficulty("normal", 1, 1, 1)
Difficulty.hard = difficulty("hard", 1.25, 1.5, 0.8)
Difficulty.eradication = difficulty("eradication", 1.5, 2, 0.6)

Difficulty.all = table.freeze(all)

return table.freeze(Difficulty)
