--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/unit/NeoplasmUnitType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: data.

-- This is just a preset. Contains no new behavior.
local Env = require("../../world/meta/Env")
local Fx = require("../../content/Fx") :: any
local LiquidExplodeAbility = require("../../entities/abilities/LiquidExplodeAbility")
local LiquidRegenAbility = require("../../entities/abilities/LiquidRegenAbility")
local Liquids = require("../../content/Liquids") :: any
local Num = require("../../java/Num")
local Pal = require("../../graphics/Pal")
local RegenAbility = require("../../entities/abilities/RegenAbility")
local StatusEffects = require("../../content/StatusEffects")
local UnitType = require("../UnitType")

local NeoplasmUnitType = setmetatable({}, UnitType)
NeoplasmUnitType.__index = NeoplasmUnitType

export type NeoplasmUnitType = any

function NeoplasmUnitType.construct(self: NeoplasmUnitType, name: string)
	UnitType.construct(self, name)

	self.outlineColor = Pal.neoplasmOutline
	self.immunities:addAll({ StatusEffects.burning, StatusEffects.melting })
	self.envDisabled = Env.none
	self.drawCell = false

	local regen = RegenAbility.new()
	-- fully regen in 70 seconds
	regen.percentAmount = Num.f32(Num.f32(1 / (70 * 60)) * 100)
	self.abilities:add(regen)

	local explode = LiquidExplodeAbility.new()
	explode.liquid = Liquids.neoplasm
	self.abilities:add(explode)

	local liquidRegen = LiquidRegenAbility.new()
	liquidRegen.liquid = Liquids.neoplasm
	liquidRegen.slurpEffect = Fx.neoplasmHeal
	self.abilities:add(liquidRegen)

	-- green flashing is unnecessary since they always regen
	self.healFlash = true

	self.healColor = Pal.neoplasm1

	--TODO
	-- - liquid regen ability
	-- - new explode effect
end

function NeoplasmUnitType.new(name: string): NeoplasmUnitType
	local self = setmetatable({}, NeoplasmUnitType)
	NeoplasmUnitType.construct(self, name)
	return self
end

function NeoplasmUnitType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == NeoplasmUnitType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return NeoplasmUnitType
