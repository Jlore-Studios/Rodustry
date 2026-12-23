--!strict
-- Rodustry: original file (GPL-3.0).
-- ItemUnitStance (src/core/ai/ItemUnitStance.luau): the stance of mining an item, found by its item, made by name from
-- the dump, and forgotten when a new game's content is built.

local assert = require("../../assert")
local fs = require("@lune/fs")
local json = require("../../../tools/json")
local ContentType = require("../../../src/core/ctype/ContentType")
local Core: any = require("../../../src/core/arc/Core")
local I18NBundle = require("../../../src/core/arc/util/I18NBundle")
local Item = require("../../../src/core/type/Item")
local ItemUnitStance = require("../../../src/core/ai/ItemUnitStance")
local Items = require("../../../src/core/content/Items")
local TextureRegion = require("../../../src/core/arc/graphics/g2d/TextureRegion")
local TextureRegionDrawable = require("../../../src/core/arc/scene/style/TextureRegionDrawable")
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

	["its text is the bundle's, about its item, as Java's"] = function()
		build()
		local java: any = json.decode(fs.readFile("data/upstream/vectors/pathbases.json")).stances
		local bundle = Core.bundle
		Core.bundle = I18NBundle.createEmptyBundle()
		Core.bundle:getProperties():put("stance.mine", java[1])
		local ok, err = pcall(function()
			assert.equal((#java - 1) / 3, ItemUnitStance.all().size)
			for i = 2, #java, 3 do
				local item = Vars.content:item(java[i])
				local name = item.localizedName
				item.localizedName = java[i + 1]
				local text = ItemUnitStance.getByItem(item):localized()
				item.localizedName = name
				assert.equal(text, java[i + 2])
			end
		end)
		Core.bundle = bundle
		if not ok then
			error(err, 0)
		end
	end,

	["its icon is its item's"] = function()
		build()
		Items.copper.uiIcon = TextureRegion.new()
		local icon = ItemUnitStance.getByItem(Items.copper):getIcon()
		assert.equal(getmetatable(icon), TextureRegionDrawable :: any)
		assert.equal(icon:getRegion(), Items.copper.uiIcon)
	end,
}
