--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/defense/turrets/PointDefenseTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: none.

-- A fast-turning turret that shoots incoming enemy bullets down with a small beam
-- instead of aiming at units: each hit shaves bulletDamage off its target bullet.
local Angles = require("../../../../arc/math/Angles")
local Color = require("../../../../arc/graphics/Color")
local Draw = require("../../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../../graphics/Drawf")
local Fx = require("../../../../content/Fx")
local Idle = require("../../../../entities/Idle")
local Mathf = require("../../../../arc/math/Mathf")
local Num = require("../../../../java/Num")
local ReloadTurret = require("./ReloadTurret")
local Sounds = require("../../../../gen/Sounds")
local Stat = require("../../../meta/Stat")
local StatUnit = require("../../../meta/StatUnit")
local Tmp = require("../../../../arc/util/Tmp")
local Vars = require("../../../../Vars")
local Vec2 = require("../../../../arc/math/geom/Vec2")
local Zones = require("../../../../entities/Zones")

local f32 = Num.f32

-- Required on first use: the entity groups hold bullets, whose modules reach the blocks.
local function groups(): any
	return (require :: any)("../../../../gen/Groups")
end

local PointDefenseTurret = setmetatable({}, ReloadTurret)
PointDefenseTurret.__index = PointDefenseTurret

export type PointDefenseTurret = any

function PointDefenseTurret.construct(self: PointDefenseTurret, name: string)
	ReloadTurret.construct(self, name)
	self.timerTarget = self.timers
	self.timers += 1
	self.retargetTime = 5

	self.baseRegion = nil

	self.color = Color.white
	self.beamEffect = Fx.pointBeam
	self.hitEffect = Fx.pointHit
	self.shootEffect = Fx.sparkShoot

	self.shootSound = Sounds.shootSegment

	self.shootCone = 5
	self.bulletDamage = 10
	self.shootLength = 3

	self.rotateSpeed = 20
	self.reload = 30

	self.coolantMultiplier = 2
end

function PointDefenseTurret.new(name: string): PointDefenseTurret
	local self = setmetatable({}, PointDefenseTurret)
	PointDefenseTurret.construct(self, name)
	return self
end

function PointDefenseTurret.icons(self: PointDefenseTurret): { any }
	return { self.baseRegion, self.region }
end

function PointDefenseTurret.setStats(self: PointDefenseTurret)
	ReloadTurret.setStats(self)

	self.stats:add(Stat.reload, f32(60 / self.reload), StatUnit.perSecond)
	self.stats:add(Stat.damage, self.bulletDamage, StatUnit.none)
end

-- Upstream's inner class PointDefenseBuild.
local ReloadTurretBuild: any = ReloadTurret.ReloadTurretBuild
local PointDefenseBuild: any = setmetatable({}, ReloadTurretBuild)
PointDefenseBuild.__index = PointDefenseBuild
PointDefenseTurret.PointDefenseBuild = PointDefenseBuild
PointDefenseTurret.buildClass = PointDefenseBuild

function PointDefenseBuild.construct(self: any, block: any)
	ReloadTurretBuild.construct(self, block)
	self.target = nil
end

function PointDefenseBuild.updateTile(self: any)
	local block = self.block
	local range = block.range
	--retarget
	if self:timer(block.timerTarget, block.retargetTime) then
		self.target = groups().bullet
			:intersect(f32(self.x - range), f32(self.y - range), f32(range * 2), f32(range * 2))
			:minFloatf(function(b: any): boolean
				return b.team ~= self.team and b.type.hittable
			end, function(b: any): number
				return b:dst2(self)
			end)
	end

	--pooled bullets
	if self.target ~= nil and not self.target:isAdded() then
		self.target = nil
	end

	if block.coolant ~= nil and self.reloadCounter < block.reload then
		self:updateCooling()
	end

	--look at target
	local target = self.target
	if
		target ~= nil
		and target:within(self, range)
		and target.team ~= self.team
		and target.type ~= nil
		and target.type.hittable
	then
		local dest = self:angleTo(target)
		self.rotationField = Angles.moveToward(self.rotationField, dest, f32(block.rotateSpeed * self:edelta()))
		self.reloadCounter = f32(self.reloadCounter + self:edelta())

		--shoot when possible
		if Angles.within(self.rotationField, dest, block.shootCone) and self.reloadCounter >= block.reload then
			local realDamage = f32(block.bulletDamage * (Vars :: any).state.rules:blockDamage(self.team))
			if target.damage > realDamage then
				target.damage = f32(target.damage - realDamage)
			else
				target:remove()
			end

			local v1 = Tmp.v1:trns(self.rotationField, block.shootLength)
			local shootX, shootY = f32(self.x + v1.x), f32(self.y + v1.y)

			block.beamEffect:at(shootX, shootY, self.rotationField, block.color, Vec2.new():set(target))
			block.shootEffect:at(shootX, shootY, self.rotationField, block.color)
			block.hitEffect:at(target.x, target.y, block.color)
			local pitch = Mathf.random(f32(0.9), f32(1.1))
			block.shootSound:at(shootX, shootY, pitch)
			self.reloadCounter = 0
		end
	end
end

function PointDefenseBuild.idleFor(self: any): number
	local block = self.block
	if
		self.target ~= nil
		or not self.enabled
		or (block.coolant ~= nil and self.reloadCounter < block.reload and self.efficiency > 0)
		or not Zones.quiet(self, Zones.BULLET, block.range)
	then
		return 0
	end
	return Idle.steady(self)
end

function PointDefenseBuild.catchUp(self: any, idle: any, from: number, to: number)
	Idle.timer(idle, self, self.block.timerTarget, self.block.retargetTime, from, to)
end

function PointDefenseBuild.shouldConsume(self: any): boolean
	return ReloadTurretBuild.shouldConsume(self) and self.target ~= nil
end

function PointDefenseBuild.draw(self: any)
	local block, x, y = self.block, self.x, self.y
	local shift, angle = block.size / 2, self.rotationField - 90
	Draw.rect(block.baseRegion, x, y)
	Drawf.shadow(block.region, x - shift, y - shift, angle)
	Draw.rect(block.region, x, y, angle)
end

function PointDefenseBuild.write(self: any, write: any)
	ReloadTurretBuild.write(self, write)

	write:f(self.rotationField)
end

function PointDefenseBuild.read(self: any, read: any, revision: number)
	ReloadTurretBuild.read(self, read, revision)

	self.rotationField = read:f()
end

-- Whether x is a PointDefenseTurret: its class, or a superclass of its class, is
-- PointDefenseTurret.
function PointDefenseTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == PointDefenseTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return PointDefenseTurret
