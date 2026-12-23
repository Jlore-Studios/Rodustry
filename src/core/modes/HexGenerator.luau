--!strict
-- Rodustry: original file (GPL-3.0).
-- Hex PvP's map: walls with an opening between every two hexes, the ground, and in each hex the round's patches of ore,
-- sand, water and rock, turned by a multiple of 60 degrees. Everything comes from the Rand it is given.
local HexConfig = require("./HexConfig")
local HexGrid = require("./HexGrid")
local Mathf = require("../arc/math/Mathf")
local Rand = require("../arc/math/Rand")
local Simplex = require("../arc/util/noise/Simplex")
local Threads = require("../arc/util/Threads")

local HexGenerator = {}

type Spot = { x: number, y: number, radius: number, kind: string, block: any }

-- A round's patches, in tiles from a hex's middle: one in each of as many equal slices of the circle, in random order.
local function layout(config: HexConfig.HexConfig, rand: Rand.Rand, block: (string) -> any): { Spot }
	local patches: { HexConfig.Patch } = {}
	for _, patch in config.patches do
		for _ = 1, patch.count do
			table.insert(patches, patch)
		end
	end
	for i = #patches, 2, -1 do
		local other = rand:randomInt(i - 1) + 1
		patches[i], patches[other] = patches[other], patches[i]
	end

	local spots = {}
	local slice = 360 / #patches
	for i, patch in patches do
		local angle = (i - 1) * slice + rand:random(0, slice / 4)
		local dst = rand:random(config.patchNear, config.patchFar)
		table.insert(spots, {
			x = Mathf.cosDeg(angle) * dst,
			y = Mathf.sinDeg(angle) * dst,
			radius = patch.radius,
			kind = patch.kind,
			block = block(patch.block),
		})
	end
	return spots
end

-- Fills the tiles, which are grid.size by grid.size. block gives a block by its name.
function HexGenerator.generate(
	tiles: any,
	config: HexConfig.HexConfig,
	grid: HexGrid.HexGrid,
	rand: Rand.Rand,
	block: (string) -> any
)
	local floors = {}
	for i, name in config.floors do
		floors[i] = block(name)
	end
	local wall = block(config.wall)
	local spots = layout(config, rand, block)
	local turns = {}
	for i = 1, grid.count do
		turns[i] = rand:randomInt(5) * 60
	end
	local floorSeed, wobbleSeed = rand:randomInt(1000000), rand:randomInt(1000000)

	tiles:fill()
	for _, tile in tiles do
		local x, y = tile.x, tile.y
		if x == 0 then
			Threads.rest()
		end
		local first, second, firstDst, secondDst = grid:nearest(x, y)
		local noise = Simplex.noise2d(floorSeed, 3, 0.5, 1 / config.floorScale, x, y)
		noise = (noise - 0.5) * config.floorSpread + 0.5
		tile:setFloor(floors[math.clamp(math.floor(noise * #floors) + 1, 1, #floors)])

		if first > grid.count then
			tile:setBlock(wall)
			continue
		end

		-- How far the tile is from the line halfway between the two middles, and along it from the opening.
		local ax, ay, bx, by = grid.xs[first], grid.ys[first], grid.xs[second], grid.ys[second]
		local apart = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
		if (secondDst - firstDst) / (2 * apart) < config.wallThickness / 2 then
			local along = ((x - (ax + bx) / 2) * (by - ay) - (y - (ay + by) / 2) * (bx - ax)) / apart
			if second > grid.count or math.abs(along) > config.gapWidth / 2 then
				tile:setBlock(wall)
				continue
			end
		end

		-- The tile as it is before the hex's turn, so that every hex's patches have the same edges.
		local cos, sin = Mathf.cosDeg(turns[first]), Mathf.sinDeg(turns[first])
		local dx, dy = x - ax, y - ay
		local px, py = dx * cos + dy * sin, dy * cos - dx * sin
		local wobble = Simplex.noise2d(wobbleSeed, 2, 0.5, 1 / config.patchWobbleScale, px, py) * 2 - 1
		for _, spot in spots do
			local dst = math.sqrt((px - spot.x) ^ 2 + (py - spot.y) ^ 2) + wobble * config.patchWobble
			if dst <= spot.radius then
				if spot.kind == "ore" then
					tile:setOverlay(spot.block)
				elseif spot.kind == "floor" then
					tile:setFloor(spot.block)
				else
					tile:setBlock(spot.block)
				end
				break
			end
		end
	end
end

return table.freeze(HexGenerator)
