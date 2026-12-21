--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DuctRouter.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: the data, the item config and minimapColor; no building or drawing.

-- The ducts' sorter and router in one: unconfigured it sends what it takes to the
-- sides in turn; configured with an item, that item goes straight.
--
-- The translation: Item.class, the config key, is the Item module (Block's header),
-- and the handlers are upstream's assignments to the building's sortItem, live on
-- anything holding that field, as LightBlock's are.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - The building: DuctRouterBuild, upstream's inner class, comes with the
--     buildings, and with it the routing and its configuration table
--     (ItemSelection). minimapColor reads only the build's sortItem, so it is live.
--   - Rendering: drawPlanRegion. The regions stay nil, and icons hands them back
--     unset, as DirectionBridge's does.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Env = require("../../meta/Env")
local Item = require("../../../type/Item")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local TargetPriority = require("../../../entities/TargetPriority")

local f32 = Num.f32

local DuctRouter = setmetatable({}, Block)
DuctRouter.__index = DuctRouter

export type DuctRouter = any

local function notPorted(what: string): never
	error(`DuctRouter: not yet ported ({what})`, 3)
end

function DuctRouter.construct(self: DuctRouter, name: string)
	Block.construct(self, name)
	self.speed = f32(5)

	self.topRegion = nil

	self.group = BlockGroup.transportation
	self.update = true
	self.solid = false
	self.hasItems = true
	self.unloadable = false
	self.itemCapacity = 1
	self.noUpdateDisabled = true
	self.configurable = true
	self.saveConfig = true
	self.rotate = true
	self.clearOnDoubleTap = true
	self.underBullets = true
	self.priority = TargetPriority.transport
	self.envEnabled = Num.int32(bit32.bor(Env.space, Env.terrestrial, Env.underwater))
	self.drawCached = true
	self.drawDynamic = false

	self:config(Item, function(tile: any, item: any)
		tile.sortItem = item
	end)
	self:configClear(function(tile: any)
		tile.sortItem = nil
	end)
end

function DuctRouter.new(name: string): DuctRouter
	local self = setmetatable({}, DuctRouter)
	DuctRouter.construct(self, name)
	return self
end

function DuctRouter.setStats(self: DuctRouter)
	Block.setStats(self)

	self.stats:add(Stat.itemsMoved, f32(f32(60 / self.speed) * self.itemCapacity), StatUnit.itemsSecond)
end

function DuctRouter.icons(self: DuctRouter): { any }
	return { self.region, self.topRegion }
end

function DuctRouter.drawPlanRegion(_self: DuctRouter, _plan: any, _list: any)
	notPorted("rendering")
end

function DuctRouter.minimapColor(_self: DuctRouter, tile: any): number
	local build = tile.build
	return if build == nil or build.sortItem == nil then 0 else build.sortItem.color:rgba()
end

function DuctRouter.rotatedOutput(_self: DuctRouter, _x: number, _y: number, _destination: any?): boolean
	return false
end

-- Whether x is a DuctRouter: its class, or a superclass of its class, is DuctRouter.
function DuctRouter.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == DuctRouter then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return DuctRouter
