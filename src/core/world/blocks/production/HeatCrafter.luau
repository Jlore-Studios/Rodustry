--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/production/HeatCrafter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, setStats and the heat bar slot; no building.

-- A crafter that requires contact from heater blocks to craft: its building's efficiency
-- follows the heat it takes in, up to maxEfficiency past the requirement.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: HeatCrafterBuild, upstream's inner class (a HeatConsumer), comes with
--     the buildings, and with it the heat efficiency. Its heatRequirement() method is the
--     building's; this block's field of the name is only the data.
--   - UI: setBars' heat bar is stored under its name, its contents
--     error, as every bar's do.
local GenericCrafter = require("./GenericCrafter")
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
