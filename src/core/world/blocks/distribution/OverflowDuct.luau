--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/OverflowDuct.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and icons; no building or drawing.

-- The ducts' overflow gate: items go straight while ahead takes them, else to the
-- sides, one every speed ticks; inverted (an underflow duct) the sides come first.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: OverflowDuctBuild, upstream's inner class, comes with the
--     buildings, and with it the overflow choice.
--   - Rendering: drawPlanRegion. The regions stay nil, and icons hands them back
--     unset, as DirectionBridge's does.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")

local f32 = Num.f32

local OverflowDuct = setmetatable({}, Block)
OverflowDuct.__index = OverflowDuct

export type OverflowDuct = any

local function notPorted(what: string): never
	error(`OverflowDuct: not yet ported ({what})`, 3)
end

function OverflowDuct.construct(self: OverflowDuct, name: string)
	Block.construct(self, name)
	self.speed = f32(5)
	self.invert = false

	self.topRegion = nil

	self.group = BlockGroup.transportation
	self.update = true
	self.solid = false
	self.hasItems = true
	self.conveyorPlacement = true
	self.unloadable = false
	self.itemCapacity = 1
	self.noUpdateDisabled = true
	self.rotate = true
	self.underBullets = true
	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater))
	self.regionRotated1 = 1
	self.drawCached = true
	self.drawDynamic = false
end

function OverflowDuct.new(name: string): OverflowDuct
	local self = setmetatable({}, OverflowDuct)
	OverflowDuct.construct(self, name)
	return self
end

function OverflowDuct.setStats(self: OverflowDuct)
	Block.setStats(self)

	self.stats:add(Stat.itemsMoved, f32(60 / self.speed), StatUnit.itemsSecond)
end

function OverflowDuct.icons(self: OverflowDuct): { any }
	return { self.region, self.topRegion }
end

function OverflowDuct.drawPlanRegion(_self: OverflowDuct, _plan: any, _list: any)
	notPorted("rendering")
end

function OverflowDuct.rotatedOutput(_self: OverflowDuct, _x: number, _y: number, _destination: any?): boolean
	return false
end

-- Whether x is an OverflowDuct: its class, or a superclass of its class, is OverflowDuct.
function OverflowDuct.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == OverflowDuct then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return OverflowDuct
