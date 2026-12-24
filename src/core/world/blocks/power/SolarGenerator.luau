--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/SolarGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: the building is SolarGenerator.SolarGeneratorBuild.

-- A generator fed by light alone: no generator flag, so enemies rank it below the other
-- generators, and it works in any environment.
local Attribute = require("../../meta/Attribute")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Idle = require("../../../entities/Idle")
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
local GeneratorBuild: any = PowerGenerator.GeneratorBuild
local SolarGeneratorBuild: any = setmetatable({}, GeneratorBuild)
SolarGeneratorBuild.__index = SolarGeneratorBuild
SolarGenerator.SolarGeneratorBuild = SolarGeneratorBuild
SolarGenerator.buildClass = SolarGeneratorBuild

-- What each that is enabled makes of the light: the same for all.
function SolarGenerator.light(): number
	local state: any = Vars.state
	if state == nil then
		return 0
	end
	local rules = state.rules
	return f32(
		rules.solarMultiplier
			* Mathf.maxZero(f32(Attribute.light:env() + (if rules.lighting then f32(1 - rules.ambientLight.a) else 1)))
	)
end

function SolarGeneratorBuild.updateTile(self: any)
	self.productionEfficiency = if self.enabled then SolarGenerator.light() else 0
end

-- It rests always, and has at each tick what the light then gives. Its power graph goes by the light, too, and doesn't ask it.
SolarGeneratorBuild.followsLight = true

function SolarGeneratorBuild.getPowerProduction(self: any): number
	Idle.settled(self)
	return GeneratorBuild.getPowerProduction(self)
end
SolarGeneratorBuild.steadyPower = SolarGeneratorBuild.getPowerProduction

function SolarGeneratorBuild.idleFor(self: any): number
	return if getmetatable(self).updateTile == SolarGeneratorBuild.updateTile then Idle.steady(self) else 0
end

function SolarGeneratorBuild.catchUp(self: any, idle: any, _from: number, to: number)
	self.productionEfficiency = if not self.enabled then 0 elseif to == idle.pass then idle.light else idle.lightBefore
end

function SolarGeneratorBuild.warmup(self: any): number
	Idle.settled(self)
	return GeneratorBuild.warmup(self)
end

function SolarGeneratorBuild.ambientVolume(self: any): number
	Idle.settled(self)
	return GeneratorBuild.ambientVolume(self)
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
