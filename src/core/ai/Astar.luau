--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/ai/Astar.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: the heuristics are functions; costs and rotations are buffers.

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
local GridBits = require("../arc/struct/GridBits")
local Num = require("../java/Num")
local Obj = require("../java/Obj")
local PQueue = require("../arc/struct/PQueue")
local Seq = require("../arc/struct/Seq")
local Structs = require("../arc/util/Structs")
local Threads = require("../arc/util/Threads")

local f32 = Num.f32
-- How many tiles to go on from between two calls of Threads.rest.
local REST = 128

export type DistanceHeuristic = (x1: number, y1: number, x2: number, y2: number) -> number
export type TileHeuristic = (tile: any, from: any) -> number

local Astar = {}

function Astar.manhattan(x1: number, y1: number, x2: number, y2: number): number
	return math.abs(x1 - x2) + math.abs(y1 - y2)
end

local out = Seq.new()
local queue = PQueue.new(200 * 200 // 4, function(_a: any, _b: any): number
	return 0
end)
local costs: buffer? = nil
local rotations: buffer? = nil
local rank: buffer? = nil

-- Vars, on first use: requiring it at load would run before the game state exists.
local varsModule: any = nil
local function world(): any
	if varsModule == nil then
		varsModule = (require :: any)("../Vars")
	end
	return varsModule.world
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

	local closed = GridBits.new(width, height)

	local cost = costs
	if cost == nil or buffer.len(cost) ~= width * height * 4 then
		cost = buffer.create(width * height * 4)
		costs = cost
	end
	local costOf = cost :: buffer
	buffer.fill(costOf, 0, 0)

	queue:clear()
	-- What upstream's comparator works out for both tiles each time, noted once: a tile's cost is set before it is added.
	local ranks = rank
	if ranks == nil or buffer.len(ranks) ~= width * height * 4 then
		ranks = buffer.create(width * height * 4)
		rank = ranks
	end
	local rankOf = ranks :: buffer
	local function add(tile: any, index: number)
		local cost_ = buffer.readf32(costOf, index * 4)
		buffer.writef32(rankOf, index * 4, f32(cost_ + f32(dh(tile.x, tile.y, finish.x, finish.y))))
		queue:add(tile)
	end
	queue.comparator = function(a: any, b: any): number
		local first = buffer.readf32(rankOf, (a.x + a.y * width) * 4)
		local second = buffer.readf32(rankOf, (b.x + b.y * width) * 4)
		return if first < second then -1 elseif first > second then 1 else Obj.compareTo(first, second)
	end
	add(start, start:array())
	local rotation = rotations
	if rotation == nil or buffer.len(rotation) ~= width * height then
		rotation = buffer.create(width * height)
		rotations = rotation
	end
	local rotationOf = rotation :: buffer

	local found, polled = false, 0
	while not queue:empty() do
		polled += 1
		if polled % REST == 0 then
			Threads.rest()
		end
		local next = queue:poll()
		local baseCost = buffer.readf32(costOf, next:array() * 4)
		if next == finish then
			found = true
			break
		end
		closed:set(next.x, next.y)
		for _, point in Geometry.d4Field do
			local newx, newy = next.x + point.x, next.y + point.y
			if Structs.inBounds(newx, newy, width, height) then
				local child = tiles:getn(newx, newy)
				-- Upstream asks this last, of three tiles in four in vain: what it is passable for and costs is dear.
				if not closed:get(child.x, child.y) and passable(child) then
					local newCost = f32(f32(th(child, next)) + baseCost)
					closed:set(child.x, child.y)
					local index = child:array()
					buffer.writei8(rotationOf, index, child:relativeTo(next.x, next.y))
					buffer.writef32(costOf, index * 4, newCost)
					add(child, index)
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
