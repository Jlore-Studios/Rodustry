--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/world/blocks/sandbox/ItemVoid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-21. Changes: none.

-- The sandbox item sink: it accepts every item its neighbours hand it and
-- destroys them, counting them only as flow. It holds no items of its own:
-- upstream's building keeps a fake item module for the flow counts, since
-- real items can't be added to older blocks without breaking saves.
local Block = require("../../Block")
local BlockGroup = require("../../meta/BlockGroup")
local Building: any = require("../../../entities/Building")
local Env = require("../../meta/Env")
local ItemModule = require("../../modules/ItemModule")

local ItemVoid = setmetatable({}, Block)
ItemVoid.__index = ItemVoid

export type ItemVoid = any

function ItemVoid.construct(self: ItemVoid, name: string)
	Block.construct(self, name)
	self.group = BlockGroup.transportation
	self.update = true
	self.solid = true
	self.acceptsItems = true
	self.envEnabled = Env.any
end

function ItemVoid.new(name: string): ItemVoid
	local self = setmetatable({}, ItemVoid)
	ItemVoid.construct(self, name)
	return self
end

-- Java's ItemVoid.ItemVoidBuild. Its field flowItems shares its name with the method, so it is flowItemsField.
local ItemVoidBuild = setmetatable({}, Building)
ItemVoidBuild.__index = ItemVoidBuild
ItemVoid.ItemVoidBuild = ItemVoidBuild
ItemVoid.buildClass = ItemVoidBuild

function ItemVoidBuild.construct(self: any, block: any)
	Building.construct(self, block)
	--I need a fake item module, because items can't be added to older blocks (breaks saves)
	self.flowItemsField = ItemModule.new()
end

function ItemVoidBuild.flowItems(self: any): any
	return self.flowItemsField
end

function ItemVoidBuild.handleItem(self: any, _source: any, item: any)
	self.flowItemsField:handleFlow(item, 1)
end

function ItemVoidBuild.acceptItem(self: any, _source: any, _item: any): boolean
	return self.enabled
end

-- Whether x is an ItemVoid: its class, or a superclass of its class, is ItemVoid.
function ItemVoid.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ItemVoid then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ItemVoid
