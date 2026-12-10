--!strict
-- Rodustry: original file (GPL-3.0).
-- IntQuadTree (src/core/arc/math/geom/IntQuadTree.luau). Arc has no test for it, so: scripts of random inserts,
-- removes, moves, clears and queries (data/upstream/vectors/quadtree.json, from tools/extract/Vectors.java), replayed
-- against the port, the tree's shape compared with Java's after every step (tests/quadtrees.luau).

local assert = require("../../../../assert")
local quadtrees = require("../../../../quadtrees")
local IntQuadTree = require("../../../../../src/core/arc/math/geom/IntQuadTree")
local IntSeq = require("../../../../../src/core/arc/struct/IntSeq")
local Rect = require("../../../../../src/core/arc/math/geom/Rect")

return {
	["every step gives Java's tree and every query Java's finds, in order"] = function()
		local failures
		local missing = quadtrees.uncalled(IntQuadTree, function()
			failures = quadtrees.replay(true)
		end)
		assert.none(failures, "IntQuadTree steps that differ from Java's")
		assert.none(missing, "IntQuadTree functions the scripts never call")
	end,

	["getFittingChild picks Java's child for boxes on, beside and across the midlines"] = function()
		local failures = quadtrees.fittingChild(function(bounds: Rect.Rect): any
			return IntQuadTree.new(bounds, function() end)
		end)
		assert.none(failures, "getFittingChild calls that differ from Java's")
	end,

	["the constant"] = function()
		assert.equal(IntQuadTree.maxObjectsPerNode, 5)
	end,

	-- Mindustry's UnitGroup passes its provider as a lambda; a child shares its parent's.
	["the provider is a function, and children share it"] = function()
		local asked = {}
		local tree = IntQuadTree.new(Rect.new(0, 0, 100, 100), function(id: number, out: Rect.Rect)
			asked[id] = true
			out:set(id * 10, id * 10, 1, 1)
		end)
		for id = 0, 5 do
			tree:insert(id)
		end
		assert.equal(tree.leaf, false)
		assert.truthy(rawequal((tree.botLeft :: any).prov, tree.prov))
		local out = IntSeq.new()
		tree:intersect(0, 0, 25, 25, out)
		assert.equal(out.size, 3)
		assert.truthy(asked[5])
	end,
}
