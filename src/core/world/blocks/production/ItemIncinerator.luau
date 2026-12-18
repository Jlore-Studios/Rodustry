--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/ItemIncinerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and icons; no building.

-- An incinerator that accepts only items and optionally requires a liquid, e.g. slag:
-- its building burns items while it has efficiency, over the liquid it holds.
--
-- Partial (port/status.json): the building, ItemIncineratorBuild, upstream's inner
-- class, comes with the buildings, and with it the burning. The regions stay nil, and
-- icons hands them back unset, as LiquidBlock's does.
local Block = require("../../Block")
local Fx = require("../../../content/Fx")
local Num = require("../../../java/Num")

local f32 = Num.f32

local ItemIncinerator = setmetatable({}, Block)
ItemIncinerator.__index = ItemIncinerator

export type ItemIncinerator = any

function ItemIncinerator.construct(self: ItemIncinerator, name: string)
	Block.construct(self, name)
	self.effect = Fx.incinerateSlag
	self.effectChance = f32(0.2)

	self.liquidRegion = nil
	self.topRegion = nil

	self.update = true
	self.solid = true
end

function ItemIncinerator.new(name: string): ItemIncinerator
	local self = setmetatable({}, ItemIncinerator)
	ItemIncinerator.construct(self, name)
	return self
end

function ItemIncinerator.icons(self: ItemIncinerator): { any }
	return { self.region, self.topRegion }
end

-- Whether x is an ItemIncinerator: its class, or a superclass of its class, is ItemIncinerator.
function ItemIncinerator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ItemIncinerator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ItemIncinerator
