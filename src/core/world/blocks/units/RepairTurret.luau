--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/RepairTurret.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, init, setStats and icons; no building or beam.

-- A turret that heals one damaged allied unit at a time with a beam,
-- drawing power only while it has a target. With acceptCoolant it also
-- drinks coolant, healing faster by the coolant's heat capacity.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: RepairPointBuild, upstream's inner class, comes with
--     the buildings, and with it the rotation it writes.
--   - Rendering: drawPlace, drawBeam and the regions (the beam's shared
--     scratch rect and rand are its own). Stats: setStats' coolant booster
--     line reads Core.bundle's "bar.strength" text, so it errors there
--     while coolant is accepted.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local Color = require("../../../arc/graphics/Color")
local ConsumeCoolant = require("../../consumers/ConsumeCoolant")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StatValues = require("../../meta/StatValues")
local Vars = require("../../../Vars")

local f32 = Num.f32

local RepairTurret = setmetatable({}, Block)
RepairTurret.__index = RepairTurret

export type RepairTurret = any

local function notPorted(what: string): never
	error(`RepairTurret: not yet ported ({what})`, 3)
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
