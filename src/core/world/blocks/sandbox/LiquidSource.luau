--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/sandbox/LiquidSource.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: all but the configuration table.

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
--   - UI: buildConfiguration (ItemSelection). setBars still takes the liquid bar away.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Env = require("../../meta/Env")
local Liquid = require("../../../type/Liquid")
local LiquidBlock = require("../liquid/LiquidBlock")
local Vars = require("../../../Vars")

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

function LiquidSource.drawPlanConfig(self: LiquidSource, plan: any, _list: any)
	self:drawPlanConfigCenter(plan, plan.config, "center", true)
end

function LiquidSource.icons(self: LiquidSource): { any }
	return { self.bottomRegion, self.region }
end

-- Java's LiquidSource.LiquidSourceBuild.
local LiquidSourceBuild = setmetatable({}, Building)
LiquidSourceBuild.__index = LiquidSourceBuild
LiquidSource.LiquidSourceBuild = LiquidSourceBuild
LiquidSource.buildClass = LiquidSourceBuild

function LiquidSourceBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.source = nil
end

function LiquidSourceBuild.updateTile(self: any)
	if self.source == nil then
		self.liquids:clear()
	else
		self.liquids:set(self.source, self.block.liquidCapacity)
		self:dumpLiquid(self.source)
	end
end

function LiquidSourceBuild.draw(self: any)
	local block, x, y = self.block, self.x, self.y
	Building.draw(self)

	Draw.rect(block.bottomRegion, x, y)

	if self.source == nil then
		Draw.rect(block.crossRegion, x, y)
	else
		LiquidBlock.drawTiledFrames(block.size, x, y, 0, self.source, 1)
	end

	Draw.rect(block.region, x, y)
end

function LiquidSourceBuild.drawSelect(self: any)
	Building.drawSelect(self)
	self:drawItemSelection(self.source)
end

function LiquidSourceBuild.buildConfiguration(_self: any, _table: any)
	notPorted("UI")
end

function LiquidSourceBuild.config(self: any): any
	return self.source
end

function LiquidSourceBuild.version(_self: any): number
	return 1
end

function LiquidSourceBuild.write(self: any, write: any)
	Building.write(self, write)
	write:s(if self.source == nil then -1 else self.source.id)
end

function LiquidSourceBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	local id = if revision == 1 then read:s() else read:b()
	self.source = if id == -1 then nil else Vars.content:liquid(id)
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
