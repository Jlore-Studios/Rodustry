--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/world/Tiles.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: Java's long[] tmp states are Luau buffers, 8 bytes an entry; a host may rest between rows (Threads.rest).

-- A tile container.
--
-- Where the port differs from Java:
-- - A long is two unsigned 32-bit halves (Long): getTmpFloorState and getTmpBlockState return hi, lo, and
--   setTmpFloorState and setTmpBlockState take pos, hi, lo. Each state's long array is a Luau buffer, 8 bytes an
--   entry, zeroed on creation as Java's new long[] is; a state never set reads back 0, 0.
-- - iterator() is TileIterator's: hasNext, next and remove, which removes the item next last returned. A for loop
--   over the Tiles (__iter, below) is the for-each loop.
local Num = require("../java/Num")
local Point2 = require("../arc/math/geom/Point2")
local Threads = require("../arc/util/Threads")
local Tile = require("./Tile")
local Zones = require("../entities/Zones")

local int32 = Num.int32
-- Vars.tilesize
local TILE = 8

local Tiles = {}
Tiles.__index = Tiles

type Fields = {
	-- The grid's width and height, in tiles. Ints.
	width: number,
	height: number,
	-- Java's Tile[], from 1 here: array[i + 1] is Java's array[i].
	array: { any },
	-- Java's Puddle[] and Fire[], from 1 here.
	puddles: { any },
	fires: { any },
	-- how many fires there are, and how many in each of the squares by which turrets wait for them (Zones.luau)
	burning: number,
	burns: { [number]: number },
	-- Java's long[] tmp states, 8 bytes an entry, or nil until first set.
	tmpFloorState: buffer?,
	tmpBlockState: buffer?,
	-- Not Java's: what the map's writing says of the tiles, from when it is kept (MapBytes), or nil.
	kept: any,
}

export type Tiles = typeof(setmetatable({} :: Fields, Tiles))

function Tiles.new(width: number, height: number): Tiles
	local size = int32(width) * int32(height)
	return setmetatable(
		{
			width = int32(width),
			height = int32(height),
			array = table.create(size),
			-- Few tiles have any: no room is made for the others.
			puddles = {},
			fires = {},
			burning = 0,
			burns = {},
			tmpFloorState = nil,
			tmpBlockState = nil,
			kept = nil,
		} :: Fields,
		Tiles
	)
end

local function stateSize(self: Tiles): number
	return self.width * self.height * 8
end

local function stateBuffer(self: Tiles, which: "floor" | "block"): buffer
	local size = stateSize(self)
	local current = if which == "floor" then self.tmpFloorState else self.tmpBlockState
	if current ~= nil and buffer.len(current) == size then
		return current
	end
	local fresh = buffer.create(size)
	if which == "floor" then
		self.tmpFloorState = fresh
	else
		self.tmpBlockState = fresh
	end
	return fresh
end

local function getState(self: Tiles, which: "floor" | "block", pos: number): (number, number)
	local current = if which == "floor" then self.tmpFloorState else self.tmpBlockState
	if current == nil then
		return 0, 0
	end
	return buffer.readu32(current, pos * 8 + 4), buffer.readu32(current, pos * 8)
end

local function setState(self: Tiles, which: "floor" | "block", pos: number, hi: number, lo: number)
	local current = stateBuffer(self, which)
	buffer.writeu32(current, pos * 8, lo)
	buffer.writeu32(current, pos * 8 + 4, hi)
end

function Tiles.getTmpFloorState(self: Tiles, pos: number): (number, number)
	return getState(self, "floor", pos)
end

function Tiles.setTmpFloorState(self: Tiles, pos: number, hi: number, lo: number)
	setState(self, "floor", pos, hi, lo)
end

function Tiles.getTmpBlockState(self: Tiles, pos: number): (number, number)
	return getState(self, "block", pos)
end

function Tiles.setTmpBlockState(self: Tiles, pos: number, hi: number, lo: number)
	setState(self, "block", pos, hi, lo)
end

function Tiles.getPuddle(self: Tiles, pos: number): any
	return self.puddles[pos + 1]
end

function Tiles.setPuddle(self: Tiles, pos: number, p: any)
	self.puddles[pos + 1] = p
end

function Tiles.getFire(self: Tiles, pos: number): any
	return self.fires[pos + 1]
end

