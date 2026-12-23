--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/power/PowerGenerator.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, stats, drawer and GeneratorBuild; no fireballs, rendering or bars.

-- A block that makes power: powerProduction a tick at full efficiency, and an explosion on
-- destruction shaped by the explosion fields.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - GeneratorBuild's onExplosion: the fireballs (Bullets.fireball.createNet), which come with the bullet entity and
--     are reached only when the block's explosionFireballs asks for them.
--   - Rendering: draw and drawLight.
--   - The drawer: load, icons and drawPlanRegion delegate to it (DrawBlock's header).
--   - UI: setBars' power bar is stored under its name, its contents error, as every bar's
--     do. The sounds are nil, as every block's are.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building: any = require("../../../entities/Building")
local Bullets = require("../../../content/Bullets")
local Damage = require("../../../entities/Damage")
local DrawDefault = require("../../draw/DrawDefault")
local Effect = require("../../../entities/Effect")
local EnumSet = require("../../../arc/struct/EnumSet")
local Fires = require("../../../entities/Fires")
local Fx = require("../../../content/Fx")
local Geometry = require("../../../arc/math/geom/Geometry")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local PowerDistributor = require("./PowerDistributor")
local Puddles = require("../../../entities/Puddles")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Team = require("../../../game/Team")
local Time = require("../../../arc/util/Time")
local Tmp = require("../../../arc/util/Tmp")
local Vars = require("../../../Vars")

local f32 = Num.f32

local PowerGenerator = setmetatable({}, PowerDistributor)
PowerGenerator.__index = PowerGenerator

export type PowerGenerator = any

local function notPorted(what: string): never
	error(`PowerGenerator: not yet ported ({what})`, 3)
end

function PowerGenerator.construct(self: PowerGenerator, name: string)
	PowerDistributor.construct(self, name)
	-- The amount of power produced per tick in case of an efficiency of 1.0, which represents 100%.
	self.powerProduction = 0
	self.generationType = Stat.basePowerGeneration
	self.drawer = DrawDefault.new()

	self.explosionRadius = 12
	self.explosionDamage = 0
	self.explodeEffect = Fx.none
	self.explodeSound = nil -- Sounds.none (sounds aren't ported)

	self.explosionPuddles = 10
	self.explosionPuddleRange = f32(Vars.tilesize * 2)
	self.explosionPuddleAmount = 100
	self.explosionPuddleLiquid = nil
	self.explosionMinWarmup = 0

	self.explosionShake = 0
	self.explosionShakeDuration = 6
	self.explosionBreaksProps = true
	-- Size of scorch effect on the ground after explosion. Value from 1-9. < 1 to disable.
	self.explosionScorchSize = 0
	-- Chance for each tile in the explosion radius to catch on fire.
	self.explosionIgnitionChance = 0
	-- If true, the ignition chance decreases with distance.
	self.explosionScaleIgnitionChance = true
	-- The speed at which ignition spreads.
	self.explosionSpeed = f32(0.4)
	-- Extra number of fireballs spawned from explosions.
	self.explosionFireballs = 0

	self.sync = true
	self.baseExplosiveness = 5
	self.flags = EnumSet.of(BlockFlag.generator)
end

function PowerGenerator.new(name: string): PowerGenerator
	local self = setmetatable({}, PowerGenerator)
	PowerGenerator.construct(self, name)
	return self
end

function PowerGenerator.getDisplayedPowerProduction(self: PowerGenerator): number
	return self.powerProduction
end

function PowerGenerator.icons(self: PowerGenerator): { any }
	return self.drawer:finalIcons(self)
end

function PowerGenerator.load(self: PowerGenerator)
	Block.load(self)
	self.drawer:load(self)
end

function PowerGenerator.setStats(self: PowerGenerator)
	Block.setStats(self)
	self.stats:add(self.generationType, f32(self.powerProduction * 60), StatUnit.powerSecond)
end

function PowerGenerator.setBars(self: PowerGenerator)
	Block.setBars(self)

	if self.hasPower and self.outputsPower then
		self:addBar("power", function(_entity: any): any
			return notPorted("UI")
		end)
	end
end

function PowerGenerator.drawPlanRegion(self: PowerGenerator, plan: any, list: any)
	self.drawer:drawPlanBlock(self, plan, list)
end

function PowerGenerator.outputsItems(_self: PowerGenerator): boolean
	return false
end

-- Upstream's inner class GeneratorBuild. A building's block is its outer instance, so what
-- upstream reads off the enclosing PowerGenerator is read off self.block here.
local GeneratorBuild: any = setmetatable({}, Building)
GeneratorBuild.__index = GeneratorBuild
PowerGenerator.GeneratorBuild = GeneratorBuild
PowerGenerator.buildClass = GeneratorBuild

function GeneratorBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.generateTime = 0
	-- The efficiency of the producer. An efficiency of 1.0 means 100%
	self.productionEfficiency = 0
end

function GeneratorBuild.draw(_self: any)
	notPorted("rendering")
end

function GeneratorBuild.warmup(self: any): number
	return if self.enabled then self.productionEfficiency else 0
end

function GeneratorBuild.onDestroyed(self: any)
	Building.onDestroyed(self)

	if Vars.state.rules.reactorExplosions then
		self:createExplosion()
	end
end

function GeneratorBuild.shouldExplode(self: any): boolean
	return self:warmup() >= self.block.explosionMinWarmup
end

function GeneratorBuild.createExplosion(self: any)
	if self:shouldExplode() then
		self:onExplosion()
	end
end

function GeneratorBuild.onExplosion(self: any)
	local block = self.block
	if block.explosionDamage > 0 then
		Damage.damage(self.x, self.y, f32(block.explosionRadius * Vars.tilesize), block.explosionDamage)
	end

	if block.explosionIgnitionChance > 0 or block.explosionBreaksProps then
		local radius = block.explosionRadius
		Geometry.circle(self:tileX(), self:tileY(), radius, function(tx: number, ty: number)
			local t = Vars.world:tile(tx, ty)
			local dst = Mathf.dst(self:tileX(), self:tileY(), tx, ty)

			--Create fires
			if
				block.explosionIgnitionChance > 0
				and Mathf.chance(
					f32(
						block.explosionIgnitionChance
							* (if block.explosionScaleIgnitionChance then f32(1 - Mathf.sqrt(f32(dst / radius))) else 1)
					)
				)
			then
				Time.run(f32(dst / block.explosionSpeed), function()
					Fires.create(t)
				end)
			end

			--Break boulders
			if block.explosionBreaksProps and t ~= nil and t:block().unitMoveBreakable then --Probably a good enough indicator
				local ConstructBlock = (require :: any)("../ConstructBlock")
				ConstructBlock.deconstructFinish(t, t:block(), nil)
			end
		end)
	end

	if block.explosionFireballs > 0 then
		local amount = Mathf.randomInt(1, block.explosionFireballs)
		for _ = 1, amount do
			(Bullets :: any).fireball:createNet(
				Team.derelict,
				self.x,
				self.y,
				Mathf.random(360),
				-1,
				Mathf.random(0.5, 1),
				1
			)
		end
	end

	block.explodeEffect:at(self)
	-- explodeSound.at(this): the sounds aren't ported, so every block's is nil.

	if block.explosionPuddleLiquid ~= nil then
		for _ = 1, block.explosionPuddles do
			local angle = Mathf.random(360)
			Tmp.v1:trns(angle, Mathf.random(block.explosionPuddleRange))
			local tile = Vars.world:tileWorld(f32(self.x + Tmp.v1.x), f32(self.y + Tmp.v1.y))
			Puddles.deposit(tile, block.explosionPuddleLiquid, block.explosionPuddleAmount)
		end
	end

	if block.explosionShake > 0 then
		(Effect :: any).shake(block.explosionShake, block.explosionShakeDuration, self)
	end

	if block.explosionScorchSize > 0 then
		(Effect :: any).scorch(self.x, self.y, block.explosionScorchSize)
	end
end

function GeneratorBuild.drawLight(_self: any)
	notPorted("rendering")
end

function GeneratorBuild.ambientVolume(self: any): number
	return Mathf.clamp(self.productionEfficiency)
end

function GeneratorBuild.getPowerProduction(self: any): number
	return if self.enabled then f32(self.block.powerProduction * self.productionEfficiency) else 0
end

function GeneratorBuild.version(_self: any): number
	return 1
end

function GeneratorBuild.write(self: any, write: any)
	Building.write(self, write)
	write:f(self.productionEfficiency)
	write:f(self.generateTime)
end

function GeneratorBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.productionEfficiency = read:f()
	if revision >= 1 then
		self.generateTime = read:f()
	end
end

-- Whether x is a PowerGenerator: its class, or a superclass of its class, is PowerGenerator.
function PowerGenerator.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PowerGenerator then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PowerGenerator
