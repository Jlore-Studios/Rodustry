--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/IntQuadTree.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; the provider is a function.

-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does.
-- - IntQuadTreeProvider is a functional interface, so prov is a Luau function: prov(object, out) fills out with the
--   object's rough bounding box.
-- - intersect(x, y, width, height, out) takes an Intc (a function) or an IntSeq to fill, and intersect(rect, out)
--   takes a Rect in place of the four floats.
-- - A subclass overrides hitbox and newChild: the tree calls both as methods, as Java's protected methods are called.
-- - Unlike QuadTree, split has no minimum node size, as in Java.
local IntSeq = require("../../struct/IntSeq")
local Num = require("../../../java/Num")
local Rect = require("./Rect")

local f32 = Num.f32

local IntQuadTree = {}
IntQuadTree.__index = IntQuadTree

IntQuadTree.maxObjectsPerNode = 5

-- Represents an object in a QuadTree: fills the out parameter with this element's rough bounding box. This should
-- never be smaller than the actual object, but may be larger.
export type IntQuadTreeProvider = (object: number, out: Rect.Rect) -> ()

type Fields = {
	tmp: Rect.Rect,
	prov: IntQuadTreeProvider,
	bounds: Rect.Rect,
	objects: IntSeq.IntSeq,
	botLeft: IntQuadTree?,
	botRight: IntQuadTree?,
	topLeft: IntQuadTree?,
	topRight: IntQuadTree?,
	leaf: boolean,
	totalObjects: number,
}
export type IntQuadTree = typeof(setmetatable({} :: Fields, IntQuadTree))

function IntQuadTree.new(bounds: Rect.Rect, prov: IntQuadTreeProvider): IntQuadTree
	return setmetatable(
		{
			tmp = Rect.new(),
			prov = prov,
			bounds = bounds,
			objects = IntSeq.new(false, 10),
			botLeft = nil,
			botRight = nil,
			topLeft = nil,
			topRight = nil,
			leaf = true,
			totalObjects = 0,
		} :: Fields,
		IntQuadTree
	)
end

function IntQuadTree.split(self: IntQuadTree)
	if not self.leaf then
		return
	end

	local bounds = self.bounds
	local subW = f32(bounds.width / 2)
	local subH = f32(bounds.height / 2)

	if self.botLeft == nil then
		self.botLeft = self:newChild(Rect.new(bounds.x, bounds.y, subW, subH))
		self.botRight = self:newChild(Rect.new(f32(bounds.x + subW), bounds.y, subW, subH))
		self.topLeft = self:newChild(Rect.new(bounds.x, f32(bounds.y + subH), subW, subH))
		self.topRight = self:newChild(Rect.new(f32(bounds.x + subW), f32(bounds.y + subH), subW, subH))
	end
	self.leaf = false

	-- Transfer objects to children if they fit entirely in one
	local objects = self.objects
	local i = 0
	while i < objects.size do
		local obj = objects.items[i + 1]
		self:hitbox(obj)
		local child = self:getFittingChild(self.tmp)
		if child ~= nil then
			child:insert(obj)
			objects:removeIndex(i)
			i -= 1
		end
		i += 1
	end
end

function IntQuadTree.unsplit(self: IntQuadTree)
	if self.leaf then
		return
	end
	local botLeft, botRight = self.botLeft :: IntQuadTree, self.botRight :: IntQuadTree
	local topLeft, topRight = self.topLeft :: IntQuadTree, self.topRight :: IntQuadTree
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
function IntQuadTree.insert(self: IntQuadTree, obj: number)
	self:hitbox(obj)
	if not self.bounds:overlaps(self.tmp) then
		-- New object not in quad tree, ignoring
		-- throw an exception?
		return
	end

	self.totalObjects += 1

	if self.leaf and self.objects.size + 1 > IntQuadTree.maxObjectsPerNode then
		self:split()
	end

	if self.leaf then
		-- Leaf, so no need to add to children, just add to root
		self.objects:add(obj)
	else
		self:hitbox(obj)
		-- Add to relevant child, or root if can't fit completely in a child
		local child = self:getFittingChild(self.tmp)
		if child ~= nil then
			child:insert(obj)
		else
			self.objects:add(obj)
		end
	end
