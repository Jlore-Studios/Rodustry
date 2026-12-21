--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/heat/HeatProducer.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, setStats, the heat bar slot and the drawer; no building.

-- A crafter that puts out heat on its facing side instead of (or beside) items: its
-- building warms toward heatOutput while it runs.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: HeatProducerBuild, upstream's inner class (a HeatBlock), comes with
--     the buildings, and with it the warming and its save pair.
--   - The drawer its constructor installs (a DrawMulti with a DrawHeatOutput).
--     UI: setBars' heat bar is stored under its name, its contents error.
local DrawDefault = require("../../draw/DrawDefault")
local DrawHeatOutput = require("../../draw/DrawHeatOutput")
local DrawMulti = require("../../draw/DrawMulti")
local EnumSet = require("../../../arc/struct/EnumSet")
local GenericCrafter = require("../production/GenericCrafter")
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
