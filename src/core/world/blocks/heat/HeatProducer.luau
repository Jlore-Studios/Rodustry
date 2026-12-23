--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/heat/HeatProducer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the bars' contents and what the drawer draws.

-- A crafter that puts out heat on its facing side instead of (or beside) items: its
-- building warms toward heatOutput while it runs.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: HeatProducerBuild is whole.
--     It runs on Building's behavior, which the world lane is porting: until that lands
--     an update errors, and tests/productionreplay.luau holds only the rest to Java.
--   - The drawer its constructor installs (a DrawMulti with a DrawHeatOutput).
--     UI: setBars' heat bar is stored under its name, its contents error.
local DrawDefault = require("../../draw/DrawDefault")
local DrawHeatOutput = require("../../draw/DrawHeatOutput")
local DrawMulti = require("../../draw/DrawMulti")
local EnumSet = require("../../../arc/struct/EnumSet")
local GenericCrafter = require("../production/GenericCrafter")
local HeatBlock = require("./HeatBlock")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local HeatProducer = setmetatable({}, GenericCrafter)
HeatProducer.__index = HeatProducer

export type HeatProducer = any

local function notPorted(what: string): never
	error(`HeatProducer: not yet ported ({what})`, 3)
end

function HeatProducer.construct(self: HeatProducer, name: string)
	GenericCrafter.construct(self, name)
	self.heatOutput = f32(10)
	self.warmupRate = f32(0.15)

	self.drawer = DrawMulti.new({ DrawDefault.new(), DrawHeatOutput.new() })
	self.rotateDraw = false
	self.rotate = true
	self.canOverdrive = false
	self.drawArrow = true
	--it doesn't count as a standard crafter
	self.flags = EnumSet.of()
end

function HeatProducer.new(name: string): HeatProducer
	local self = setmetatable({}, HeatProducer)
	HeatProducer.construct(self, name)
	return self
end

function HeatProducer.setStats(self: HeatProducer)
	GenericCrafter.setStats(self)

	self.stats:add(Stat.output, self.heatOutput, StatUnit.heatUnits)
end

function HeatProducer.setBars(self: HeatProducer)
	GenericCrafter.setBars(self)

	self:addBar("heat", function(_entity: any): any
		return notPorted("UI")
	end)
end

-- Java's HeatProducer.HeatProducerBuild, a HeatBlock. Its field heat shares its name with a method, so it is heatField.
local GenericCrafterBuild = GenericCrafter.GenericCrafterBuild
local HeatProducerBuild: any = setmetatable({}, GenericCrafterBuild)
HeatProducerBuild.__index = HeatProducerBuild
HeatProducer.HeatProducerBuild = HeatProducerBuild
HeatProducer.buildClass = HeatProducerBuild
HeatProducerBuild[HeatBlock] = true

function HeatProducerBuild.construct(self: any, block: any)
	GenericCrafterBuild.construct(self, block)
	self.heatField = 0
end

function HeatProducerBuild.updateTile(self: any)
	GenericCrafterBuild.updateTile(self)

	--heat approaches target at the same speed regardless of efficiency
	self.heatField = Mathf.approachDelta(
		self.heatField,
		f32(self.block.heatOutput * self.efficiency),
		f32(self.block.warmupRate * self:delta())
	)
end

function HeatProducerBuild.heatFrac(self: any): number
	return f32(self.heatField / self.block.heatOutput)
end

function HeatProducerBuild.heat(self: any): number
	return self.heatField
end

function HeatProducerBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.heat then
		return self.heatField
	end
	return GenericCrafterBuild.sense(self, sensor)
end

function HeatProducerBuild.write(self: any, write: any)
	GenericCrafterBuild.write(self, write)
	write:f(self.heatField)
end

function HeatProducerBuild.read(self: any, read: any, revision: number)
	GenericCrafterBuild.read(self, read, revision)
	self.heatField = read:f()
end

-- Whether x is a HeatProducer: its class, or a superclass of its class, is HeatProducer.
function HeatProducer.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == HeatProducer then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return HeatProducer
