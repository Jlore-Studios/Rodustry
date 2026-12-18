--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/LiquidBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data; no building or liquid flow.

-- The item bridge turned to liquid: what it holds crosses the gap to the linked
-- bridge, in any environment.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LiquidBridgeBuild, upstream's inner class, comes with the
--     buildings, and with it the transport (ItemBridge's header).
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local ItemBridge = require("../distribution/ItemBridge")

local LiquidBridge = setmetatable({}, ItemBridge)
LiquidBridge.__index = LiquidBridge

export type LiquidBridge = any

function LiquidBridge.construct(self: LiquidBridge, name: string)
	ItemBridge.construct(self, name)
	self.hasItems = false
	self.hasLiquids = true
	self.outputsLiquid = true
	self.canOverdrive = false
	self.group = BlockGroup.liquids
	self.envEnabled = Env.any
end

function LiquidBridge.new(name: string): LiquidBridge
	local self = setmetatable({}, LiquidBridge)
	LiquidBridge.construct(self, name)
	return self
end

-- Whether x is a LiquidBridge: its class, or a superclass of its class, is LiquidBridge.
function LiquidBridge.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidBridge then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidBridge
