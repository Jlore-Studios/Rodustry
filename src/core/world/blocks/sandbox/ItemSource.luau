--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/sandbox/ItemSource.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: partial: all but the configuration table.

-- The sandbox item source: it makes its configured item from nothing,
-- itemsPerSecond of them, and pushes them out. A removed item configures
-- as none.
--
-- The translation: Item.class, the config key, is the Item module (Block's
-- header), and the handlers are upstream's assignments to the building's
-- outputItem, live on anything holding that field, as Sorter's are.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - UI: buildConfiguration (ItemSelection). setBars still takes the items bar away.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Core = require("../../../arc/Core")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Env = require("../../meta/Env")
local Fill = require("../../../arc/graphics/g2d/Fill")
local Item = require("../../../type/Item")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Vars = require("../../../Vars")

local f32 = Num.f32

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

function ItemSource.icons(self: ItemSource): { any }
	return { Core.atlas:find("source-bottom"), self.region }
end

function ItemSource.drawPlanConfig(self: ItemSource, plan: any, _list: any)
	self:drawPlanConfigCenter(plan, plan.config, "center", true)
end

function ItemSource.outputsItems(_self: ItemSource): boolean
	return true
end

-- Java's ItemSource.ItemSourceBuild.
local ItemSourceBuild = setmetatable({}, Building)
ItemSourceBuild.__index = ItemSourceBuild
ItemSource.ItemSourceBuild = ItemSourceBuild
ItemSource.buildClass = ItemSourceBuild

function ItemSourceBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.counter = 0
	self.outputItem = nil
end

function ItemSourceBuild.draw(self: any)
	local x, y = self.x, self.y
	if self.outputItem == nil then
		Draw.rect("cross-full", x, y)
	else
		Draw.color(self.outputItem.color)
		Fill.square(x, y, Vars.tilesize / 2 - 0.00001)
		Draw.color()
	end

	Building.draw(self)
end

function ItemSourceBuild.drawSelect(self: any)
	Building.drawSelect(self)
	self:drawItemSelection(self.outputItem)
end

function ItemSourceBuild.updateTile(self: any)
	local outputItem = self.outputItem
	if outputItem == nil then
		return
	end

	self.counter = f32(self.counter + self:edelta())
	local limit = f32(60 / self.block.itemsPerSecond)

	while self.counter >= limit do
		self.items:set(outputItem, 1)
		self:dump(outputItem)
		self:produced(outputItem)
		self.items:set(outputItem, 0)
		self.counter = f32(self.counter - limit)
	end
end

function ItemSourceBuild.configured(self: any, builder: any, value: any)
	Building.configured(self, builder, value)

	if not Vars.headless then
		self:recache()
	end
end

function ItemSourceBuild.buildConfiguration(_self: any, _table: any)
	notPorted("UI")
end

function ItemSourceBuild.acceptItem(_self: any, _source: any, _item: any): boolean
	return false
end

function ItemSourceBuild.config(self: any): any
	return self.outputItem
end

function ItemSourceBuild.write(self: any, write: any)
	Building.write(self, write)
	write:s(if self.outputItem == nil then -1 else self.outputItem.id)
end

function ItemSourceBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	self.outputItem = Vars.content:item(read:s())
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
