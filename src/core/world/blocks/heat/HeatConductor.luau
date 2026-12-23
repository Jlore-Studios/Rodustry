--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/heat/HeatConductor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the building's fields heat and sideHeat are heatField and sideHeatField.

-- A block that carries heat from producers to consumers: its building takes in the heat
-- of what faces it (split over its other sides if splitHeat) and counts as heat itself.
local Bar = require("../../../ui/Bar")
local Block = require("../../Block")
local Building: any = require("../../../entities/Building")
local Core = require("../../../arc/Core")
local DrawDefault = require("../../draw/DrawDefault")
local HeatBlock = require("./HeatBlock")
local HeatConsumer = require("./HeatConsumer")
local IntSet = require("../../../arc/struct/IntSet")
local LAccess = require("../../../logic/LAccess")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Vars = require("../../../Vars")

local f32 = Num.f32

local HeatConductor = setmetatable({}, Block)
HeatConductor.__index = HeatConductor

export type HeatConductor = any

function HeatConductor.construct(self: HeatConductor, name: string)
	Block.construct(self, name)
	self.visualMaxHeat = f32(15)
	self.drawer = DrawDefault.new()
	self.splitHeat = false

	self.update = true
	self.solid = true
	self.rotate = true
	self.rotateDraw = false
	self.size = 3
	self.noUpdateDisabled = true
end

function HeatConductor.new(name: string): HeatConductor
	local self = setmetatable({}, HeatConductor)
	HeatConductor.construct(self, name)
	return self
end

function HeatConductor.setBars(self: HeatConductor)
	Block.setBars(self)

	-- TODO show number
	self:addBar("heat", function(entity: any): any
		return Bar.new(function(): string
			return Core.bundle:format("bar.heatamount", { Num.toInt(f32(entity.heatField + f32(0.001))) })
		end, function(): any
			return Pal.lightOrange
		end, function(): number
			return f32(entity.heatField / self.visualMaxHeat)
		end)
	end)
end

function HeatConductor.load(self: HeatConductor)
	Block.load(self)

	self.drawer:load(self)
end

function HeatConductor.drawPlanRegion(self: HeatConductor, plan: any, list: any)
	self.drawer:drawPlanBlock(self, plan, list)
end

function HeatConductor.icons(self: HeatConductor): { any }
	return self.drawer:finalIcons(self)
end

-- Java's HeatConductor.HeatConductorBuild, a HeatBlock and a HeatConsumer. Its fields heat and sideHeat share their
-- names with methods, so they are heatField and sideHeatField.
local HeatConductorBuild: any = setmetatable({}, Building)
HeatConductorBuild.__index = HeatConductorBuild
HeatConductor.HeatConductorBuild = HeatConductorBuild
HeatConductor.buildClass = HeatConductorBuild
HeatConductorBuild[HeatBlock] = true
HeatConductorBuild[HeatConsumer] = true

function HeatConductorBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.heatField = 0
	self.sideHeatField = { 0, 0, 0, 0 }
	self.cameFrom = IntSet.new()
	self.lastHeatUpdate = -1
end

function HeatConductorBuild.draw(self: any)
	self.block.drawer:draw(self)
end

function HeatConductorBuild.drawLight(self: any)
	Building.drawLight(self)
	self.block.drawer:drawLight(self)
end

function HeatConductorBuild.sideHeat(self: any): { number }
	return self.sideHeatField
end

function HeatConductorBuild.heatRequirement(self: any): number
	return self.block.visualMaxHeat
end

function HeatConductorBuild.updateTile(self: any)
	self:updateHeat()
end

function HeatConductorBuild.updateHeat(self: any)
	if self.lastHeatUpdate == Vars.state.updateId then
		return
	end

	self.lastHeatUpdate = Vars.state.updateId
	self.heatField = if self.enabled then self:calculateHeat(self.sideHeatField, self.cameFrom) else 0
end

function HeatConductorBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.heat then
		return self.heatField
	end
	return Building.sense(self, sensor)
end

function HeatConductorBuild.warmup(self: any): number
	return self.heatField
end

function HeatConductorBuild.heat(self: any): number
	return self.heatField
end

function HeatConductorBuild.heatFrac(self: any): number
	return f32(f32(self.heatField / self.block.visualMaxHeat) / (if self.block.splitHeat then 3 else 1))
end

-- Whether x is a HeatConductor: its class, or a superclass of its class, is HeatConductor.
function HeatConductor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == HeatConductor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return HeatConductor
