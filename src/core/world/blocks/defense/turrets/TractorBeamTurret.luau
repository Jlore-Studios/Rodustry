--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/TractorBeamTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A turret that holds one enemy unit in a beam and pulls it closer, optionally wearing
-- it down and applying a status while it hangs there. init widens the block's clip size
-- to cover the beam's reach.
--
-- status starts as StatusEffects.none off the holder the content build fills.
local Angles = require("../../../../arc/math/Angles")
local BaseTurret = require("./BaseTurret")
local Color = require("../../../../arc/graphics/Color")
local Draw = require("../../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../../graphics/Drawf")
local Env = require("../../../meta/Env")
local Idle = require("../../../../entities/Idle")
local Layer = require("../../../../graphics/Layer")
local Mathf = require("../../../../arc/math/Mathf")
local Num = require("../../../../java/Num")
local Sounds = require("../../../../gen/Sounds")
local Stat = require("../../../meta/Stat")
local StatUnit = require("../../../meta/StatUnit")
local StatusEffects = require("../../../../content/StatusEffects")
local StatValues = require("../../../meta/StatValues")
local Time = require("../../../../arc/util/Time")
local Tmp = require("../../../../arc/util/Tmp")
local Vars = require("../../../../Vars")
local Zones = require("../../../../entities/Zones")

local f32 = Num.f32

-- Required on first use: Units' modules reach the blocks.
local function units(): any
	return (require :: any)("../../../../entities/Units")
end

local TractorBeamTurret = setmetatable({}, BaseTurret)
TractorBeamTurret.__index = TractorBeamTurret

export type TractorBeamTurret = any

function TractorBeamTurret.construct(self: TractorBeamTurret, name: string)
	BaseTurret.construct(self, name)
	self.timerTarget = self.timers
	self.timers += 1
	self.retargetTime = 5

	self.shootCone = 6
	self.shootLength = 5
	self.laserWidth = f32(0.6)
	self.force = f32(0.3)
	self.scaledForce = 0
	self.damage = 0
	self.targetAir = true
	self.targetGround = false
	self.laserColor = Color.white
	self.status = StatusEffects.none
	self.statusDuration = 300
	self.statusChance = 1

	self.shootSound = Sounds.beamParallax
	self.shootSoundVolume = f32(0.9)

	self.baseRegion = nil
	self.laser = nil
	self.laserStart = nil
	self.laserEnd = nil

	self.rotateSpeed = 10
	self.coolantMultiplier = 1
	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
end

function TractorBeamTurret.new(name: string): TractorBeamTurret
	local self = setmetatable({}, TractorBeamTurret)
	TractorBeamTurret.construct(self, name)
	return self
end

function TractorBeamTurret.icons(self: TractorBeamTurret): { any }
	return { self.baseRegion, self.region }
end

function TractorBeamTurret.setStats(self: TractorBeamTurret)
	BaseTurret.setStats(self)

	self.stats:add(Stat.targetsAir, self.targetAir)
	self.stats:add(Stat.targetsGround, self.targetGround)
	if self.damage > 0 then
		self.stats:add(Stat.damage, f32(self.damage * 60), StatUnit.perSecond)
	end
	if self.status ~= StatusEffects.none and self.statusChance > 0 then
		self.stats:add(Stat.status, StatValues.statusText(self.status, self.statusDuration, self.statusChance))
	end
end

function TractorBeamTurret.init(self: TractorBeamTurret)
	BaseTurret.init(self)

	self:updateClipRadius(f32(self.range + Vars.tilesize))
end

-- Upstream's inner class TractorBeamBuild.
local BaseTurretBuild: any = BaseTurret.BaseTurretBuild
local TractorBeamBuild: any = setmetatable({}, BaseTurretBuild)
TractorBeamBuild.__index = TractorBeamBuild
TractorBeamTurret.TractorBeamBuild = TractorBeamBuild
TractorBeamTurret.buildClass = TractorBeamBuild

function TractorBeamBuild.construct(self: any, block: any)
	BaseTurretBuild.construct(self, block)
	self.target = nil
	self.lastX, self.lastY, self.strength = 0, 0, 0
	self.any = false
	self.coolantMultiplier = 1
end

