--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/units/UnitCargoUnloadPoint.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data and the item config; no building.

-- The drop a cargo drone flies to: cargo units bring it its configured
-- item until it sits full for staleTimeDuration, when it stops being
-- flown to.
--
-- The translation: Item.class, the config key, is the Item module (Block's
-- header), and the handlers are upstream's assignments to the building's
-- item, live on anything holding that field, as Sorter's are.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: UnitCargoUnloadPointBuild, upstream's inner class,
--     comes with the buildings, and with it the staleness and the saved
--     item and stale flag it writes. Rendering: the top region.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local EnumSet = require("../../../arc/struct/EnumSet")
local Item = require("../../../type/Item")
local Num = require("../../../java/Num")

local f32 = Num.f32

local UnitCargoUnloadPoint = setmetatable({}, Block)
UnitCargoUnloadPoint.__index = UnitCargoUnloadPoint

export type UnitCargoUnloadPoint = any

function UnitCargoUnloadPoint.construct(self: UnitCargoUnloadPoint, name: string)
	Block.construct(self, name)
	-- If a block is full for this amount of time, it will not be flown to anymore.
	self.staleTimeDuration = f32(60 * 6)
	self.topRegion = nil

	self.update = true
	self.solid = true
	self.hasItems = true
	self.configurable = true
	self.saveConfig = true
	self.clearOnDoubleTap = true
	self.flags = EnumSet.of(BlockFlag.unitCargoUnloadPoint)

	self:config(Item, function(build: any, item: any)
		build.item = item
	end)
	self:configClear(function(build: any)
		build.item = nil
	end)
end

function UnitCargoUnloadPoint.new(name: string): UnitCargoUnloadPoint
	local self = setmetatable({}, UnitCargoUnloadPoint)
	UnitCargoUnloadPoint.construct(self, name)
	return self
end

-- Whether x is a UnitCargoUnloadPoint: its class, or a superclass of its class, is UnitCargoUnloadPoint.
function UnitCargoUnloadPoint.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == UnitCargoUnloadPoint then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return UnitCargoUnloadPoint
