--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DuctJunction.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, init and setStats; no building or load.

-- The ducts' crossing: an item keeps the direction it came in on, one per side,
-- crossing in speed ticks. No base block is one; Duct's junctionReplacement is
-- upstream's commented-out seam for it.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: DuctJunctionBuild, upstream's inner class, comes with the
--     buildings, and with it the crossing flow.
--   - Rendering: load, which would also mark the sprite square, as every block's
--     load does its own work. The regions stay nil.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Color = require("../../../arc/graphics/Color")
local Env = require("../../meta/Env")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local TargetPriority = require("../../../entities/TargetPriority")

local f32 = Num.f32

local DuctJunction = setmetatable({}, Block)
DuctJunction.__index = DuctJunction

export type DuctJunction = any

local function notPorted(what: string): never
	error(`DuctJunction: not yet ported ({what})`, 3)
end

function DuctJunction.construct(self: DuctJunction, name: string)
	Block.construct(self, name)
	self.transparentColor = Color.new(f32(0.4), f32(0.4), f32(0.4), f32(0.1))
	self.bottomRegion = nil
	self.topRegion = nil
	self.speed = f32(5)

	self.update = true
	self.solid = false
	self.underBullets = true
	self.group = BlockGroup.transportation
	self.unloadable = false
	self.floating = true
	self.noUpdateDisabled = true
	self.hasItems = true

	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater))
end

function DuctJunction.new(name: string): DuctJunction
	local self = setmetatable({}, DuctJunction)
	DuctJunction.construct(self, name)
	return self
end

function DuctJunction.setStats(self: DuctJunction)
	Block.setStats(self)
	--4 tems is misleading
	self.stats:remove(Stat.itemCapacity)
end

function DuctJunction.load(_self: DuctJunction)
	notPorted("rendering")
end

function DuctJunction.outputsItems(_self: DuctJunction): boolean
	return true
end

function DuctJunction.init(self: DuctJunction)
	self.itemCapacity = 4
	Block.init(self)
end

-- Whether x is a DuctJunction: its class, or a superclass of its class, is DuctJunction.
function DuctJunction.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DuctJunction then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DuctJunction
