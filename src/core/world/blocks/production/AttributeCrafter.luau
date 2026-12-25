--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/AttributeCrafter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none.

-- A crafter that gains efficiency from the attribute of the floors under it: its building
-- crafts (and, with outputScale, yields) at baseEfficiency plus the floors' summed
-- attribute, capped by maxBoost.
--
-- The translation: a Tile is read through its ported methods, as Pump's are, and a floor's
-- attributes are its Attributes.
local Attribute = require("../../meta/Attribute")
local Bar = require("../../../ui/Bar")
local Block = require("../../Block")
local Core = require("../../../arc/Core")
local GenericCrafter = require("./GenericCrafter")
local Neighbors = require("../../../entities/Neighbors")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")

local f32 = Num.f32

local AttributeCrafter = setmetatable({}, GenericCrafter)
AttributeCrafter.__index = AttributeCrafter

export type AttributeCrafter = any

function AttributeCrafter.construct(self: AttributeCrafter, name: string)
	GenericCrafter.construct(self, name)
	self.attribute = Attribute.heat
	-- Base efficiency of the crafter.
	self.baseEfficiency = f32(1)
	-- Maximum efficiency/output boost from attributes.
	self.maxBoost = f32(1)
	-- Minimum efficiency required to place this block.
	self.minEfficiency = f32(-1)
	-- Whether to show this bar in the UI.
	self.displayEfficiency = true
	self.displayScaledOutput = true
	-- Whether liquid consumption scales with efficiency.
	self.scaleLiquidConsumption = false
	-- Scaled output (yield) multiplier, scales with attribute. <=0 to disable.
	self.outputScale = f32(0)
	-- Scaled efficiency (speed) multiplier, scales with attribute. <=0 to disable.
	self.boostScale = f32(1)
end

function AttributeCrafter.new(name: string): AttributeCrafter
	local self = setmetatable({}, AttributeCrafter)
	AttributeCrafter.construct(self, name)
	return self
end

function AttributeCrafter.drawPlace(self: AttributeCrafter, x: number, y: number, rotation: number, valid: boolean)
	GenericCrafter.drawPlace(self, x, y, rotation, valid)

	if
		(not self.displayEfficiency or self.boostScale <= 0)
		and (not self.displayScaledOutput or self.outputScale <= 0)
	then
		return
	end

	local function percent(base: number, scale: number): number
		local boost = Num.min(self.maxBoost, f32(scale * self:sumAttribute(self.attribute, x, y)))
		return Num.toInt(f32(f32(base + boost) * 100))
	end

	self:drawPlaceText(
		(
			if self.displayEfficiency and self.boostScale > 0
				then Core.bundle:format("bar.efficiency", { percent(self.baseEfficiency, self.boostScale) })
				else ""
		)
			.. (
				if self.displayScaledOutput and self.outputScale > 0
					then "\n" .. Core.bundle:format("bar.yield", { percent(1, self.outputScale) })
					else ""
			),
		x,
		y,
		valid
	)
end

function AttributeCrafter.setBars(self: AttributeCrafter)
	GenericCrafter.setBars(self)

	if
		(not self.displayEfficiency or self.boostScale <= 0) and (not self.displayScaledOutput or self.outputScale <= 0)
	then
		return
	end

	if self.displayEfficiency and self.boostScale > 0 then
		self:addBar("efficiency", function(entity: any): any
			return Bar.new(function(): string
				return Core.bundle:format("bar.efficiency", { Num.toInt(f32(entity:efficiencyMultiplier() * 100)) })
			end, function(): any
				return Pal.lightOrange
			end, function(): number
				return entity:efficiencyMultiplier()
			end)
		end)
	end
	if self.displayScaledOutput and self.outputScale > 0 then
		self:addBar("yield", function(entity: any): any
			return Bar.new(function(): string
				return Core.bundle:format("bar.yield", { Num.toInt(f32(entity:outputMultiplier() * 100)) })
			end, function(): any
				return Pal.lightOrange
			end, function(): number
				return entity:outputMultiplier()
			end)
		end)
	end
end

function AttributeCrafter.canPlaceOn(self: AttributeCrafter, tile: any, _team: any, _rotation: number): boolean
	--make sure there's enough efficiency at this location
	local sum = f32(0)
	for _, other in tile:getLinkedTilesAs(self, Block.tempTiles) do
		sum = f32(sum + other:floor().attributes:get(self.attribute))
	end
	return f32(self.baseEfficiency + sum) >= self.minEfficiency
end

function AttributeCrafter.setStats(self: AttributeCrafter)
	GenericCrafter.setStats(self)
	if self.outputScale > 0 then
		self.stats:add(
			if self.baseEfficiency <= f32(0.0001) then Stat.tiles else Stat.affinities,
			self.attribute,
			self.floating,
			f32(f32(self.boostScale * self.size) * self.size),
			f32(self.outputScale * self.size * self.size),
			Seq.with(table.unpack(self.outputItems)),
			self.craftTime,
			not self.displayEfficiency
		)
	else
		self.stats:add(
			if self.baseEfficiency <= f32(0.0001) then Stat.tiles else Stat.affinities,
			self.attribute,
			self.floating,
			f32(f32(self.boostScale * self.size) * self.size),
			not self.displayEfficiency
		)
	end
end

-- Java's AttributeCrafter.AttributeCrafterBuild.
local GenericCrafterBuild = GenericCrafter.GenericCrafterBuild
local AttributeCrafterBuild: any = setmetatable({}, GenericCrafterBuild)
AttributeCrafterBuild.__index = AttributeCrafterBuild
AttributeCrafter.AttributeCrafterBuild = AttributeCrafterBuild
AttributeCrafter.buildClass = AttributeCrafterBuild

function AttributeCrafterBuild.construct(self: any, block: any)
	GenericCrafterBuild.construct(self, block)
	self.attrsum = 0
end

function AttributeCrafterBuild.getProgressIncrease(self: any, base: number): number
	return f32(GenericCrafterBuild.getProgressIncrease(self, base) * self:efficiencyMultiplier())
end

function AttributeCrafterBuild.outputMultiplier(self: any): number
	local block = self.block
	return f32(
		f32(block.baseEfficiency + Num.min(block.maxBoost, f32(block.outputScale * self.attrsum)))
			+ block.attribute:env()
	)
end

function AttributeCrafterBuild.efficiencyMultiplier(self: any): number
	local block = self.block
	return f32(
		f32(block.baseEfficiency + Num.min(block.maxBoost, f32(block.boostScale * self.attrsum)))
			+ block.attribute:env()
	)
end

function AttributeCrafterBuild.efficiencyScale(self: any): number
	return if self.block.scaleLiquidConsumption
		then self:efficiencyMultiplier()
		else GenericCrafterBuild.efficiencyScale(self)
end

function AttributeCrafterBuild.scaleOutput(self: any, amount: number): number
	return if self.block.outputScale > 0 then f32(amount * self:outputMultiplier()) else amount
end

function AttributeCrafterBuild.pickedUp(self: any)
	self.attrsum = 0
	self.warmupField = 0
end

function AttributeCrafterBuild.onProximityUpdate(self: any)
	GenericCrafterBuild.onProximityUpdate(self)

	self.attrsum = self.block:sumAttribute(self.block.attribute, self.tile.x, self.tile.y)
end
Neighbors.own(AttributeCrafterBuild.onProximityUpdate)

-- Whether x is an AttributeCrafter: its class, or a superclass of its class, is AttributeCrafter.
function AttributeCrafter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == AttributeCrafter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return AttributeCrafter
