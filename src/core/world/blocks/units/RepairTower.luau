--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/RepairTower.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and setStats; no building or drawing.

-- Heals every damaged allied unit in its range, all at once, unless
-- suppressed. Its circle and glow values are the heal ring its building
-- draws while any unit in range is still damaged.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: RepairTowerBuild, upstream's inner class, comes with
--     the buildings (refreshInterval is how often it re-scans its range).
--   - Rendering: drawPlace and the glow region.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local EnumSet = require("../../../arc/struct/EnumSet")
local Num = require("../../../java/Num")
local Pal = require("../../../graphics/Pal")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Vars = require("../../../Vars")

local f32 = Num.f32

local RepairTower = setmetatable({}, Block)
RepairTower.__index = RepairTower

export type RepairTower = any

RepairTower.refreshInterval = 6

local function notPorted(what: string): never
	error(`RepairTower: not yet ported ({what})`, 3)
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
