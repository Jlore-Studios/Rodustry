--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/liquid/LiquidBridge.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: a constructor function and instanceOf.

-- The item bridge turned to liquid: what it holds crosses the gap to the linked
-- bridge, in any environment.
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local Idle = require("../../../entities/Idle")
local ItemBridge = require("../distribution/ItemBridge")
local LiquidFlow = require("./LiquidFlow")
local Num = require("../../../java/Num")

local f32 = Num.f32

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

-- Java's LiquidBridge.LiquidBridgeBuild.
local LiquidBridgeBuild: any = setmetatable({}, ItemBridge.ItemBridgeBuild)
LiquidBridgeBuild.__index = LiquidBridgeBuild
LiquidBridge.LiquidBridgeBuild = LiquidBridgeBuild
LiquidBridge.buildClass = LiquidBridgeBuild

-- The id of the bridge that gave something away in the last update of one.
local flowed = -1

function LiquidBridgeBuild.updateTransport(self: any, other: any)
	flowed = -1
	if self.warmupField >= 0.25 then
		-- moved |= : the liquid moves whether or not something already had
		local flow = self:moveLiquid(other, self.liquids.currentField)
		if flow > 0 then
			flowed = self.id
			self.moved = self.moved or flow > f32(0.05)
		end
	end
end

function LiquidBridgeBuild.transportRests(self: any, other: any, updated: boolean?): boolean
	if updated and flowed == self.id then
		return false
	end
	return self.warmupField < 0.25 or Idle.stays(self, other, self.liquids:current())
end

function LiquidBridgeBuild.catchUpTransport() end

function LiquidBridgeBuild.dumpRests(self: any, updated: boolean?): boolean
	if updated and flowed == self.id then
		return false
	end
	return Idle.still(self, self.liquids:current(), 1)
end

function LiquidBridgeBuild.catchUpDump() end

function LiquidBridgeBuild.doDump(self: any)
	flowed = if self:dumpLiquid(self.liquids.currentField, 1) then self.id else -1
end

-- Its update as LiquidFlow does it, while it only passes liquid on. It has ItemBridgeBuild's acceptLiquid.
function LiquidBridgeBuild.flowFor(self: any): LiquidFlow.Flow?
	return if self.updateTile == LiquidBridgeBuild.updateTile then LiquidFlow.ofBridge(self) else nil
end
LiquidFlow.accepting(LiquidBridgeBuild.acceptLiquid, function(self: any, source: any): boolean
	-- one that is turned off, or on again, tells whoever goes by its links (Idle.changed)
	local block = self.block
	return block.hasLiquids
		and self.team == source.team
		and (not block.noAcceptDisabled or self.enabled)
		and ItemBridge.accepts(self, source)
end)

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
