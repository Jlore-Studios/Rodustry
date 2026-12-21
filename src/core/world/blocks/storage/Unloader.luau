--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/storage/Unloader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: partial: the data, the item config, init's item cache, setStats and the bar removal; no building or drawing.

-- Balances one item (the configured one, or each in turn) between the blocks around
-- it, cores and core-linked storage included unless allowCoreUnload is off, one item
-- every speed ticks.
--
-- The translation: Item.class, the config key, is the Item module (Block's header),
-- and the handlers are upstream's assignments to the building's sortItem, live on
-- anything holding that field, as Sorter's are. allItems, upstream's static cache of
-- content.items(), is a module field, (re)filled by init; nil until then, as Java's
-- null is.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: UnloaderBuild with its ContainerStats, upstream's inner classes,
--     comes with the buildings, and with it the balancing and its configuration
--     table (ItemSelection).
--   - Rendering: drawPlanConfig. The center region stays nil, as every block's
--     regions do. UI: setBars still takes the items bar away.
local Block = require("../../Block")
local Item = require("../../../type/Item")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local Vars = require("../../../Vars")

local f32 = Num.f32

local Unloader = setmetatable({}, Block)
Unloader.__index = Unloader

export type Unloader = any

local function notPorted(what: string): never
	error(`Unloader: not yet ported ({what})`, 3)
end

-- Cached result of content.items()
Unloader.allItems = nil

function Unloader.construct(self: Unloader, name: string)
	Block.construct(self, name)
	self.centerRegion = nil

	self.speed = f32(1)
	self.allowCoreUnload = true

	self.update = true
	self.solid = true
	self.health = 70
	self.hasItems = true
	self.configurable = true
	self.saveConfig = true
	self.itemCapacity = 0
	self.noUpdateDisabled = true
	self.clearOnDoubleTap = true
	self.unloadable = false
	self.drawCached = true
	self.drawDynamic = false

	self:config(Item, function(tile: any, item: any)
		tile.sortItem = item
	end)
	self:configClear(function(tile: any)
		tile.sortItem = nil
	end)
end

function Unloader.new(name: string): Unloader
	local self = setmetatable({}, Unloader)
	Unloader.construct(self, name)
	return self
end

function Unloader.init(self: Unloader)
	Block.init(self)

	Unloader.allItems = Vars.content:items():toArray()
end

function Unloader.setStats(self: Unloader)
	Block.setStats(self)
	self.stats:add(Stat.speed, f32(60 / self.speed), StatUnit.itemsSecond)
end

function Unloader.drawPlanConfig(_self: Unloader, _plan: any, _list: any)
	notPorted("rendering")
end

function Unloader.setBars(self: Unloader)
	Block.setBars(self)
	self:removeBar("items")
end

-- Whether x is an Unloader: its class, or a superclass of its class, is Unloader.
function Unloader.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == Unloader then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return Unloader
