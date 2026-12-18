--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DirectionLiquidBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data and icons; no building or liquid flow.

-- The direction bridge for liquids: what it holds crosses to the same bridge ahead,
-- and spills forward when there is none.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: DuctBridgeBuild (upstream's name for this class's inner class)
--     comes with the buildings, and with it the flow; its drawing reads LiquidBlock.
--   - Rendering: the bottom region stays nil, and icons hands the regions back
--     unset, as DirectionBridge's does.
local BlockGroup = require("../../meta/BlockGroup")
local DirectionBridge = require("./DirectionBridge")
local Num = require("../../../java/Num")

local f32 = Num.f32

local DirectionLiquidBridge = setmetatable({}, DirectionBridge)
DirectionLiquidBridge.__index = DirectionLiquidBridge

export type DirectionLiquidBridge = any

function DirectionLiquidBridge.construct(self: DirectionLiquidBridge, name: string)
	DirectionBridge.construct(self, name)
	self.timerFlow = self.timers
	self.timers += 1

	self.speed = f32(5)
	self.liquidPadding = f32(1)

	self.bottomRegion = nil

	self.outputsLiquid = true
	self.group = BlockGroup.liquids
	self.canOverdrive = false
	self.liquidCapacity = f32(20)
	self.hasLiquids = true
	self.regionRotated1 = 2
end

function DirectionLiquidBridge.new(name: string): DirectionLiquidBridge
	local self = setmetatable({}, DirectionLiquidBridge)
	DirectionLiquidBridge.construct(self, name)
	return self
end

function DirectionLiquidBridge.icons(self: DirectionLiquidBridge): { any }
	return { self.bottomRegion, self.region, self.dirRegion }
end

-- Whether x is a DirectionLiquidBridge: its class, or a superclass of its class, is DirectionLiquidBridge.
function DirectionLiquidBridge.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DirectionLiquidBridge then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DirectionLiquidBridge
