--!strict
-- Rodustry: original file (GPL-3.0).
-- Attributes (src/core/world/blocks/Attributes.luau) against Attributes.java: get, set, clear, the two adds with
-- Java's float rounding, toString, JSON, and growth when attributes are added
-- later.

local assert = require("../../../assert")
local Attribute = require("../../../../src/core/world/meta/Attribute")
local Attributes = require("../../../../src/core/world/blocks/Attributes")
local Json = require("../../../../src/core/arc/util/serialization/Json")
local JsonReader = require("../../../../src/core/arc/util/serialization/JsonReader")

return {
	["get and set read an attribute's slot, defaulting to 0"] = function()
		local attrs = Attributes.new()
		assert.equal(attrs:get(Attribute.heat), 0)
		attrs:set(Attribute.water, 5)
		assert.equal(attrs:get(Attribute.water), 5)
		assert.equal(attrs:get(Attribute.heat), 0)
	end,

	["clear zeroes every slot"] = function()
		local attrs = Attributes.new()
		attrs:set(Attribute.oil, 2)
		attrs:set(Attribute.sand, 3)
		attrs:clear()
		assert.equal(attrs:get(Attribute.oil), 0)
		assert.equal(attrs:get(Attribute.sand), 0)
	end,

	["add sums the slots, with an optional scale, as Java's floats do"] = function()
		local attrs = Attributes.new()
		local other = Attributes.new()
		attrs:set(Attribute.heat, 1.5)
		other:set(Attribute.heat, 2.25)
		other:set(Attribute.spores, 4)
		attrs:add(other)
		assert.equal(attrs:get(Attribute.heat), 3.75)
		assert.equal(attrs:get(Attribute.spores), 4)
		attrs:add(other, 2)
		assert.equal(attrs:get(Attribute.heat), 8.25)
		assert.equal(attrs:get(Attribute.spores), 12)
	end,

	["toString names only the nonzero slots"] = function()
		local attrs = Attributes.new()
		assert.equal(attrs:toString(), "Attributes{}")
		attrs:set(Attribute.water, 1)
		attrs:set(Attribute.sand, 0.5)
		assert.equal(attrs:toString(), "Attributes{water: 1.0, sand: 0.5}")
	end,

	["a shorter array grows on next use, keeping its values"] = function()
		local attrs = Attributes.new()
		attrs:set(Attribute.heat, 7)
		local saved = Attribute.all
		local added = Attribute.add("specattr")
		assert.equal(attrs:get(added), 0)
		attrs:set(added, 9)
		assert.equal(attrs:get(Attribute.heat), 7)
		Attribute.all = saved
		Attribute.map:remove("specattr")
	end,

	["JSON holds the ones that aren't 0, and reading sets every one"] = function()
		-- JsonIO.spec.luau holds the text to Java's.
		local attrs = Attributes.new()
		attrs:set(Attribute.water, 0.5)
		attrs:set(Attribute.heat, 2)
		local text = Json.new():toJson(attrs)
		assert.equal(text, "{heat:2,water:0.5}")
		local back = Json.new():fromJson(Attributes, text)
		assert.equal(back:get(Attribute.heat), 2)
		assert.equal(back:get(Attribute.water), 0.5)
		assert.equal(back:get(Attribute.oil), 0)
		back:read(nil, JsonReader.new():parse("{oil:3}"))
		assert.equal(back:get(Attribute.heat), 0)
		assert.equal(back:get(Attribute.oil), 3)
	end,
}
