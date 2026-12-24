--!strict
-- Rodustry: original file (GPL-3.0).
-- Hex PvP's grid: where each hex's middle tile is, and whose hex a tile is in. A tile belongs to the nearest middle, the
-- same rule Rules.polygonCoreProtection has for cores, so that a hex is what its core protects.
local HexConfig = require("./HexConfig")

local HexGrid = {}
HexGrid.__index = HexGrid

export type HexGrid = typeof(setmetatable(
	{} :: {
		-- The map's size in tiles, on both sides.
		size: number,
		-- How many hexes there are. Their indices go from 0: the middle one, then ring by ring.
		count: number,
		-- The middle tiles, of the hexes and then of one more ring around them, which is wall. From 1: hex h is at h + 1.
		xs: { number },
		ys: { number },
		-- How far a hex's tiles are from its middle at most, in x and in y.
		reach: number,
		-- For each square of SQUARE by SQUARE tiles, row by row, the middles that are nearest or next nearest to a tile in it.
		near: { { number } },
		across: number,
	},
	HexGrid
))

local SQUARE = 16

-- The steps from a hex to its six neighbours, in axial coordinates, in turning order.
local STEPS = { { 1, 0 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { 0, -1 }, { 1, -1 } }

-- The middles that can be nearest or next nearest to a tile of a square, in their order: two others are nearer to all of the
-- square than any that is left out, however the tile lies.
local function around(xs: { number }, ys: { number }, left: number, top: number): { number }
	local right, bottom = left + SQUARE, top + SQUARE
	local first, second = math.huge, math.huge
	for i, x in xs do
		local dx, dy = math.max(x - left, right - x), math.max(ys[i] - top, bottom - ys[i])
		local furthest = dx * dx + dy * dy
		if furthest < first then
			first, second = furthest, first
		elseif furthest < second then
			second = furthest
		end
	end
	local out = {}
	for i, x in xs do
		local dx, dy = math.max(left - x, 0, x - right), math.max(top - ys[i], 0, ys[i] - bottom)
		if dx * dx + dy * dy <= second then
			table.insert(out, i)
		end
	end
	return out
end

function HexGrid.new(config: HexConfig.HexConfig): HexGrid
	local spacing, rings = config.spacing, config.rings
	local rise = spacing * math.sqrt(3) / 2
	-- From the middle tile to the far corner of the last ring's hexes, whose middles are `rings` steps away.
	local reach = math.ceil(rings * spacing + spacing / math.sqrt(3)) + config.border
	local xs, ys = {}, {}
	local function add(q: number, r: number)
		table.insert(xs, reach + math.round(spacing * (q + r / 2)))
		table.insert(ys, reach + math.round(rise * r))
	end

	add(0, 0)
	local count = 1
	for ring = 1, rings + 1 do
		if ring == rings + 1 then
			count = #xs
		end
		-- Start `ring` steps out one way, and walk each of the ring's six sides.
		local q, r = STEPS[5][1] * ring, STEPS[5][2] * ring
		for _, step in STEPS do
			for _ = 1, ring do
				add(q, r)
				q += step[1]
				r += step[2]
			end
		end
	end

	-- A hex's corner is spacing / sqrt(3) from its middle, and every middle is rounded, to half a tile off in x and in y.
	local corner = math.ceil(spacing / math.sqrt(3)) + 2
	local size = reach * 2 + 1
	local across, near = math.ceil(size / SQUARE), {}
	for row = 0, across - 1 do
		for column = 0, across - 1 do
			table.insert(near, around(xs, ys, column * SQUARE, row * SQUARE))
		end
	end
	return table.freeze(
		setmetatable(
			{ size = size, count = count, xs = xs, ys = ys, reach = corner, near = near, across = across },
			HexGrid
		)
	)
end

-- The indices from 1, in xs and ys, of the middle nearest to a tile and of the next nearest, and the two distances
-- squared. Of two as near, the first is nearer.
function HexGrid.nearest(self: HexGrid, x: number, y: number): (number, number, number, number)
	local first, second = 0, 0
	local firstDst, secondDst = math.huge, math.huge
	local xs, ys = self.xs, self.ys
	-- All of them for a tile that isn't on the map.
	local column, row = x // SQUARE, y // SQUARE
	local near = if column >= 0 and column < self.across then self.near[row * self.across + column + 1] else nil
	for k = 1, if near ~= nil then #near else #xs do
		local i = if near ~= nil then near[k] else k
		local dx, dy = x - xs[i], y - ys[i]
		local dst = dx * dx + dy * dy
		if dst < firstDst then
			second, secondDst = first, firstDst
			first, firstDst = i, dst
		elseif dst < secondDst then
			second, secondDst = i, dst
		end
	end
	return first, second, firstDst, secondDst
end

-- The hex a tile is in, or -1 outside them.
function HexGrid.hexAt(self: HexGrid, x: number, y: number): number
	local first = self:nearest(x, y)
	return if first <= self.count then first - 1 else -1
end

-- A hex's middle tile.
function HexGrid.middle(self: HexGrid, hex: number): (number, number)
	return self.xs[hex + 1], self.ys[hex + 1]
end

return HexGrid
