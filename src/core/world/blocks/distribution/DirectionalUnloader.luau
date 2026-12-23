--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/distribution/DirectionalUnloader.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: partial: all but the configuration table.

-- The ducts' unloader: every speed ticks it pulls one item (the configured one, or
-- any in turn) from the container behind it to whatever ahead takes it, and holds
-- nothing itself.
--
-- The translation: Item.class, the config key, is the Item module (Block's
-- header), and the handlers are upstream's: set the building's unloadItem, then
-- its recache, which the buildings bring.
--
-- Partial (port/status.json), each missing path erroring "not yet ported":
--   - UI: buildConfiguration (ItemSelection).
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local CoreBlock = require("../storage/CoreBlock")
local Draw = require("../../../arc/graphics/g2d/Draw")
local Env = require("../../meta/Env")
local Item = require("../../../type/Item")
local Num = require("../../../java/Num")
local Stat = require("../../meta/Stat")
local StatUnit = require("../../meta/StatUnit")
local StorageBlock = require("../storage/StorageBlock")
local TargetPriority = require("../../../entities/TargetPriority")
local Vars = require("../../../Vars")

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

function DirectionalUnloader.drawPlanRegion(self: DirectionalUnloader, plan: any, list: any)
	Draw.rect(self.region, plan:drawx(), plan:drawy())
	Draw.rect(self.topRegion, plan:drawx(), plan:drawy(), plan.rotation * 90)
	self:drawPlanConfig(plan, list)
end

function DirectionalUnloader.drawPlanConfig(self: DirectionalUnloader, plan: any, _list: any)
	self:drawPlanConfigCenter(plan, plan.config, "duct-unloader-center")
end

function DirectionalUnloader.setBars(self: DirectionalUnloader)
	Block.setBars(self)
	self:removeBar("items")
end

function DirectionalUnloader.icons(self: DirectionalUnloader): { any }
	return { self.region, self.topRegion, self.arrowRegion }
end

-- Java's DirectionalUnloader.DirectionalUnloaderBuild.
local DirectionalUnloaderBuild = setmetatable({}, Building)
DirectionalUnloaderBuild.__index = DirectionalUnloaderBuild
DirectionalUnloader.DirectionalUnloaderBuild = DirectionalUnloaderBuild
DirectionalUnloader.buildClass = DirectionalUnloaderBuild

function DirectionalUnloaderBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.unloadTimer = 0
	self.unloadItem = nil
	self.offset = 0
end

function DirectionalUnloaderBuild.updateTile(self: any)
	local block = self.block
	local speed = block.speed
	self.unloadTimer = f32(self.unloadTimer + self:edelta())
	if self.unloadTimer >= speed then
		local front, back = self:front(), self:back()

		if
			front ~= nil
			and back ~= nil
			and back.items ~= nil
			and front.team == self.team
			and back.team == self.team
			and back:canUnload()
			and (
				block.allowCoreUnload
				or not (
					Building.instanceOf(back, CoreBlock.CoreBuild)
					or (Building.instanceOf(back, StorageBlock.StorageBuild) and back.linkedCore ~= nil)
				)
			)
		then
			local unloadItem = self.unloadItem
			if unloadItem == nil then
				local itemseq = Vars.content:items()
				local itemc = itemseq.size
				for i = 0, itemc - 1 do
					local item = itemseq:get((i + self.offset) % itemc)
					if back.items:has(item) and front:acceptItem(self, item) then
						front:handleItem(self, item)
						back.items:remove(item, 1)
						back:itemTaken(item)
						self.offset = item.id + 1
						break
					end
				end
			elseif back.items:has(unloadItem) and front:acceptItem(self, unloadItem) then
				front:handleItem(self, unloadItem)
				back.items:remove(unloadItem, 1)
				back:itemTaken(unloadItem)
			end
		end

		self.unloadTimer = math.fmod(self.unloadTimer, speed)
	end
end

function DirectionalUnloaderBuild.draw(self: any)
	local block, x, y = self.block, self.x, self.y
	Draw.rect(block.region, x, y)

	Draw.rect(block.topRegion, x, y, self:rotdeg())

	if self.unloadItem ~= nil then
		Draw.color(self.unloadItem.color)
		Draw.rect(block.centerRegion, x, y)
		Draw.color()
	else
		Draw.rect(block.arrowRegion, x, y, self:rotdeg())
	end
end

function DirectionalUnloaderBuild.drawSelect(self: any)
	Building.drawSelect(self)
	self:drawItemSelection(self.unloadItem)
end

function DirectionalUnloaderBuild.buildConfiguration(_self: any, _table: any)
	notPorted("UI")
end

function DirectionalUnloaderBuild.config(self: any): any
	return self.unloadItem
end

function DirectionalUnloaderBuild.write(self: any, write: any)
	Building.write(self, write)
	write:s(if self.unloadItem == nil then -1 else self.unloadItem.id)
	write:s(self.offset)
end

function DirectionalUnloaderBuild.read(self: any, read: any, revision: number)
	Building.read(self, read, revision)
	local id = read:s()
	self.unloadItem = if id == -1 then nil else Vars.content:item(id)
	self.offset = read:s()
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