function TractorBeamBuild.updateTile(self: any)
	if self.activationTimer > 0 then
		self.activationTimer = f32(self.activationTimer - Time.delta)
		return
	end

	local block = self.block
	local eff = f32(self.efficiency * self.coolantMultiplier)
	local edelta = f32(eff * self:delta())

	--retarget
	if self:timer(block.timerTarget, block.retargetTime) then
		self.target = units().closestEnemy(self.team, self.x, self.y, block.range, function(u: any): boolean
			return u:checkTarget(block.targetAir, block.targetGround)
		end)
	end

	local target, coolant = self.target, block.coolant

	--consume coolant
	if target ~= nil and coolant ~= nil then
		local maxUsed = coolant.amount

		local liquid = self.liquids:current()

		local used = Num.min(
			Num.min(self.liquids:get(liquid), f32(maxUsed * Time.delta)),
			Num.max(0, f32(f32(1 / self.coolantMultiplier) / liquid.heatCapacity))
		)

		self.liquids:remove(liquid, used)

		if Mathf.chance(0.06 * used) then
			local spread = f32(block.size * Vars.tilesize / 2)
			local ex = f32(self.x + Mathf.range(spread))
			block.coolEffect:at(ex, f32(self.y + Mathf.range(spread)))
		end

		self.coolantMultiplier = f32(1 + f32(f32(used * liquid.heatCapacity) * self.coolantMultiplier))
	end

	self.any = false

	--look at target
	if
		target ~= nil
		and target:within(self, f32(block.range + f32(target.hitSize / 2)))
		and target.team ~= self.team
		and target:checkTarget(block.targetAir, block.targetGround)
		and self.efficiency > f32(0.02)
	then
		if not (Vars :: any).headless and (Vars :: any).control ~= nil then
			(Vars :: any).control.sound:loop(block.shootSound, self, block.shootSoundVolume)
		end

		local dest = self:angleTo(target)
		self.rotationField = Angles.moveToward(self.rotationField, dest, f32(block.rotateSpeed * edelta))
		self.lastX = target.x
		self.lastY = target.y
		self.strength = Mathf.lerpDelta(self.strength, 1, f32(0.1))

		--shoot when possible
		if Angles.within(self.rotationField, dest, block.shootCone) then
			if block.damage > 0 then
				target:damageContinuousPierce(
					f32(
						f32(f32(block.damage * eff) * self.timeScale) * (Vars :: any).state.rules:blockDamage(self.team)
					)
				)
			end

			if block.status ~= StatusEffects.none and Mathf.chance(block.statusChance) then
				target:apply(block.status, block.statusDuration)
			end

			self.any = true
			local pull = f32(f32(1 - f32(target:dst(self) / block.range)) * block.scaledForce)
			target:impulseNet(Tmp.v1:set(self):sub(target):limit(f32(f32(block.force + pull) * edelta)))
		end
	else
		self.strength = Mathf.lerpDelta(self.strength, 0, f32(0.1))
	end
end

function TractorBeamBuild.idleFor(self: any): number
	local block = self.block
	if
		self.target ~= nil
		or not self.enabled
		or self.activationTimer > 0
		or not Zones.quiet(self, Zones.UNIT, block.range)
	then
		return 0
	end
	return Idle.steady(self)
end

function TractorBeamBuild.catchUp(self: any, idle: any, from: number, to: number)
	self.strength = Idle.lerps(idle, self.strength, 0, f32(0.1), from, to)
	Idle.timer(idle, self, self.block.timerTarget, self.block.retargetTime, from, to)
end

function TractorBeamBuild.shouldConsume(self: any): boolean
	return BaseTurretBuild.shouldConsume(self) and self.target ~= nil
end

function TractorBeamBuild.estimateDps(self: any): number
	if not self.any or self.block.damage <= 0 then
		return 0
	end
	return f32(f32(f32(self.block.damage * 60) * self.efficiency) * self.coolantMultiplier)
end

function TractorBeamBuild.draw(self: any)
	local block, x, y = self.block, self.x, self.y
	local shift, angle = block.size / 2, self.rotationField - 90
	Draw.rect(block.baseRegion, x, y)
	Drawf.shadow(block.region, x - shift, y - shift, angle)
	Draw.rect(block.region, x, y, angle)

	--draw laser if applicable
	if self.any and not self:isPayload() then
		Draw.z(Layer.bullet)
		local ang = self:angleTo(self.lastX, self.lastY)

		Draw.mixcol(block.laserColor, Mathf.absin(4, 0.6))

		Drawf.laser(
			block.laser,
			block.laserStart,
			block.laserEnd,
			x + Angles.trnsx(ang, block.shootLength),
			y + Angles.trnsy(ang, block.shootLength),
			self.lastX,
			self.lastY,
			self.strength * self.efficiency * block.laserWidth
		)

		Draw.mixcol()
	end
end

function TractorBeamBuild.write(self: any, write: any)
	BaseTurretBuild.write(self, write)

	write:f(self.rotationField)
end

function TractorBeamBuild.read(self: any, read: any, revision: number)
	BaseTurretBuild.read(self, read, revision)

	self.rotationField = read:f()
end

-- Whether x is a TractorBeamTurret: its class, or a superclass of its class, is
-- TractorBeamTurret.
function TractorBeamTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == TractorBeamTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return TractorBeamTurret
