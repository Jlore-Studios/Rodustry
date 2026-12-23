--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DirectionLiquidBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the block and its building; no drawing.

-- The direction bridge for liquids: what it holds crosses to the same bridge ahead,
-- and spills forward when there is none.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - Rendering: the building's drawing, which reads LiquidBlock. The bottom region stays
--     nil, and icons hands the regions back unset, as DirectionBridge's does.
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local DirectionBridge = require("./DirectionBridge")
local Num = require("../../../java/Num")

local f32 = Num.f32

local DirectionLiquidBridge = setmetatable({}, DirectionBridge)
DirectionLiquidBridge.__index = DirectionLiquidBridge

export type DirectionLiquidBridge = any

local function notPorted(what: string): never
	error(`DirectionLiquidBridge: not yet ported ({what})`, 3)
end

function DirectionLiquidBridge.construct(self: DirectionLiquidBridge, name: string)
	DirectionBridge.construct(self, name)
	self.timerFlow = self.timers
	self.timers += 1

	self.speed = f32(5)
	self.liquidPadding = f32(1)

	self.bottomRegion = nil

	self.outputsLiquid = true
	self.group = BlockGroup.liquids
	self.canOverdrive = false
	self.liquidCapacity = f32(20)
	self.hasLiquids = true
	self.regionRotated1 = 2
end

function DirectionLiquidBridge.new(name: string): DirectionLiquidBridge
	local self = setmetatable({}, DirectionLiquidBridge)
	DirectionLiquidBridge.construct(self, name)
	return self
end

function DirectionLiquidBridge.icons(self: DirectionLiquidBridge): { any }
	return { self.bottomRegion, self.region, self.dirRegion }
end

-- Java's DirectionLiquidBridge.DuctBridgeBuild.
local DuctBridgeBuild = setmetatable({}, DirectionBridge.DirectionBridgeBuild)
DuctBridgeBuild.__index = DuctBridgeBuild
DirectionLiquidBridge.DuctBridgeBuild = DuctBridgeBuild
DirectionLiquidBridge.buildClass = DuctBridgeBuild

function DuctBridgeBuild.construct(self: any, block: any)
	DirectionBridge.DirectionBridgeBuild.construct(self, block)
end

function DuctBridgeBuild.drawCached(_self: any)
	notPorted("rendering")
end

function DuctBridgeBuild.draw(_self: any)
	notPorted("rendering")
end

function DuctBridgeBuild.updateTile(self: any)
	local liquids, occupied = self.liquids, self.occupied
	local link = self:findLink()
	self.lastLink = link
	if link ~= nil then
		self:moveLiquid(link, liquids:current())
		link.occupied[self.rotation % 4 + 1] = self
	end

	if link == nil then
		if liquids:currentAmount() > f32(0.0001) and self:timer(self.block.timerFlow, 1) then
			self:moveLiquidForward(false, liquids:current())
		end
	end

	for i = 0, 3 do
		local from = occupied[i + 1]
		if from == nil or from.rotation ~= i or not from:isValid() or from.lastLink ~= self then
			occupied[i + 1] = nil
		end
	end
end

function DuctBridgeBuild.acceptLiquid(self: any, source: any, liquid: any): boolean
	local link = self:findLink()
	--only accept if there's an output point, or it comes from a link
	if
		link == nil
		and not (Building.instanceOf(source, DirectionBridge.DirectionBridgeBuild) and source:findLink() == self)
	then
		return false
	end

	local rel = self:relativeToEdge(source.tile)
	local liquids = self.liquids
	local from = self.occupied[(rel + 2) % 4 + 1]

	return self.block.hasLiquids
		and self.team == source.team
		and (liquids:current() == liquid or liquids:get(liquids:current()) < f32(0.2))
		and rel ~= self.rotation
		and (from == nil or from == source)
end

-- Whether x is a DirectionLiquidBridge: its class, or a superclass of its class, is DirectionLiquidBridge.
function DirectionLiquidBridge.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DirectionLiquidBridge then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DirectionLiquidBridge
