--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/entities/abilities/LiquidExplodeAbility.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no units or stats.

-- Deposits its liquid in puddles around the unit when it dies.
--
-- The translation: liquid (Liquids.water) is the holder's field, nil until the content build sets it, as
-- BulletType's status is.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Units (M9): death (Puddles, the world).
--   - Stats: addStats (Ability's, which errors the same way).
local Ability = require("./Ability")
local Liquids = require("../../content/Liquids")
local Num = require("../../java/Num")

local f32 = Num.f32

local LiquidExplodeAbility = setmetatable({}, Ability)
LiquidExplodeAbility.__index = LiquidExplodeAbility

export type LiquidExplodeAbility = any

local function notPorted(what: string): never
	error(`LiquidExplodeAbility: not yet ported ({what})`, 3)
end

function LiquidExplodeAbility.construct(self: LiquidExplodeAbility)
	Ability.construct(self)
	self.liquid = Liquids.water
	self.amount = 120
	self.radAmountScale = 5
	self.radScale = 1
	self.noiseMag = f32(6.5)
	self.noiseScl = 5
end

function LiquidExplodeAbility.new(): LiquidExplodeAbility
	local self = setmetatable({}, LiquidExplodeAbility)
	LiquidExplodeAbility.construct(self)
	return self
end

function LiquidExplodeAbility.death(_self: LiquidExplodeAbility, _unit: any)
	notPorted("Puddles")
end

function LiquidExplodeAbility.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidExplodeAbility then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidExplodeAbility
