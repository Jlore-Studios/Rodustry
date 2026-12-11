--!strict
-- Rodustry: original file (GPL-3.0).
-- ItemUnitStance (src/core/ai/ItemUnitStance.luau): the stance of mining an item, found by its item, made by name from
-- the dump, and forgotten when a new game's content is built.

local assert = require("../../assert")
local ContentType = require("../../../src/core/ctype/ContentType")
local Item = require("../../../src/core/type/Item")
local ItemUnitStance = require("../../../src/core/ai/ItemUnitStance")
local Items = require("../../../src/core/content/Items")
local UnitStance = require("../../../src/core/ai/UnitStance")
local Vars = require("../../../src/core/Vars")

local function build()
	Vars.init()
	Vars.content:createBaseContent()
end

return {
	["a stance for an item is named for it, toggles, and excludes mining by hand"] = function()
		build()
		local ore = Item.new("ore")
		local stance = ItemUnitStance.new(ore)
		assert.equal(stance.name, "item-ore")
		assert.equal(stance.icon, "item-ore")
		assert.equal(stance.keybind, nil)
		assert.equal(stance.toggle, true)
		assert.equal(stance.item, ore)
		assert.equal(stance.incompatibleStances.size, 1)
		assert.equal(stance.incompatibleStances:get(0), UnitStance.mineAuto)
		assert.equal(stance:getContentType(), ContentType.unitStance)
		assert.equal(stance:toString(), "UnitStance:item-ore")
		assert.truthy(ItemUnitStance.instanceOf(stance))
		assert.truthy(UnitStance.instanceOf(stance))
		assert.equal(ItemUnitStance.instanceOf(UnitStance.mineAuto), false)
	end,

	["it takes mining by hand's own incompatible stances too"] = function()
		build()
		local other = UnitStance.new("other", "none", nil)
		UnitStance.mineAuto.incompatibleStances:add(other)
		local stance = ItemUnitStance.new(Item.new("ore"))
		assert.equal(stance.incompatibleStances.size, 2)
		assert.equal(stance.incompatibleStances:get(1), other)
	end,

	["each item's stance is found by its item, and all lists them in order"] = function()
		build()
		local items = Vars.content:items()
		local all = ItemUnitStance.all()
		assert.equal(all.size, items.size)
		for i = 0, items.size - 1 do
			local item = items:get(i)
			assert.equal(ItemUnitStance.getByItem(item), all:get(i))
			assert.equal(all:get(i).name, "item-" .. item.name)
		end
		assert.equal(ItemUnitStance.getByItem(nil), nil)
		assert.equal(ItemUnitStance.getByItem(Item.new("loose")), nil)
	end,

	["a new game's content forgets the last game's stances"] = function()
		build()
		local copper = ItemUnitStance.getByItem(Items.copper)
		build()
		assert.equal(ItemUnitStance.all().size, Vars.content:items().size)
		assert.truthy(ItemUnitStance.getByItem(Items.copper) ~= copper)
		assert.equal(ItemUnitStance.getByItem(Items.copper).item, Items.copper)
	end,

	["ByName makes the stance of the item its name names, which must exist"] = function()
		build()
		local ore = Item.new("deep-ore")
		local stance = ItemUnitStance.ByName.new("item-deep-ore")
		assert.equal(stance.item, ore)
		assert.equal(ItemUnitStance.getByItem(ore), stance)
		assert.errors(function()
			ItemUnitStance.ByName.new("item-nothing")
		end, "no item for the stance 'item-nothing'")
		assert.errors(function()
			ItemUnitStance.ByName.new("copper")
		end, "no item for the stance 'copper'")
	end,

	["its text and icon aren't ported"] = function()
		build()
		local stance = ItemUnitStance.getByItem(Items.copper)
		assert.errors(function()
			stance:localized()
		end, "not yet ported (the bundle)")
		assert.errors(function()
			stance:getIcon()
		end, "not yet ported (icons)")
	end,
}
