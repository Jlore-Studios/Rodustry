--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/RepairFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and the constructors; no units, sounds or stats.

-- Periodically heals damaged allies in range, optionally waiting until the heal is worth it (smartHeal).
--
-- The translation: RepairFieldAbility(), (amount, reload, range) and (amount, reload, range, healPercent)
-- are new(amount?, reload?, range?, healPercent?). sound (Sounds.healWave) isn't ported (LICENSES.md): the
-- field stays nil, which the content check skips. The protected static scratch list is the targets field.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update (Units.nearby).
--   - Stats: addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local Seq = require("../../arc/struct/Seq")

local f32 = Num.f32

local RepairFieldAbility = setmetatable({}, Ability)
RepairFieldAbility.__index = RepairFieldAbility

export type RepairFieldAbility = any

-- a high capacity is needed to account for t1 spam in custom gamemodes, but set too high it becomes expensive
RepairFieldAbility.targets = Seq.new(50)

local function notPorted(what: string): never
	error(`RepairFieldAbility: not yet ported ({what})`, 3)
end

function RepairFieldAbility.construct(
	self: RepairFieldAbility,
	amount: number?,
	reload: number?,
	range: number?,
	healPercent: number?
)
	Ability.construct(self)
	self.amount = 1
	self.reload = 100
	self.range = 60
	self.healPercent = 0
	self.healEffect = Fx.heal
	self.activeEffect = Fx.healWaveDynamic
	self.sound = nil
	self.soundVolume = f32(0.5)
	self.parentizeEffects = false
	-- Multiplies healing to units of the same type by this amount.
	self.sameTypeHealMult = 1
	-- Maximum number of units healed.
	self.maxTargets = -1

	-- If true, this ability will consider missing hp, number of targets, cooldowns...etc.
	self.smartHeal = false
	-- If a damaged unit health % is lower than this heal it as soon as possible. Values close to 1 will likely waste healing potential.
	self.smartHealPercent = 0
	-- A multiplier on potential healing efficiency. High values -> efficient aoe healing. Low values -> efficient single target healing.
	self.smartHealStrength = 1
	-- If all damaged units havent been hurt for at least this amount of time, force healing them, regardless of thresholds.
	self.smartDowntime = 480
	-- How often to check for healing when at least 1 damaged unit is found.
	self.smartInterval = 20
	-- Random initial reload multiplier to check for damaged units. Useful for desyncing healer timers once.
	self.randDesync = -1

	self.healTimer = 0
	self.downTimer = 0
	self.healthMissing = 0
	self.sumMaxHealth = 0
	self.sumTypeMult = 0
	self.healthChange = 0
	self.hasHealed = false
	self.healNow = false

	-- The constructors' bodies.
	if amount ~= nil then
		self.amount = f32(amount)
		self.reload = f32(reload :: number)
		self.range = f32(range :: number)
		if healPercent ~= nil then
			self.healPercent = f32(healPercent)
		end
	end
end

function RepairFieldAbility.new(
	amount: number?,
	reload: number?,
	range: number?,
	healPercent: number?
): RepairFieldAbility
	local self = setmetatable({}, RepairFieldAbility)
	RepairFieldAbility.construct(self, amount, reload, range, healPercent)
	return self
end

function RepairFieldAbility.update(_self: RepairFieldAbility, _unit: any)
	notPorted("units (M9)")
end

function RepairFieldAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RepairFieldAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RepairFieldAbility
