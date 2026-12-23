--!strict
-- Rodustry: original file (GPL-3.0).
-- CacheLayer (src/core/graphics/CacheLayer.luau) against CacheLayer.java: init()'s default layers and ids, add and
-- addLast, each ShaderLayer's shader, and the rendering stubs that error not yet ported.

local assert = require("../../assert")
local CacheLayer = require("../../../src/core/graphics/CacheLayer")
local Shaders = require("../../../src/core/graphics/Shaders")

return {
	["init makes the nine default layers, in Java's order"] = function()
		CacheLayer.init()
		local names = {
			"water",
			"mud",
			"tar",
			"slag",
			"arkycite",
			"cryofluid",
			"space",
			"normal",
			"walls",
		}
		assert.equal(#CacheLayer.all, 9)
		for i, name in names do
			local layer = CacheLayer[name]
			assert.equal(layer.id, i - 1, name)
			assert.equal(CacheLayer.all[i], layer, name)
		end
		for _, name in { "water", "mud", "tar", "slag", "arkycite", "cryofluid" } do
			assert.equal(CacheLayer[name].liquid, true, name)
		end
		for _, name in { "water", "mud", "tar", "slag", "arkycite", "cryofluid", "space" } do
			assert.equal(CacheLayer[name].shader.name, name)
			assert.truthy(CacheLayer[name].shader == Shaders[name], name)
		end
		assert.equal(CacheLayer.space.liquid, false)
		assert.equal(CacheLayer.normal.liquid, false)
	end,

	["init starts over, and the base layer's begin and end stay empty"] = function()
		CacheLayer.init()
		CacheLayer.init()
		assert.equal(#CacheLayer.all, 9)
		assert.equal(CacheLayer.normal.id, 7)
		CacheLayer.normal:begin()
		CacheLayer.normal:end_()
	end,

	["addLast appends with new ids, and add inserts at an index"] = function()
		CacheLayer.init()
		local extra = CacheLayer.new()
		CacheLayer.addLast({ extra })
		assert.equal(#CacheLayer.all, 10)
		assert.equal(extra.id, 9)
		local inserted = CacheLayer.new()
		CacheLayer.add(2, inserted)
		assert.equal(#CacheLayer.all, 11)
		assert.equal(inserted.id, 2)
		assert.equal(CacheLayer.all[3], inserted)
		assert.equal(CacheLayer.normal.id, 8)
		assert.equal(extra.id, 10)
	end,

	["add's array form registers before the normal layer, one at a time"] = function()
		CacheLayer.init()
		local first, second = CacheLayer.new(), CacheLayer.new()
		CacheLayer.add({ first, second })
		assert.equal(second.id, 7)
		assert.equal(first.id, 8)
		assert.equal(CacheLayer.normal.id, 9)
	end,

	["a ShaderLayer's begin and end error not yet ported"] = function()
		CacheLayer.init()
		assert.errors(function()
			CacheLayer.water:begin()
		end, "not yet ported")
		assert.errors(function()
			CacheLayer.water:end_()
		end, "not yet ported")
	end,
}
