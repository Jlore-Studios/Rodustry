--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/RepairTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but Units and rendering; the turret's rotation, which hides Building's, is rotationField.

-- A turret that heals one damaged allied unit at a time with a beam,
-- drawing power only while it has a target. With acceptCoolant it also
-- drinks coolant, healing faster by the coolant's heat capacity.
--
-- Not yet ported, each path erroring so (port/status.json):
--   - Units (bullets' lane): the search for a target.
--   - Rendering: drawPlace, drawBeam, draw, drawSelect and the regions (the beam's scratch rect and rand are its own).
--     Stats: setStats' coolant booster line reads Core.bundle's "bar.strength" text, so it errors there while
--     coolant is accepted.
local Angles = require("../../../arc/math/Angles")
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local BlockStatus = require("../../meta/BlockStatus")
local Building = require("../../../entities/Building")
local Color = require("../../../arc/graphics/Color")
local ConsumeCoolant = require("../../consumers/ConsumeCoolant")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local RotBlock = require("../RotBlock")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")
local Vec2 = require("../../../arc/math/geom/Vec2")

local f32 = Num.f32

local RepairTurret = setmetatable({}, Block)
RepairTurret.__index = RepairTurret

export type RepairTurret = any

local function notPorted(what: string): never
	error(`RepairTurret: not yet ported ({what})`, 3)
end

-- Units is the bullets lane's, and not here yet.
local function units(): any
	return (require :: any)("../../../entities/Units")
end

function RepairTurret.construct(self: RepairTurret, name: string)
	Block.construct(self, name)
	self.timerTarget = self.timers
	self.timers += 1
	self.timerEffect = self.timers
	self.timers += 1

	self.repairRadius = 50
	self.repairSpeed = f32(0.3)
	self.powerUse = 0
	self.length = 5
	self.beamWidth = 1
	self.pulseRadius = 6
	self.pulseStroke = 2
	self.acceptCoolant = false

	self.coolantUse = f32(0.5)
	-- Effect displayed when coolant is used.
	self.coolEffect = Fx.fuelburn
	-- How much healing is increased by with heat capacity.
	self.coolantMultiplier = 1

	self.baseRegion = nil
	self.laser = nil
	self.laserEnd = nil
	self.laserTop = nil
	self.laserTopEnd = nil

	self.laserColor = Color.valueOf("98ffa9")
	self.laserTopColor = Color.white:cpy()

	self.update = true
	self.solid = true
	self.flags = EnumSet.of(BlockFlag.repair)
	self.hasPower = true
	self.outlineIcon = true
	--yeah, this isn't the same thing, but it's close enough
	self.group = BlockGroup.projectors

	self.envEnabled = Num.int32(bit32.bor(self.envEnabled, Env.space))
	self.ambientSound = nil -- Sounds.beamHeal (sounds aren't ported)
	self.ambientSoundVolume = 1
end

function RepairTurret.new(name: string): RepairTurret
	local self = setmetatable({}, RepairTurret)
	RepairTurret.construct(self, name)
	return self
end

function RepairTurret.setStats(self: RepairTurret)
	Block.setStats(self)
	self.stats:add(Stat.range, f32(self.repairRadius / Vars.tilesize), StatUnit.blocks)
	self.stats:add(Stat.repairSpeed, f32(self.repairSpeed * 60), StatUnit.perSecond)

	if self.acceptCoolant then
		self.stats:remove(Stat.booster)
		-- Core.bundle.get("bar.strength") needs the bundle, which errors there.
		local strength: string = notPorted("Core.bundle")
		self.stats:add(
			Stat.booster,
			StatValues.speedBoosters(
				strength,
				self.coolantUse,
				self.coolantMultiplier,
				true,
				function(liquid: any): boolean
					return self:consumesLiquid(liquid)
				end
			)
		)
	end
end

function RepairTurret.init(self: RepairTurret)
	if self.acceptCoolant then
		self.hasLiquids = true
		self:consume(ConsumeCoolant.new(self.coolantUse)):optionalBool(true, true)
	end

	self:consumePowerCond(self.powerUse, function(entity: any): boolean
		return entity.target ~= nil
	end)
	self:updateClipRadius(f32(self.repairRadius + Vars.tilesize))
	Block.init(self)
end

function RepairTurret.drawPlace(_self: RepairTurret, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

function RepairTurret.icons(self: RepairTurret): { any }
	return { self.baseRegion, self.region }
end

function RepairTurret.drawBeam(
	_x: number,
	_y: number,
	_rotation: number,
	_length: number,
	_id: number,
	_target: any,
	_team: any,
	_strength: number,
	_pulseStroke: number,
	_pulseRadius: number,
	_beamWidth: number,
	_lastEnd: any,
	_offset: any,
	_laserColor: any,
	_laserTopColor: any,
	_laser: any,
	_laserEnd: any,
	_laserTop: any,
	_laserTopEnd: any
)
	notPorted("rendering")
end

-- RepairPointBuild (Ranged, RotBlock). Java's float rotation, the turret's, hides Building's int one, and both are
-- saved: the turret's is rotationField.
local RepairPointBuild = setmetatable({}, Building)
RepairPointBuild.__index = RepairPointBuild
RepairTurret.RepairPointBuild = RepairPointBuild
RepairTurret.buildClass = RepairPointBuild
RepairPointBuild[RotBlock :: any] = true

export type RepairPointBuild = any

function RepairPointBuild.construct(self: RepairPointBuild, block: any)
	Building.construct(self, block)
	self.target = nil
	self.offset = Vec2.new()
	self.lastEnd = Vec2.new()
	self.strength = 0
	self.rotationField = 90
end

function RepairPointBuild.buildRotation(self: RepairPointBuild): number
	return self.rotationField
end

function RepairPointBuild.draw(_self: RepairPointBuild)
	notPorted("rendering")
end

function RepairPointBuild.drawSelect(_self: RepairPointBuild)
	notPorted("rendering")
end

function RepairPointBuild.shouldAmbientSound(self: RepairPointBuild): boolean
	return self.target ~= nil and self.efficiency > 0
end

function RepairPointBuild.updateTile(self: RepairPointBuild)
	local block = self.block
	local multiplier = 1
	if block.acceptCoolant then
		multiplier =
			f32(1 + f32(f32(self.liquids:current().heatCapacity * block.coolantMultiplier) * self.optionalEfficiency))
	end

	local target = self.target
	if
		target ~= nil
		and (
			target.dead
			or f32(target:dst(self) - f32(target.hitSize / 2)) > block.repairRadius
			or target.health >= target.maxHealth
		)
	then
		target = nil
		self.target = nil
	end

	if target == nil then
		self.offset:setZero()
	end

	local healed = false

	if target ~= nil and self.efficiency > 0 then
		local angle = Angles.angle(self.x, self.y, f32(target.x + self.offset.x), f32(target.y + self.offset.y))
		if Angles.angleDist(angle, self.rotationField) < 30 then
			healed = true
			target:heal(f32(f32(f32(block.repairSpeed * self.strength) * self:edelta()) * multiplier))
		end
		self.rotationField =
			Mathf.slerpDelta(self.rotationField, angle, f32(f32(0.5 * self.efficiency) * self.timeScale))
	end

	self.strength = Mathf.lerpDelta(self.strength, if healed then 1 else 0, f32(f32(0.08) * Time.delta))

	if self:timer(block.timerTarget, 20) then
		-- Upstream also places its shared rect here, which nothing reads.
		self.target = units().closest(self.team, self.x, self.y, block.repairRadius, function(u: any): boolean
			return u:damaged()
		end)
	end
end

function RepairPointBuild.shouldConsume(self: RepairPointBuild): boolean
	return self.target ~= nil and self.enabled
end

function RepairPointBuild.status(self: RepairPointBuild): any
	return if Mathf.equal(self.potentialEfficiency, 0, f32(0.01)) then BlockStatus.noInput else Building.status(self)
end

function RepairPointBuild.range(self: RepairPointBuild): number
	return self.block.repairRadius
end

function RepairPointBuild.write(self: RepairPointBuild, write: any)
	Building.write(self, write)

	write:f(self.rotationField)
end

function RepairPointBuild.read(self: RepairPointBuild, read: any, revision: number)
	Building.read(self, read, revision)

	if revision >= 1 then
		self.rotationField = read:f()
	end
end

function RepairPointBuild.version(_self: RepairPointBuild): number
	return 1
end

-- Whether x is a RepairTurret: its class, or a superclass of its class, is RepairTurret.
function RepairTurret.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RepairTurret then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RepairTurret
