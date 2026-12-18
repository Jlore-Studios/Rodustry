--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/LiquidRegenAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no units or stats.

-- Heals the unit by slurping its liquid from the puddles under it.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): update (Puddles, the world).
--   - Stats: addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Fx = require("../../content/Fx")
local Num = require("../../java/Num")

local f32 = Num.f32

local LiquidRegenAbility = setmetatable({}, Ability)
LiquidRegenAbility.__index = LiquidRegenAbility

export type LiquidRegenAbility = any

local function notPorted(what: string): never
	error(`LiquidRegenAbility: not yet ported ({what})`, 3)
end

function LiquidRegenAbility.construct(self: LiquidRegenAbility)
	Ability.construct(self)
	self.liquid = nil
	self.slurpSpeed = 5
	self.regenPerSlurp = 6
	self.slurpEffectChance = f32(0.4)
	self.slurpEffect = Fx.heal
end

function LiquidRegenAbility.new(): LiquidRegenAbility
	local self = setmetatable({}, LiquidRegenAbility)
	LiquidRegenAbility.construct(self)
	return self
end

function LiquidRegenAbility.update(_self: LiquidRegenAbility, _unit: any)
	notPorted("Puddles")
end

function LiquidRegenAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidRegenAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidRegenAbility
