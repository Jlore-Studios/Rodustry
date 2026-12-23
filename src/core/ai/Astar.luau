--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/ai/Astar.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the heuristics are functions; costs and rotations are buffers; the queue is in place.

-- A* over the world's tiles, for generators and tools: one path at a time, on the shared arrays below.
--
-- The translation:
-- - A DistanceHeuristic is a function (x1, y1, x2, y2) -> number. A TileHeuristic is a function (tile, from) ->
--   number: Java's cost(Tile) reads the first alone, and an override of its default cost(Tile from, Tile tile) reads
--   both.
-- - pathfind takes tiles or coordinates: pathfind(from, to, th, passable), pathfind(startX, startY, endX, endY, th,
--   passable) and pathfind(startX, startY, endX, endY, th, dh, passable).
-- - Java's float[] costs is a buffer of f32, and its byte[][] rotations a buffer of i8, by x + y * width.
-- - The heuristics and passable are asked once for a tile, before it is closed, and must have no effects.
-- - The Seq pathfind returns is shared, as Java's is: the next call clears it.
local Geometry = require("../arc/math/geom/Geometry")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local Seq = require("../arc/struct/Seq")
local Threads = require("../arc/util/Threads")

local f32 = Num.f32
local d4x, d4y = Geometry.d4xField, Geometry.d4yField
-- How many tiles to go on from between two calls of Threads.rest.
local REST = 128

export type DistanceHeuristic = (x1: number, y1: number, x2: number, y2: number) -> number
export type TileHeuristic = (tile: any, from: any) -> number

local Astar = {}

function Astar.manhattan(x1: number, y1: number, x2: number, y2: number): number
	return math.abs(x1 - x2) + math.abs(y1 - y2)
end

local out = Seq.new()
local costs: buffer? = nil
local rotations: buffer? = nil

-- Vars, on first use: requiring it at load would run before the game state exists.
local varsModule: any = nil
local function world(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule.world
end

-- Float.compare of two ranks of which neither is less: equal ones, or with a NaN. None is -0, since the start's cost is 0.
local function compareOdd(a: number, b: number): number
	return if a == b then 0 else Obj.compareTo(a, b)
end

local function search(
	startX: number,
	startY: number,
	endX: number,
	endY: number,
	th: TileHeuristic,
	dh: DistanceHeuristic,
	passable: (any) -> boolean
): Seq.Seq
	local tiles = world().tiles
	local width, height = tiles.width, tiles.height

	local start = tiles:getn(startX, startY)
	local finish = tiles:getn(endX, endY)

	-- A byte to a tile, by its index, where upstream has a GridBits.
	local closed = buffer.create(width * height)

	local cost = costs
	if cost == nil or buffer.len(cost) ~= width * height * 4 then
		cost = buffer.create(width * height * 4)
		costs = cost
	end
	local costOf = cost :: buffer
	buffer.fill(costOf, 0, 0)

	local rotation = rotations
	if rotation == nil or buffer.len(rotation) ~= width * height then
		rotation = buffer.create(width * height)
		rotations = rotation
	end
	local rotationOf = rotation :: buffer

	-- PQueue in place, by what upstream's comparator works out for both tiles each time, noted once: a tile's cost is set
	-- before it is added. The heap is two arrays, from 1: the tiles' indices, and their ranks. It moves them just as
	-- PQueue does, so tiles of one rank come out in the same order.
	local heap: { number }, ranks: { number }, size = {}, {}, 0
	local function add(index: number, x: number, y: number, newCost: number)
		local rank = f32(newCost + f32(dh(x, y, endX, endY)))
		local at = size
		size += 1
		while at > 0 do
			local parent = (at - 1) // 2
			local other = ranks[parent + 1]
			if rank > other or (not (rank < other) and compareOdd(rank, other) >= 0) then
				break
			end
			heap[at + 1], ranks[at + 1] = heap[parent + 1], other
			at = parent
		end
		heap[at + 1], ranks[at + 1] = index, rank
	end
	local function poll(): number
		local first = heap[1]
		size -= 1
		local index, rank = heap[size + 1], ranks[size + 1]
		local at, half = 0, size // 2
		while at < half do
			local child = at * 2 + 1
			local least = ranks[child + 1]
			if child + 1 < size then
				local right = ranks[child + 2]
				if least > right or (not (least < right) and compareOdd(least, right) > 0) then
					child += 1
					least = right
				end
			end
			if rank < least or (not (rank > least) and compareOdd(rank, least) <= 0) then
				break
			end
			heap[at + 1], ranks[at + 1] = heap[child + 1], least
			at = child
		end
		heap[at + 1], ranks[at + 1] = index, rank
		return first
	end

	local array = tiles.array
	local finishIndex = finish.x + finish.y * width
	add(start.x + start.y * width, start.x, start.y, 0)

	local found, polled = false, 0
	while size > 0 do
		polled += 1
		if polled % REST == 0 then
			Threads.rest()
		end
		local index = poll()
		if index == finishIndex then
			found = true
			break
		end
		local next = array[index + 1]
		local baseCost = buffer.readf32(costOf, index * 4)
		local x, y = index % width, index // width
		buffer.writeu8(closed, index, 1)
		for i = 1, 4 do
			local newx, newy = x + d4x[i], y + d4y[i]
			if newx >= 0 and newy >= 0 and newx < width and newy < height then
				local at = newx + newy * width
				-- Upstream asks this last, of three tiles in four in vain: what it is passable for and costs is dear.
				if buffer.readu8(closed, at) == 0 then
					local child = array[at + 1]
					if passable(child) then
						local newCost = f32(f32(th(child, next)) + baseCost)
						buffer.writeu8(closed, at, 1)
						-- the way back
						buffer.writei8(rotationOf, at, (i + 1) % 4)
						buffer.writef32(costOf, at * 4, newCost)
						add(at, newx, newy, newCost)
					end
				end
			end
		end
	end

	out:clear()

	if not found then
		return out
	end

	local current = finish
	while current ~= start do
		out:add(current)

		local rot = buffer.readi8(rotationOf, current:array())
		current = tiles:getn(current.x + Geometry.d4xField[rot + 1], current.y + Geometry.d4yField[rot + 1])
	end

	out:reverse()

	return out
end

function Astar.pathfind(a: any, b: any, c: any, d: any, e: any, f: any, g: any): Seq.Seq
	if type(a) == "table" then
		return search(a.x, a.y, b.x, b.y, c, Astar.manhattan, d)
	elseif g == nil then
		return search(a, b, c, d, e, Astar.manhattan, f)
	end
	return search(a, b, c, d, e, f, g)
end

return Astar
