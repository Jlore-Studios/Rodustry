--!strict
-- Rodustry: derived from Mindustry core/src/mindustry/graphics/g3d/PlanetGrid.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-18. Changes: arrays from 1 with Java's ids; the three pos overloads dispatch on their arguments.

-- TODO clean this up somehow
--
-- The translation:
-- - Java's arrays (a grid's tiles, corners and edges, and each one's own) are Luau arrays from 1: Java's tiles[i]
--   is tiles[i + 1], and every id and every index pos returns stays Java's, from 0 (CLAUDE.md, rule 3).
-- - pos(Ptile, Ptile), pos(Ptile, Corner) and pos(Corner, Corner) are one pos that tells them apart by their
--   fields: a Ptile has an edgeCount, a Corner hasn't.
-- - Mathf.pow(int, int) is Mathf.powInt. create is synchronized in Java, which a Luau thread needs no word for.
-- - The nested classes are PlanetGrid.Ptile, PlanetGrid.Corner and PlanetGrid.Edge, each its instances'
--   metatable; Ptile.empty is the shared static.
-- - The cache holds its grids until release, which ContentLoader.load calls once the planets have their meshes: Serpulo's,
--   of 7,292 tiles, takes some 25 MB, and nothing asks for it again. Those that something else holds stay in it.
local Mathf = require("../../arc/math/Mathf")
local Num = require("../../java/Num")
local Threads = require("../../arc/util/Threads")
local Vec3 = require("../../arc/math/geom/Vec3")

local f32 = Num.f32

local PlanetGrid = {}
PlanetGrid.__index = PlanetGrid

export type PlanetGrid = any

local Ptile = {}
Ptile.__index = Ptile
PlanetGrid.Ptile = Ptile

local Corner = {}
Corner.__index = Corner
PlanetGrid.Corner = Corner

local Edge = {}
Edge.__index = Edge
PlanetGrid.Edge = Edge

function Ptile.new(id: number, edgeCount: number): any
	local self = setmetatable({}, Ptile) :: any
	self.id = id
	self.edgeCount = edgeCount
	self.tiles = table.create(edgeCount)
	self.corners = table.create(edgeCount)
	self.edges = table.create(edgeCount)
	self.v = Vec3.new()
	return self
end

function Ptile.toString(self: any): string
	return "Ptile{" .. "id=" .. self.id .. " " .. tostring(self.v) .. "}"
end

Ptile.__tostring = Ptile.toString

Ptile.empty = Ptile.new(0, 0)

function Corner.new(id: number): any
	local self = setmetatable({}, Corner) :: any
	self.id = id
	self.tiles = table.create(3)
	self.corners = table.create(3)
	self.edges = table.create(3)
	self.v = Vec3.new()
	return self
end

function Edge.new(id: number): any
	local self = setmetatable({}, Edge) :: any
	self.id = id
	self.tiles = table.create(2)
	self.corners = table.create(2)
	return self
end

local cache: { [number]: any } = setmetatable({}, { __mode = "v" }) :: any
local held: { [number]: any } = {}

local x = f32(-0.525731112119133606)
local z = f32(-0.850650808352039932)

local iTiles = {
	Vec3.new(-x, 0, z),
	Vec3.new(x, 0, z),
	Vec3.new(-x, 0, -z),
	Vec3.new(x, 0, -z),
	Vec3.new(0, z, x),
	Vec3.new(0, z, -x),
	Vec3.new(0, -z, x),
	Vec3.new(0, -z, -x),
	Vec3.new(z, x, 0),
	Vec3.new(-z, x, 0),
	Vec3.new(z, -x, 0),
	Vec3.new(-z, -x, 0),
}

local iTilesP = {
	{ 9, 4, 1, 6, 11 },
	{ 4, 8, 10, 6, 0 },
	{ 11, 7, 3, 5, 9 },
	{ 2, 7, 10, 8, 5 },
	{ 9, 5, 8, 1, 0 },
	{ 2, 3, 8, 4, 9 },
	{ 0, 1, 10, 7, 11 },
	{ 11, 6, 10, 3, 2 },
	{ 5, 3, 10, 1, 4 },
	{ 2, 5, 4, 0, 11 },
	{ 3, 7, 6, 1, 8 },
	{ 7, 2, 9, 0, 6 },
}

