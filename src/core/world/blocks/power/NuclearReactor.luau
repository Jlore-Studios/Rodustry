--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/NuclearReactor.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, setStats, the heat bar slot and NuclearReactorBuild; no bar contents.

-- A reactor whose output goes by how full of thorium it is, heating as it runs: coolant
-- carries the heat away, and at full heat it melts down.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - UI: setBars' heat bar is stored under its name, its contents error. The sounds are nil.
-- fuelItem reads Items.thorium as upstream's field initializer does: the holder's field is
-- nil until the items load, and a content build's dumped reference replaces it either way.
local BlockFlag = require("../../meta/BlockFlag")
local Building: any = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Events = require("../../../arc/Events")
local EventType = require("../../../game/EventType")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Fx = require("../../../content/Fx")
local HeatBlock = require("../heat/HeatBlock")
local Iconc = require("../../../gen/Iconc")
local Items = require("../../../content/Items")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Planets = require("../../../content/Planets")
local PowerGenerator = require("./PowerGenerator")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Strings = require("../../../arc/util/Strings")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

local NuclearReactor = setmetatable({}, PowerGenerator)
NuclearReactor.__index = NuclearReactor

export type NuclearReactor = any

local function notPorted(what: string): never
	error(`NuclearReactor: not yet ported ({what})`, 3)
end

