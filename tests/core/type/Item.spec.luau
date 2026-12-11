--!strict
-- Rodustry: original file (GPL-3.0).
-- Item (src/core/type/Item.luau): its constructors, defaults and what it says of itself. Its base content's values
-- after init are the content check's (tests/ContentParity.spec.luau).

local assert = require("../../assert")
local Color = require("../../../src/core/arc/graphics/Color")
local ContentType = require("../../../src/core/ctype/ContentType")
local Item = require("../../../src/core/type/Item")
local Vars = require("../../../src/core/Vars")

return {
	["Item(name) is a new black, and Item(name, color) keeps the color it's given"] = function()
		Vars.init()
		local plain = Item.new("plain")
		assert.equal(plain.color:toString(), "000000ff")
		assert.truthy(plain.color ~= Color.black, "a new color")
		local color = Color.valueOf("d99d73")
		assert.equal(Item.new("colored", color).color, color)
	end,

	["an item starts with upstream's defaults"] = function()
		Vars.init()
		local item = Item.new("item")
		assert.equal(item.cost, 1)
		assert.equal(item.frameTime, 5)
		assert.equal(item.hardness, 0)
		assert.equal(item.buildable, true)
		assert.equal(item.hidden, false)
		assert.equal(item.lowPriority, false)
		assert.equal(item.localizedName, "item")
		assert.equal(item.id, 0)
		assert.equal(Vars.content:item("item"), item)
	end,

	["it is an item, named by its localized name, hidden when it says so"] = function()
		Vars.init()
		local item = Item.new("thing")
		assert.equal(item:getContentType(), ContentType.item)
		assert.equal(item:toString(), "thing")
		item.localizedName = "Thing"
		assert.equal(item:toString(), "Thing")
		assert.equal(item:isHidden(), false)
		item.hidden = true
		assert.equal(item:isHidden(), true)
		assert.truthy(Item.instanceOf(item))
		assert.truthy(not Item.instanceOf({}))
		assert.truthy(not Item.instanceOf("thing"))
	end,

	["what isn't ported errors"] = function()
		Vars.init()
		local item = Item.new("thing")
		assert.errors(function()
			item:isOnPlanet(nil)
		end, "not yet ported (Planets)")
		assert.errors(function()
			item:setStats()
		end, "not yet ported (Stats)")
		assert.errors(function()
			item:loadIcon()
		end, "not yet ported")
		assert.errors(function()
			item:createIcons(nil)
		end, "not yet ported")
		assert.errors(function()
			item:sense(nil)
		end, "not yet ported (logic)")
		assert.errors(function()
			item:senseObject(nil)
		end, "not yet ported (logic)")
	end,
}
