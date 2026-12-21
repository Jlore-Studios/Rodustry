--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/SolarGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and setStats; no building.

-- A generator fed by light alone: no generator flag, so enemies rank it below the other
-- generators, and it works in any environment.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: SolarGeneratorBuild, upstream's inner class, comes with the buildings.
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local PowerGenerator = require("./PowerGenerator")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local SolarGenerator = setmetatable({}, PowerGenerator)
SolarGenerator.__index = SolarGenerator

export type SolarGenerator = any

function SolarGenerator.construct(self: SolarGenerator, name: string)
	PowerGenerator.construct(self, name)
	--remove the BlockFlag.generator flag to make this a lower priority target than other generators.
	self.flags = EnumSet.of()
	self.envEnabled = Env.any
end

function SolarGenerator.new(name: string): SolarGenerator
	local self = setmetatable({}, SolarGenerator)
	SolarGenerator.construct(self, name)
	return self
end

function SolarGenerator.setStats(self: SolarGenerator)
	PowerGenerator.setStats(self)
	self.stats:remove(self.generationType)
	self.stats:add(self.generationType, f32(self.powerProduction * 60), StatUnit.powerSecond)
end

-- Whether x is a SolarGenerator: its class, or a superclass of its class, is SolarGenerator.
function SolarGenerator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == SolarGenerator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return SolarGenerator