local function tileCount(size: number): number
	return 10 * Mathf.powInt(3, size) + 2
end

local function cornerCount(size: number): number
	return 20 * Mathf.powInt(3, size)
end

local function edgeCount(size: number): number
	return 30 * Mathf.powInt(3, size)
end

PlanetGrid.tileCount = tileCount
PlanetGrid.cornerCount = cornerCount
PlanetGrid.edgeCount = edgeCount

-- pos(Ptile, Ptile), pos(Ptile, Corner) and pos(Corner, Corner): the first's index of the second, or -1.
local function pos(a: any, b: any): number
	if a.edgeCount ~= nil then
		local list = if b.edgeCount ~= nil then a.tiles else a.corners
		for i = 0, a.edgeCount - 1 do
			if list[i + 1] == b then
				return i
			end
		end
	else
		for i = 0, 2 do
			if a.corners[i + 1] == b then
				return i
			end
		end
	end
	return -1
end

PlanetGrid.pos = pos

local function addCorner(id: number, grid: any, t1: number, t2: number, t3: number)
	local c = grid.corners[id + 1]
	local t = { grid.tiles[t1 + 1], grid.tiles[t2 + 1], grid.tiles[t3 + 1] }
	c.v:set(t[1].v):add(t[2].v):add(t[3].v):nor()
	for i = 0, 2 do
		t[i + 1].corners[pos(t[i + 1], t[(i + 2) % 3 + 1]) + 1] = c
		c.tiles[i + 1] = t[i + 1]
	end
end

PlanetGrid.addCorner = addCorner

local function addEdge(id: number, grid: any, t1: number, t2: number)
	local e = grid.edges[id + 1]
	local t = { grid.tiles[t1 + 1], grid.tiles[t2 + 1] }
	local c = {
		grid.corners[t[1].corners[pos(t[1], t[2]) + 1].id + 1],
		grid.corners[t[1].corners[(pos(t[1], t[2]) + 1) % t[1].edgeCount + 1].id + 1],
	}
	for i = 0, 1 do
		t[i + 1].edges[pos(t[i + 1], t[(i + 1) % 2 + 1]) + 1] = e
		e.tiles[i + 1] = t[i + 1]
		c[i + 1].edges[pos(c[i + 1], c[(i + 1) % 2 + 1]) + 1] = e
		e.corners[i + 1] = c[i + 1]
	end
end

PlanetGrid.addEdge = addEdge

-- this is protected so if you want to make strange grids you should know what you're doing.
function PlanetGrid.new(size: number): PlanetGrid
	local self = setmetatable({}, PlanetGrid) :: any
	self.size = size

	local tiles, corners, edges = tileCount(size), cornerCount(size), edgeCount(size)
	self.tiles = table.create(tiles)
	for i = 0, tiles - 1 do
		Threads.rest()
		self.tiles[i + 1] = Ptile.new(i, if i < 12 then 5 else 6)
	end

	self.corners = table.create(corners)
	for i = 0, corners - 1 do
		Threads.rest()
		self.corners[i + 1] = Corner.new(i)
	end

	self.edges = table.create(edges)
	for i = 0, edges - 1 do
		Threads.rest()
		self.edges[i + 1] = Edge.new(i)
	end
	return self
end

function PlanetGrid.create(size: number): PlanetGrid
	-- cache grids between calls, since only ~5 different grids total are needed
	if size < 10 and cache[size + 1] ~= nil then
		return cache[size + 1]
	end

	local result: any
	if size == 0 then
		result = PlanetGrid.initialGrid()
	else
		result = PlanetGrid.subdividedGrid(PlanetGrid.create(size - 1))
	end

	-- store grid in cache
	if size < 10 then
		cache[size + 1] = result
		held[size + 1] = result
	end

	return result
end

-- Lets go of the grids that nobody else holds.
function PlanetGrid.release()
	table.clear(held)
