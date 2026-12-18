--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/Incinerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no building.

-- A powered block that burns whatever items and incinerable liquids are fed into it once
-- its building is hot, with a flame drawn in flameColor.
--
-- Partial (port/status.json): the building, IncineratorBuild, upstream's inner class,
-- comes with the buildings, and with it the burning and the flame. The block itself is
-- only its data.
local Block = require("../../Block")
local Color = require("../../../arc/graphics/Color")
local Fx = require("../../../content/Fx")

local Incinerator = setmetatable({}, Block)
Incinerator.__index = Incinerator

export type Incinerator = any

function Incinerator.construct(self: Incinerator, name: string)
	Block.construct(self, name)
	self.effect = Fx.fuelburn
	self.flameColor = Color.valueOf("ffad9d")

	self.hasPower = true
	self.hasLiquids = true
	self.update = true
	self.solid = true
end

function Incinerator.new(name: string): Incinerator
	local self = setmetatable({}, Incinerator)
	Incinerator.construct(self, name)
	return self
end

-- Whether x is an Incinerator: its class, or a superclass of its class, is Incinerator.
function Incinerator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Incinerator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Incinerator