function NuclearReactor.construct(self: NuclearReactor, name: string)
	PowerGenerator.construct(self, name)
	self.timerFuel = self.timers
	self.timers += 1

	self.lightColor = Color.valueOf("7f19ea")
	self.coolColor = Color.new(1, 1, 1, 0)
	self.hotColor = Color.valueOf("ff9575a3")
	-- ticks to consume 1 fuel
	self.itemDuration = 120
	-- heating per frame * fullness
	self.heating = f32(0.01)
	-- max heat this block can output per side
	self.heatOutput = 8
	-- rate at which heat progress increases
	self.heatWarmupRate = 1
	-- rate at which fuel consumption scales with heat
	self.heatConsumeRate = 10
	-- time taken to cool down if no fuel is inputted even if coolant is not present
	self.ambientCooldownTime = f32(60 * 20)
	-- threshold at which block starts smoking
	self.smokeThreshold = f32(0.3)
	-- heat threshold at which lights start flashing
	self.flashThreshold = f32(0.46)

	-- heat removed per unit of coolant
	self.coolantPower = f32(0.5)

	self.fuelItem = Items.thorium

	self.topRegion = nil
	self.lightsRegion = nil

	self.itemCapacity = 30
	self.liquidCapacity = 30
	self.hasItems = true
	self.hasLiquids = true
	self.rebuildable = false
	self.emitLight = true
	self.flags = EnumSet.of(BlockFlag.reactor, BlockFlag.generator)
	self.schematicPriority = -5
	self.envEnabled = Env.any

	self.explosionShake = 6
	self.explosionShakeDuration = 16

	self.explosionRadius = 19
	self.explosionDamage = 1250 * 4

	self.explodeEffect = Fx.reactorExplosion
	self.explodeSound = nil -- Sounds.explosionReactor (sounds aren't ported)
end

function NuclearReactor.new(name: string): NuclearReactor
	local self = setmetatable({}, NuclearReactor)
	NuclearReactor.construct(self, name)
	return self
end

function NuclearReactor.setStats(self: NuclearReactor)
	self.stats.timePeriod = self.itemDuration
	PowerGenerator.setStats(self)

	self.stats:add(Stat.meltdownTime, function(table_: any)
		local avg = f32(f32(self.itemDuration / 60) / f32(1 + f32(self.heatConsumeRate / 2)))
		local val = f32(f32(f32(30 * self.heating) * self.itemCapacity) * avg)
		local seconds = f32(f32(self.itemCapacity * avg) * f32(1 - Mathf.sqrt(f32(1 - f32(1 / val)))))
		if val > 1 then
			table_:add(
				Strings.autoFixed(seconds, 2)
					.. " "
					.. StatUnit.seconds:localized()
					.. " "
					.. Core.bundle:format("bar.whenfull", {})
			)
		else
			table_:add(Core.bundle:format("bar.nevermelts", {}))
		end
	end)
	if self.hasItems then
		self.stats:add(Stat.productionTime, f32(self.itemDuration / 60), StatUnit.seconds)
	end
	local ui, state = Vars.ui, Vars.state
	if self.heatOutput > 0 and ui ~= nil then
		local planet = if ui.planet:isShown()
			then ui.planet.state.planet
			elseif state:isGame() then state:getPlanet()
			else nil
		if planet ~= nil and planet == Planets.erekir then
			--using StatUnit.localized() strips the icon
			self.stats:add(Stat.output, function(table_: any)
				table_:add(Core.bundle:format("bar.upto", {
					"[red]"
						.. utf8.char(Iconc.codes.waves)
						.. "[] "
						.. Strings.fixed(self.heatOutput, 0)
						.. " "
						.. Core.bundle:get("unit.heatunitsperside"),
				}))
			end)
		end
	end
end

function NuclearReactor.setBars(self: NuclearReactor)
	PowerGenerator.setBars(self)
	self:addBar("heat", function(_entity: any): any
		return notPorted("UI")
	end)
end

-- Upstream's inner class NuclearReactorBuild, a HeatBlock. Its field heat shares its name with
-- the method heat(), so the field is heatField.
local NuclearReactorBuild: any = setmetatable({}, PowerGenerator.GeneratorBuild)
NuclearReactorBuild.__index = NuclearReactorBuild
NuclearReactor.NuclearReactorBuild = NuclearReactorBuild
NuclearReactor.buildClass = NuclearReactorBuild
-- implements HeatBlock
NuclearReactorBuild[HeatBlock] = true

function NuclearReactorBuild.construct(self: any, block: any)
	PowerGenerator.GeneratorBuild.construct(self, block)
	self.heatField = 0
	self.heatLastFrame = 0
	self.heatProgress = 0
	self.flash = 0
	self.smoothLight = 0
end

function NuclearReactorBuild.updateTile(self: any)
	local block = self.block
	local fuel = self.items:get(block.fuelItem)
	local fullness = f32(fuel / block.itemCapacity)
	self.productionEfficiency = fullness

	if fuel > 0 and self.enabled then
		self.heatLastFrame = f32(f32(fullness * block.heating) * Num.min(self:delta(), 4))
		self.heatField = f32(self.heatField + self.heatLastFrame)

		if
			self:timer(
				block.timerFuel,
				f32(
					block.itemDuration
						/ f32(
							self.timeScale
								+ (
									if self.heatField > self.heatLastFrame
										then f32(self.heatField * block.heatConsumeRate)
										else 0
								)
						)
				)
			)
		then
			self:consume()
		end
	else
		self.productionEfficiency = 0
		self.heatField = Num.max(0, f32(self.heatField - f32(Time.delta / block.ambientCooldownTime)))
	end

	if self.heatField > 0 then
		local maxUsed = Num.min(self.liquids:currentAmount(), f32(self.heatField / block.coolantPower))
		self.heatField = f32(self.heatField - f32(maxUsed * block.coolantPower))
		self.liquids:remove(self.liquids:current(), maxUsed)
	end

	if self.heatField > block.smokeThreshold then
		local smoke = f32(1 + f32(f32(self.heatField - block.smokeThreshold) / f32(1 - block.smokeThreshold))) --ranges from 1.0 to 2.0
		-- A double: smoke / 20.0 * delta().
		if Mathf.chance(smoke / 20 * self:delta()) then
			local half = f32(f32(block.size * Vars.tilesize) / 2)
			local ex = f32(self.x + Mathf.range(half));
			(Fx :: any).reactorsmoke:at(ex, f32(self.y + Mathf.range(half)))
		end
	end

	self.heatField = Mathf.clamp(self.heatField)
	self.heatProgress = if block.heatOutput > 0
		then Mathf.approachDelta(
			self.heatProgress,
			f32(
				f32(self.heatField * block.heatOutput)
					* (if self.enabled and self.productionEfficiency > 0 then 1 else 0)
			),
			f32(block.heatWarmupRate * self:delta())
		)
		else 0

	if self.heatField >= f32(0.999) then
		Events.fire(EventType.Trigger.thoriumReactorOverheat)
		self:kill()
	end
end

function NuclearReactorBuild.heatFrac(self: any): number
	return f32(self.heatProgress / self.block.heatOutput)
end

function NuclearReactorBuild.heat(self: any): number
	return self.heatProgress
end

function NuclearReactorBuild.sense(self: any, sensor: any): any
	if sensor == LAccess.heat then
		return self.heatField
	end
	return Building.sense(self, sensor)
end

function NuclearReactorBuild.shouldExplode(self: any): boolean
	return PowerGenerator.GeneratorBuild.shouldExplode(self)
		and (self.items:get(self.block.fuelItem) >= 5 or self.heatField >= 0.5)
end

function NuclearReactorBuild.drawLight(self: any)
	local fract = self.productionEfficiency
	self.smoothLight = Mathf.lerpDelta(self.smoothLight, fract, f32(0.08))
	Drawf.light(
		self.x,
		self.y,
		f32(f32(90 + Mathf.absin(5, 5)) * self.smoothLight),
		Tmp.c1:set(self.block.lightColor):lerp(Color.scarlet, self.heatField),
		f32(f32(0.6) * self.smoothLight)
	)
end

function NuclearReactorBuild.draw(self: any)
	PowerGenerator.GeneratorBuild.draw(self)

	local block, heat = self.block, self.heatField
	Draw.color(block.coolColor, block.hotColor, heat)
	Fill.rect(self.x, self.y, block.size * Vars.tilesize, block.size * Vars.tilesize)

	Draw.color(self.liquids:current().color)
	Draw.alpha(f32(self.liquids:currentAmount() / block.liquidCapacity))
	Draw.rect(block.topRegion, self.x, self.y)

	if heat > block.flashThreshold then
		self.flash = f32(
			self.flash
				+ f32(
					f32(1 + f32(f32(f32(heat - block.flashThreshold) / f32(1 - block.flashThreshold)) * f32(5.4)))
						* Time.delta
				)
		)
		Draw.color(Color.red, Color.yellow, Mathf.absin(self.flash, 9, 1))
		Draw.alpha(f32(0.3))
		Draw.rect(block.lightsRegion, self.x, self.y)
	end

	Draw.reset()
end

function NuclearReactorBuild.write(self: any, write: any)
	PowerGenerator.GeneratorBuild.write(self, write)
	write:f(self.heatField)
end

function NuclearReactorBuild.read(self: any, read: any, revision: number)
	PowerGenerator.GeneratorBuild.read(self, read, revision)
	self.heatField = read:f()
end

-- Whether x is a NuclearReactor: its class, or a superclass of its class, is NuclearReactor.
function NuclearReactor.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == NuclearReactor then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return NuclearReactor