end

function PlanetGrid.initialGrid(): PlanetGrid
	local grid: any = PlanetGrid.new(0)

	for _, t in grid.tiles do
		t.v = iTiles[t.id + 1]
		for k = 0, 4 do
			t.tiles[k + 1] = grid.tiles[iTilesP[t.id + 1][k + 1] + 1]
		end
	end
	for i = 0, 4 do
		addCorner(i, grid, 0, iTilesP[1][(i + 4) % 5 + 1], iTilesP[1][i + 1])
	end
	for i = 0, 4 do
		addCorner(i + 5, grid, 3, iTilesP[4][(i + 4) % 5 + 1], iTilesP[4][i + 1])
	end
	addCorner(10, grid, 10, 1, 8)
	addCorner(11, grid, 1, 10, 6)
	addCorner(12, grid, 6, 10, 7)
	addCorner(13, grid, 6, 7, 11)
	addCorner(14, grid, 11, 7, 2)
	addCorner(15, grid, 11, 2, 9)
	addCorner(16, grid, 9, 2, 5)
	addCorner(17, grid, 9, 5, 4)
	addCorner(18, grid, 4, 5, 8)
	addCorner(19, grid, 4, 8, 1)

	-- add corners to corners
	for _, c in grid.corners do
		for k = 0, 2 do
			c.corners[k + 1] = c.tiles[k + 1].corners[(pos(c.tiles[k + 1], c) + 1) % 5 + 1]
		end
	end
	-- new edges
	local nextEdge = 0
	for _, t in grid.tiles do
		for k = 0, 4 do
			if t.edges[k + 1] == nil then
				addEdge(nextEdge, grid, t.id, iTilesP[t.id + 1][k + 1])
				nextEdge += 1
			end
		end
	end
	return grid
end

function PlanetGrid.subdividedGrid(prev: any): PlanetGrid
	local grid: any = PlanetGrid.new(prev.size + 1)

	local prevTiles = #prev.tiles
	local prevCorners = #prev.corners

	-- old tiles
	for i = 0, prevTiles - 1 do
		Threads.rest()
		grid.tiles[i + 1].v = prev.tiles[i + 1].v
		for k = 0, grid.tiles[i + 1].edgeCount - 1 do
			grid.tiles[i + 1].tiles[k + 1] = grid.tiles[prev.tiles[i + 1].corners[k + 1].id + prevTiles + 1]
		end
	end
	-- old corners become tiles
	for i = 0, prevCorners - 1 do
		Threads.rest()
		grid.tiles[i + prevTiles + 1].v = prev.corners[i + 1].v
		for k = 0, 2 do
			grid.tiles[i + prevTiles + 1].tiles[2 * k + 1] =
				grid.tiles[prev.corners[i + 1].corners[k + 1].id + prevTiles + 1]
			grid.tiles[i + prevTiles + 1].tiles[2 * k + 2] = grid.tiles[prev.corners[i + 1].tiles[k + 1].id + 1]
		end
	end
	-- new corners
	local nextCorner = 0
	for _, n in prev.tiles do
		Threads.rest()
		local t = grid.tiles[n.id + 1]
		for k = 0, t.edgeCount - 1 do
			addCorner(nextCorner, grid, t.id, t.tiles[(k + t.edgeCount - 1) % t.edgeCount + 1].id, t.tiles[k + 1].id)
			nextCorner += 1
		end
	end
	-- connect corners
	for _, c in grid.corners do
		Threads.rest()
		for k = 0, 2 do
			c.corners[k + 1] = c.tiles[k + 1].corners[(pos(c.tiles[k + 1], c) + 1) % c.tiles[k + 1].edgeCount + 1]
		end
	end
	-- new edges
	local nextEdge = 0
	for _, t in grid.tiles do
		Threads.rest()
		for k = 0, t.edgeCount - 1 do
			if t.edges[k + 1] == nil then
				addEdge(nextEdge, grid, t.id, t.tiles[k + 1].id)
				nextEdge += 1
			end
		end
	end

	return grid
end

return PlanetGrid
