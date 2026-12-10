--!strict
-- Rodustry: original file (GPL-3.0).
-- QuadTree (src/core/arc/math/geom/QuadTree.luau). Arc has no test for it, so: scripts of random inserts, removes,
-- moves, fills, clears and queries (data/upstream/vectors/quadtree.json, from tools/extract/Vectors.java), replayed
-- against the port, the tree's shape compared with Java's after every step (tests/quadtrees.luau).

local assert = require("../../../../assert")
local quadtrees = require("../../../../quadtrees")
local QuadTree = require("../../../../../src/core/arc/math/geom/QuadTree")
local Rect = require("../../../../../src/core/arc/math/geom/Rect")
local Seq = require("../../../../../src/core/arc/struct/Seq")

local function box(x: number, y: number, w: number, h: number): any
	return {
		x = x,
		y = y,
		w = w,
		h = h,
		hitbox = function(self: any, out: Rect.Rect)
			out:set(self.x, self.y, self.w, self.h)
		end,
	}
end

return {
	["every step gives Java's tree and every query Java's finds, in order"] = function()
		local failures
		local missing = quadtrees.uncalled(QuadTree, function()
			failures = quadtrees.replay(false)
		end)
		assert.none(failures, "QuadTree steps that differ from Java's")
		assert.none(missing, "QuadTree functions the scripts never call")
	end,

	["getFittingChild picks Java's child for boxes on, beside and across the midlines"] = function()
		local failures = quadtrees.fittingChild(QuadTree.new)
		assert.none(failures, "getFittingChild calls that differ from Java's")
	end,

	["the constants"] = function()
		assert.equal(QuadTree.minNodeSize, 10)
		assert.equal(QuadTree.maxObjectsPerNode, 5)
	end,

	-- Mindustry's quadtrees (BlockIndexer's, BlockRenderer's) subclass QuadTree for its hitbox and newChild.
	["a subclass's hitbox and newChild are the ones the tree calls"] = function()
		local Points = setmetatable({}, { __index = QuadTree })
		Points.__index = Points
		function Points.new(bounds: Rect.Rect): any
			return setmetatable(QuadTree.new(bounds) :: any, Points)
		end
		function Points.newChild(_self: any, rect: Rect.Rect): any
			return Points.new(rect)
		end
		function Points.hitbox(self: any, t: any)
			self.tmp:set(t.px, t.py, 0, 0)
		end

		local tree = Points.new(Rect.new(0, 0, 100, 100))
		local items = {}
		for i = 1, 6 do
			items[i] = { px = i * 3, py = i * 3 }
			tree:insert(items[i])
		end
		assert.equal(tree.leaf, false)
		assert.truthy(getmetatable(tree.botLeft) == Points)
		local out = Seq.new()
		tree:intersect(0, 0, 10, 10, out)
		assert.equal(out.size, 3)
		-- remove checks totalObjects before it counts the removal, so the tree unsplits on the second.
		assert.truthy(tree:remove(items[1]))
		assert.equal(tree.leaf, false)
		assert.truthy(tree:remove(items[2]))
		assert.truthy(tree.leaf)
		assert.equal(tree.objects.size, 4)
	end,

	["intersect adds to the Seq it is given, after what it holds"] = function()
		local tree = QuadTree.new(Rect.new(0, 0, 100, 100))
		local a, b = box(1, 1, 2, 2), box(50, 50, 2, 2)
		tree:insert(a)
		tree:insert(b)
		local out = Seq.new()
		out:add(b)
		tree:intersect(Rect.new(0, 0, 10, 10), out)
		assert.equal(out.size, 2)
		assert.truthy(rawequal(out:get(0), b))
		assert.truthy(rawequal(out:get(1), a))
	end,
}
