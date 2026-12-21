--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DirectionalUnloader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, the item config and the items bar's removal; no building or drawing.

-- The ducts' unloader: every speed ticks it pulls one item (the configured one, or
-- any in turn) from the container behind it to whatever ahead takes it, and holds
-- nothing itself.
--
-- The translation: Item.class, the config key, is the Item module (Block's
-- header), and the handlers are upstream's: set the building's unloadItem, then
-- its recache, which the buildings bring.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: DirectionalUnloaderBuild, upstream's inner class, comes with
--     the buildings, and with it the unloading (its core check reads CoreBlock's
--     and StorageBlock's buildings) and its configuration table (ItemSelection).
--   - Rendering: drawPlanRegion and drawPlanConfig. The regions stay nil, and
--     icons hands them back unset, as DirectionBridge's does.
--     UI: setBars stores Block's bars without the items one; each bar's contents
--     error, as every bar's do.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local Item = require("../../../type/Item")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")

local f32 = Num.f32

local DirectionalUnloader = setmetatable({}, Block)
DirectionalUnloader.__index = DirectionalUnloader

export type DirectionalUnloader = any

local function notPorted(what: string): never
	error(`DirectionalUnloader: not yet ported ({what})`, 3)
end

function DirectionalUnloader.construct(self: DirectionalUnloader, name: string)
	Block.construct(self, name)
	self.centerRegion = nil
	self.topRegion = nil
	self.arrowRegion = nil

	self.speed = f32(1)
	self.allowCoreUnload = false

	self.group = BlockGroup.transportation
	self.update = true
	self.solid = true
	self.hasItems = true
	self.configurable = true
	self.saveConfig = true
	self.rotate = true
	self.itemCapacity = 0
	self.noUpdateDisabled = true
	self.unloadable = false
	self.isDuct = true
	self.envDisabled = Env.none
	self.clearOnDoubleTap = true
	self.priority = TargetPriority.transport
	self.drawCached = true
	self.drawDynamic = false

	self:config(Item, function(tile: any, item: any)
		tile.unloadItem = item
		tile:recache()
	end)
	self:configClear(function(tile: any)
		tile.unloadItem = nil
		tile:recache()
	end)
end

function DirectionalUnloader.new(name: string): DirectionalUnloader
	local self = setmetatable({}, DirectionalUnloader)
	DirectionalUnloader.construct(self, name)
	return self
end

function DirectionalUnloader.setStats(self: DirectionalUnloader)
	Block.setStats(self)
	self.stats:add(Stat.speed, f32(60 / self.speed), StatUnit.itemsSecond)
end

function DirectionalUnloader.drawPlanRegion(_self: DirectionalUnloader, _plan: any, _list: any)
	notPorted("rendering")
end

function DirectionalUnloader.drawPlanConfig(_self: DirectionalUnloader, _plan: any, _list: any)
	notPorted("rendering")
end

function DirectionalUnloader.setBars(self: DirectionalUnloader)
	Block.setBars(self)
	self:removeBar("items")
end

function DirectionalUnloader.icons(self: DirectionalUnloader): { any }
	return { self.region, self.topRegion, self.arrowRegion }
end

-- Whether x is a DirectionalUnloader: its class, or a superclass of its class, is DirectionalUnloader.
function DirectionalUnloader.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DirectionalUnloader then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DirectionalUnloader
