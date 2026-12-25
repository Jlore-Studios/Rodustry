--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/LiquidRouter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none but the language's.

-- A solid tank that spills what it holds to every neighbour: upstream's router,
-- container and tank are all this class at different capacities.
local Draw = require("../../../arc/graphics/g2d/Draw")
local Idle = require("../../../entities/Idle")
local LiquidBlock = require("./LiquidBlock")
local LiquidFlow = require("./LiquidFlow")
local Num = require("../../../java/Num")

local f32 = Num.f32

local LiquidRouter = setmetatable({}, LiquidBlock)
LiquidRouter.__index = LiquidRouter

export type LiquidRouter = any

function LiquidRouter.construct(self: LiquidRouter, name: string)
	LiquidBlock.construct(self, name)
	self.liquidPadding = f32(0)

	self.solid = true
	self.noUpdateDisabled = true
	self.canOverdrive = false
	self.floating = true
end

function LiquidRouter.new(name: string): LiquidRouter
	local self = setmetatable({}, LiquidRouter)
	LiquidRouter.construct(self, name)
	return self
end

function LiquidRouter.icons(self: LiquidRouter): { any }
	return { self.bottomRegion, self.region }
end

-- Java's LiquidRouter.LiquidRouterBuild.
local LiquidRouterBuild: any = setmetatable({}, LiquidBlock.LiquidBuild)
LiquidRouterBuild.__index = LiquidRouterBuild
LiquidRouter.LiquidRouterBuild = LiquidRouterBuild
LiquidRouter.buildClass = LiquidRouterBuild

-- The id of the router that gave something away in the last update of one.
local flowed = -1

function LiquidRouterBuild.updateTile(self: any)
	local module = self.liquids
	local liquids, slot = module.liquids, module.currentField.id + 1
	local held = liquids[slot]
	-- What flows can be less than a float shows: then it is as level as it ever gets.
	flowed = if self:dumpLiquid(module.currentField) and liquids[slot] ~= held then self.id else -1
end

function LiquidRouterBuild.idleFor(self: any, updated: boolean?): number
	if updated and flowed == self.id then
		-- it isn't level yet
		return 0
	end
	return if self.enabled and Idle.still(self, self.liquids:current(), 2) then Idle.steady(self) else 0
end

-- Its update as LiquidFlow does it, while it only passes liquid on.
function LiquidRouterBuild.flowFor(self: any): LiquidFlow.Flow?
	return if self.updateTile == LiquidRouterBuild.updateTile then LiquidFlow.ofRouter(self) else nil
end

function LiquidRouterBuild.draw(self: any)
	local block, liquids = self.block, self.liquids
	Draw.rect(block.bottomRegion, self.x, self.y)

	if liquids:currentAmount() > f32(0.001) then
		LiquidBlock.drawTiledFrames(
			block.size,
			self.x,
			self.y,
			block.liquidPadding,
			liquids:current(),
			liquids:currentAmount() / block.liquidCapacity
		)
	end

	Draw.rect(block.region, self.x, self.y)
end

function LiquidRouterBuild.acceptLiquid(self: any, _source: any, liquid: any): boolean
	return self.liquids:current() == liquid or self.liquids:currentAmount() < f32(0.2)
end
Idle.acceptingLiquid(LiquidRouterBuild.acceptLiquid)
LiquidFlow.accepting(LiquidRouterBuild.acceptLiquid)

-- Whether x is a LiquidRouter: its class, or a superclass of its class, is LiquidRouter.
function LiquidRouter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidRouter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidRouter
