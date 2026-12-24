--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/QuadTree.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; intersect(Boolf) is intersectBoolf.

-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does.
-- - QuadTreeObject is any object with a hitbox(out) method: Luau calls it as obj:hitbox(rect).
-- - intersect(x, y, width, height, out) takes a Cons (a function) or a Seq to fill, and intersect(rect, out) takes a
--   Rect in place of the four floats. The Boolf overload, which Luau can't tell from the Cons one, is intersectBoolf.
-- - A subclass (Mindustry's quadtrees) overrides hitbox and newChild: the tree calls both as methods, as Java's
--   protected methods are called.
-- - split walks objects' items itself, as Java's does, so the order objects end up in matches Java's.
-- - The queries and fill run thousands of times a tick (bench/), so they do in place what Java's compiler inlines:
--   Num.f32, Rect.overlaps, getFittingChild and hitbox. A query's far edges, which overlaps rounds again for each
--   rectangle, are rounded once. A subclass's hitbox is still called, but not another override of these. insert goes
--   down the tree in a loop and asks for a hitbox once, not twice for each node. clear leaves out what is clear.
-- - tileSize isn't upstream's. BlockIndexer sets it on its trees of buildings: a query that fills a Seq then works out
--   a building's hitbox from its fields, where turrets that look for a target ask 19,000 buildings in a tick.
-- - Nor is sized.hitbox: the hitbox method of units and bullets, a square of hitSize around x and y. HitboxComp sets it. Queries with
--   intersect, fill and insert work out that box themselves for objects that have this very method, and ask all others.
-- - A node has sixteen fields: with one more, a Luau table takes twice the room, and a large map's trees have some 50,000 nodes.
--   So all trees have one tmp, the class's, which a hitbox is read from as soon as it is there. A leaf, as most are, has four, in a
--   third of the room: the children and their edges come with makeChildren.
local Rect = require("./Rect")
local Seq = require("../../struct/Seq")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

-- Rect.overlaps, with the far edges of the other rectangle: whether r overlaps it.
local function touches(r: Rect.Rect, x: number, y: number, right: number, top: number): boolean
	local rx, ry = r.x, r.y
	return rx < right and f32(rx + r.width) > x and ry < top and f32(ry + r.height) > y
end

local QuadTree = {}
QuadTree.__index = QuadTree

-- if many objects are stacked on a point, it may split infinitely, so floor the size
QuadTree.minNodeSize = 10
QuadTree.maxObjectsPerNode = 5
local sized: { hitbox: any } = { hitbox = nil }
QuadTree.sized = sized

-- Represents an object in a QuadTree: hitbox(out) fills the out parameter with this element's rough bounding box.
-- This should never be smaller than the actual object, but may be larger.
export type QuadTreeObject = any

type Fields = {
	tmp: Rect.Rect,
	bounds: Rect.Rect,
	objects: Seq.Seq,
	botLeft: QuadTree?,
	botRight: QuadTree?,
	topLeft: QuadTree?,
	topRight: QuadTree?,
	leaf: boolean,
	totalObjects: number,
	-- The children's edges, once they are made (makeChildren): the far ones begin where the near ones end.
	nearLeft: number,
	middleX: number,
	farRight: number,
	nearBottom: number,
	middleY: number,
	farTop: number,
	-- For a tree of buildings, whose hitbox is their block's size times this around them: what a tile measures.
	tileSize: number?,
	-- scratch partitioning lists reused across fill() calls to avoid allocating every rebuild
	fillBL: Seq.Seq?,
	fillBR: Seq.Seq?,
	fillTL: Seq.Seq?,
	fillTR: Seq.Seq?,
}
export type QuadTree = typeof(setmetatable({} :: Fields, QuadTree))

-- What hitbox fills, for all trees: a field of the class.
local TMP = Rect.new()
QuadTree.tmp = TMP

function QuadTree.new(bounds: Rect.Rect): QuadTree
	return setmetatable({ bounds = bounds, objects = Seq.new(false), leaf = true, totalObjects = 0 } :: any, QuadTree)
end

-- The four children, made on the first split or fill.
local function makeChildren(self: QuadTree)
	local bounds = self.bounds
	local subW = f32(bounds.width / 2)
	local subH = f32(bounds.height / 2)
	self.botLeft = self:newChild(Rect.new(bounds.x, bounds.y, subW, subH))
	self.botRight = self:newChild(Rect.new(f32(bounds.x + subW), bounds.y, subW, subH))
	self.topLeft = self:newChild(Rect.new(bounds.x, f32(bounds.y + subH), subW, subH))
	self.topRight = self:newChild(Rect.new(f32(bounds.x + subW), f32(bounds.y + subH), subW, subH))

	-- What Rect.overlaps asks of the four, which share their edges and keep them.
	local near, far = (self.botLeft :: QuadTree).bounds, (self.topRight :: QuadTree).bounds
	self.nearLeft, self.middleX, self.farRight = near.x, far.x, f32(far.x + far.width)
	self.nearBottom, self.middleY, self.farTop = near.y, far.y, f32(far.y + far.height)
end

function QuadTree.split(self: QuadTree)
	if not self.leaf or self.bounds.width <= QuadTree.minNodeSize or self.bounds.height <= QuadTree.minNodeSize then
		return
	end

	if self.botLeft == nil then
		makeChildren(self)
	end
	self.leaf = false

	local objects = self.objects
	local items = objects.items
	local hitbox = self.hitbox
	local plain, box, tmp = hitbox == QuadTree.hitbox, sized.hitbox, TMP
	local middleX, middleY = self.middleX, self.middleY
	local nearLeft, nearBottom, farRight, farTop = self.nearLeft, self.nearBottom, self.farRight, self.farTop

	-- Transfer objects to children if they fit entirely in one
	local i, size = 1, objects.size
	while i <= size do
		local obj = items[i]
		local x, y, width, height
		if plain and obj.hitbox == box then
			width = obj.hitSize
			local half = f32(width / 2)
			x, y, height = f32(obj.x - half), f32(obj.y - half), width
		else
			hitbox(self, obj)
			x, y, width, height = tmp.x, tmp.y, tmp.width, tmp.height
		end
		-- getFittingChild
		local child: QuadTree? = nil
		if y > middleY then
			if x > middleX then
				child = self.topRight
			elseif x < middleX and f32(x + width) < middleX then
				child = self.topLeft
			end
		elseif y < middleY and f32(y + height) < middleY then
			if x > middleX then
				child = self.botRight
			elseif x < middleX and f32(x + width) < middleX then
				child = self.botLeft
			end
		end
		if child == nil then
			i += 1
			continue
		end
		if
			child.leaf
			and child.objects.size < QuadTree.maxObjectsPerNode
			-- it may have moved out of this node since it was put here
			and farRight > x
			and farTop > y
			and nearLeft < f32(x + width)
			and nearBottom < f32(y + height)
		then
			-- insert, for a child with room
			child.totalObjects += 1
			child.objects:add(obj)
		else
			child:insert(obj)
		end
		-- the last one takes its place, and is next
		items[i] = items[size]
		items[size] = nil
		size -= 1
		objects.size = size
	end
end

function QuadTree.unsplit(self: QuadTree)
	if self.leaf then
		return
	end
	local botLeft, botRight = self.botLeft :: QuadTree, self.botRight :: QuadTree
	local topLeft, topRight = self.topLeft :: QuadTree, self.topRight :: QuadTree
	self.objects:addAll(botLeft.objects)
	self.objects:addAll(botRight.objects)
	self.objects:addAll(topLeft.objects)
	self.objects:addAll(topRight.objects)
	botLeft:clear()
	botRight:clear()
	topLeft:clear()
	topRight:clear()
	self.leaf = true
end

-- Inserts an object into this node or its child nodes. This will split a leaf node if it exceeds the object limit.
function QuadTree.insert(self: QuadTree, obj: QuadTreeObject)
	local x, y, width, height
	if self.hitbox == QuadTree.hitbox and obj.hitbox == sized.hitbox then
		width = obj.hitSize
		local half = f32(width / 2)
		x, y, height = f32(obj.x - half), f32(obj.y - half), width
	else
		self:hitbox(obj)
		local tmp = TMP
		x, y, width, height = tmp.x, tmp.y, tmp.width, tmp.height
	end
	local right, top = f32(x + width), f32(y + height)

	-- Java's method calls itself for the child that the object fits in. This goes down in a loop.
	local node = self
	if not touches(node.bounds, x, y, right, top) then
		-- New object not in quad tree, ignoring
		-- throw an exception?
		return
	end
	while true do
		node.totalObjects += 1

		if node.leaf then
			if node.objects.size + 1 > QuadTree.maxObjectsPerNode then
				node:split()
			end
			if node.leaf then
				-- Leaf, so no need to add to children, just add to root
				break
			end
		end
		-- Add to relevant child, or root if can't fit completely in a child
		local middleX, middleY = node.middleX, node.middleY
		local child: QuadTree
		if y > middleY then
			if x > middleX then
				child = node.topRight :: QuadTree
			elseif x < middleX and right < middleX then
				child = node.topLeft :: QuadTree
			else
				break
			end
		elseif y < middleY and top < middleY then
			if x > middleX then
				child = node.botRight :: QuadTree
			elseif x < middleX and right < middleX then
				child = node.botLeft :: QuadTree
			else
				break
			end
		else
			break
		end
		-- The child touches it, as this node does and it is on that side, unless it is past the far edge.
		if not (node.farRight > x and node.farTop > y) then
			return
		end
		node = child
	end
	node.objects:add(obj)
end

-- Rebuilds this tree from scratch using the given list of objects.
function QuadTree.fill(self: QuadTree, list: Seq.Seq)
	-- a parent's fill has cleared its children already
	if not self.leaf or self.objects.size > 0 then
		self:clear()
	end
	self.totalObjects = list.size

	local bounds = self.bounds
	if
		list.size <= QuadTree.maxObjectsPerNode
		or bounds.width <= QuadTree.minNodeSize
		or bounds.height <= QuadTree.minNodeSize
	then
		if list.size > 0 then
			self.objects:addAll(list)
		end
		return
	end

	if self.botLeft == nil then
		makeChildren(self)
	end
	self.leaf = false

	if self.fillBL == nil then
		self.fillBL = Seq.new(false)
		self.fillBR = Seq.new(false)
		self.fillTL = Seq.new(false)
		self.fillTR = Seq.new(false)
	end
	local fillBL, fillBR = self.fillBL :: Seq.Seq, self.fillBR :: Seq.Seq
	local fillTL, fillTR = self.fillTL :: Seq.Seq, self.fillTR :: Seq.Seq
	if fillBL.size > 0 then
		fillBL:clear()
	end
	if fillBR.size > 0 then
		fillBR:clear()
	end
	if fillTL.size > 0 then
		fillTL:clear()
	end
	if fillTR.size > 0 then
		fillTR:clear()
	end

	local items = list.items
	local size = list.size
	local tmp = TMP
	local hitbox = self.hitbox
	local plain, box = hitbox == QuadTree.hitbox, sized.hitbox
	local verticalMidpoint = f32(bounds.x + f32(bounds.width / 2))
	local horizontalMidpoint = f32(bounds.y + f32(bounds.height / 2))

	-- single partitioning pass instead of one split()-check per insert
	for i = 1, size do
		local obj = items[i]
		local x, y, width, height
		if plain and obj.hitbox == box then
			width = obj.hitSize
			local half = f32(width / 2)
			x, y, height = f32(obj.x - half), f32(obj.y - half), width
		else
			if plain then
				obj:hitbox(tmp)
			else
				hitbox(self, obj)
			end
			x, y, width, height = tmp.x, tmp.y, tmp.width, tmp.height
		end

		-- getFittingChild
		local into = self.objects -- doesn't fit any quadrant, stays in this node
		if x < verticalMidpoint and f32(x + width) < verticalMidpoint then
			if y > horizontalMidpoint then
				into = fillTL
			elseif y < horizontalMidpoint and f32(y + height) < horizontalMidpoint then
				into = fillBL
			end
		elseif x > verticalMidpoint then
			if y > horizontalMidpoint then
				into = fillTR
			elseif y < horizontalMidpoint and f32(y + height) < horizontalMidpoint then
				into = fillBR
			end
		end
		-- add, in place while there is room
		local n = into.size
		if n < into.capacity then
			into.items[n + 1] = obj
			into.size = n + 1
		else
			into:add(obj)
		end
	end

	(self.botLeft :: QuadTree):fill(fillBL);
	(self.botRight :: QuadTree):fill(fillBR);
	(self.topLeft :: QuadTree):fill(fillTL);
	(self.topRight :: QuadTree):fill(fillTR)
end

-- Removes an object from this node or its child nodes.
function QuadTree.remove(self: QuadTree, obj: QuadTreeObject): boolean
	local result
	if self.leaf then
		-- Leaf, no children, remove from root
		result = self.objects:remove(obj, true)
	else
		-- Remove from relevant child
		self:hitbox(obj)
		local child = self:getFittingChild(TMP)

		if child ~= nil then
			result = child:remove(obj)
		else
			-- Or root if object doesn't fit in a child
			result = self.objects:remove(obj, true)
		end

		if self.totalObjects <= QuadTree.maxObjectsPerNode then
			self:unsplit()
		end
	end
	if result then
		self.totalObjects -= 1
	end
	return result
end

-- clear, for a child: most are leaves with nothing in them.
local function clearChild(child: QuadTree)
	if not child.leaf or child.objects.size > 0 or child.totalObjects ~= 0 then
		child:clear()
	end
end

-- Removes all objects.
function QuadTree.clear(self: QuadTree)
	local objects = self.objects
	if objects.size > 0 then
		objects:clear()
	end
	self.totalObjects = 0
	if not self.leaf then
		clearChild(self.topLeft :: QuadTree)
		clearChild(self.topRight :: QuadTree)
		clearChild(self.botLeft :: QuadTree)
		clearChild(self.botRight :: QuadTree)
	end
	self.leaf = true
end

function QuadTree.getFittingChild(self: QuadTree, boundingBox: Rect.Rect): QuadTree?
	local bounds = self.bounds
	local verticalMidpoint = f32(bounds.x + f32(bounds.width / 2))
	local horizontalMidpoint = f32(bounds.y + f32(bounds.height / 2))

	-- Object can completely fit within the top quadrants
	local topQuadrant = boundingBox.y > horizontalMidpoint
	-- Object can completely fit within the bottom quadrants
	local bottomQuadrant = boundingBox.y < horizontalMidpoint
		and f32(boundingBox.y + boundingBox.height) < horizontalMidpoint

	-- Object can completely fit within the left quadrants
	if boundingBox.x < verticalMidpoint and f32(boundingBox.x + boundingBox.width) < verticalMidpoint then
		if topQuadrant then
			return self.topLeft
		elseif bottomQuadrant then
			return self.botLeft
		end
	elseif boundingBox.x > verticalMidpoint then -- Object can completely fit within the right quadrants
		if topQuadrant then
			return self.topRight
		elseif bottomQuadrant then
			return self.botRight
		end
	end

	-- Else, object needs to be in parent cause it can't fit completely in a quadrant
	return nil
end

-- The children in the order every query visits them.
local function children(self: QuadTree): (QuadTree, QuadTree, QuadTree, QuadTree)
	return self.topLeft :: QuadTree, self.topRight :: QuadTree, self.botLeft :: QuadTree, self.botRight :: QuadTree
end

-- intersect, with the rectangle's far edges in place of its size.
local function walk(
	self: QuadTree,
	x: number,
	y: number,
	right: number,
	top: number,
	out: any,
	isCons: boolean,
	tileSize: number?
)
	if not self.leaf then
		-- Rect.overlaps for each child, in the order that every query visits them.
		local middleX, middleY = self.middleX, self.middleY
		local inLeft = self.nearLeft < right and middleX > x
		local inRight = middleX < right and self.farRight > x
		if middleY < top and self.farTop > y then
			if inLeft then
				local child = self.topLeft :: QuadTree
				if child.totalObjects > 0 then
					walk(child, x, y, right, top, out, isCons, tileSize)
				end
			end
			if inRight then
				local child = self.topRight :: QuadTree
				if child.totalObjects > 0 then
					walk(child, x, y, right, top, out, isCons, tileSize)
				end
			end
		end
		if self.nearBottom < top and middleY > y then
			if inLeft then
				local child = self.botLeft :: QuadTree
				if child.totalObjects > 0 then
					walk(child, x, y, right, top, out, isCons, tileSize)
				end
			end
			if inRight then
				local child = self.botRight :: QuadTree
				if child.totalObjects > 0 then
					walk(child, x, y, right, top, out, isCons, tileSize)
				end
			end
		end
	end

	local objects = self.objects
	if objects.size == 0 then
		return
	end

	if tileSize ~= nil then
		local items = objects.items
		for i = 1, objects.size do
			local item = items[i]
			local size = item.block.size * tileSize
			local half = f32(size / 2)
			local left = f32(item.x - half)
			if left < right and f32(left + size) > x then
				local bottom = f32(item.y - half)
				if bottom < top and f32(bottom + size) > y then
					local count = out.size
					if count < out.capacity then
						out.items[count + 1] = item
						out.size = count + 1
					else
						out:add(item)
					end
				end
			end
		end
		return
	end

	local tmp = TMP
	local hitbox = self.hitbox
	local plain, box = hitbox == QuadTree.hitbox, sized.hitbox

	local i = 0
	while i < objects.size do
		local item = objects.items[i + 1]
		local touched
		if plain and item.hitbox == box then
			local size = item.hitSize
			local half = f32(size / 2)
			local left = f32(item.x - half)
			touched = left < right and f32(left + size) > x
			if touched then
				local bottom = f32(item.y - half)
				touched = bottom < top and f32(bottom + size) > y
			end
		else
			if plain then
				item:hitbox(tmp)
			else
				hitbox(self, item)
			end
			touched = touches(tmp, x, y, right, top)
		end
		if touched then
			if isCons then
				out(item)
			else
				out:add(item)
			end
		end
		i += 1
	end
end

-- intersect(x, y, width, height, out) and intersect(rect, out): with out a Cons (a function), processes objects that
-- may intersect the given rectangle; this will never result in false positives. With out a Seq, fills it with any
-- objects that may intersect the given rectangle.
function QuadTree.intersect(self: QuadTree, a: any, b: any, c: number?, d: number?, e: any)
	if self.totalObjects == 0 then
		return
	end
	local x, y, width, height, out = a, b, c, d, e
	if type(a) ~= "number" then
		out = b
		x, y, width, height = a.x, a.y, a.width, a.height
	end
	local isCons = type(out) == "function"
	local tileSize = if isCons then nil else self.tileSize
	walk(self, x, y, f32(x + (width :: number)), f32(y + (height :: number)), out, isCons, tileSize)
end

-- Processes objects that may intersect the given rectangle. Returning true will break out of the function.
-- This will never result in false positives.
function QuadTree.intersectBoolf(
	self: QuadTree,
	x: number,
	y: number,
	width: number,
	height: number,
	out: (QuadTreeObject) -> boolean
): boolean
	if not self.leaf then
		local topLeft, topRight, botLeft, botRight = children(self)
		if topLeft.bounds:overlaps(x, y, width, height) and topLeft:intersectBoolf(x, y, width, height, out) then
			return true
		end
		if topRight.bounds:overlaps(x, y, width, height) and topRight:intersectBoolf(x, y, width, height, out) then
			return true
		end
		if botLeft.bounds:overlaps(x, y, width, height) and botLeft:intersectBoolf(x, y, width, height, out) then
			return true
		end
		if botRight.bounds:overlaps(x, y, width, height) and botRight:intersectBoolf(x, y, width, height, out) then
			return true
		end
	end

	local objects = self.objects

	local i = 0
	while i < objects.size do
		local item = objects.items[i + 1]
		self:hitbox(item)
		if TMP:overlaps(x, y, width, height) and out(item) then
			return true
		end
		i += 1
	end
	return false
end

-- Tries to find any object matching the predicate in this tree.
-- This will never result in false positives.
function QuadTree.find(
	self: QuadTree,
	x: number,
	y: number,
	width: number,
	height: number,
	out: (QuadTreeObject) -> boolean
): QuadTreeObject?
	if not self.leaf then
		local topLeft, topRight, botLeft, botRight = children(self)
		local result
		if topLeft.bounds:overlaps(x, y, width, height) then
			result = topLeft:find(x, y, width, height, out)
			if result ~= nil then
				return result
			end
		end
		if topRight.bounds:overlaps(x, y, width, height) then
			result = topRight:find(x, y, width, height, out)
			if result ~= nil then
				return result
			end
		end
		if botLeft.bounds:overlaps(x, y, width, height) then
			result = botLeft:find(x, y, width, height, out)
			if result ~= nil then
				return result
			end
		end
		if botRight.bounds:overlaps(x, y, width, height) then
			result = botRight:find(x, y, width, height, out)
			if result ~= nil then
				return result
			end
		end
	end

	local objects = self.objects

	local i = 0
	while i < objects.size do
		local item = objects.items[i + 1]
		self:hitbox(item)
		if TMP:overlaps(x, y, width, height) and out(item) then
			return item
		end
		i += 1
	end
	return nil
end

-- @return whether an object overlaps this rectangle.
-- This will never result in false positives.
function QuadTree.any(self: QuadTree, x: number, y: number, width: number, height: number): boolean
	if not self.leaf then
		local topLeft, topRight, botLeft, botRight = children(self)
		if topLeft.bounds:overlaps(x, y, width, height) and topLeft:any(x, y, width, height) then
			return true
		end
		if topRight.bounds:overlaps(x, y, width, height) and topRight:any(x, y, width, height) then
			return true
		end
		if botLeft.bounds:overlaps(x, y, width, height) and botLeft:any(x, y, width, height) then
			return true
		end
		if botRight.bounds:overlaps(x, y, width, height) and botRight:any(x, y, width, height) then
			return true
		end
	end

	local objects = self.objects

	local i = 0
	while i < objects.size do
		local item = objects.items[i + 1]
		self:hitbox(item)
		if TMP:overlaps(x, y, width, height) then
			return true
		end
		i += 1
	end
	return false
end

-- Adds all quadtree objects to the specified Seq.
function QuadTree.getObjects(self: QuadTree, out: Seq.Seq)
	out:addAll(self.objects)

	if not self.leaf then
		local topLeft, topRight, botLeft, botRight = children(self)
		topLeft:getObjects(out)
		topRight:getObjects(out)
		botLeft:getObjects(out)
		botRight:getObjects(out)
	end
end

function QuadTree.newChild(_self: QuadTree, rect: Rect.Rect): QuadTree
	return QuadTree.new(rect)
end

function QuadTree.hitbox(_self: QuadTree, t: QuadTreeObject)
	t:hitbox(TMP)
end

return QuadTree
