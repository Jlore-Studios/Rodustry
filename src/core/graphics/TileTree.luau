--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- A quadtree of what doesn't move: BlockRenderer's trees of tiles, whose hitbox stays as it is while they are in one. It finds just what
-- a QuadTree does, in the same order.
--
-- What lies across a middle line stays in the node that the line divides. So in a large map the nodes near the root have thousands of
-- tiles, and every query comes by all of them: 4,000 for the 50 that a camera sees in the largest base, which is asked for each time that
-- the camera crosses a tile. Here
--
--   - a node with more than a leaf has keeps the edges of its objects' hitboxes from one query to the next, until one comes or goes
--   - of a node that lies within a query's rectangle, no object is asked for its hitbox. Whatever went down to a child fits there, so
--     all of it overlaps the rectangle. (insert leaves out what is outside of the whole tree. fill doesn't, so this isn't filled with
--     that)
--
-- That goes for queries that give a function. All others are QuadTree's own.
local QuadTree = require("../arc/math/geom/QuadTree")
local Rect = require("../arc/math/geom/Rect")

local readf32, writef32 = buffer.readf32, buffer.writef32

local TileTree: any = setmetatable({}, QuadTree)
TileTree.__index = TileTree

-- How many bytes a hitbox's edges take.
local BOX = 16

type Out = (any) -> ()

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

function TileTree.new(bounds: Rect.Rect): any
	return setmetatable(QuadTree.new(bounds) :: any, TileTree)
end

-- QuadTree calls insert, remove and clear for a child too, as methods.
function TileTree.insert(self: any, obj: any): any
	local node: any = QuadTree.insert(self, obj)
	if node ~= nil and node.boxes ~= nil then
		node.boxes = nil
	end
	return node
end

function TileTree.remove(self: any, obj: any): boolean
	local count = self.objects.size
	local removed = QuadTree.remove(self, obj)
	if self.objects.size ~= count and self.boxes ~= nil then
		self.boxes = nil
	end
	return removed
end

function TileTree.clear(self: any)
	if self.boxes ~= nil then
		self.boxes = nil
	end
	QuadTree.clear(self)
end

-- The edges of the hitboxes of a node's objects: left, bottom, right and top.
local function edges(self: any): buffer
	local objects, tmp = self.objects, QuadTree.tmp
	local boxes = buffer.create(objects.size * BOX)
	for i = 1, objects.size do
		self:hitbox(objects.items[i])
		local at = (i - 1) * BOX
		writef32(boxes, at, tmp.x)
		writef32(boxes, at + 4, tmp.y)
		writef32(boxes, at + 8, tmp.x + tmp.width)
		writef32(boxes, at + 12, tmp.y + tmp.height)
	end
	return boxes
end

-- Gives all that a node and its children have, in the order that a query finds it in.
local function all(self: any, out: Out)
	if not self.leaf then
		local topLeft, topRight, botLeft, botRight = self.topLeft, self.topRight, self.botLeft, self.botRight
		if topLeft.totalObjects > 0 then
			all(topLeft, out)
		end
		if topRight.totalObjects > 0 then
			all(topRight, out)
		end
		if botLeft.totalObjects > 0 then
			all(botLeft, out)
		end
		if botRight.totalObjects > 0 then
			all(botRight, out)
		end
	end
	local objects = self.objects
	local items = objects.items
	for i = 1, objects.size do
		out(items[i])
	end
end

-- Goes through a child of which the rectangle has something, or all.
local function walk(self: any, whole: boolean, x: number, y: number, right: number, top: number, out: Out)
	if self.totalObjects == 0 then
		return
	elseif whole then
		all(self, out)
		return
	end
	if not self.leaf then
		-- As in QuadTree's: Rect.overlaps for each child, in the order that every query visits them.
		local left, middleX, farRight = self.nearLeft, self.middleX, self.farRight
		local bottom, middleY, farTop = self.nearBottom, self.middleY, self.farTop
		local inLeft, inRight = left < right and middleX > x, middleX < right and farRight > x
		local allLeft, allRight = left >= x and middleX <= right, middleX >= x and farRight <= right
		if middleY < top and farTop > y then
			local high = middleY >= y and farTop <= top
			if inLeft then
				walk(self.topLeft, high and allLeft, x, y, right, top, out)
			end
			if inRight then
				walk(self.topRight, high and allRight, x, y, right, top, out)
			end
		end
		if bottom < top and middleY > y then
			local low = bottom >= y and middleY <= top
			if inLeft then
				walk(self.botLeft, low and allLeft, x, y, right, top, out)
			end
			if inRight then
				walk(self.botRight, low and allRight, x, y, right, top, out)
			end
		end
	end

	local objects = self.objects
	local items, kept = objects.items, self.boxes
	if kept == nil and objects.size <= QuadTree.maxObjectsPerNode then
		-- As most have: for so few they aren't worth their room.
		local tmp = QuadTree.tmp
		for i = 1, objects.size do
			local item = items[i]
			self:hitbox(item)
			if tmp.x < right and f32(tmp.x + tmp.width) > x and tmp.y < top and f32(tmp.y + tmp.height) > y then
				out(item)
			end
		end
		return
	end
	local boxes: buffer = kept or edges(self)
	if kept == nil then
		self.boxes = boxes
	end
	for i = 0, buffer.len(boxes) - BOX, BOX do
		if
			readf32(boxes, i) < right
			and readf32(boxes, i + 8) > x
			and readf32(boxes, i + 4) < top
			and readf32(boxes, i + 12) > y
		then
			out(items[i / BOX + 1])
		end
	end
end

function TileTree.intersect(self: any, a: any, b: any, c: number?, d: number?, e: any)
	local x, y, width, height, out = a, b, c, d, e
	if type(a) ~= "number" then
		out = b
		x, y, width, height = a.x, a.y, a.width, a.height
	end
	if type(out) ~= "function" then
		QuadTree.intersect(self, x, y, width, height, out)
		return
	end
	walk(self, false, x, y, f32(x + (width :: number)), f32(y + (height :: number)), out)
end

return TileTree