function Tiles.setFire(self: Tiles, pos: number, f: any)
	local was = self.fires[pos + 1]
	self.fires[pos + 1] = f
	if (f == nil) ~= (was == nil) then
		local count = if f == nil then -1 else 1
		self.burning += count
		Zones.lit(self.burns, pos % self.width * TILE, pos // self.width * TILE, count)
	end
end

function Tiles.each(self: Tiles, cons: (number, number) -> ())
	for x = 0, self.width - 1 do
		for y = 0, self.height - 1 do
			cons(x, y)
		end
	end
end

-- Fills this tile set with empty air tiles.
function Tiles.fill(self: Tiles)
	for i = 0, self.width * self.height - 1 do
		if i % self.width == 0 then
			Threads.rest()
		end
		self.array[i + 1] = Tile.new(i % self.width, math.floor(i / self.width))
	end
end

-- Sets a tile at a position; does not range-check. Use with caution.
function Tiles.set(self: Tiles, x: number, y: number, tile: any)
	self.array[y * self.width + x + 1] = tile
	if self.kept ~= nil then
		self.kept:touch(x, y)
	end
end

-- Sets a tile at a raw array position; used for fast iteration / 1-D for-loops.
function Tiles.seti(self: Tiles, i: number, tile: any)
	self.array[i + 1] = tile
	if self.kept ~= nil then
		self.kept:touch(i % self.width, i // self.width)
	end
end

-- Whether these coordinates are in bounds: in(x, y), which Luau keeps as a keyword, takes its parameters'
-- type as a suffix (CLAUDE.md, rule 3).
function Tiles.inInt(self: Tiles, x: number, y: number): boolean
	return x >= 0 and x < self.width and y >= 0 and y < self.height
end

-- A tile at coordinates, or nil if out of bounds.
function Tiles.get(self: Tiles, x: number, y: number): any
	if x < 0 or x >= self.width or y < 0 or y >= self.height then
		return nil
	end
	return self.array[y * self.width + x + 1]
end

-- A tile at coordinates; throws an exception if out of bounds.
function Tiles.getn(self: Tiles, x: number, y: number): any
	if x < 0 or x >= self.width or y < 0 or y >= self.height then
		error(`IllegalArgumentException: {x}, {y} out of bounds: width={self.width}, height={self.height}`, 2)
	end
	return self.array[y * self.width + x + 1]
end

-- A tile at coordinates, clamped.
function Tiles.getc(self: Tiles, x: number, y: number): any
	x = math.clamp(x, 0, self.width - 1)
	y = math.clamp(y, 0, self.height - 1)
	return self.array[y * self.width + x + 1]
end

-- A tile at an iteration index [0, width * height].
function Tiles.geti(self: Tiles, idx: number): any
	return self.array[idx + 1]
end

-- A tile at an int position (not equivalent to geti).
function Tiles.getp(self: Tiles, pos: number): any
	return self:get(Point2.x(pos), Point2.y(pos))
end

function Tiles.eachTile(self: Tiles, cons: (any) -> ())
	for i = 1, self.width * self.height do
		cons(self.array[i])
	end
end

-- Java's TileIterator, for code that walks the tiles with an Iterator: hasNext, next, and remove, which removes
-- the item next last returned. A for loop over the Tiles (__iter, below) is the for-each loop.
local TileIterator = {}
TileIterator.__index = TileIterator

type TileIterator = {
	tiles: Tiles,
	index: number,
}

function Tiles.iterator(self: Tiles): TileIterator
	return setmetatable({ tiles = self, index = 0 }, TileIterator) :: any
end

function TileIterator.hasNext(self: TileIterator): boolean
	return self.index < self.tiles.width * self.tiles.height
end

function TileIterator.next(self: TileIterator): any
	if self.index >= self.tiles.width * self.tiles.height then
		error(`NoSuchElementException: {self.index}`, 2)
	end
	self.index += 1
	return self.tiles.array[self.index]
end

function TileIterator.remove(_self: TileIterator)
	-- Java's Iterator.remove, which TileIterator doesn't override.
	error("UnsupportedOperationException", 2)
end

-- for _, tile in tiles: the whole grid in row order, as Java's for-each does.
Tiles.__iter = function(self: Tiles): () -> (number?, any)
	local size = self.width * self.height
	local index = 0
	return function()
		if index >= size then
			return nil, nil
		end
		index += 1
		return index - 1, self.array[index]
	end
end

return Tiles
