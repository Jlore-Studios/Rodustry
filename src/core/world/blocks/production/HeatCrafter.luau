--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/HeatCrafter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the bar's contents.

-- A crafter that requires contact from heater blocks to craft: its building's efficiency
-- follows the heat it takes in, up to maxEfficiency past the requirement.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: HeatCrafterBuild is whole.
--     It runs on Building's behavior, which the world lane is porting: until that lands
--     an update errors, and tests/productionreplay.luau holds only the rest to Java.
--     Its heatRequirement() method is the building's; this block's field of the name is
--     only the data.
--   - UI: setBars' heat bar is stored under its name, its contents
--     error, as every bar's do.
local BlockStatus = require("../../meta/BlockStatus")
local GenericCrafter = require("./GenericCrafter")
local HeatConsumer = require("../heat/HeatConsumer")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local HeatCrafter = setmetatable({}, GenericCrafter)
HeatCrafter.__index = HeatCrafter

export type HeatCrafter = any

local function notPorted(what: string): never
	error(`HeatCrafter: not yet ported ({what})`, 3)
end

function HeatCrafter.construct(self: HeatCrafter, name: string)
	GenericCrafter.construct(self, name)
	-- Base heat requirement for 100% efficiency.
	self.heatRequirement = f32(10)
	-- After heat meets this requirement, excess heat will be scaled by this number.
	self.overheatScale = f32(1)
	-- Maximum possible efficiency after overheat.
	self.maxEfficiency = f32(4)
end

function HeatCrafter.new(name: string): HeatCrafter
	local self = setmetatable({}, HeatCrafter)
	HeatCrafter.construct(self, name)
	return self
end

function HeatCrafter.setBars(self: HeatCrafter)
	GenericCrafter.setBars(self)

	self:addBar("heat", function(_entity: any): any
		return notPorted("UI")
	end)
end

function HeatCrafter.setStats(self: HeatCrafter)
	GenericCrafter.setStats(self)

	self.stats:add(Stat.input, self.heatRequirement, StatUnit.heatUnits)
	self.stats:add(Stat.maxEfficiency, Num.toInt(f32(self.maxEfficiency * 100)), StatUnit.percent)
end

-- Java's HeatCrafter.HeatCrafterBuild, a HeatConsumer. Its field sideHeat shares its name with a method, so it is
-- sideHeatField.
local GenericCrafterBuild = GenericCrafter.GenericCrafterBuild
local HeatCrafterBuild: any = setmetatable({}, GenericCrafterBuild)
HeatCrafterBuild.__index = HeatCrafterBuild
HeatCrafter.HeatCrafterBuild = HeatCrafterBuild
HeatCrafter.buildClass = HeatCrafterBuild
HeatCrafterBuild[HeatConsumer] = true

function HeatCrafterBuild.construct(self: any, block: any)
	GenericCrafterBuild.construct(self, block)
	--TODO sideHeat could be smooth
	self.sideHeatField = { 0, 0, 0, 0 }
	self.heat = 0
end

function HeatCrafterBuild.updateTile(self: any)
	self.heat = self:calculateHeat(self.sideHeatField)

	GenericCrafterBuild.updateTile(self)
end

function HeatCrafterBuild.status(self: any): any
	if self.block.heatRequirement > 0 and self.heat <= 0 and self.enabled then
		return BlockStatus.noInput
	end
	return GenericCrafterBuild.status(self)
end

function HeatCrafterBuild.shouldConsume(self: any): boolean
	return (self.block.heatRequirement <= 0 or self.heat > 0) and GenericCrafterBuild.shouldConsume(self)
end

function HeatCrafterBuild.heatRequirement(self: any): number
	return self.block.heatRequirement
end

function HeatCrafterBuild.sideHeat(self: any): { number }
	return self.sideHeatField
end

function HeatCrafterBuild.warmupTarget(self: any): number
	return Mathf.clamp(f32(self.heat / self.block.heatRequirement))
end

function HeatCrafterBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.heat then
		return self.heat
	end
	return GenericCrafterBuild.sense(self, sensor)
end

function HeatCrafterBuild.efficiencyScale(self: any): number
	local block = self.block
	local over = Num.max(f32(self.heat - block.heatRequirement), 0)
	return Num.min(
		f32(
			Mathf.clamp(f32(self.heat / block.heatRequirement))
				+ f32(f32(over / block.heatRequirement) * block.overheatScale)
		),
		block.maxEfficiency
	)
end

-- Whether x is a HeatCrafter: its class, or a superclass of its class, is HeatCrafter.
function HeatCrafter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == HeatCrafter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return HeatCrafter
