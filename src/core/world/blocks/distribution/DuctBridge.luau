--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DuctBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and setStats; no building.

-- The ducts' bridge: one item every speed ticks to the duct bridge ahead, up to
-- four items held.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: DuctBridgeBuild, upstream's inner class, comes with the
--     buildings, and with it the flow across.
local Block = require("../../Block")
local DirectionBridge = require("./DirectionBridge")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local f32 = Num.f32

local DuctBridge = setmetatable({}, DirectionBridge)
DuctBridge.__index = DuctBridge

export type DuctBridge = any

function DuctBridge.construct(self: DuctBridge, name: string)
	DirectionBridge.construct(self, name)
	self.speed = f32(5)

	self.itemCapacity = 4
	self.hasItems = true
	self.underBullets = true
	self.isDuct = true
end

function DuctBridge.new(name: string): DuctBridge
	local self = setmetatable({}, DuctBridge)
	DuctBridge.construct(self, name)
	return self
end

function DuctBridge.setStats(self: DuctBridge)
	Block.setStats(self)
	self.stats:add(Stat.itemsMoved, f32(60 / self.speed), StatUnit.itemsSecond)
end

-- Whether x is a DuctBridge: its class, or a superclass of its class, is DuctBridge.
function DuctBridge.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DuctBridge then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DuctBridge
