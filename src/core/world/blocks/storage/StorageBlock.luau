--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/storage/StorageBlock.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-20. Changes: none.

-- A block that only holds items, each up to its own capacity: beside a core it joins
-- the core's network (coreMerge), sharing the core's items and capacity.
local Block = require("../../Block")
local BlockFlag = require("../../meta/BlockFlag")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Edges = require("../../Edges")
local EnumSet = require("../../../arc/struct/EnumSet")
local Env = require("../../meta/Env")
local Fx = require("../../../content/Fx")
local Idle = require("../../../entities/Idle")
local LAccess = require("../../../logic/LAccess")
local Mathf = require("../../../arc/math/Mathf")
local Num = require("../../../java/Num")
local Vars = require("../../../Vars")

local StorageBlock = setmetatable({}, Block)
StorageBlock.__index = StorageBlock

export type StorageBlock = any

function StorageBlock.construct(self: StorageBlock, name: string)
	Block.construct(self, name)
	self.coreMerge = true

	self.hasItems = true
	self.solid = true
	self.update = false
	self.sync = true
	self.destructible = true
	self.separateItemCapacity = true
	self.group = BlockGroup.transportation
	self.flags = EnumSet.of(BlockFlag.storage)
	self.allowResupply = true
	self.envEnabled = Env.any
	self.drawCached = true
	self.drawDynamic = false
end

function StorageBlock.new(name: string): StorageBlock
	local self = setmetatable({}, StorageBlock)
	StorageBlock.construct(self, name)
	return self
end

function StorageBlock.outputsItems(_self: StorageBlock): boolean
	return false
end

function StorageBlock.incinerateEffect(build: any, source: any)
	if Mathf.chance(0.3) then
		local edge = Edges.getFacingEdge(source, build)
		local edge2 = Edges.getFacingEdge(build, source)
		if edge ~= nil and edge2 ~= nil and build.wasVisible then
			Fx.coreBurn:at((edge:worldx() + edge2:worldx()) / 2, (edge:worldy() + edge2:worldy()) / 2)
		end
	end
end

-- Java's StorageBlock.StorageBuild.
local StorageBuild = setmetatable({}, Building)
StorageBuild.__index = StorageBuild
StorageBlock.StorageBuild = StorageBuild
StorageBlock.buildClass = StorageBuild

function StorageBuild.construct(self: any, block: any)
	Building.construct(self, block)
	self.linkedCore = nil
end

function StorageBuild.acceptItem(self: any, source: any, item: any): boolean
	if self.linkedCore ~= nil then
		return self.linkedCore:acceptItem(source, item)
	end
	return self.items:get(item) < self:getMaximumAccepted(item)
end

function StorageBuild.canUnload(self: any): boolean
	if self.linkedCore == nil then
		return Building.canUnload(self)
	end
	return self.linkedCore:canUnload()
end

function StorageBuild.handleItem(self: any, source: any, item: any)
	local linkedCore = self.linkedCore
	if linkedCore ~= nil then
		if linkedCore.items:get(item) >= linkedCore.storageCapacity then
			StorageBlock.incinerateEffect(self, source)
		end
		linkedCore.noEffect = true
		linkedCore:handleItem(source, item)
	else
		Building.handleItem(self, source, item)
	end
end

function StorageBuild.itemTaken(self: any, item: any)
	if self.linkedCore ~= nil then
		self.linkedCore:itemTaken(item)
	end
end

function StorageBuild.removeStack(self: any, item: any, amount: number): number
	local result = Building.removeStack(self, item, amount)

	local state: any = Vars.state
	if self.linkedCore ~= nil and self.team == state.rules.defaultTeam and state:isCampaign() then
		state.rules.sector.info:handleCoreItem(item, -result)
	end

	return result
end

function StorageBuild.getMaximumAccepted(self: any, item: any): number
	return if self.linkedCore ~= nil then self.linkedCore:getMaximumAccepted(item) else self.block.itemCapacity
end
-- One linked to a core takes what the core does, whose rules can change.
Idle.accepting(StorageBuild, function(self: any, source: any, who: any, depth: number): boolean
	return self.linkedCore == nil and Idle.byItems(self, source, who, depth)
end)

function StorageBuild.explosionItemCap(self: any): number
	--when linked to a core, containers/vaults are made significantly less explosive.
	local itemCapacity = self.block.itemCapacity
	return if self.linkedCore ~= nil then math.min(Num.idiv(itemCapacity, 60), 6) else itemCapacity
end

function StorageBuild.drawSelect(self: any)
	if self.linkedCore ~= nil then
		self.linkedCore:drawSelect()
	end
end

function StorageBuild.sense(self: any, sensor: any): number
	if sensor == LAccess.itemCapacity and self.linkedCore ~= nil then
		return self.linkedCore:sense(sensor)
	end
	return Building.sense(self, sensor)
end

function StorageBuild.overwrote(self: any, previous: any)
	--only add prev items when core is not linked
	if self.linkedCore == nil then
		local items = self.items
		for _, other in previous do
			if
				other.items ~= nil
				and other.items ~= items
				and not (Building.instanceOf(other, StorageBuild) and other.linkedCore ~= nil)
			then
				items:add(other.items)
			end
		end

		local itemCapacity = self.block.itemCapacity
		items:each(function(i: any, a: number)
			items:set(i, math.min(a, itemCapacity))
		end)
	end
end

function StorageBuild.canPickup(self: any): boolean
	return self.linkedCore == nil
end

function StorageBuild.allowDeposit(self: any): boolean
	return self.linkedCore ~= nil or Building.allowDeposit(self)
end

-- Whether x is a StorageBlock: its class, or a superclass of its class, is StorageBlock.
function StorageBlock.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == StorageBlock then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return StorageBlock
