--!strict
-- Rodustry: original file (GPL-3.0).
-- Which chunks of the floor to bake, keep and drop. The floor is baked to one image per chunk of CHUNK by CHUNK tiles
-- (upstream's FloorRenderer caches it by the same size), a few chunks a frame, the ones nearest the camera first.
local ChunkGrid = {}
ChunkGrid.__index = ChunkGrid

-- Tiles to a chunk's side.
ChunkGrid.CHUNK = 30
local CHUNK = ChunkGrid.CHUNK
local TILE = 8
local SIZE = CHUNK * TILE

export type Chunk = {
	x: number,
	y: number,
	-- Whether its image is out of date, or was never made.
	dirty: boolean,
	baked: boolean,
	-- The last frame it was on the screen.
	seen: number,
	-- What its image counts toward the limit: 1 for one as sharp as can be.
	weight: number,
}

export type ChunkGrid = typeof(setmetatable(
	{} :: {
		-- The map's size, in chunks.
		width: number,
		height: number,
		chunks: { [number]: Chunk },
		-- The chunks with an image, the ones a memory limit counts.
		baked: { Chunk },
		-- How many images to keep, at most, when some are off the screen, by their weight, and what those there are weigh.
		limit: number,
		weight: number,
		frame: number,
	},
	ChunkGrid
))

-- A grid for a map of so many tiles, which keeps at most limit images.
function ChunkGrid.new(tilesWide: number, tilesHigh: number, limit: number): ChunkGrid
	return setmetatable({
		width = math.ceil(tilesWide / CHUNK),
		height = math.ceil(tilesHigh / CHUNK),
		chunks = {},
		baked = {},
		limit = limit,
		weight = 0,
		frame = 0,
	}, ChunkGrid)
end

-- The chunk at x, y, in chunks from 0.
function ChunkGrid.at(self: ChunkGrid, x: number, y: number): Chunk
	local key = y * self.width + x
	local chunk = self.chunks[key]
	if chunk == nil then
		chunk = { x = x, y = y, dirty = true, baked = false, seen = -1, weight = 1 }
		self.chunks[key] = chunk
	end
	return chunk
end

-- Marks a chunk whose image is out of date.
function ChunkGrid.mark(self: ChunkGrid, x: number, y: number)
	self:at(x, y).dirty = true
end

-- Says what a chunk's image counts toward the limit.
function ChunkGrid.weigh(self: ChunkGrid, chunk: Chunk, weight: number)
	if chunk.baked then
		self.weight += weight - chunk.weight
	end
	chunk.weight = weight
end

-- Marks the chunks whose image shows a tile: its own, and a neighbor when the tile is on the edge between them, since
-- floors blend over their edges.
function ChunkGrid.markTile(self: ChunkGrid, tileX: number, tileY: number)
	for cy = math.max(0, (tileY - 1) // CHUNK), math.min(self.height - 1, (tileY + 1) // CHUNK) do
		for cx = math.max(0, (tileX - 1) // CHUNK), math.min(self.width - 1, (tileX + 1) // CHUNK) do
			local chunk = self.chunks[cy * self.width + cx]
			if chunk ~= nil then
				chunk.dirty = true
			end
		end
	end
end

-- A chunk's center, in world units. A tile's sprite is centered on its position, so the chunk starts half a tile before
-- its first tile's.
function ChunkGrid.center(chunk: Chunk): (number, number)
	return chunk.x * SIZE + SIZE / 2 - TILE / 2, chunk.y * SIZE + SIZE / 2 - TILE / 2
end

-- The first and the last chunk of the map in a box in world units: x1, y1, x2, y2. None if one is less than the other.
function ChunkGrid.box(
	self: ChunkGrid,
	left: number,
	bottom: number,
	right: number,
	top: number
): (number, number, number, number)
	return math.max(0, (left + TILE / 2) // SIZE),
		math.max(0, (bottom + TILE / 2) // SIZE),
		math.min(self.width - 1, (right + TILE / 2) // SIZE),
		math.min(self.height - 1, (top + TILE / 2) // SIZE)
end

-- One frame: the chunks to bake now, at most budget of them, and the ones whose images to drop. Bake and drop them all:
-- they are marked as done. The view is a box in world units. drawn says whether there is something to bake of a chunk yet: one that
-- has nothing waits, and takes no other's turn. All have without it.
function ChunkGrid.update(
	self: ChunkGrid,
	left: number,
	bottom: number,
	right: number,
	top: number,
	budget: number,
	drawn: ((chunk: Chunk) -> boolean)?
): ({ Chunk }, { Chunk })
	self.frame += 1
	local frame = self.frame
	local wanted: { Chunk } = {}
	local x1, y1, x2, y2 = self:box(left, bottom, right, top)
	for y = y1, y2 do
		for x = x1, x2 do
			local chunk = self:at(x, y)
			chunk.seen = frame
			if chunk.dirty and (drawn == nil or drawn(chunk)) then
				table.insert(wanted, chunk)
			end
		end
	end

	-- The nearest first, one with no image before one that is only out of date.
	local middleX, middleY = (left + right) / 2, (bottom + top) / 2
	local function distance(chunk: Chunk): number
		local x, y = ChunkGrid.center(chunk)
		return (x - middleX) ^ 2 + (y - middleY) ^ 2
	end
	table.sort(wanted, function(a, b)
		if a.baked ~= b.baked then
			return not a.baked
		end
		local da, db = distance(a), distance(b)
		if da ~= db then
			return da < db
		end
		return a.y * self.width + a.x < b.y * self.width + b.x
	end)

	local bake: { Chunk } = {}
	for i = 1, math.min(budget, #wanted) do
		local chunk = wanted[i]
		chunk.dirty = false
		if not chunk.baked then
			chunk.baked = true
			self.weight += chunk.weight
			table.insert(self.baked, chunk)
		end
		table.insert(bake, chunk)
	end

	-- Over the limit, the ones seen the longest ago go, but never one on the screen.
	local drop: { Chunk } = {}
	if self.weight > self.limit then
		table.sort(self.baked, function(a, b)
			if a.seen ~= b.seen then
				return a.seen < b.seen
			end
			return a.y * self.width + a.x < b.y * self.width + b.x
		end)
		while self.weight > self.limit and #self.baked > 0 and self.baked[1].seen < frame do
			local chunk = table.remove(self.baked, 1) :: Chunk
			chunk.baked = false
			chunk.dirty = true
			self.weight = if #self.baked == 0 then 0 else self.weight - chunk.weight
			table.insert(drop, chunk)
		end
	end
	return bake, drop
end

return ChunkGrid
