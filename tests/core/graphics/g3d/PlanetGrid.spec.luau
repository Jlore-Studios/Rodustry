--!strict
-- Rodustry: original file (GPL-3.0).
-- PlanetGrid (src/core/graphics/g3d/PlanetGrid.luau) against what Mindustry built (data/upstream/vectors/
-- planetgrid.json, from tools/extract/Vectors.java): grids of sizes 0 to 3, every tile, corner and edge - its
-- vector to the bit, and its neighbours by id, in order. Then the cache, the counts and pos.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local calls = require("../../../calls")
local json = require("../../../../tools/json")
local PlanetGrid = require("../../../../src/core/graphics/g3d/PlanetGrid")

local vectors = json.decode(fs.readFile("data/upstream/vectors/planetgrid.json"))

local function sameVec(v: any, bits: { any }): boolean
	return calls.same(v.x, calls.float(bits[1]))
		and calls.same(v.y, calls.float(bits[2]))
		and calls.same(v.z, calls.float(bits[3]))
end

local function sameIds(items: { any }, ids: { any }): boolean
	if #items ~= #ids then
		return false
	end
	for i, item in items do
		if (if item == nil then -1 else item.id) ~= ids[i] then
			return false
		end
	end
	return true
end

return {
	["every grid is Java's, tile by tile"] = function()
		local failures = {}
		for _, want in vectors.grids do
			local grid = PlanetGrid.create(want.size)
			if #grid.tiles ~= #want.tiles or #grid.corners ~= #want.corners or #grid.edges ~= #want.edges then
				table.insert(
					failures,
					`size {want.size}: {#grid.tiles}/{#grid.corners}/{#grid.edges} of {#want.tiles}/{#want.corners}/{#want.edges}`
				)
				continue
			end
			for i, tile in want.tiles do
				local got = grid.tiles[i]
				if
					got.id ~= i - 1
					or not sameVec(got.v, tile.v)
					or not sameIds(got.tiles, tile.tiles)
					or not sameIds(got.corners, tile.corners)
					or not sameIds(got.edges, tile.edges)
					or got:toString() ~= tile.text
				then
					table.insert(failures, `size {want.size} tile {i - 1}`)
				end
			end
			for i, corner in want.corners do
				local got = grid.corners[i]
				if
					got.id ~= i - 1
					or not sameVec(got.v, corner.v)
					or not sameIds(got.tiles, corner.tiles)
					or not sameIds(got.corners, corner.corners)
					or not sameIds(got.edges, corner.edges)
				then
					table.insert(failures, `size {want.size} corner {i - 1}`)
				end
			end
			for i, edge in want.edges do
				local got = grid.edges[i]
				if got.id ~= i - 1 or not sameIds(got.tiles, edge.tiles) or not sameIds(got.corners, edge.corners) then
					table.insert(failures, `size {want.size} edge {i - 1}`)
				end
			end
		end
		assert.equal(#failures, 0, table.concat(failures, "\n"))

		local empty = PlanetGrid.Ptile.empty
		assert.equal(empty.id, vectors.empty.id)
		assert.equal(empty.edgeCount, vectors.empty.edgeCount)
		assert.truthy(sameVec(empty.v, vectors.empty.v))
		assert.equal(empty:toString(), vectors.empty.text)
		assert.equal(tostring(empty), vectors.empty.text)
	end,

	["create caches, the counts grow by threes, and pos finds a neighbour"] = function()
		assert.truthy(PlanetGrid.create(2) == PlanetGrid.create(2))
		assert.truthy(PlanetGrid.create(1) ~= PlanetGrid.create(2))
		assert.equal(PlanetGrid.tileCount(0), 12)
		assert.equal(PlanetGrid.tileCount(3), 272)
		assert.equal(PlanetGrid.cornerCount(2), 180)
		assert.equal(PlanetGrid.edgeCount(2), 270)

		local grid = PlanetGrid.create(1)
		local tile = grid.tiles[1]
		assert.equal(tile.id, 0)
		assert.equal(tile.edgeCount, 5)
		assert.equal(grid.tiles[13].edgeCount, 6)
		assert.equal(PlanetGrid.pos(tile, tile.tiles[1]), 0)
		assert.equal(PlanetGrid.pos(tile, tile.tiles[#tile.tiles]), #tile.tiles - 1)
		assert.equal(PlanetGrid.pos(tile, tile.corners[2]), 1)
		local corner = tile.corners[1]
		assert.equal(PlanetGrid.pos(corner, corner.corners[3]), 2)
		assert.equal(PlanetGrid.pos(tile, PlanetGrid.Ptile.new(999, 5)), -1)
		assert.equal(PlanetGrid.pos(corner, PlanetGrid.Corner.new(999)), -1)

		-- A bare grid, as the protected constructor makes one: tiles with no neighbours yet.
		local bare = PlanetGrid.new(0)
		assert.equal(bare.size, 0)
		assert.equal(#bare.tiles, 12)
		assert.equal(bare.tiles[1].tiles[1], nil)
		-- Subdividing it by hand reaches the size 1 grid, as create does.
		local subdivided = PlanetGrid.subdividedGrid(PlanetGrid.initialGrid())
		assert.equal(subdivided.size, 1)
		assert.equal(#subdivided.tiles, 32)
	end,
}
