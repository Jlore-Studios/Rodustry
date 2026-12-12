--!strict
-- Rodustry: original file (GPL-3.0).
-- Attributes (src/core/world/blocks/Attributes.luau) against Attributes.java: get, set, clear, the two adds with
-- Java's float rounding, toString, and growth when attributes are added later.

local assert = require("../../../assert")
local Attribute = require("../../../../src/core/world/meta/Attribute")
local Attributes = require("../../../../src/core/world/blocks/Attributes")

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

	["write and read error not yet ported (Arc's Json)"] = function()
		local attrs = Attributes.new()
		assert.errors(function()
			attrs:write(nil)
		end, "not yet ported")
		assert.errors(function()
			attrs:read(nil, nil)
		end, "not yet ported")
	end,
}
