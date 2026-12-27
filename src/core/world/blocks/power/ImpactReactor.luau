--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/ImpactReactor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: none.

-- A reactor that takes power to start and then makes far more: warmup climbs toward 1 only
-- at full efficiency and power, and production goes as its fifth power.
--
-- setBars writes stats.timePeriod as upstream's does when a stats table is there (a content build's dumped one).
local Bar = require("../../../ui/Bar")
local BlockFlag = require("../../meta/BlockFlag")
local Building: any = require("../../../entities/Building")
local Core = require("../../../arc/Core")
local DrawDefault = require("../../draw/DrawDefault")
local DrawMulti = require("../../draw/DrawMulti")
local DrawPlasma = require("../../draw/DrawPlasma")
local DrawRegion = require("../../draw/DrawRegion")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fx = require("../../../content/Fx")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local PowerGenerator = require("./PowerGenerator")
local Sounds = require("../../../gen/Sounds")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Strings = require("../../../arc/util/Strings")
local Time = require("../../../arc/util/Time")

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local ImpactReactor = setmetatable({}, PowerGenerator)
ImpactReactor.__index = ImpactReactor

export type ImpactReactor = any

function ImpactReactor.construct(self: ImpactReactor, name: string)
	PowerGenerator.construct(self, name)
	self.timerUse = self.timers
	self.timers += 1
	self.warmupSpeed = f32(0.001)
	self.itemDuration = 60

	self.hasPower = true
	self.hasLiquids = true
	self.liquidCapacity = 30
	self.hasItems = true
	self.outputsPower = true
	self.consumesPower = true
	self.flags = EnumSet.of(BlockFlag.reactor, BlockFlag.generator)
	self.lightRadius = 115
	self.emitLight = true
	self.envEnabled = Env.any

	self.drawer = DrawMulti.new({ DrawRegion.new("-bottom"), DrawPlasma.new(), DrawDefault.new() })

	self.explosionShake = 6
	self.explosionShakeDuration = 16
	self.explosionDamage = 1900 * 4
	self.explosionMinWarmup = f32(0.3)
	self.explodeEffect = Fx.impactReactorExplosion
	self.explodeSound = Sounds.explosionReactor2
end

function ImpactReactor.new(name: string): ImpactReactor
	local self = setmetatable({}, ImpactReactor)
	ImpactReactor.construct(self, name)
	return self
end

function ImpactReactor.setBars(self: ImpactReactor)
	if self.stats ~= nil then
		self.stats.timePeriod = self.itemDuration
	end
	PowerGenerator.setBars(self)

	self:addBar("power", function(entity: any): any
		return Bar.new(function(): string
			local usage = if self.consPower == nil then 0 else self.consPower.usage
			local made = Num.max(f32(entity:getPowerProduction() - usage), 0)
			return Core.bundle:format("bar.poweroutput", {
				Strings.fixed(f32(f32(made * 60) * entity.timeScale), 1),
			})
		end, function(): any
			return Pal.powerBar
		end, function(): number
			return entity.productionEfficiency
		end)
	end)
end

function ImpactReactor.setStats(self: ImpactReactor)
	self.stats.timePeriod = self.itemDuration
	PowerGenerator.setStats(self)

	if self.hasItems then
		self.stats:add(Stat.productionTime, f32(self.itemDuration / 60), StatUnit.seconds)
	end

	if self.consPower ~= nil then
		--exponential decay formula
		local max = self:statWarmup(f32(0.001))
		local t90 = self:statWarmup(f32(0.1))
		local t99 = self:statWarmup(f32(0.01))
		local equal = self:statWarmup(f32(1 - Mathf.pow(f32(self.consPower.usage / self.powerProduction), f32(1 / 5))))

		self.stats:add(Stat.warmupTime, function(t: any)
			local text = Strings.autoFixed(max, 2) .. " " .. StatUnit.seconds:localized()
			if self.consPower ~= nil then
				text ..= " ~ " .. Strings.autoFixed(equal, 2) .. " " .. StatUnit.seconds:localized()
				text ..= " " .. StatUnit.powerEquilibrium:localized()
			end
			local tip: { any } = { Strings.autoFixed(t90, 2), Strings.autoFixed(t99, 2) }
			t:add(text):tooltip(Core.bundle:format("bar.lerpwarmuptime", tip))
		end)
	end
end

--progress remaining
function ImpactReactor.statWarmup(self: ImpactReactor, progress: number): number
	return f32(f32(f32(-f32(math.log(progress))) / self.warmupSpeed) / 60)
end

-- Upstream's inner class ImpactReactorBuild. Its fields warmup and totalProgress share their
-- names with methods, so they are warmupField and totalProgressField.
local ImpactReactorBuild: any = setmetatable({}, PowerGenerator.GeneratorBuild)
ImpactReactorBuild.__index = ImpactReactorBuild
ImpactReactor.ImpactReactorBuild = ImpactReactorBuild
ImpactReactor.buildClass = ImpactReactorBuild

function ImpactReactorBuild.construct(self: any, block: any)
	PowerGenerator.GeneratorBuild.construct(self, block)
	self.warmupField = 0
	self.totalProgressField = 0
end

function ImpactReactorBuild.updateTile(self: any)
	local block = self.block
	local consPower = block.consPower
	if self.efficiency >= f32(0.9999) and self.power.status >= f32(0.99) then
		local prevOut = consPower ~= nil and self:getPowerProduction() <= consPower:requestedPower(self)

		self.warmupField = Mathf.lerpDelta(self.warmupField, 1, f32(block.warmupSpeed * self.timeScale))
		if Mathf.equal(self.warmupField, 1, f32(0.001)) then
			self.warmupField = 1
		end

		if not prevOut and consPower ~= nil and self:getPowerProduction() > consPower:requestedPower(self) then
			Events.fire(EventType.Trigger.impactPower)
		end

		if self:timer(block.timerUse, f32(block.itemDuration / self.timeScale)) then
			self:consume()
		end
	else
		self.warmupField = Mathf.lerpDelta(self.warmupField, 0, f32(0.01))
	end

	self.totalProgressField = f32(self.totalProgressField + f32(self.warmupField * Time.delta))

	self.productionEfficiency = Mathf.pow(self.warmupField, 5)
end

function ImpactReactorBuild.warmup(self: any): number
	return self.warmupField
end

function ImpactReactorBuild.totalProgress(self: any): number
	return self.totalProgressField
end

function ImpactReactorBuild.ambientVolume(self: any): number
	return self.warmupField
end

function ImpactReactorBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.heat then
		return self.warmupField
	end
	return Building.sense(self, sensor)
end

function ImpactReactorBuild.write(self: any, write: any)
	PowerGenerator.GeneratorBuild.write(self, write)
	write:f(self.warmupField)
end

function ImpactReactorBuild.read(self: any, read: any, revision: number)
	PowerGenerator.GeneratorBuild.read(self, read, revision)
	self.warmupField = read:f()
end

-- Whether x is an ImpactReactor: its class, or a superclass of its class, is ImpactReactor.
function ImpactReactor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ImpactReactor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ImpactReactor
