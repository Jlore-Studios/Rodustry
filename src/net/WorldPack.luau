--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- The world that a player gets on joining, in half as many bytes as upstream's stream of it, and that stream again, to the byte.
-- So the server writes it by NetworkIO as ever and the client reads it by NetworkIO as ever: a save has nothing to do with this.
--
-- Nearly all of a world is what SaveVersion.writeMap writes, which zlib doesn't see through. So of that:
-- - the floors, the ores and the blocks are each a grid of kinds, coded by GridCoder. A building of several tiles is one square.
--   Upstream names its block again for each of its tiles;
-- - what the buildings write of themselves goes by the block and by how many bytes it is. Of those that have both alike, first come
--   the first bytes of all, then the second ones, and so on: zlib sees through one health after another, one rotation after another.
-- - the names of all content, by which a client tells the server's ids, are its own to the letter unless the world has content of its
--   own. A client that has said so (WorldPack.id) isn't sent them.
-- - a building's links are other buildings' places. They go as how far those are from it (NEAR): so two belts' bridges are alike.
--
-- A packet, whose first byte no packet of PacketCodec or EntityDeltas has:
--   u8 PACKET, varint the bytes of upstream's stream, varint how many of them are left out as names
--   varint the bytes of each of the three grids that follow: of the floors, the overlays and the blocks
--   and until the packet's end, deflated:
--   varint the bytes before the map, but for what is left out, and these
--   varint the bytes after the map, u16 its width, u16 its height
--   varint how many floors, u16 each one's id; the same of the overlays
--   varint how many kinds of block, for each u16 its id, u8 what follows it in the stream (KIND), u8 how many tiles wide it is
--   for each block that has buildings, in the order of their first one's center: varint the length of each of them
--   for each of these blocks, and for each length of its buildings in the order of the first: varint how many links, varint
--   where each is; then the buildings' bytes, column by column
--   the 7 bytes of each tile that has data of its own, column by column
--   the stream after the map.
local ByteArrayOutputStream = require("../core/java/ByteArrayOutputStream") :: any
local DataOutputStream = require("../core/java/DataOutputStream") :: any
local GridCoder = require("./GridCoder")
local SaveIO = require("../core/io/SaveIO") :: any
local Threads = require("../core/arc/util/Threads")
local Zlib = require("../core/java/Zlib")

local WorldPack = {}

WorldPack.PACKET = 252

-- KIND: what writeMap says of a tile after its block: whether it has a building, and data of its own. And whether it is the
-- building's center, for a kind that isn't a whole square.
local BUILDING, DATA, CENTER = 1, 4, 8
local DATA_BYTES = 7
-- A run in the stream has so many tiles after its first at most.
local RUN = 255

-- How far a link reaches at most to go as a distance, in tiles: nearly all do, and in a small world with more, numbers that are
-- none would count as links. NEAR stands for no distance, in x and in y. No tile is that far out.
local REACH, NEAR = 30, 0x7e80
-- With fewer buildings alike, links stay as they are.
local ALIKE = 4
-- After how many tiles or runs of the map packing has a place to rest.
local REST = 1024

--#region bytes

local function u16(data: buffer, at: number): number
	return bit32.byteswap(buffer.readu16(data, at)) // 65536
end

