--!strict
-- Rodustry: original file (GPL-3.0).
-- QuadTree (src/core/arc/math/geom/QuadTree.luau). Arc has no test for it, so: scripts of random inserts, removes,
-- moves, fills, clears and queries (data/upstream/vectors/quadtree.json, from tools/extract/Vectors.java), replayed
-- against the port, the tree's shape compared with Java's after every step (tests/quadtrees.luau).

local assert = require("../../../../assert")
local quadtrees = require("../../../../quadtrees")
local f32 = require("../../../../../src/core/java/Num").f32
local HitboxComp = require("../../../../../src/core/entities/comp/HitboxComp")
local QuadTree = require("../../../../../src/core/arc/math/geom/QuadTree")
local Rand = require("../../../../../src/core/arc/math/Rand")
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

-- fill and intersect as Java's source has them, a call for each step. Rect.overlaps and getFittingChild are held to Java's
-- bits by specs of their own.
local function plainFill(tree: any, list: any)
	tree:clear()
	tree.totalObjects = list.size
	if tree.botLeft == nil or list.size <= 5 or tree.bounds.width <= 10 or tree.bounds.height <= 10 then
		tree.objects:addAll(list)
		return
	end
	tree.leaf = false
	local lists: { [any]: any } = {}
	local quarters = { tree.botLeft, tree.botRight, tree.topLeft, tree.topRight }
	for _, child in quarters do
		lists[child] = Seq.new(false)
	end
	for i = 0, list.size - 1 do
		tree:hitbox(list:get(i))
		local child = tree:getFittingChild(tree.tmp)
		if child == nil then
			tree.objects:add(list:get(i))
		else
			lists[child]:add(list:get(i))
		end
	end
	for _, child in quarters do
		plainFill(child, lists[child])
	end
end

local function plainIntersect(tree: any, x: number, y: number, w: number, h: number, out: (any) -> ())
	if not tree.leaf then
		for _, child in { tree.topLeft, tree.topRight, tree.botLeft, tree.botRight } do
			if child.bounds:overlaps(x, y, w, h) then
				plainIntersect(child, x, y, w, h, out)
			end
		end
	end
	for i = 0, tree.objects.size - 1 do
		tree:hitbox(tree.objects:get(i))
		if tree.tmp:overlaps(x, y, w, h) then
			out(tree.objects:get(i))
		end
	end
end

-- A tree's nodes, each with its objects, by their id.
local function shape(tree: any): string
	local ids = {}
	for i = 0, tree.objects.size - 1 do
		table.insert(ids, tree.objects:get(i).id)
	end
	local text = `{tree.totalObjects}:{table.concat(ids, ",")}`
	return if tree.leaf
		then text
		else `{text}({shape(tree.botLeft)} {shape(tree.botRight)} {shape(tree.topLeft)} {shape(tree.topRight)})`
end

local Shifted = setmetatable({}, { __index = QuadTree }) :: any
Shifted.__index = Shifted
function Shifted.new(bounds: Rect.Rect): any
	return setmetatable(QuadTree.new(bounds) :: any, Shifted)
end
function Shifted.newChild(_self: any, rect: Rect.Rect): any
	return Shifted.new(rect)
end
function Shifted.hitbox(self: any, t: any)
	self.tmp:set(t.x, t.y, f32(t.w / 2), f32(t.h / 2))
end

