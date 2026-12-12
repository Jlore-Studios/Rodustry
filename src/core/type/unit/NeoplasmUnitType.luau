--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/unit/NeoplasmUnitType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: data; the abilities wait for Ability.

-- This is just a preset. Contains no new behavior.
--
-- Partial (port/status.json): the RegenAbility, LiquidExplodeAbility and LiquidRegenAbility the constructor gives
-- the neoplasm units error "not yet ported (abilities)": Ability isn't ported, and the dump fills the field with
-- its data once the type registers.
local Env = require("../../world/meta/Env")
local Pal = require("../../graphics/Pal")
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

	-- The abilities wait for Ability (the header).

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
