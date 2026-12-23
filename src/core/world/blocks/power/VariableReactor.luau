--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/VariableReactor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: no sounds.

-- A reactor fed by heat from its neighbours, cooled in proportion: starved of coolant it
-- grows unstable, and at full instability it goes off.
--
-- The sounds are nil, as every block's are.
-- explosionPuddleLiquid reads Liquids.slag as upstream's constructor does: the holder's
-- field is nil until the liquids load, and a content build's dumped reference replaces it.
local Bar = require("../../../ui/Bar")
local Blending = require("../../../arc/graphics/Blending")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Fx = require("../../../content/Fx")
local HeatConsumer = require("../heat/HeatConsumer")
local LAccess = require("../../../logic/LAccess")
local Layer = require("../../../graphics/Layer")
local Liquids = require("../../../content/Liquids")
local Mathf = require("../../../arc/math/Mathf")
local MultiEffect = require("../../../entities/effect/MultiEffect")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local PowerGenerator = require("./PowerGenerator")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")
local WrapEffect = require("../../../entities/effect/WrapEffect")

local f32 = Num.f32

local VariableReactor = setmetatable({}, PowerGenerator)
VariableReactor.__index = VariableReactor

export type VariableReactor = any

function VariableReactor.construct(self: VariableReactor, name: string)
	PowerGenerator.construct(self, name)
	self.maxHeat = 100
	-- How quickly instability moves towards 1, per frame.
	self.unstableSpeed = f32(f32(1 / 60) / 3)
	self.warmupSpeed = f32(0.1)
	self.effect = Fx.fluxVapor
	self.effectChance = f32(0.05)
	self.effectColor = Color.valueOf("ffdf9d")

	self.flashThreshold = f32(0.01)
	self.flashAlpha = f32(0.4)
	self.flashSpeed = 7
	self.flashColor1 = Color.red
	self.flashColor2 = Color.valueOf("89e8b6")

	self.lightsRegion = nil

	self.powerProduction = 20
	self.rebuildable = false

	self.explosionRadius = 16
	self.explosionDamage = 1500
	self.explodeEffect = MultiEffect.new({ Fx.bigShockwave, WrapEffect.new(Fx.titanSmoke, Color.valueOf("e3ae6f")) })
	self.explodeSound = nil -- Sounds.explosionReactor2 (sounds aren't ported)

	self.explosionPuddles = 70
	self.explosionPuddleRange = f32(Vars.tilesize * 6)
	self.explosionPuddleLiquid = Liquids.slag
	self.explosionPuddleAmount = 100
end

function VariableReactor.new(name: string): VariableReactor
	local self = setmetatable({}, VariableReactor)
	VariableReactor.construct(self, name)
	return self
end

function VariableReactor.setBars(self: VariableReactor)
	PowerGenerator.setBars(self)

	self:addBar("instability", function(entity: any): any
		return Bar.new("bar.instability", Pal.sap, function(): number
			return entity.instability
		end)
	end)

	self:addBar("heat", function(entity: any): any
		return Bar.new(function(): string
			return Core.bundle:format("bar.heatpercent", {
				Num.toInt(entity.heat),
				Num.toInt(f32(Mathf.clamp(f32(entity.heat / self.maxHeat)) * 100)),
			})
		end, function(): any
			return Pal.lightOrange
		end, function(): number
			return f32(entity.heat / self.maxHeat)
		end)
	end)
end

function VariableReactor.setStats(self: VariableReactor)
	PowerGenerator.setStats(self)

	self.stats:add(Stat.input, self.maxHeat, StatUnit.heatUnits)
end

-- Upstream's inner class VariableReactorBuild, a HeatConsumer. Its fields sideHeat, warmup and
-- totalProgress share their names with methods, so they take a Field suffix.
--TODO: draw warmup fraction on block?
local VariableReactorBuild: any = setmetatable({}, PowerGenerator.GeneratorBuild)
VariableReactorBuild.__index = VariableReactorBuild
VariableReactor.VariableReactorBuild = VariableReactorBuild
VariableReactor.buildClass = VariableReactorBuild
-- implements HeatConsumer
VariableReactorBuild[HeatConsumer] = true

function VariableReactorBuild.construct(self: any, block: any)
	PowerGenerator.GeneratorBuild.construct(self, block)
	self.sideHeatField = { 0, 0, 0, 0 }
	self.heat = 0
	self.instability = 0
	self.totalProgressField = 0
	self.warmupField = 0
	self.flash = 0
end

function VariableReactorBuild.updateTile(self: any)
	local block = self.block
	self.heat = self:calculateHeat(self.sideHeatField)

	self.productionEfficiency = self.efficiency
	self.warmupField =
		Mathf.lerpDelta(self.warmupField, if self.productionEfficiency > 0 then 1 else 0, block.warmupSpeed)

	if self.instability >= 1 then
		self:kill()
	end

	self.totalProgressField = f32(self.totalProgressField + f32(self.productionEfficiency * Time.delta))

	if Mathf.chanceDelta(f32(block.effectChance * self.warmupField)) then
		block.effect:at(self.x, self.y, block.effectColor)
	end
end

function VariableReactorBuild.shouldExplode(self: any): boolean
	return self.heat > 0
end

function VariableReactorBuild.draw(self: any)
	PowerGenerator.GeneratorBuild.draw(self)

	local block, instability = self.block, self.instability
	if instability > block.flashThreshold then
		local over = f32(f32(instability - block.flashThreshold) / f32(1 - block.flashThreshold))
		if not Vars.state:isPaused() then
			self.flash = f32(self.flash + f32(f32(1 + f32(over * block.flashSpeed)) * Time.delta))
		end
		Draw.z(Layer.blockAdditive)
		Draw.blend(Blending.additive)
		Draw.color(block.flashColor1, block.flashColor2, Mathf.absin(self.flash, 8, 1))
		Draw.alpha(f32(block.flashAlpha * Mathf.clamp(f32(over * 4))))
		Draw.rect(block.lightsRegion, self.x, self.y)
		Draw.blend()
	end
end

function VariableReactorBuild.totalProgress(self: any): number
	return self.totalProgressField
end

function VariableReactorBuild.warmup(self: any): number
	return self.warmupField
end

function VariableReactorBuild.updateEfficiencyMultiplier(self: any)
	local block = self.block
	--at this stage efficiency = how much coolant is provided

	--target efficiency value
	local target = Mathf.clamp(f32(self.heat / block.maxHeat))

	--fraction of coolant provided (from what is needed)
	local efficiencyMet = Mathf.clamp(if Mathf.zero(target) then 1 else f32(self.efficiency / target))
	local met = efficiencyMet >= f32(0.99999)

	--if all requirements are met, instability moves toward 0 at 50% of speed
	--if requirements are not meant, instability approaches 1 at a speed scaled by how much efficiency is *not* met
	self.instability = Mathf.approachDelta(
		self.instability,
		if met then 0 else 1,
		if met then 0.5 else f32(block.unstableSpeed * f32(1 - efficiencyMet))
	)

	--now scale efficiency by target, so it consumes less depending on heat
	self.efficiency = f32(self.efficiency * target)
end

function VariableReactorBuild.sideHeat(self: any): { number }
	return self.sideHeatField
end

function VariableReactorBuild.heatRequirement(self: any): number
	return self.block.maxHeat
end

function VariableReactorBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.heat then
		return self.heat
	end
	return Building.sense(self, sensor)
end

function VariableReactorBuild.write(self: any, write: any)
	PowerGenerator.GeneratorBuild.write(self, write)

	write:f(self.heat)
	write:f(self.instability)
	write:f(self.warmupField)
end

function VariableReactorBuild.read(self: any, read: any, revision: number)
	PowerGenerator.GeneratorBuild.read(self, read, revision)

	self.heat = read:f()
	self.instability = read:f()
	self.warmupField = read:f()
end

-- Whether x is a VariableReactor: its class, or a superclass of its class, is VariableReactor.
function VariableReactor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == VariableReactor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return VariableReactor
