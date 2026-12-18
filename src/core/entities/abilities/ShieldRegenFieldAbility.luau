--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/ShieldRegenFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and the constructors; no units, sounds or stats.

-- Periodically adds shield to allies in range, up to a cap.
--
-- The translation: ShieldRegenFieldAbility(amount, max, reload, range) and the package-private
-- ShieldRegenFieldAbility() are new(amount?, max?, reload?, range?). sound (Sounds.shieldWave) isn't
-- ported (LICENSES.md): the field stays nil, which the content check skips.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update (Units.nearby).
--   - Stats: addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")

local f32 = Num.f32

local ShieldRegenFieldAbility = setmetatable({}, Ability)
ShieldRegenFieldAbility.__index = ShieldRegenFieldAbility

export type ShieldRegenFieldAbility = any

local function notPorted(what: string): never
	error(`ShieldRegenFieldAbility: not yet ported ({what})`, 3)
end

function ShieldRegenFieldAbility.construct(
	self: ShieldRegenFieldAbility,
	amount: number?,
	max: number?,
	reload: number?,
	range: number?
)
	Ability.construct(self)
	self.amount = 1
	self.max = 100
	self.reload = 100
	self.range = 60
	self.applyEffect = Fx.shieldApply
	self.activeEffect = Fx.shieldWave
	self.sound = nil
	self.soundVolume = f32(0.7)
	self.parentizeEffects = false

	self.timer = 0
	self.applied = false

	-- The constructor's body.
	if amount ~= nil then
		self.amount = f32(amount)
		self.max = f32(max :: number)
		self.reload = f32(reload :: number)
		self.range = f32(range :: number)
	end
end

function ShieldRegenFieldAbility.new(
	amount: number?,
	max: number?,
	reload: number?,
	range: number?
): ShieldRegenFieldAbility
	local self = setmetatable({}, ShieldRegenFieldAbility)
	ShieldRegenFieldAbility.construct(self, amount, max, reload, range)
	return self
end

function ShieldRegenFieldAbility.update(_self: ShieldRegenFieldAbility, _unit: any)
	notPorted("units (M9)")
end

function ShieldRegenFieldAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ShieldRegenFieldAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ShieldRegenFieldAbility
