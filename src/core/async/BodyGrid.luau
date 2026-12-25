--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Which bodies of a layer overlap one of them: what PhysicsWorld asks its quad tree in Java. That tree is made anew in each tick, and
-- to find 70 pairs that touch it looks at 1,850 bodies (bench's `fight`). This is a grid that is kept from tick to tick: a body is in
-- the square that its center is in, and changes it when it leaves.
--
-- **It answers as Java's tree does**, for what comes of a push goes by the order of the pushes, to the bit:
--   - *Who.* The tree is filled at the step's start, and bodies move while it is asked. It finds those whose box overlaps now, but only
--     in nodes that the asked box touches. So one that was pushed out of its node can be missed, and is missed here (reaches).
--   - *In which order.* That of the tree's walk: the nodes in a node come before its own bodies, top left, top right, bottom left,
--     bottom right; in a node they come as they are in the list. All of that follows from where they were at the start (before).
--   - Who has had its turn (`collided`) is left out here, not by the caller. If nobody touches the body, none are returned: it moves
--     only when it is pushed, so those that are only near can't come to touch it.
--
-- **The tree's nodes without the tree.** At the closest, its lines are the world's size / 2^levels apart: a strip. A box is in the
-- smallest node that has none of its lines through the box. The numbers of the strips that two edges of a box are in differ first in the
-- bit of the largest node's line between them, so where a box would be in a tree that is split everywhere takes a few operations (place).
-- The real tree splits a node only if more than maxObjectsPerNode are in it, so how many are in each is kept too (counts). Places are
-- worked out when the first question about an order comes in a step, for those that moved since the last one.
--
-- A body outside of the world's bounds, or bounds whose lines aren't floats, are for the tree itself (`whole`).
local QuadTree = require("../arc/math/geom/QuadTree")
local Rect = require("../arc/math/geom/Rect")
local Seq = require("../arc/struct/Seq")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

-- A square's side, and what its row counts for in its number.
local SQUARE, ROW = 64, 65536
-- The most levels of nodes: a node's number has 11 bits for its column, as many for its row, and its level.
local MOST = 11
local LINE = 2048

-- PhysicsBody, and what the grid notes on it.
export type Body = {
	x: number,
	y: number,
	radius: number,
	hitSize: number,
	mass: number,
	collided: boolean,
	local_: boolean,
	-- where it was at the start of the step
	startX: number,
	startY: number,
	-- its square, and which one it is in there; nil if it is in none
	square: number?,
	slot: number,
	-- which one it is in the list, as of the last question about an order
	index: number,
	-- the column and the row of strips, and the level, of its place among the nodes, and where it was for that
	column: number,
	row: number,
	level: number,
	placedX: number?,
	placedY: number?,
}

local BodyGrid = {}
BodyGrid.__index = BodyGrid

type Fields = {
	whole: QuadTree.QuadTree,
	-- whether this step asks `whole`
	tree: boolean,
	-- whether the lines between the nodes are floats
	exact: boolean,
	x: number,
	y: number,
	width: number,
	height: number,
	levels: number,
	stripWidth: number,
	stripHeight: number,
	squares: { [number]: { Body } },
	-- the largest radius of a body in the grid
	largest: number,
	list: Seq.Seq,
	-- whether this step has everybody's place
	placed: boolean,
	-- how many are in each node and in those within it, by the node's number, and in which nodes: none has 0
	counts: { [number]: number },
}
export type BodyGrid = typeof(setmetatable({} :: Fields, BodyGrid))

function BodyGrid.new(bounds: Rect.Rect): BodyGrid
	-- QuadTree.fill's: how often a node can be split
	local levels, width, height = 0, bounds.width, bounds.height
	while width > QuadTree.minNodeSize and height > QuadTree.minNodeSize and levels <= MOST do
		width, height = f32(width / 2), f32(height / 2)
		levels += 1
	end
	-- Whole numbers of 1024ths below 2^14 are floats.
	local function fits(value: number): boolean
		return value * 1024 % 1 == 0 and math.abs(value) < 16384
	end
	return setmetatable(
		{
			whole = QuadTree.new(bounds),
			tree = false,
			exact = levels > 0 and levels <= MOST and fits(bounds.x) and fits(bounds.y) and fits(
				math.abs(bounds.x) + bounds.width
			) and fits(math.abs(bounds.y) + bounds.height) and fits(width) and fits(height),
			x = bounds.x,
			y = bounds.y,
			width = bounds.width,
			height = bounds.height,
			levels = levels,
			stripWidth = width,
			stripHeight = height,
			squares = {},
			largest = 0,
			list = Seq.new(false),
			placed = false,
			counts = {},
		} :: Fields,
		BodyGrid
	)
end

local function leaveSquare(self: BodyGrid, body: Body)
	local square = body.square
	if square == nil then
		return
	end
	local squares = self.squares
	local bodies = squares[square] :: { Body }
	local last = #bodies
	local other = bodies[last]
	local slot = body.slot
	bodies[slot] = other
	other.slot = slot
	bodies[last] = nil
	if last == 1 then
		squares[square] = nil
	end
	body.square = nil
end

-- After a body was moved.
function BodyGrid.moved(self: BodyGrid, body: Body)
	local square: number = body.y // SQUARE * ROW + body.x // SQUARE
	if square == body.square then
		return
	end
	leaveSquare(self, body)
	if square ~= square then
		-- Not a number: nobody overlaps it.
		return
	end
	local bodies = self.squares[square]
	if bodies == nil then
		bodies = {}
		self.squares[square] = bodies
	end
	local slot = #bodies + 1
	bodies[slot] = body
	body.square, body.slot = square, slot
end

-- One more or one less in the nodes that a body's place is in, from the root down.
local function count(self: BodyGrid, body: Body, by: number)
	local counts, levels = self.counts, self.levels
	local column, row = body.column, body.row
	for level = 0, body.level do
		local shift = levels - level
		local node = (level * LINE + bit32.rshift(row, shift)) * LINE + bit32.rshift(column, shift)
		local now = (counts[node] or 0) + by
		if now == 0 then
			counts[node] = nil
		else
			counts[node] = now
		end
	end
end

function BodyGrid.remove(self: BodyGrid, body: Body)
	leaveSquare(self, body)
	if body.placedX ~= nil then
		count(self, body, -1)
		body.placedX, body.placedY = nil, nil
	end
	if body.radius >= self.largest then
		local largest = 0
		for _, bodies in self.squares do
			for _, other in bodies do
				largest = math.max(largest, other.radius)
			end
		end
		self.largest = largest
	end
end

-- QuadTree.fill.
function BodyGrid.fill(self: BodyGrid, list: Seq.Seq)
	self.list = list
	self.placed = false
	self.tree = not self.exact
	local left, bottom = self.x + 1, self.y + 1
	local right, top = self.x + self.width - 1, self.y + self.height - 1
	local largest = self.largest
	local items = list.items
	for i = 1, list.size do
		local body: Body = items[i]
		local x, y, radius = body.x, body.y, body.radius
		if not (x - radius > left and x + radius < right and y - radius > bottom and y + radius < top) then
			self.tree = true
		end
		if radius > largest then
			largest = radius
		end
		body.startX, body.startY = x, y
		if y // SQUARE * ROW + x // SQUARE ~= body.square then
			self:moved(body)
		end
	end
	self.largest = largest
	if self.tree then
		self.whole:fill(list)
	elseif self.whole.totalObjects > 0 then
		self.whole:clear()
	end
end

-- Everybody's place among the nodes, by where they were at the step's start.
local function place(self: BodyGrid)
	self.placed = true
	local left, bottom, stripWidth, stripHeight = self.x, self.y, self.stripWidth, self.stripHeight
	local levels = self.levels
	local items = self.list.items
	for i = 1, self.list.size do
		local body: Body = items[i]
		body.index = i
		local x, y = body.startX, body.startY
		if x == body.placedX and y == body.placedY then
			continue
		end
		local size = body.hitSize
		local half = f32(size / 2)
		local boxX, boxY = f32(x - half), f32(y - half)
		-- The strips that its edges are in. An edge on a line crosses it: the far edge is in the strip after it, the near one before it.
		local column, row = -((left - boxX) // stripWidth) - 1, -((bottom - boxY) // stripHeight) - 1
		local crossed = bit32.bor(
			bit32.bxor(column, (f32(boxX + size) - left) // stripWidth),
			bit32.bxor(row, (f32(boxY + size) - bottom) // stripHeight)
		)
		local level = bit32.countlz(crossed) - 32 + levels
		local shift = levels - level
		column, row = bit32.lshift(bit32.rshift(column, shift), shift), bit32.lshift(bit32.rshift(row, shift), shift)
		if body.placedX == nil or column ~= body.column or row ~= body.row or level ~= body.level then
			if body.placedX ~= nil then
				count(self, body, -1)
			end
			body.column, body.row, body.level = column, row, level
			count(self, body, 1)
		end
		body.placedX, body.placedY = x, y
	end
end

-- Whether the tree's walk comes to one body before it comes to another.
local function before(self: BodyGrid, a: Body, b: Body): boolean
	local levels = self.levels
	local columns, rows = bit32.bxor(a.column, b.column), bit32.bxor(a.row, b.row)
	-- the smallest node that both are in
	local level = math.min(bit32.countlz(bit32.bor(columns, rows)) - 32 + levels, a.level, b.level)
	local shift = levels - level
	if level < levels and (a.level > level or b.level > level) then
		local node = (level * LINE + bit32.rshift(a.row, shift)) * LINE + bit32.rshift(a.column, shift)
		if self.counts[node] > QuadTree.maxObjectsPerNode then
			-- The node is split.
			if a.level == level or b.level == level then
				return a.level > level
			end
			local bit = shift - 1
			if bit32.btest(rows, bit32.lshift(1, bit)) then
				return a.row > b.row
			end
			return a.column < b.column
		end
	end
	return a.index < b.index
end

-- Whether the node that a body was in at the start touches a box.
local function reaches(self: BodyGrid, body: Body, x: number, y: number, right: number, top: number): boolean
	local startX, startY, radius = body.startX, body.startY, body.radius
	if startX - radius < right and startX + radius > x and startY - radius < top and startY + radius > y then
		-- it is within the node
		return true
	end
	if not self.placed then
		place(self)
	end
	local counts, levels = self.counts, self.levels
	local level, shift = 0, levels
	while level < body.level do
		local node = (level * LINE + bit32.rshift(body.row, shift)) * LINE + bit32.rshift(body.column, shift)
		if counts[node] <= QuadTree.maxObjectsPerNode then
			break
		end
		level += 1
		shift -= 1
	end
	if level == 0 then
		-- the tree doesn't ask this of its root
		return true
	end
	local width, height = self.stripWidth * bit32.lshift(1, shift), self.stripHeight * bit32.lshift(1, shift)
	local nodeX = self.x + bit32.rshift(body.column, shift) * width
	local nodeY = self.y + bit32.rshift(body.row, shift) * height
	return nodeX < right and nodeX + width > x and nodeY < top and nodeY + height > y
end

-- QuadTree.intersect with a body's box: fills `out`, which is empty, with those of the others that come after it.
function BodyGrid.intersect(self: BodyGrid, body: Body, out: Seq.Seq)
	local bodyX, bodyY, radius, size = body.x, body.y, body.radius, body.hitSize
	local x, y = f32(bodyX - radius), f32(bodyY - radius)
	if self.tree then
		self.whole:intersect(x, y, size, size, out)
		return
	end
	local right, top = f32(x + size), f32(y + size)
	local squares = self.squares
	-- a little more than two that overlap are apart
	local own = radius + 1
	local reach = own + self.largest
	local first, last = (bodyX - reach) // SQUARE, (bodyX + reach) // SQUARE
	local touched, found = false, 0
	for row = (bodyY - reach) // SQUARE * ROW, (bodyY + reach) // SQUARE * ROW, ROW do
		for square = row + first, row + last do
			local bodies = squares[square]
			if bodies == nil then
				continue
			end
			for _, other in bodies do
				-- Most are ruled out by how far they are, or have had their turn.
				local otherX, otherY = other.x, other.y
				local apart = own + other.radius
				if
					otherX - bodyX >= apart
					or bodyX - otherX >= apart
					or otherY - bodyY >= apart
					or bodyY - otherY >= apart
					or other.collided
					or other == body
				then
					continue
				end
				-- QuadTree's box of it
				local otherSize = other.hitSize
				local half = f32(otherSize / 2)
				local boxX = f32(otherX - half)
				if boxX < right and f32(boxX + otherSize) > x then
					local boxY = f32(otherY - half)
					if boxY < top and f32(boxY + otherSize) > y then
						if
							(otherX ~= other.startX or otherY ~= other.startY)
							and not reaches(self, other, x, y, right, top)
						then
							continue
						end
						found += 1
						out:add(other)
						if not touched then
							-- as PhysicsWorld.update asks it
							local together = f32(radius + other.radius)
							local dx, dy = f32(bodyX - otherX), f32(bodyY - otherY)
							touched = f32(f32(dx * dx) + f32(dy * dy)) < f32(together * together)
						end
					end
				end
			end
		end
	end
	if not touched then
		if found > 0 then
			out:clear()
		end
	elseif found > 1 then
		if not self.placed then
			place(self)
		end
		-- They are few.
		local items = out.items
		for i = 2, found do
			local one = items[i]
			local at = i - 1
			while at > 0 and before(self, one, items[at]) do
				items[at + 1] = items[at]
				at -= 1
			end
			items[at + 1] = one
		end
	end
end

return BodyGrid