return {
	["fill and intersect are their steps, for boxes that end on an edge or a midline to the bit"] = function()
		local rand = Rand.new(8)
		local wrong, found, edges = {}, 0, 0
		for round = 1, 60 do
			local bounds = Rect.new(f32(rand:random(50) / 3), f32(rand:random(50) / 7), f32(1000 / 3), f32(2000 / 7))
			local new = if round % 3 == 0 then Shifted.new else QuadTree.new
			local tree, plain = new(bounds), new(bounds)
			local list = Seq.new()
			local lines: { { number } } = { {}, {} }
			for axis, at in { { bounds.x, bounds.width }, { bounds.y, bounds.height } } do
				local half = f32(at[2] / 2)
				local quarter = f32(half / 2)
				local mid = f32(at[1] + half)
				lines[axis] = { mid, f32(at[1] + quarter), f32(mid + quarter), f32(at[1] + at[2]) }
			end
			-- A box that begins or ends on a line, or anywhere.
			local function side(axis: number): (number, number)
				local size = f32(rand:random(1, 60) / 3)
				local line = lines[axis][rand:randomInt(3) + 1]
				local kind = rand:randomInt(3)
				if kind == 0 then
					return line, size
				elseif kind == 1 then
					return f32(line - size), size
				end
				return f32(rand:random(330)), size
			end
			for i = 1, 60 do
				local x, w = side(1)
				local y, h = side(2)
				local object = box(x, y, w, h)
				object.id = i
				list:add(object)
			end
			tree:fill(list)
			plain:fill(list)
			plainFill(plain, list)
			local corner = tree.topRight.bounds
			assert.equal({ corner.x, corner.y }, { lines[1][1], lines[2][1] })
			if shape(tree) ~= shape(plain) then
				table.insert(wrong, `round {round}: the tree`)
			end
			for i = 1, 80 do
				local x, w = side(1)
				local y, h = side(2)
				-- one that touches an object's side
				local near = list:get(rand:randomInt(59))
				if i % 4 == 0 then
					x = f32(near.x + near.w)
				elseif i % 4 == 1 then
					x = f32(near.x - w)
				elseif i % 4 == 2 then
					y = f32(near.y + near.h)
				end
				local want, got, byRect = {}, {}, Seq.new()
				plainIntersect(tree, x, y, w, h, function(object: any)
					table.insert(want, object.id)
				end)
				tree:intersect(x, y, w, h, function(object: any)
					table.insert(got, object.id)
				end)
				tree:intersect(Rect.new(x, y, w, h), byRect)
				local same = #want == #got and #want == byRect.size
				for k, id in want do
					same = same and got[k] == id and byRect:get(k - 1).id == id
				end
				if not same then
					table.insert(wrong, `round {round}, query {i}`)
				end
				found += #want
				edges += if near.x + near.w ~= f32(near.x + near.w) then 1 else 0
			end
		end
		assert.none(wrong, "what differs from its steps")
		assert.truthy(found > 1000 and edges > 1000)
	end,

	["a tree with a tileSize finds what each building's own hitbox gives, where the building is now"] = function()
		local rand = Rand.new(21)
		local bounds = Rect.new(0, 0, 800, 800)
		local tree, plain = QuadTree.new(bounds), QuadTree.new(bounds)
		tree.tileSize = 8
		local list = {}
		for i = 1, 300 do
			local build: any = { id = i, block = { size = rand:randomInt(4) + 1 } }
			-- on the grid, as buildings are, and a few between
			local off = if i % 5 == 0 then f32(rand:random(8) / 3) else 0
			build.x, build.y = f32(rand:randomInt(99) * 4 + off), f32(rand:randomInt(99) * 4 + off)
			function build.hitbox(self: any, out: Rect.Rect)
				out:setCentered(self.x, self.y, self.block.size * 8, self.block.size * 8)
			end
			list[i] = build
			tree:insert(build)
			plain:insert(build)
		end
		assert.equal(shape(tree), shape(plain))
		local wrong, found = {}, 0
		for i = 1, 400 do
			if i == 200 then
				-- the map editor moves buildings that are in the tree
				for k = 1, 300, 7 do
					list[k].x = f32(list[k].x + 4)
				end
			end
			local x, y = rand:randomInt(200) * 4, rand:randomInt(200) * 4
			local w, h = rand:randomInt(40) * 4, rand:randomInt(40) * 4
			if i % 2 == 0 then
				-- one that ends or begins on a building's edge
				local near, half = list[rand:randomInt(299) + 1], 0
				half = near.block.size * 4
				if i % 4 == 0 then
					x, y = f32(f32(near.x - half) + half * 2), f32(f32(near.y - half) + half * 2 - 1)
				else
					w, h = f32(f32(near.x - half) - x), f32(f32(near.y - half) - y)
				end
			end
			local got, want = Seq.new(), {}
			tree:intersect(x, y, w, h, got)
			plainIntersect(plain, x, y, w, h, function(build: any)
				table.insert(want, build.id)
			end)
			local ids = {}
			for k = 0, got.size - 1 do
				table.insert(ids, got:get(k).id)
			end
			if table.concat(ids, ",") ~= table.concat(want, ",") then
				table.insert(wrong, `query {i}`)
			end
			found += #want
		end
		assert.none(wrong, "queries that differ")
		assert.truthy(found > 1000)
	end,

	["units and bullets are where their hitbox says, though the tree works it out"] = function()
		local rand = Rand.new(34)
		local wrong, found = {}, 0
		for round = 1, 40 do
			local bounds = Rect.new(f32(rand:random(50) / 3), f32(rand:random(50) / 7), f32(1000 / 3), f32(2000 / 7))
			-- a subclass's hitbox goes before an object's own
			local new = if round % 3 == 0 then Shifted.new else QuadTree.new
			local tree, plain = new(bounds), new(bounds)
			local list, same = Seq.new(), Seq.new()
			local midX, midY = f32(bounds.x + f32(bounds.width / 2)), f32(bounds.y + f32(bounds.height / 2))
			for i = 1, 80 do
				local size = f32(rand:random(1, 60) / 3)
				local x, y = f32(rand:random(340)), f32(rand:random(300))
				if i % 5 == 0 then
					-- one that ends or begins on a midline
					x, y = f32(midX + size / 2 * (i % 2 * 2 - 1)), f32(midY - size / 2)
				end
				local object: any = { id = i, x = x, y = y, w = size, h = size, hitSize = size }
				-- the same, but nothing about it says so
				local other: any = { id = i, x = x, y = y, w = size, h = size }
				function other.hitbox(_self: any, out: Rect.Rect)
					HitboxComp.hitbox(object, out)
				end
				if i % 7 == 0 then
					-- as large, but with a hitbox of its own
					object.hitbox = function(self: any, out: Rect.Rect)
						out:set(self.x, self.y, 3, 4)
					end
					other.hitbox = object.hitbox
				else
					object.hitbox = HitboxComp.hitbox
				end
				list:add(object)
				same:add(other)
				if round % 2 == 0 then
					tree:insert(object)
					plain:insert(other)
				end
			end
			if round % 2 == 1 then
				tree:fill(list)
				plain:fill(same)
				plainFill(plain, same)
			end
			if shape(tree) ~= shape(plain) then
				table.insert(wrong, `round {round}: the tree`)
			end
			for i = 1, 60 do
				local x, y = f32(rand:random(340)), f32(rand:random(300))
				local w, h = f32(rand:random(60)), f32(rand:random(60))
				if i % 3 == 0 then
					local near = list:get(rand:randomInt(79))
					x = f32(f32(near.x - f32(near.hitSize / 2)) + near.hitSize)
				end
				local want, got, seq = {}, {}, Seq.new()
				plainIntersect(plain, x, y, w, h, function(object: any)
					table.insert(want, object.id)
				end)
				tree:intersect(x, y, w, h, function(object: any)
					table.insert(got, object.id)
				end)
				tree:intersect(x, y, w, h, seq)
				local equal = #want == #got and #want == seq.size
				for k, id in want do
					equal = equal and got[k] == id and seq:get(k - 1).id == id
				end
				if not equal then
					table.insert(wrong, `round {round}, query {i}`)
				end
				found += #want
			end
		end
		assert.none(wrong, "what differs")
		assert.truthy(found > 1000)
	end,

	["a query sees what its Cons removes and adds as it goes"] = function()
		local tree = QuadTree.new(Rect.new(0, 0, 100, 100))
		local objects = {}
		for i = 1, 4 do
			objects[i] = box(i, i, 2, 2)
			objects[i].id = i
			tree:insert(objects[i])
		end
		local seen = {}
		tree:intersect(0, 0, 50, 50, function(object: any)
			table.insert(seen, object.id)
			if object.id == 1 then
				tree:remove(objects[2])
				tree.objects:add(objects[2])
				tree:intersect(0, 0, 50, 50, function() end)
			end
		end)
		-- a node's list has no order: the last object takes a removed one's place
		assert.equal(seen, { 1, 4, 3, 2 })
	end,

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

	["insertAll gives the tree that insert gives, one after another"] = function()
		local rand = Rand.new(77)
		local wrong, deep = {}, 0
		for round = 1, 300 do
			-- some whose lines are rounded, some that few splits make too small
			local bounds = if round % 3 == 0
				then Rect.new(f32(rand:random(50) / 3), f32(rand:random(50) / 7), f32(1000 / 3), f32(2000 / 7))
				elseif round % 3 == 1 then Rect.new(-100, -100, 600, 600)
				else Rect.new(0, 0, 45, 45)
			local all, single = QuadTree.new(bounds), QuadTree.new(bounds)
			-- a tree is filled again and again
			for time = 1, 3 do
				local list = Seq.new()
				local close = if time == 2 then 30 else 340
				for i = 1, rand:randomInt(60) do
					local size = f32(rand:random(1, 60) / 3)
					local x, y = f32(rand:random(close)), f32(rand:random(close))
					if i % 6 == 0 then
						x = f32(bounds.x + bounds.width / 2 + size / 2 * (i % 4 - 1))
					end
					if round % 5 ~= 0 then
						-- none beyond the edges
						x = math.clamp(x, bounds.x, bounds.x + bounds.width)
						y = math.clamp(y, bounds.y, bounds.y + bounds.height)
					end
					local object: any = { id = i, x = f32(x), y = f32(y), hitSize = size, hitbox = HitboxComp.hitbox }
					if round % 7 == 0 and i % 9 == 0 then
						function object.hitbox(self: any, out: Rect.Rect)
							out:set(self.x, self.y, 3, 4)
						end
					end
					list:add(object)
				end
				all:clear()
				single:clear()
				QuadTree.sized.insertAll(all, list)
				for i = 0, list.size - 1 do
					single:insert(list:get(i))
				end
				if shape(all) ~= shape(single) then
					table.insert(wrong, `round {round}, {time}`)
				end
				deep += if all.leaf then 0 else 1
			end
		end
		assert.none(wrong, "what differs")
		assert.truthy(deep > 500, `{deep}`)
	end,

	["a tree holds nobody that isn't in it any more"] = function()
		local tree = QuadTree.new(Rect.new(0, 0, 400, 400))
		local rand = Rand.new(3)
		-- How many objects a node and those under it lead to, in whatever they have.
		local function held(value: any, seen: { [any]: boolean }): number
			if type(value) ~= "table" or seen[value] then
				return 0
			end
			seen[value] = true
			local count = if value.w ~= nil then 1 else 0
			for _, one in next, value do
				count += held(one, seen)
			end
			return count
		end
		local function boxes(count: number, size: number): Seq.Seq
			local list = Seq.new()
			for _ = 1, count do
				list:add(box(rand:random(size), rand:random(size), 2, 2))
			end
			return list
		end
		tree:fill(boxes(200, 390))
		assert.equal(held(tree, {}), 200)
		-- These are all in one corner, so that the other nodes aren't filled again.
		tree:fill(boxes(30, 40))
		assert.equal(held(tree, {}), 30)
		tree:clear()
		assert.equal(held(tree, {}), 0)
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
