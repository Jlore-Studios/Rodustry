--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/RepairTower.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but Units and rendering; the fields warmup and totalProgress take a Field suffix.

-- Heals every damaged allied unit in its range, all at once, unless
-- suppressed. Its circle and glow values are the heal ring its building
-- draws while any unit in range is still damaged.
--
-- Not yet ported, each path erroring so (port/status.json):
--   - Units (bullets' lane): the scan for damaged units.
--   - Rendering: drawPlace, draw, drawSelect and the glow region.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building = require("../../../entities/Building")
local EnumSet = require("../../../arc/struct/EnumSet")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Seq = require("../../../arc/struct/Seq")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Time = require("../../../arc/util/Time")
local Vars = require("../../../Vars")

local f32 = Num.f32

local RepairTower = setmetatable({}, Block)
RepairTower.__index = RepairTower

export type RepairTower = any

RepairTower.refreshInterval = 6

local function notPorted(what: string): never
	error(`RepairTower: not yet ported ({what})`, 3)
end

-- Units is the bullets lane's, and not here yet.
local function units(): any
	return (require :: any)("../../../entities/Units")
end

function RepairTower.construct(self: RepairTower, name: string)
	Block.construct(self, name)
	self.range = 80
	self.circleColor = Pal.heal
	self.glowColor = Pal.heal:cpy():aFloat(f32(0.5))
	self.circleSpeed = 120
	self.circleStroke = 3
	self.squareRad = 3
	self.squareSpinScl = f32(0.8)
	self.glowMag = f32(0.5)
	self.glowScl = 8
	self.healAmount = 1
	self.glow = nil

	self.update = true
	self.solid = true
	self.suppressable = true
	self.flags = EnumSet.of(BlockFlag.repair)
end

function RepairTower.new(name: string): RepairTower
	local self = setmetatable({}, RepairTower)
	RepairTower.construct(self, name)
	return self
end

function RepairTower.setStats(self: RepairTower)
	Block.setStats(self)

	self.stats:add(Stat.range, f32(self.range / Vars.tilesize), StatUnit.blocks)
	self.stats:add(Stat.repairSpeed, f32(self.healAmount * 60), StatUnit.perSecond)
end

function RepairTower.drawPlace(_self: RepairTower, _x: number, _y: number, _rotation: number, _valid: boolean)
	notPorted("rendering")
end

-- RepairTowerBuild (Ranged): targets are the damaged units its last scan found. warmup and totalProgress are fields and
-- methods upstream, so the fields are warmupField and totalProgressField.
local RepairTowerBuild = setmetatable({}, Building)
RepairTowerBuild.__index = RepairTowerBuild
RepairTower.RepairTowerBuild = RepairTowerBuild
RepairTower.buildClass = RepairTowerBuild

export type RepairTowerBuild = any

function RepairTowerBuild.construct(self: RepairTowerBuild, block: any)
	Building.construct(self, block)
	self.refresh = Mathf.random(RepairTower.refreshInterval)
	self.warmupField = 0
	self.totalProgressField = 0
	self.targets = Seq.new()
end

function RepairTowerBuild.updateTile(self: RepairTowerBuild)
	local block = self.block

	if self.potentialEfficiency > 0 then
		self.refresh = f32(self.refresh + Time.delta)
		if self.refresh >= RepairTower.refreshInterval then
			self.targets:clear()
			self.refresh = 0
			units().nearby(self.team, self.x, self.y, block.range, function(u: any)
				if u:damaged() then
					self.targets:add(u)
				end
			end)
		end
	end

	if self:checkSuppression() then
		self.warmupField = 0
		return
	end

	local any = false
	if self.efficiency > 0 then
		for _, target in self.targets do
			if target:damaged() then
				target:heal(f32(block.healAmount * self:edelta()))
				any = true
			end
		end
	end

	self.warmupField = Mathf.lerpDelta(self.warmupField, if any then self.efficiency else 0, f32(0.08))
	self.totalProgressField = f32(self.totalProgressField + f32(Time.delta / block.circleSpeed))
end

function RepairTowerBuild.shouldConsume(self: RepairTowerBuild): boolean
	return self.targets.size > 0
end

function RepairTowerBuild.draw(_self: RepairTowerBuild)
	notPorted("rendering")
end

function RepairTowerBuild.range(self: RepairTowerBuild): number
	return self.block.range
end

function RepairTowerBuild.warmup(self: RepairTowerBuild): number
	return self.warmupField
end

function RepairTowerBuild.drawSelect(_self: RepairTowerBuild)
	notPorted("rendering")
end

-- Whether x is a RepairTower: its class, or a superclass of its class, is RepairTower.
function RepairTower.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == RepairTower then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return RepairTower
