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
	},
	HexGrid
))

-- The steps from a hex to its six neighbours, in axial coordinates, in turning order.
local STEPS = { { 1, 0 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { 0, -1 }, { 1, -1 } }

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
	return table.freeze(
		setmetatable({ size = reach * 2 + 1, count = count, xs = xs, ys = ys, reach = corner }, HexGrid)
	)
end

-- The indices from 1, in xs and ys, of the middle nearest to a tile and of the next nearest, and the two distances
-- squared. Of two as near, the first is nearer.
function HexGrid.nearest(self: HexGrid, x: number, y: number): (number, number, number, number)
	local first, second = 0, 0
	local firstDst, secondDst = math.huge, math.huge
	local ys = self.ys
	for i, cx in self.xs do
		local dx, dy = x - cx, y - ys[i]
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