local function putU16(out: buffer, at: number, value: number)
	buffer.writeu16(out, at, bit32.byteswap(value) // 65536)
end

-- What grows as it is written.
type Out = { data: buffer, size: number }
-- What it begins with: so little that every world has it grow, a small one's in a spec too.
local START = 16

local function room(out: Out, size: number): number
	local at = out.size
	if at + size > buffer.len(out.data) then
		local more = buffer.create(math.max(at + size, buffer.len(out.data) * 2))
		buffer.copy(more, 0, out.data, 0, at)
		out.data = more
	end
	out.size = at + size
	return at
end

-- (room can make out.data another buffer, so it is asked first.)
local function putByte(out: Out, value: number)
	local at = room(out, 1)
	buffer.writeu8(out.data, at, value)
end

local function putVarint(out: Out, value: number)
	while value >= 128 do
		putByte(out, value % 128 + 128)
		value //= 128
	end
	putByte(out, value)
end

local function putBytes(out: Out, from: buffer, at: number, size: number)
	local to = room(out, size)
	buffer.copy(out.data, to, from, at, size)
end

-- The first `size` bytes.
local function exactly(from: buffer, size: number): buffer
	local exact = buffer.create(size)
	buffer.copy(exact, 0, from, 0, size)
	return exact
end

type In = { data: buffer, at: number }

local function takeVarint(input: In): number
	local value, scale = 0, 1
	while true do
		local byte = buffer.readu8(input.data, input.at)
		input.at += 1
		value += byte % 128 * scale
		if byte < 128 then
			return value
		end
		scale *= 128
		if scale > 2 ^ 35 then
			error("WorldPack: a number is too long", 0)
		end
	end
end

local function take(input: In, size: number): number
	local at = input.at
	input.at += size
	return at
end

-- `rows` of `size` bytes each as columns.
local function columns(from: buffer, fromAt: number, to: buffer, toAt: number, rows: number, size: number)
	for k = 0, size - 1 do
		Threads.rest()
		local at = fromAt + k
		for _ = 1, rows do
			buffer.writeu8(to, toAt, buffer.readu8(from, at))
			toAt += 1
			at += size
		end
	end
end

--#endregion
--#region links

-- Whether the four bytes at `at` are a tile's place near the building at x and y, as Point2.pack has it.
local function isNear(data: buffer, at: number, x: number, y: number): boolean
	return math.abs(u16(data, at) - x) <= REACH and math.abs(u16(data, at + 2) - y) <= REACH
end

local function isMark(value: number): boolean
	return value >= NEAR - REACH and value <= NEAR + REACH
end

-- Whether what stands `k` bytes into each of these buildings is a link in most of them, and different ones: then in all where
-- it is, its place is made its distance.
local function link(rows: buffer, size: number, k: number, cells: { number }, width: number): boolean
	local count = #cells
	local step = math.max(1, count // 16)
	local near, asked, same = 0, 0, true
	local first = buffer.readu32(rows, k)
	for i = 1, count, step do
		local at = (i - 1) * size + k
		asked += 1
		if isNear(rows, at, cells[i] % width, cells[i] // width) then
			near += 1
		elseif near * 2 + 8 < asked then
			return false
		end
		same = same and buffer.readu32(rows, at) == first
	end
	if near * 2 < asked or same then
		return false
	end
	for i = 1, count do
		local at = (i - 1) * size + k
		if isMark(u16(rows, at)) and isMark(u16(rows, at + 2)) then
			return false
		end
	end
	for i, cell in cells do
		local at = (i - 1) * size + k
		local x, y = cell % width, cell // width
		if isNear(rows, at, x, y) then
			putU16(rows, at, u16(rows, at) - x + NEAR)
			putU16(rows, at + 2, u16(rows, at + 2) - y + NEAR)
		end
	end
	return true
end

local function unlink(rows: buffer, size: number, k: number, cells: { number }, width: number)
	for i, cell in cells do
		local at = (i - 1) * size + k
		local x, y = u16(rows, at), u16(rows, at + 2)
		if isMark(x) and isMark(y) then
			putU16(rows, at, x - NEAR + cell % width)
			putU16(rows, at + 2, y - NEAR + cell // width)
		end
	end
end

--#endregion
--#region groups

-- The buildings of one block: their cells, and where their bytes are and how many.
type Group = { cells: { number }, at: { number }, sizes: { number } }

-- Those of a group that are alike in their size too, in the order of the first of each: the size, and which they are.
local function bySize(group: Group): { { size: number, which: { number } } }
	local all, of: { [number]: { size: number, which: { number } } } = {}, {}
	for i, size in group.sizes do
		local one = of[size]
		if one == nil then
			one = { size = size, which = {} }
			of[size] = one
			table.insert(all, one)
		end
		table.insert(one.which, i)
	end
	return all
end

local function cellsOf(group: Group, which: { number }): { number }
	local cells = table.create(#which)
	for i, k in which do
		cells[i] = group.cells[k]
	end
	return cells
end

--#endregion
--#region packing

-- The kinds of a grid, in the order they were met.
type Kinds = { of: { [number]: number }, list: { number } }

local function kindOf(kinds: Kinds, key: number): number
	local kind = kinds.of[key]
	if kind == nil then
		table.insert(kinds.list, key)
		kind = #kinds.list
		kinds.of[key] = kind
	end
	return kind
end

local function fillRun(cells: buffer, from: number, count: number, kind: number)
	for at = from * 2, (from + count - 1) * 2, 2 do
		buffer.writeu16(cells, at, kind)
	end
end

-- One of the three grids: its cells, how many are in a row, how many kinds there are and for the blocks how wide each is.
type Grid = { cells: buffer, width: number, kinds: number, squares: buffer? }

-- The grids that were packed last, and what became of them. Coding them is most of the work, and those of the next player who
-- joins are often the same: all three as a round begins with everybody, and the ground at any time.
export type Kept = { [number]: { grid: Grid, coded: buffer } }

local function same(a: buffer?, b: buffer?): boolean
	if a == nil or b == nil then
		return a == b
	end
	local size = buffer.len(a)
	if size ~= buffer.len(b) then
		return false
	end
	local words = size // 4 * 4
	for at = 0, words - 4, 4 do
		if at % 65536 == 0 then
			Threads.rest()
		end
		if buffer.readu32(a, at) ~= buffer.readu32(b, at) then
			return false
		end
	end
	for at = words, size - 1 do
		if buffer.readu8(a, at) ~= buffer.readu8(b, at) then
			return false
		end
	end
	return true
end

local function encode(kept: Kept?, which: number, grid: Grid): buffer
	local last = if kept ~= nil then kept[which] else nil
	if
		last ~= nil
		and last.grid.width == grid.width
		and last.grid.kinds == grid.kinds
		and same(last.grid.cells, grid.cells)
		and same(last.grid.squares, grid.squares)
	then
		return last.coded
	end
	local height = buffer.len(grid.cells) // 2 // grid.width
	local coded = GridCoder.encode(grid.cells, grid.width, height, grid.kinds, grid.squares)
	if kept ~= nil then
		kept[which] = { grid = grid, coded = coded }
	end
	return coded
end

-- What the stream says of the content just before the map, as this game would write it (writeContentHeader).
function WorldPack.names(): buffer
	local out = ByteArrayOutputStream.new()
	SaveIO.getSaveWriter():writeContentHeader(DataOutputStream.new(out))
	return out:toByteArray()
end

-- What stands for such names.
function WorldPack.id(names: buffer): string
	return `{buffer.len(names)}:{Zlib.adler32(names)}`
end

-- What a packet has of a stream from where the map begins, coded: the three grids, and the rest until the stream's end, which is
-- deflated with what comes before the map.
type Map = { rest: buffer, parts: { buffer } }

-- nil if the map isn't quite as writeMap writes it.
local function mapOf(raw: buffer, from: number, to: number, sizeOf: (block: number) -> number, kept: Kept?): Map?
	local width, height = u16(raw, from), u16(raw, from + 2)
	local count = width * height
	local at = from + 4

	-- The floors and the overlays.
	local floors, overlays = buffer.create(count * 2), buffer.create(count * 2)
	local floorKinds: Kinds, overlayKinds: Kinds = { of = {}, list = {} }, { of = {}, list = {} }
	local i, last, lastRun, steps = 0, -1, RUN, 0
	while i < count do
		steps += 1
		if steps % REST == 0 then
			Threads.rest()
		end
		local both, run = buffer.readu32(raw, at), buffer.readu8(raw, at + 4)
		if both == last and lastRun < RUN then
			return nil
		end
		last, lastRun = both, run
		fillRun(floors, i, run + 1, kindOf(floorKinds, u16(raw, at)))
		fillRun(overlays, i, run + 1, kindOf(overlayKinds, u16(raw, at + 2)))
		at += 5
		i += run + 1
	end

	-- The blocks: first what the stream has of each tile, a number for each kind of it (id * 16 + KIND).
	local tiles = buffer.create(count * 4)
	local order: { Group } = {}
	local groups: { [number]: Group } = {}
	local data: { number } = {}
	i, last, lastRun, steps = 0, -1, RUN, 0
	while i < count do
		steps += 1
		if steps % REST == 0 then
			Threads.rest()
		end
		local id, kind = u16(raw, at), buffer.readu8(raw, at + 2)
		at += 3
		if kind >= DATA then
			table.insert(data, at)
			at += DATA_BYTES
		end
		if kind == 0 then
			local run = buffer.readu8(raw, at)
			at += 1
			if id == last and lastRun < RUN then
				return nil
			end
			last, lastRun = id, run
			for k = i, i + run do
				buffer.writeu32(tiles, k * 4, id * 16)
			end
			i += run + 1
			continue
		end
		last = -1
		if kind % 2 == BUILDING then
			local center = buffer.readu8(raw, at) ~= 0
			at += 1
			if center then
				kind += CENTER
				local size = bit32.byteswap(buffer.readu32(raw, at))
				local group = groups[id]
				if group == nil then
					group = { cells = {}, at = {}, sizes = {} }
					groups[id] = group
					table.insert(order, group)
				end
				table.insert(group.cells, i)
				table.insert(group.at, at + 4)
				table.insert(group.sizes, size)
				at += 4 + size
			end
		end
		buffer.writeu32(tiles, i * 4, id * 16 + kind)
		i += 1
	end
	if at ~= to then
		return nil
	end

	-- Then the grid, with each whole building as one square: its key is its id * 16 + BUILDING, and its size apart. Should two of a
	-- block lie over each other, neither has the other's center, and where both are, they say the same.
	local blocks = buffer.create(count * 2)
	local blockKinds: Kinds = { of = {}, list = {} }
	local widths: { number } = {}
	for cell = 0, count - 1 do
		if cell % REST == 0 then
			Threads.rest()
		end
		if buffer.readu16(blocks, cell * 2) ~= 0 then
			continue
		end
		local key = buffer.readu32(tiles, cell * 4)
		local size = 1
		if key % 16 == BUILDING then
			size = sizeOf(key // 16)
			local x, y, middle = cell % width, cell // width, (size - 1) // 2
			local whole = size > 1 and x + size <= width and y + size <= height
			for k = 0, if whole then size * size - 1 else -1 do
				local other = cell + k // size * width + k % size
				local is = if k == middle * size + middle then key + CENTER else key
				if buffer.readu32(tiles, other * 4) ~= is then
					whole = false
					break
				end
			end
			size = if whole then size else 1
		elseif key % 16 == BUILDING + CENTER and sizeOf(key // 16) == 2 then
			-- The center of a square of two is its first tile.
			local x, y = cell % width, cell // width
			local other = key - CENTER
			if
				x + 2 <= width
				and y + 2 <= height
				and buffer.readu32(tiles, (cell + 1) * 4) == other
				and buffer.readu32(tiles, (cell + width) * 4) == other
				and buffer.readu32(tiles, (cell + width + 1) * 4) == other
			then
				key, size = other, 2
			end
		end
		local kind = kindOf(blockKinds, key * 256 + size)
		widths[kind] = size
		for other = cell, cell + (size - 1) * width, width do
			fillRun(blocks, other, size, kind)
		end
	end
	if math.max(#floorKinds.list, #overlayKinds.list, #blockKinds.list) > GridCoder.MOST then
		return nil
	end

	local out: Out = { data = buffer.create(START), size = 0 }
	putVarint(out, buffer.len(raw) - to)
	local head = room(out, 4)
	putU16(out.data, head, width)
	putU16(out.data, head + 2, height)
	for _, kinds in { floorKinds, overlayKinds } do
		putVarint(out, #kinds.list)
		for _, id in kinds.list do
			local to2 = room(out, 2)
			putU16(out.data, to2, id)
		end
	end
	putVarint(out, #blockKinds.list)
	for _, key in blockKinds.list do
		local to4 = room(out, 4)
		putU16(out.data, to4, key // 4096)
		buffer.writeu8(out.data, to4 + 2, key // 256 % 16)
		buffer.writeu8(out.data, to4 + 3, key % 256)
	end
	for _, group in order do
		for _, size in group.sizes do
			putVarint(out, size)
		end
	end
	for _, group in order do
		for _, alike in bySize(group) do
			local size, number = alike.size, #alike.which
			local rows = buffer.create(size * number)
			for k, which in alike.which do
				buffer.copy(rows, (k - 1) * size, raw, group.at[which], size)
			end
			local links: { number } = {}
			if number >= ALIKE then
				local cells = cellsOf(group, alike.which)
				local k = 0
				while k + 4 <= size do
					Threads.rest()
					if link(rows, size, k, cells, width) then
						table.insert(links, k)
						k += 4
					else
						k += 1
					end
				end
			end
			putVarint(out, #links)
			for _, k in links do
				putVarint(out, k)
			end
			local to4 = room(out, size * number)
			columns(rows, 0, out.data, to4, number, size)
		end
	end
	for k = 0, DATA_BYTES - 1 do
		for _, where in data do
			putByte(out, buffer.readu8(raw, where + k))
		end
	end
	putBytes(out, raw, to, buffer.len(raw) - to)

	local squares = buffer.create(#widths + 1)
	for kind, size in widths do
		buffer.writeu8(squares, kind, size)
	end
	local parts = {
		encode(kept, 1, { cells = floors, width = width, kinds = #floorKinds.list }),
		encode(kept, 2, { cells = overlays, width = width, kinds = #overlayKinds.list }),
		encode(kept, 3, { cells = blocks, width = width, kinds = #blockKinds.list, squares = squares }),
	}
	return { rest = exactly(out.data, out.size), parts = parts }
end

-- The map of streams that have one and the same: empty at first, for as long as the caller has such streams.
export type Shared = { map: Map? }

-- The packet for what NetworkIO.writeWorld wrote. Its marks are where the names begin, where the map does (writeMap) and where that
-- ends. sizeOf gives a block's size by its id, and `has` is the id of the names that the client has. `kept` is a table of the
-- caller's, empty at first, for what this call and the next have alike: the packet is the same without it. `common` is for streams
-- that are the same from the map on, to the byte, as those of a round's world are for all who are sent it. nil if the map isn't
-- quite as writeMap writes it: then it has to go as it is.
-- It reads nothing of the game, and has many places to rest (Threads.rest): so it can go on while the world does (Connections.sendWorld).
function WorldPack.pack(
	raw: buffer,
	marks: { number },
	sizeOf: (block: number) -> number,
	has: string?,
	kept: Kept?,
	common: Shared?
): buffer?
	local namesAt, from, to = marks[1], marks[2], marks[3]
	local map = if common ~= nil then common.map else nil
	if map == nil then
		map = mapOf(raw, from, to, sizeOf, kept)
		if map == nil then
			return nil
		elseif common ~= nil then
			common.map = map
		end
	end
	assert(map ~= nil, "a map")

	local names = 0
	if has ~= nil then
		local own = buffer.create(from - namesAt)
		buffer.copy(own, 0, raw, namesAt, from - namesAt)
		names = if WorldPack.id(own) == has then from - namesAt else 0
	end
	local out: Out = { data = buffer.create(START), size = 0 }
	putVarint(out, from - names)
	putBytes(out, raw, 0, from - names)
	putBytes(out, map.rest, 0, buffer.len(map.rest))
	local parts = table.clone(map.parts)
	local packet: Out = { data = buffer.create(START), size = 0 }
	putByte(packet, WorldPack.PACKET)
	putVarint(packet, buffer.len(raw))
	putVarint(packet, names)
	for _, part in parts do
		putVarint(packet, buffer.len(part))
	end
	table.insert(parts, Zlib.deflate(exactly(out.data, out.size)))
	for _, part in parts do
		putBytes(packet, part, 0, buffer.len(part))
	end
	return exactly(packet.data, packet.size)
end

--#endregion
--#region unpacking

-- Whether a packet is a world of these.
function WorldPack.is(data: buffer): boolean
	return buffer.len(data) > 0 and buffer.readu8(data, 0) == WorldPack.PACKET
end

-- What NetworkIO.writeWorld wrote. `names` are those that the client said it has.
function WorldPack.unpack(packet: buffer, names: buffer?): buffer
	local input: In = { data = packet, at = 1 }
	local raw = buffer.create(takeVarint(input))
	local left = takeVarint(input)
	local lengths = { takeVarint(input), takeVarint(input), takeVarint(input) }
	local starts: { number } = {}
	for i, length in lengths do
		starts[i] = take(input, length)
	end
	local rest: In = { data = Zlib.inflate(packet, input.at), at = 0 }
	local before = takeVarint(rest)
	local from = before + left
	buffer.copy(raw, 0, rest.data, take(rest, before), before)
	if left > 0 then
		if names == nil or buffer.len(names) ~= left then
			error("WorldPack: other names were left out", 0)
		end
		buffer.copy(raw, from - left, names)
	end
	local after = takeVarint(rest)
	local head = take(rest, 4)
	local width, height = u16(rest.data, head), u16(rest.data, head + 2)
	local count = width * height
	-- As the stream has them: they are only copied.
	local function kinds(): { number }
		local list = {}
		for i = 1, takeVarint(rest) do
			list[i] = buffer.readu16(rest.data, take(rest, 2))
		end
		return list
	end
	local floorIds, overlayIds = kinds(), kinds()
	local blockIds: { number }, blockKinds: { number } = {}, {}
	local squares = buffer.create(GridCoder.MOST + 1)
	for i = 1, takeVarint(rest) do
		local at = take(rest, 4)
		blockIds[i], blockKinds[i] = buffer.readu16(rest.data, at), buffer.readu8(rest.data, at + 2)
		buffer.writeu8(squares, i, buffer.readu8(rest.data, at + 3))
	end
	local function grid(which: number, many: number, sizes: buffer?): buffer
		local start = starts[which]
		return GridCoder.decode(packet, start, start + lengths[which], width, height, many, sizes)
	end
	local floors, overlays = grid(1, #floorIds, nil), grid(2, #overlayIds, nil)
	local blocks = grid(3, #blockIds, squares)

	-- How the stream has each cell (KIND): 0 for most, which have no building.
	local kindAt = buffer.create(count)
	for cell = 0, count - 1 do
		local kind = buffer.readu16(blocks, cell * 2)
		local is = blockKinds[kind]
		if is == 0 or buffer.readu8(kindAt, cell) ~= 0 then
			continue
		end
		local size = buffer.readu8(squares, kind)
		if size > 1 then
			for other = cell, cell + (size - 1) * width, width do
				buffer.fill(kindAt, other, is, size)
			end
			buffer.writeu8(kindAt, cell + (size - 1) // 2 * (width + 1), is + CENTER)
		else
			buffer.writeu8(kindAt, cell, is)
		end
	end
	Threads.rest()
	local order: { Group } = {}
	local groups: { [number]: Group } = {}
	local dataCells = 0
	for cell = 0, count - 1 do
		local kind = buffer.readu8(kindAt, cell)
		if kind == 0 then
			continue
		end
		if kind % 8 >= DATA then
			dataCells += 1
		end
		if kind >= CENTER then
			local id = blockIds[buffer.readu16(blocks, cell * 2)]
			local group = groups[id]
			if group == nil then
				group = { cells = {}, at = {}, sizes = {} }
				groups[id] = group
				table.insert(order, group)
			end
			table.insert(group.cells, cell)
		end
	end

	-- Their bytes.
	Threads.rest()
	for _, group in order do
		for i in group.cells do
			group.sizes[i] = takeVarint(rest)
		end
	end
	-- For each center's cell, where in `chunks` its bytes are, and how many.
	local chunks = buffer.create(buffer.len(raw))
	local chunkAt: { [number]: number }, chunkSize: { [number]: number } = {}, {}
	local filled = 0
	for _, group in order do
		for _, alike in bySize(group) do
			local size, number = alike.size, #alike.which
			local rows = buffer.create(size * number)
			local links: { number } = {}
			for i = 1, takeVarint(rest) do
				links[i] = takeVarint(rest)
			end
			local at = take(rest, size * number)
			for k = 0, size - 1 do
				for to = k, k + (number - 1) * size, size do
					buffer.writeu8(rows, to, buffer.readu8(rest.data, at))
					at += 1
				end
				Threads.rest()
			end
			local cells = cellsOf(group, alike.which)
			for _, k in links do
				unlink(rows, size, k, cells, width)
			end
			buffer.copy(chunks, filled, rows)
			for i, cell in cells do
				chunkAt[cell], chunkSize[cell] = filled + (i - 1) * size, size
			end
			filled += size * number
		end
	end
	local dataAt = take(rest, dataCells * DATA_BYTES)
	buffer.copy(raw, buffer.len(raw) - after, rest.data, take(rest, after), after)

	-- And the map, as writeMap writes it.
	Threads.rest()
	putU16(raw, from, width)
	putU16(raw, from + 2, height)
	local at = from + 4
	local cell = 0
	while cell < count do
		local floor, overlay = buffer.readu16(floors, cell * 2), buffer.readu16(overlays, cell * 2)
		local run, most = 0, math.min(RUN, count - 1 - cell)
		while
			run < most
			and buffer.readu16(floors, (cell + run + 1) * 2) == floor
			and buffer.readu16(overlays, (cell + run + 1) * 2) == overlay
		do
			run += 1
		end
		buffer.writeu16(raw, at, floorIds[floor])
		buffer.writeu16(raw, at + 2, overlayIds[overlay])
		buffer.writeu8(raw, at + 4, run)
		at += 5
		cell += run + 1
	end
	Threads.rest()
	cell = 0
	local dataMet = 0
	while cell < count do
		local block, kind = buffer.readu16(blocks, cell * 2), buffer.readu8(kindAt, cell)
		buffer.writeu16(raw, at, blockIds[block])
		buffer.writeu8(raw, at + 2, kind % CENTER)
		at += 3
		if kind % 8 >= DATA then
			for k = 0, DATA_BYTES - 1 do
				buffer.writeu8(raw, at + k, buffer.readu8(rest.data, dataAt + k * dataCells + dataMet))
			end
			dataMet += 1
			at += DATA_BYTES
		end
		if kind % 2 == BUILDING then
			buffer.writeu8(raw, at, kind // CENTER)
			at += 1
			if kind >= CENTER then
				local size = chunkSize[cell]
				buffer.writeu32(raw, at, bit32.byteswap(size))
				buffer.copy(raw, at + 4, chunks, chunkAt[cell], size)
				at += 4 + size
			end
		elseif kind == 0 then
			local run, most = 0, math.min(RUN, count - 1 - cell)
			while run < most and buffer.readu16(blocks, (cell + run + 1) * 2) == block do
				run += 1
			end
			buffer.writeu8(raw, at, run)
			at += 1
			cell += run
		end
		cell += 1
	end
	if at ~= buffer.len(raw) - after then
		error("WorldPack: the map has another length", 0)
	end
	return raw
end

--#endregion

return table.freeze(WorldPack)
