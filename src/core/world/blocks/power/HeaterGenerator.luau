--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/HeaterGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, setStats, the heat bar slot, the drawer and HeaterGeneratorBuild; no bar contents.

-- A consume generator that also puts out heat on its facing side, warming toward heatOutput
-- while it runs.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - UI: setBars' heat bar is stored under its name, its contents error.
local Building: any = require("../../../entities/Building")
local ConsumeGenerator = require("./ConsumeGenerator")
local DrawDefault = require("../../draw/DrawDefault")
local DrawHeatOutput = require("../../draw/DrawHeatOutput")
local DrawMulti = require("../../draw/DrawMulti")
local HeatBlock = require("../heat/HeatBlock")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local HeaterGenerator = setmetatable({}, ConsumeGenerator)
HeaterGenerator.__index = HeaterGenerator

export type HeaterGenerator = any

local function notPorted(what: string): never
	error(`HeaterGenerator: not yet ported ({what})`, 3)
end

function HeaterGenerator.construct(self: HeaterGenerator, name: string)
	ConsumeGenerator.construct(self, name)
	self.heatOutput = 10
	self.warmupRate = f32(0.15)

	self.drawer = DrawMulti.new({ DrawDefault.new(), DrawHeatOutput.new() })
	self.rotateDraw = false
	self.rotate = true
	self.canOverdrive = false
	self.drawArrow = true
end

function HeaterGenerator.new(name: string): HeaterGenerator
	local self = setmetatable({}, HeaterGenerator)
	HeaterGenerator.construct(self, name)
	return self
end

function HeaterGenerator.setStats(self: HeaterGenerator)
	ConsumeGenerator.setStats(self)

	self.stats:add(Stat.output, self.heatOutput, StatUnit.heatUnits)
end

function HeaterGenerator.rotatedOutput(_self: HeaterGenerator, _x: number, _y: number): boolean
	return false
end

function HeaterGenerator.setBars(self: HeaterGenerator)
	ConsumeGenerator.setBars(self)

	self:addBar("heat", function(_entity: any): any
		return notPorted("UI")
	end)
end

-- Upstream's inner class HeaterGeneratorBuild, a HeatBlock. Its field heat shares its name
-- with the method heat(), so the field is heatField.
local HeaterGeneratorBuild: any = setmetatable({}, ConsumeGenerator.ConsumeGeneratorBuild)
HeaterGeneratorBuild.__index = HeaterGeneratorBuild
HeaterGenerator.HeaterGeneratorBuild = HeaterGeneratorBuild
HeaterGenerator.buildClass = HeaterGeneratorBuild
-- implements HeatBlock
HeaterGeneratorBuild[HeatBlock] = true

function HeaterGeneratorBuild.construct(self: any, block: any)
	ConsumeGenerator.ConsumeGeneratorBuild.construct(self, block)
	self.heatField = 0
end

function HeaterGeneratorBuild.updateTile(self: any)
	ConsumeGenerator.ConsumeGeneratorBuild.updateTile(self)

	--heat approaches target at the same speed regardless of efficiency
	self.heatField = Mathf.approachDelta(
		self.heatField,
		f32(self.block.heatOutput * self.efficiency),
		f32(self.block.warmupRate * self:delta())
	)
end

function HeaterGeneratorBuild.heatFrac(self: any): number
	return f32(self.heatField / self.block.heatOutput)
end

function HeaterGeneratorBuild.heat(self: any): number
	return self.heatField
end

function HeaterGeneratorBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.heat then
		return self.heatField
	end
	return Building.sense(self, sensor)
end

function HeaterGeneratorBuild.write(self: any, write: any)
	ConsumeGenerator.ConsumeGeneratorBuild.write(self, write)
	write:f(self.heatField)
end

function HeaterGeneratorBuild.read(self: any, read: any, revision: number)
	ConsumeGenerator.ConsumeGeneratorBuild.read(self, read, revision)
	self.heatField = read:f()
end

-- Whether x is a HeaterGenerator: its class, or a superclass of its class, is HeaterGenerator.
function HeaterGenerator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == HeaterGenerator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return HeaterGenerator
