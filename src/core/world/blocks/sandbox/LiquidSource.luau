--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/sandbox/LiquidSource.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the liquid config, icons and the bar removal; no building or drawing.

-- The sandbox liquid source: it fills itself with its configured liquid,
-- to its whole capacity, and pushes it out; with none configured it holds
-- nothing. A removed liquid configures as none. It extends Block, not
-- LiquidBlock, as upstream's does.
--
-- The translation: Liquid.class, the config key, is the Liquid module
-- (Block's header), and the handlers are upstream's assignments to the
-- building's source, live on anything holding that field, as Sorter's are.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: LiquidSourceBuild, upstream's inner class, comes with
--     the buildings, and with it the filling, its save versions and its
--     configuration table (ItemSelection).
--   - Rendering: drawPlanConfig. The cross and bottom regions stay nil, as
--     every block's regions do. UI: setBars still takes the liquid bar away.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local Liquid = require("../../../type/Liquid")

local LiquidSource = setmetatable({}, Block)
LiquidSource.__index = LiquidSource

export type LiquidSource = any

local function notPorted(what: string): never
	error(`LiquidSource: not yet ported ({what})`, 3)
end

function LiquidSource.construct(self: LiquidSource, name: string)
	Block.construct(self, name)
	self.crossRegion = nil
	self.bottomRegion = nil

	self.update = true
	self.solid = true
	self.hasLiquids = true
	self.liquidCapacity = 10000
	self.configurable = true
	self.outputsLiquid = true
	self.saveConfig = true
	self.noUpdateDisabled = true
	self.displayFlow = false
	self.group = BlockGroup.liquids
	self.envEnabled = Env.any
	self.clearOnDoubleTap = true

	self:config(Liquid, function(tile: any, liquid: any)
		tile.source = if liquid.removed then nil else liquid
	end)
	self:configClear(function(tile: any)
		tile.source = nil
	end)
end

function LiquidSource.new(name: string): LiquidSource
	local self = setmetatable({}, LiquidSource)
	LiquidSource.construct(self, name)
	return self
end

function LiquidSource.setBars(self: LiquidSource)
	Block.setBars(self)
	self:removeBar("liquid")
end

function LiquidSource.drawPlanConfig(_self: LiquidSource, _plan: any, _list: any)
	notPorted("rendering")
end

function LiquidSource.icons(self: LiquidSource): { any }
	return { self.bottomRegion, self.region }
end

-- Whether x is a LiquidSource: its class, or a superclass of its class, is LiquidSource.
function LiquidSource.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == LiquidSource then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return LiquidSource
