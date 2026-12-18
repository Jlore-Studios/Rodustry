--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/StatusFieldAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and the constructors; no units or stats.

-- Periodically applies a status effect to allies in range.
--
-- The translation: StatusFieldAbility(effect, duration, reload, range) and the package-private
-- StatusFieldAbility() are new(effect?, duration?, reload?, range?).
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update (Units.nearby).
--   - Stats: addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")

local f32 = Num.f32

local StatusFieldAbility = setmetatable({}, Ability)
StatusFieldAbility.__index = StatusFieldAbility

export type StatusFieldAbility = any

local function notPorted(what: string): never
	error(`StatusFieldAbility: not yet ported ({what})`, 3)
end

function StatusFieldAbility.construct(
	self: StatusFieldAbility,
	effect: any?,
	duration: number?,
	reload: number?,
	range: number?
)
	Ability.construct(self)
	self.effect = nil
	self.duration = 60
	self.reload = 100
	self.range = 20
	self.onShoot = false
	self.applyEffect = Fx.none
	self.activeEffect = Fx.overdriveWave
	self.effectX = 0
	self.effectY = 0
	self.parentizeEffects = false
	self.effectSizeParam = true
	self.color = Pal.accent

	self.timer = 0

	-- The constructor's body.
	if effect ~= nil then
		self.duration = f32(duration :: number)
		self.reload = f32(reload :: number)
		self.range = f32(range :: number)
		self.effect = effect
	end
end

function StatusFieldAbility.new(effect: any?, duration: number?, reload: number?, range: number?): StatusFieldAbility
	local self = setmetatable({}, StatusFieldAbility)
	StatusFieldAbility.construct(self, effect, duration, reload, range)
	return self
end

function StatusFieldAbility.update(_self: StatusFieldAbility, _unit: any)
	notPorted("units (M9)")
end

function StatusFieldAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == StatusFieldAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return StatusFieldAbility
