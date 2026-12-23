--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/game/Gamemode.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: no bundle; constants share a metatable for methods.

-- Defines preset rule sets.
--
-- The translation: a mode is a JavaEnum constant (name, ordinal) with its private rules and validator as its fields
-- applyRules and validator, and the enum's methods through its metatable (mode:apply(rules)). The constants are
-- Gamemode's fields, and Gamemode.all holds them in order.
--
-- Partial (port/status.json): description and toString need Core.bundle, and error "not yet ported".
local Num = require("../java/Num")
local Rules = require("./Rules")
local Time = require("../arc/util/Time")

local Mode = {}
Mode.__index = Mode

export type Gamemode = typeof(setmetatable(
	{} :: {
		name: string,
		ordinal: number,
		hidden: boolean,
		applyRules: (Rules.Rules) -> (),
		validator: (any) -> boolean,
	},
	Mode
))

local function notPorted(what: string): never
	error(`Gamemode: not yet ported ({what})`, 3)
end

-- Applies this preset to this ruleset.
function Mode.apply(self: Gamemode, rules: Rules.Rules): Rules.Rules
	self.applyRules(rules)
	return rules
end

-- Whether this mode can be played on the specified map.
function Mode.valid(self: Gamemode, map: any): boolean
	return self.validator(map)
end

function Mode.description(_self: Gamemode): string
	return notPorted("the bundle")
end

function Mode.toString(_self: Gamemode): string
	return notPorted("the bundle")
end

local all: { Gamemode } = {}

local function mode(
	name: string,
	hidden: boolean,
	applyRules: (Rules.Rules) -> (),
	validator: ((any) -> boolean)?
): Gamemode
	local made = table.freeze(setmetatable({
		name = name,
		ordinal = #all,
		hidden = hidden,
		applyRules = applyRules,
		validator = validator or function(_map: any): boolean
			return true
		end,
	}, Mode))
	table.insert(all, made)
	return made
end

local Gamemode = {}

Gamemode.survival = mode("survival", false, function(rules)
	rules.waveTimer = true
	rules.waves = true
end, function(map)
	return map.spawns > 0
end)

Gamemode.sandbox = mode("sandbox", false, function(rules)
	rules.infiniteResources = true
	rules.allowEditRules = true
	rules.waves = true
	rules.waveTimer = false
end)

Gamemode.attack = mode("attack", false, function(rules)
	rules.attackMode = true
	rules.waveTimer = true

	rules.waveSpacing = Num.f32(2 * Time.toMinutes)
	rules.waveTeam:rules().infiniteResources = true
end, function(map)
	return map.teams.size > 1
end)

Gamemode.pvp = mode("pvp", false, function(rules)
	rules.pvp = true
	rules.enemyCoreBuildRadius = 600
	rules.buildCostMultiplier = 1
	rules.buildSpeedMultiplier = 1
	rules.unitBuildSpeedMultiplier = 2
	rules.attackMode = true
end, function(map)
	return map.teams.size > 1
end)

Gamemode.editor = mode("editor", true, function(rules)
	rules.infiniteResources = true
	rules.instantBuild = true
	rules.editor = true
	rules.waves = false
	rules.waveTimer = false
end)

Gamemode.all = table.freeze(all)

return table.freeze(Gamemode)
