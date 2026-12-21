--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/HeaterGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, setStats, the heat bar slot and the drawer; no building.

-- A consume generator that also puts out heat on its facing side, warming toward heatOutput
-- while it runs.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: HeaterGeneratorBuild, upstream's inner class (a HeatBlock), comes with
--     the buildings and the heat blocks.
--   - The drawer its constructor installs (a DrawMulti with a DrawHeatOutput).
--     UI: setBars' heat bar is stored under its name, its contents error.
local ConsumeGenerator = require("./ConsumeGenerator")
local DrawDefault = require("../../draw/DrawDefault")
local DrawHeatOutput = require("../../draw/DrawHeatOutput")
local DrawMulti = require("../../draw/DrawMulti")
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