end

-- Removes an object from this node or its child nodes.
function IntQuadTree.remove(self: IntQuadTree, obj: number): boolean
	local result
	if self.leaf then
		-- Leaf, no children, remove from root
		result = self.objects:removeValue(obj)
	else
		-- Remove from relevant child
		self:hitbox(obj)
		local child = self:getFittingChild(self.tmp)

		if child ~= nil then
			result = child:remove(obj)
		else
			-- Or root if object doesn't fit in a child
			result = self.objects:removeValue(obj)
		end

		if self.totalObjects <= IntQuadTree.maxObjectsPerNode then
			self:unsplit()
		end
	end
	if result then
		self.totalObjects -= 1
	end
	return result
end

-- Removes all objects.
function IntQuadTree.clear(self: IntQuadTree)
	self.objects:clear()
	self.totalObjects = 0
	if not self.leaf then
		(self.topLeft :: IntQuadTree):clear();
		(self.topRight :: IntQuadTree):clear();
		(self.botLeft :: IntQuadTree):clear();
		(self.botRight :: IntQuadTree):clear()
	end
	self.leaf = true
end

function IntQuadTree.getFittingChild(self: IntQuadTree, boundingBox: Rect.Rect): IntQuadTree?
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
local function children(self: IntQuadTree): (IntQuadTree, IntQuadTree, IntQuadTree, IntQuadTree)
	return self.topLeft :: IntQuadTree,
		self.topRight :: IntQuadTree,
		self.botLeft :: IntQuadTree,
		self.botRight :: IntQuadTree
end

-- intersect(x, y, width, height, out) and intersect(rect, out): with out an Intc (a function), processes objects that
-- may intersect the given rectangle; this will never result in false positives. With out an IntSeq, fills it with
-- any objects that may intersect the given rectangle.
function IntQuadTree.intersect(self: IntQuadTree, a: any, b: any, c: number?, d: number?, e: any)
	if type(a) ~= "number" then
		local rect = a :: Rect.Rect
		self:intersect(rect.x, rect.y, rect.width, rect.height, b)
		return
	end
	local x, y, width, height, out = a :: number, b :: number, c :: number, d :: number, e
	if not self.leaf then
		local topLeft, topRight, botLeft, botRight = children(self)
		if topLeft.bounds:overlaps(x, y, width, height) then
			topLeft:intersect(x, y, width, height, out)
		end
		if topRight.bounds:overlaps(x, y, width, height) then
			topRight:intersect(x, y, width, height, out)
		end
		if botLeft.bounds:overlaps(x, y, width, height) then
			botLeft:intersect(x, y, width, height, out)
		end
		if botRight.bounds:overlaps(x, y, width, height) then
			botRight:intersect(x, y, width, height, out)
		end
	end

	local isIntc = type(out) == "function"
	local objects = self.objects
	local i = 0
	while i < objects.size do
		local item = objects.items[i + 1]
		self:hitbox(item)
		if self.tmp:overlaps(x, y, width, height) then
			if isIntc then
				out(item)
			else
				out:add(item)
			end
		end
		i += 1
	end
end

-- @return whether an object overlaps this rectangle.
-- This will never result in false positives.
function IntQuadTree.any(self: IntQuadTree, x: number, y: number, width: number, height: number): boolean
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
		self:hitbox(objects.items[i + 1])
		if self.tmp:overlaps(x, y, width, height) then
			return true
		end
		i += 1
	end
	return false
end

-- Adds all quadtree objects to the specified IntSeq.
function IntQuadTree.getObjects(self: IntQuadTree, out: IntSeq.IntSeq)
	out:addAll(self.objects)

	if not self.leaf then
		local topLeft, topRight, botLeft, botRight = children(self)
		topLeft:getObjects(out)
		topRight:getObjects(out)
		botLeft:getObjects(out)
		botRight:getObjects(out)
	end
end

function IntQuadTree.newChild(self: IntQuadTree, rect: Rect.Rect): IntQuadTree
	return IntQuadTree.new(rect, self.prov)
end

function IntQuadTree.hitbox(self: IntQuadTree, t: number)
	self.prov(t, self.tmp)
end

return IntQuadTree
