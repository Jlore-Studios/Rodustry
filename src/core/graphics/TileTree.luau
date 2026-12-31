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
--
-- Who asks the same of every object, again and again as the camera moves, can have it asked once (gather). A node keeps the answers in its field `made`, until
-- something in it comes or goes: what the caller makes of all its objects, for one that lies within the rectangle, and else the edges of each
-- object's hitbox and what the caller says that it is, as a number.
local QuadTree = require("../arc/math/geom/QuadTree")
local Rect = require("../arc/math/geom/Rect")

local readf32, writef32 = buffer.readf32, buffer.writef32

local TileTree: any = setmetatable({}, QuadTree)
TileTree.__index = TileTree

-- How many bytes a hitbox's edges take.
local BOX = 16
-- And with what the object is.
local CODED = BOX + 4
-- How many objects a node has at most that is given as one with all that is below it, and how many at least that are given as one at all.
local PART, FEW = 128, 4

type Out = (any) -> ()

-- What gather asks, whose answers for an object may only change as it comes or goes: code says what it is, and make makes of a node, with all that is below
-- it or only its own, what part is given each time. out is given an object by itself and what it is, unless that is 0.
export type Asks = {
	code: (object: any) -> number,
	make: (node: any, whole: boolean) -> any,
	out: (object: any, code: number) -> (),
	part: (made: any) -> (),
}

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0).x
end

function TileTree.new(bounds: Rect.Rect): any
	return setmetatable(QuadTree.new(bounds) :: any, TileTree)
end

-- Has the nodes on the way down to where something is forget what was made of them. Only the tree itself is gathered from (gathers), and it goes by all of
-- them, so a child that is told by its parent needn't. When a node splits, its children are empty, and were cleared or on the way when they became so.
local function forget(self: any, obj: any)
	if not self.gathers then
		return
	end
	self:hitbox(obj)
	local box = QuadTree.tmp
	local node = self
	while node ~= nil do
		if node.made ~= nil then
			node.made = nil
		end
		if node.leaf then
			return
		end
		node = node:getFittingChild(box)
	end
end

-- QuadTree calls insert, remove and clear for a child too, as methods.
function TileTree.insert(self: any, obj: any): any
	forget(self, obj)
	local node: any = QuadTree.insert(self, obj)
	if node ~= nil and node.boxes ~= nil then
		node.boxes = nil
	end
	return node
end

function TileTree.remove(self: any, obj: any): boolean
	forget(self, obj)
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
	if self.made ~= nil then
		self.made = nil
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

-- The same with what each of them is.
local function coded(self: any, code: (object: any) -> number): buffer
	local objects, tmp = self.objects, QuadTree.tmp
	local boxes = buffer.create(objects.size * CODED)
	for i = 1, objects.size do
		self:hitbox(objects.items[i])
		local at = (i - 1) * CODED
		writef32(boxes, at, tmp.x)
		writef32(boxes, at + 4, tmp.y)
		writef32(boxes, at + 8, tmp.x + tmp.width)
		writef32(boxes, at + 12, tmp.y + tmp.height)
		buffer.writeu32(boxes, at + 16, code(objects.items[i]))
	end
	return boxes
end

-- What a node keeps for gather.
local function madeOf(self: any): { part: any?, coded: buffer? }
	local made = self.made
	if made == nil then
		made = { part = nil, coded = nil }
		self.made = made
	end
	return made
end

-- Gives what is made of nodes instead of what they have, in the same order.
local function parts(self: any, asks: Asks)
	local count = self.totalObjects
	if count < FEW then
		all(self, function(object: any)
			local code = asks.code(object)
			if code ~= 0 then
				asks.out(object, code)
			end
		end)
		return
	end
	local whole = count <= PART or self.leaf
	if not whole then
		local topLeft, topRight, botLeft, botRight = self.topLeft, self.topRight, self.botLeft, self.botRight
		if topLeft.totalObjects > 0 then
			parts(topLeft, asks)
		end
		if topRight.totalObjects > 0 then
			parts(topRight, asks)
		end
		if botLeft.totalObjects > 0 then
			parts(botLeft, asks)
		end
		if botRight.totalObjects > 0 then
			parts(botRight, asks)
		end
		if self.objects.size == 0 then
			return
		end
	end
	local made = madeOf(self)
	if made.part == nil then
		made.part = asks.make(self, whole)
	end
	asks.part(made.part)
end

-- Goes through a child of which the rectangle has something, or all.
local function walk(self: any, whole: boolean, x: number, y: number, right: number, top: number, out: Out, asks: Asks?)
	if self.totalObjects == 0 then
		return
	elseif whole then
		if asks ~= nil then
			parts(self, asks)
		else
			all(self, out)
		end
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
				walk(self.topLeft, high and allLeft, x, y, right, top, out, asks)
			end
			if inRight then
				walk(self.topRight, high and allRight, x, y, right, top, out, asks)
			end
		end
		if bottom < top and middleY > y then
			local low = bottom >= y and middleY <= top
			if inLeft then
				walk(self.botLeft, low and allLeft, x, y, right, top, out, asks)
			end
			if inRight then
				walk(self.botRight, low and allRight, x, y, right, top, out, asks)
			end
		end
	end

	local objects = self.objects
	local items, kept = objects.items, self.boxes
	if asks ~= nil then
		if objects.size == 0 then
			return
		end
		local made, give = madeOf(self), asks.out
		local boxes = made.coded or coded(self, asks.code)
		made.coded = boxes
		for i = 0, buffer.len(boxes) - CODED, CODED do
			if
				readf32(boxes, i) < right
				and readf32(boxes, i + 8) > x
				and readf32(boxes, i + 4) < top
				and readf32(boxes, i + 12) > y
			then
				local code = buffer.readu32(boxes, i + 16)
				if code ~= 0 then
					give(items[i // CODED + 1], code)
				end
			end
		end
		return
	end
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

local function nothing(_object: any) end

-- Gives what intersect finds in a rectangle, in its order: one by one, or what was made of several.
function TileTree.gather(self: any, rect: Rect.Rect, asks: Asks)
	local x, y = rect.x, rect.y
	if not self.gathers then
		self.gathers = true
	end
	walk(self, false, x, y, f32(x + rect.width), f32(y + rect.height), nothing, asks)
end

-- Gives a node's objects, for Asks.make.
function TileTree.each(self: any, whole: boolean, out: Out)
	if whole then
		all(self, out)
		return
	end
	local objects = self.objects
	for i = 1, objects.size do
		out(objects.items[i])
	end
end

return TileTree
