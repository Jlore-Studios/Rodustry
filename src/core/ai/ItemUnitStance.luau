--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/ai/ItemUnitStance.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-11. Changes: made by name from the dump.

-- The stance of mining one item: one for each item, made by UnitStance.loadAll (and loadAfterMods for mods' items).
--
-- ContentData makes the base game's from the content dump, which names each ("item-copper") but has no constructor
-- for it to call with its item: it calls ByName.new(name), which makes the stance of the item of that name, which
-- Items.load made first. clear() forgets every stance made, for UnitStance.loadAll: Java's statics would keep the last
-- load's stances too, which a game never sees (it loads once); here a process can build a game more than once (each
-- spec does), as Items.load's header says.
local Core: any = require("../arc/Core")
local ObjectMap = require("../arc/struct/ObjectMap")
local Seq = require("../arc/struct/Seq")
local TextureRegionDrawable = require("../arc/scene/style/TextureRegionDrawable")
local UnitStance = require("./UnitStance")
local Vars = require("../Vars")

local ItemUnitStance = setmetatable({}, UnitStance)
ItemUnitStance.__index = ItemUnitStance

export type ItemUnitStance = any

local itemToStance = ObjectMap.new()
local all = Seq.new()

function ItemUnitStance.construct(self: ItemUnitStance, item: any)
	UnitStance.construct(self, "item-" .. item.name, "item-" .. item.name, nil)
	self.item = item

	self.incompatibleStances:add(UnitStance.mineAuto):addAll(UnitStance.mineAuto.incompatibleStances)

	itemToStance:put(item, self)
	all:add(self)
end

function ItemUnitStance.new(item: any): ItemUnitStance
	local self = setmetatable({}, ItemUnitStance)
	ItemUnitStance.construct(self, item)
	return self
end

-- How ContentData makes one from the dump: ByName.new("item-copper") is the stance of copper.
ItemUnitStance.ByName = table.freeze({
	new = function(name: string): ItemUnitStance
		local itemName = string.match(name, "^item%-(.+)$")
		local item = if itemName ~= nil then Vars.content:item(itemName) else nil
		if item == nil then
			error(`ItemUnitStance: no item for the stance '{name}'`, 2)
		end
		return ItemUnitStance.new(item)
	end,
})

-- Forgets every stance made (the header says why).
function ItemUnitStance.clear()
	itemToStance:clear()
	all:clear()
end

function ItemUnitStance.getByItem(item: any?): ItemUnitStance?
	return if item == nil then nil else itemToStance:get(item)
end

function ItemUnitStance.all(): any
	return all
end

function ItemUnitStance.localized(self: ItemUnitStance): string
	return Core.bundle:format("stance.mine", { self.item.localizedName })
end

function ItemUnitStance.getIcon(self: ItemUnitStance): any
	return TextureRegionDrawable.new(self.item.uiIcon)
end

function ItemUnitStance.instanceOf(x: any): boolean
	local mt = getmetatable(x)
	while mt ~= nil do
		if mt == ItemUnitStance then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

return ItemUnitStance
