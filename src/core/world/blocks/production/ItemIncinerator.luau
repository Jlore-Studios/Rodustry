--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/ItemIncinerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the loading of its regions.

-- An incinerator that accepts only items and optionally requires a liquid, e.g. slag:
-- its building burns items while it has efficiency, over the liquid it holds.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ItemIncineratorBuild is whole.
--     tests/productionreplay.luau holds it to Java, update by update.
--   - The @Load regions are Block.load's to fill, which isn't ported. What is drawn with them is
--     whole, and tests/productiondraws.luau holds it to Java.
local Block = require("../../Block")
local BlockStatus = require("../../meta/BlockStatus")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local Fx = require("../../../content/Fx")
local Mathf = require("../../../arc/math/Mathf")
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

-- Java's ItemIncinerator.ItemIncineratorBuild.
local ItemIncineratorBuild: any = setmetatable({}, Building)
ItemIncineratorBuild.__index = ItemIncineratorBuild
ItemIncinerator.ItemIncineratorBuild = ItemIncineratorBuild
ItemIncinerator.buildClass = ItemIncineratorBuild

function ItemIncineratorBuild.construct(self: any, block: any)
	Building.construct(self, block)
end

function ItemIncineratorBuild.updateTile(_self: any) end

function ItemIncineratorBuild.status(self: any): any
	return if not self.enabled
		then BlockStatus.logicDisable
		elseif self.efficiency > 0 then BlockStatus.active
		else BlockStatus.noInput
end

function ItemIncineratorBuild.draw(self: any)
	local block = self.block
	Building.draw(self)

	if block.liquidRegion:found() then
		Drawf.liquid(
			block.liquidRegion,
			self.x,
			self.y,
			f32(self.liquids:currentAmount() / block.liquidCapacity),
			self.liquids:current().color
		)
	end
	if block.topRegion:found() then
		Draw.rect(block.topRegion, self.x, self.y)
	end
end

function ItemIncineratorBuild.handleItem(self: any, _source: any, _item: any)
	if Mathf.chance(self.block.effectChance) then
		self.block.effect:at(self.x, self.y)
	end
end

function ItemIncineratorBuild.acceptItem(self: any, _source: any, _item: any): boolean
	return self.efficiency > 0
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
