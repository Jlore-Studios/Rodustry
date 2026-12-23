--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/SolarGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the building is SolarGenerator.SolarGeneratorBuild.

-- A generator fed by light alone: no generator flag, so enemies rank it below the other
-- generators, and it works in any environment.
local Attribute = require("../../meta/Attribute")
local Building: any = require("../../../entities/Building")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local PowerGenerator = require("./PowerGenerator")
local StatUnit = require("../../meta/StatUnit")
local Vars = require("../../../Vars")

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

-- Upstream's inner class SolarGeneratorBuild.
local SolarGeneratorBuild: any = setmetatable({}, PowerGenerator.GeneratorBuild)
SolarGeneratorBuild.__index = SolarGeneratorBuild
SolarGenerator.SolarGeneratorBuild = SolarGeneratorBuild

function SolarGeneratorBuild.new(): any
	local self = setmetatable(Building.new() :: any, SolarGeneratorBuild)
	PowerGenerator.GeneratorBuild.construct(self)
	return self
end

function SolarGeneratorBuild.updateTile(self: any)
	local rules = Vars.state.rules
	self.productionEfficiency = if self.enabled
		then f32(
			rules.solarMultiplier
				* Mathf.maxZero(
					f32(Attribute.light:env() + (if rules.lighting then f32(1 - rules.ambientLight.a) else 1))
				)
		)
		else 0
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
