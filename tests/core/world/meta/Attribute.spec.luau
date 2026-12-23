--!strict
-- Rodustry: original file (GPL-3.0).
-- Attribute (src/core/world/meta/Attribute.luau) against Attribute.java: the seven attributes' ids and names, the
-- lookups, and env() with no state and through GameState.envAttrs.

local assert = require("../../../assert")
local Attribute = require("../../../../src/core/world/meta/Attribute")
local GameState = require("../../../../src/core/core/GameState")
local Vars = require("../../../../src/core/Vars")

return {
	["heat through steam have ids 0 to 6, in Java's order"] = function()
		local names = { "heat", "spores", "water", "oil", "light", "sand", "steam" }
		assert.equal(#Attribute.all, 7)
		for i, name in names do
			local attr = Attribute[name]
			assert.equal(attr.id, i - 1, name)
			assert.equal(attr.name, name)
			assert.equal(Attribute.all[i], attr, name)
		end
	end,

	["get, getOrNull and exists read the map"] = function()
		assert.equal(Attribute.get("water"), Attribute.water)
		assert.equal(Attribute.getOrNull("oil"), Attribute.oil)
		assert.equal(Attribute.getOrNull("missing"), nil)
		assert.equal(Attribute.exists("heat"), true)
		assert.equal(Attribute.exists("missing"), false)
		assert.errors(function()
			Attribute.get("missing")
		end, "Unknown Attribute type: missing")
	end,

	["toString is the name"] = function()
		assert.equal(Attribute.sand:toString(), "sand")
	end,

	["env is 0 with no state, and the state's envAttrs value with one"] = function()
		local old = Vars.state
		Vars.state = nil
		local ok, value = pcall(Attribute.env, Attribute.heat)
		Vars.state = old
		assert.truthy(ok)
		assert.equal(value, 0)
		local fresh = GameState.new()
		fresh.envAttrs:set(Attribute.heat, 0.5)
		Vars.state = fresh
		local heat, light = Attribute.heat:env(), Attribute.light:env()
		Vars.state = old
		assert.equal(heat, 0.5)
		assert.equal(light, 0)
	end,

	["add registers the next id, and the test restores the registry"] = function()
		local saved = Attribute.all
		local added = Attribute.add("specattr")
		assert.equal(added.id, 7)
		assert.equal(Attribute.all[8], added)
		assert.equal(Attribute.get("specattr"), added)
		Attribute.all = saved
		Attribute.map:remove("specattr")
		assert.equal(#Attribute.all, 7)
		assert.equal(Attribute.exists("specattr"), false)
	end,
}
