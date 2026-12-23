--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/RepairTower.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: partial: all but Units; the fields warmup and totalProgress take a Field suffix.

-- Heals every damaged allied unit in its range, all at once, unless
-- suppressed. Its circle and glow values are the heal ring its building
-- draws while any unit in range is still damaged.
--
-- Not yet ported, each path erroring so (port/status.json):
--   - Units (bullets' lane): the scan for damaged units.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local Building = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Drawf = require("../../../graphics/Drawf")
local EnumSet = require("../../../arc/struct/EnumSet")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Layer = require("../../../graphics/Layer")
local Lines = require("../../../arc/graphics/g2d/Lines")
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

function RepairTower.drawPlace(self: RepairTower, x: number, y: number, rotation: number, valid: boolean)
	Block.drawPlace(self, x, y, rotation, valid)

	Drawf.dashCircle(x * Vars.tilesize + self.offset, y * Vars.tilesize + self.offset, self.range, Pal.placing)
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

function RepairTowerBuild.draw(self: RepairTowerBuild)
	Building.draw(self)

	local block, warmup = self.block, self.warmupField
	if warmup <= f32(0.001) then
		return
	end

	Draw.z(Layer.effect)
	local mod = self.totalProgressField % 1
	Draw.color(block.circleColor)
	Lines.stroke(block.circleStroke * (1 - mod) * warmup)
	Lines.circle(self.x, self.y, block.range * mod)
	Draw.color(Pal.heal)
	Fill.square(self.x, self.y, block.squareRad * warmup, f32(Time.time / block.squareSpinScl))
	Draw.reset()

	Drawf.additive(
		block.glow,
		block.glowColor,
		f32(warmup * f32(f32(1 - block.glowMag) + Mathf.absin(Time.time, block.glowScl, block.glowMag))),
		self.x,
		self.y,
		0,
		Layer.blockAdditive
	)
end

function RepairTowerBuild.range(self: RepairTowerBuild): number
	return self.block.range
end

function RepairTowerBuild.warmup(self: RepairTowerBuild): number
	return self.warmupField
end

function RepairTowerBuild.drawSelect(self: RepairTowerBuild)
	Drawf.dashCircle(self.x, self.y, self.block.range, Pal.placing)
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
