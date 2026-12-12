--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/type/unit/ErekirUnitType.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: data.

-- Config class for special Erekir unit properties.
local Env = require("../../world/meta/Env")
local Pal = require("../../graphics/Pal")
local UnitType = require("../UnitType")

local ErekirUnitType = setmetatable({}, UnitType)
ErekirUnitType.__index = ErekirUnitType

export type ErekirUnitType = any

function ErekirUnitType.construct(self: ErekirUnitType, name: string)
	UnitType.construct(self, name)
	self.outlineColor = Pal.darkOutline
	self.envDisabled = Env.space
	self.researchCostMultiplier = 10
end

function ErekirUnitType.new(name: string): ErekirUnitType
	local self = setmetatable({}, ErekirUnitType)
	ErekirUnitType.construct(self, name)
	return self
end

function ErekirUnitType.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ErekirUnitType then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ErekirUnitType
