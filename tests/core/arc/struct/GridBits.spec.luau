--!strict
-- Rodustry: original file (GPL-3.0).
-- Arc's GridBits (src/core/arc/struct/GridBits.luau), against Java's code: a grid of bits over a Bits, at x + y * width.

local assert = require("../../../assert")
local GridBits = require("../../../../src/core/arc/struct/GridBits")

return {
	["set, get and clear a bit by its x and y"] = function()
		local g = GridBits.new(3, 2)
		assert.equal(g:width(), 3)
		assert.equal(g:height(), 2)
		assert.truthy(not g:get(1, 1))
		g:set(1, 1)
		assert.truthy(g:get(1, 1))
		assert.truthy(g.bits:get(4), "x + y * width")
		assert.truthy(not g:get(1, 0) and not g:get(0, 1))
		g:set(2, 0, true)
		assert.truthy(g:get(2, 0))
		g:set(1, 1, false)
		assert.truthy(not g:get(1, 1))
		g:set(0, 0)
		g:clear()
		assert.truthy(not g:get(0, 0) and not g:get(2, 0))
	end,

	["get is false outside the grid; set doesn't check, as Java's doesn't"] = function()
		local g = GridBits.new(3, 2)
		g:set(-1, 1)
		assert.truthy(g:get(2, 0), "(-1, 1) is bit 2, which is (2, 0)")
		g:set(3, 0)
		assert.truthy(g:get(0, 1), "(3, 0) is bit 3, which is (0, 1)")
		g:set(0, 5)
		assert.truthy(g.bits:get(15), "past the grid: Bits grows")
		assert.truthy(not g:get(0, 5), "but get answers false there")
		assert.truthy(not g:get(-1, 0) and not g:get(0, -1) and not g:get(3, 0) and not g:get(0, 2))
	end,

	["setGridBits copies another grid's bits"] = function()
		local a, b = GridBits.new(4, 4), GridBits.new(4, 4)
		a:set(1, 2)
		a:set(3, 3)
		b:set(0, 0)
		b:setGridBits(a)
		assert.truthy(b:get(1, 2) and b:get(3, 3))
		assert.truthy(not b:get(0, 0), "Bits.set(Bits) copies the words, clearing what other hasn't set")
		assert.truthy(GridBits.instanceOf(b) and not GridBits.instanceOf({}))
	end,
}
