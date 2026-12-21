--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/sandbox/ItemSource.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: the data, the item config, outputsItems, setStats and the bar removal; no building or drawing.

-- The sandbox item source: it makes its configured item from nothing,
-- itemsPerSecond of them, and pushes them out. A removed item configures
-- as none.
--
-- The translation: Item.class, the config key, is the Item module (Block's
-- header), and the handlers are upstream's assignments to the building's
-- outputItem, live on anything holding that field, as Sorter's are.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: ItemSourceBuild, upstream's inner class, comes with the
--     buildings, and with it the making and its configuration table
--     (ItemSelection).
--   - Rendering: drawPlanConfig and icons (the atlas's source-bottom).
--     UI: setBars still takes the items bar away.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local Item = require("../../../type/Item")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")

local ItemSource = setmetatable({}, Block)
ItemSource.__index = ItemSource

export type ItemSource = any

local function notPorted(what: string): never
	error(`ItemSource: not yet ported ({what})`, 3)
end

function ItemSource.construct(self: ItemSource, name: string)
	Block.construct(self, name)
	self.itemsPerSecond = 100

	self.hasItems = true
	self.update = true
	self.solid = true
	self.group = BlockGroup.transportation
	self.configurable = true
	self.saveConfig = true
	self.noUpdateDisabled = true
	self.envEnabled = Env.any
	self.clearOnDoubleTap = true
	self.drawCached = true
	self.drawDynamic = false

	self:config(Item, function(tile: any, item: any)
		tile.outputItem = if item.removed then nil else item
	end)
	self:configClear(function(tile: any)
		tile.outputItem = nil
	end)
end

function ItemSource.new(name: string): ItemSource
	local self = setmetatable({}, ItemSource)
	ItemSource.construct(self, name)
	return self
end

function ItemSource.setBars(self: ItemSource)
	Block.setBars(self)
	self:removeBar("items")
end

function ItemSource.setStats(self: ItemSource)
	Block.setStats(self)

	self.stats:add(Stat.output, self.itemsPerSecond, StatUnit.itemsSecond)
end

function ItemSource.icons(_self: ItemSource): { any }
	return notPorted("rendering")
end

function ItemSource.drawPlanConfig(_self: ItemSource, _plan: any, _list: any)
	notPorted("rendering")
end

function ItemSource.outputsItems(_self: ItemSource): boolean
	return true
end

-- Whether x is an ItemSource: its class, or a superclass of its class, is ItemSource.
function ItemSource.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ItemSource then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ItemSource
