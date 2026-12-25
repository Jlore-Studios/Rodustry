--!strict
-- Rodustry: original file (GPL-3.0).
-- src/net/WorldPack.luau: upstream's stream of a world comes back to the byte, whatever is in its map. Here the maps are made up,
-- with what no map should have too. tests/playedmaps.luau does it with upstream's own, and api/Clients.spec with a player's.
local Num = require("../../src/core/java/Num")
local Rand = require("../../src/core/arc/math/Rand")
local Threads = require("../../src/core/arc/util/Threads")
local WorldPack = require("../../src/net/WorldPack")
local Zlib = require("../../src/core/java/Zlib")
local assert = require("../assert")

-- What a stream has of one tile: its floor and overlay, then its block. A building's bytes are its center's.
type Tile = { floor: number, overlay: number, block: number, data: string?, build: boolean?, bytes: string? }

local function u16(value: number): string
	return string.char(value // 256 % 256, value % 256)
end

local function u32(value: number): string
	return u16(value // 65536 % 65536) .. u16(value % 65536)
end

-- As SaveVersion.writeMap has it. most is how long a run it writes.
local function mapOf(width: number, height: number, tiles: { Tile }, most: number?): string
	local out = { u16(width), u16(height) }
	local longest = most or 255
	local i = 1
	while i <= #tiles do
		local tile, run = tiles[i], 0
		while run < longest and i + run < #tiles do
			local other = tiles[i + run + 1]
			if other.floor ~= tile.floor or other.overlay ~= tile.overlay then
				break
			end
			run += 1
		end
		table.insert(out, u16(tile.floor) .. u16(tile.overlay) .. string.char(run))
		i += run + 1
	end
	i = 1
	while i <= #tiles do
		local tile, run = tiles[i], 0
		table.insert(
			out,
			u16(tile.block) .. string.char((if tile.build then 1 else 0) + (if tile.data ~= nil then 4 else 0))
		)
		if tile.data ~= nil then
			table.insert(out, tile.data)
		end
		if tile.build then
			table.insert(out, if tile.bytes ~= nil then `\1{u32(#tile.bytes)}{tile.bytes}` else "\0")
		elseif tile.data == nil then
			while run < longest and i + run < #tiles do
				local other = tiles[i + run + 1]
				if other.block ~= tile.block or other.build or other.data ~= nil then
					break
				end
				run += 1
			end
			table.insert(out, string.char(run))
		end
		i += run + 1
	end
	return table.concat(out)
end

local NAMES = "the names of all content"
-- By a block's id: those from 10 on have buildings.
local SIZES: { [number]: number } = { [10] = 1, [11] = 2, [12] = 3, [13] = 4, [14] = 1, [15] = 2 }

local function sizeOf(block: number): number
	return SIZES[block] or 1
end

local function streamOf(map: string): (buffer, { number })
	local before, after = "rules and player", "units and markers"
	local from = #before + #NAMES
	return buffer.fromstring(before .. NAMES .. map .. after), { #before, from, from + #map }
end

local function pack(map: string, has: string?): buffer?
	local raw, marks = streamOf(map)
	return WorldPack.pack(raw, marks, sizeOf, has)
end

local function same(map: string, what: string): number
	local raw = streamOf(map)
	local packet = pack(map)
	assert.truthy(packet, what)
	assert.truthy(WorldPack.is(packet :: buffer))
	assert.equal(buffer.tostring(WorldPack.unpack(packet :: buffer)) == buffer.tostring(raw), true, what)
	return buffer.len(packet :: buffer)
end

-- A map of ground alone, whose tiles `place` can put buildings on.
local function ground(width: number, height: number, floor: (i: number) -> number): { Tile }
	local tiles: { Tile } = {}
	for i = 1, width * height do
		tiles[i] = { floor = floor(i), overlay = 0, block = 0 }
	end
	return tiles
end

-- A building whose first tile is x and y, if there is room.
local function place(tiles: { Tile }, width: number, x: number, y: number, block: number, bytes: string): boolean
	local size = sizeOf(block)
	for k = 0, size * size - 1 do
		local at = (y + k // size) * width + x + k % size + 1
		if x + size > width or tiles[at] == nil or tiles[at].build then
			return false
		end
	end
	local middle = (size - 1) // 2
	for k = 0, size * size - 1 do
		local tile = tiles[(y + k // size) * width + x + k % size + 1]
		tile.block, tile.build = block, true
		tile.bytes = if k == middle * size + middle then bytes else nil
	end
	return true
end

local function noise(rand: any, count: number): string
	local out = {}
	for i = 1, count do
		out[i] = string.char(rand:randomInt(255))
	end
	return table.concat(out)
end

return {
	["maps with anything in them come back to the byte"] = function()
		local rand = Rand.new(1)
		for round = 1, 60 do
			local width, height = rand:randomInt(40) + 1, rand:randomInt(30) + 1
			local tiles = ground(width, height, function(): number
				return rand:randomInt(if round % 2 == 0 then 1 else 700)
			end)
			for _ = 1, width * height // 6 do
				local block = 10 + rand:randomInt(5)
				local x, y = rand:randomInt(width - 1), rand:randomInt(height - 1)
				place(tiles, width, x, y, block, noise(rand, rand:randomInt(3) * 7))
			end
			for _, tile in tiles do
				if rand:randomInt(9) == 0 then
					tile.overlay = rand:randomInt(3)
				end
				if not tile.build and rand:randomInt(7) == 0 then
					tile.block = rand:randomInt(6)
				end
				if rand:randomInt(30) == 0 then
					tile.data = noise(rand, 7)
				end
			end
			same(mapOf(width, height, tiles), `map {round}, {width} by {height}`)
		end
	end,

	["buildings that aren't whole come back too"] = function()
		local rand = Rand.new(2)
		for round = 1, 80 do
			local tiles = ground(12, 12, function(): number
				return 1
			end)
			for block = 11, 13 do
				for _ = 1, 6 do
					place(tiles, 12, rand:randomInt(10), rand:randomInt(10), block, noise(rand, 9))
				end
			end
			-- Tiles that are gone, or are another building's, centers with nothing around them, and tiles of a building without any.
			for _ = 1, 8 do
				local tile = tiles[rand:randomInt(143) + 1]
				tile.block, tile.build, tile.bytes = 10 + rand:randomInt(5), true, nil
				if rand:randomInt(2) == 0 then
					tile.block, tile.build = 0, nil
				elseif rand:randomInt(1) == 0 then
					tile.bytes = noise(rand, 3)
				end
			end
			same(mapOf(12, 12, tiles), `map {round}`)
		end
	end,

	["buildings at the edges, and over each other, come back too"] = function()
		-- Each tile that is said is a building's: its x, y and block, and whether it is a center.
		local function of(name: string, tilesOf: { { any } })
			local tiles = ground(12, 12, function(): number
				return 1
			end)
			for _, one in tilesOf do
				local tile = tiles[one[2] * 12 + one[1] + 1]
				tile.block, tile.build, tile.bytes = one[3], true, if one[4] then "bytes" else nil
			end
			same(mapOf(12, 12, tiles), name)
		end
		of("the top of three", { { 4, 11, 12 }, { 5, 11, 12 }, { 6, 11, 12 } })
		of("the top of two", { { 4, 11, 11, true }, { 5, 11, 11 } })
		of("two at the side", { { 11, 4, 11, true }, { 0, 5, 11 }, { 11, 5, 11 }, { 0, 6, 11 } })
		local side: { { any } } = {}
		for y = 3, 5 do
			table.insert(side, { 10, y, 12 })
			table.insert(side, { 11, y, 12, y == 4 })
			table.insert(side, { 0, y + 1, 12 })
		end
		of("three at the side", side)
		of("two twos", {
			{ 2, 1, 11, true },
			{ 3, 1, 11 },
			{ 2, 2, 11 },
			{ 3, 2, 11 },
			{ 1, 2, 11, true },
			{ 1, 3, 11 },
			{ 2, 3, 11 },
		})
		local threes: { { any } } = {}
		for y = 0, 3 do
			for x = 0, 4 do
				if y <= 2 and x >= 2 or y >= 1 and x <= 2 then
					table.insert(threes, { x, y, 12, x == 3 and y == 1 or x == 1 and y == 2 })
				end
			end
		end
		of("two threes", threes)
	end,

	["runs are as long as upstream's, over the ends of rows"] = function()
		for _, count in { 254, 255, 256, 257, 511, 512, 513, 1024 } do
			local tiles = ground(count, 3, function(i: number): number
				return if i == 2 then 5 else 1
			end)
			same(mapOf(count, 3, tiles), `{count} wide`)
			same(mapOf(3, count, tiles), `{count} high`)
		end
	end,

	["a map whose runs aren't upstream's goes as it is"] = function()
		local alike = ground(20, 20, function(): number
			return 1
		end)
		assert.equal(pack(mapOf(20, 20, alike, 100)), nil)
		assert.truthy(pack(mapOf(20, 20, alike)))
		-- Only the floors' runs: every other block is another.
		for i, tile in alike do
			tile.block = i % 2
		end
		assert.equal(pack(mapOf(20, 20, alike, 100)), nil)
		-- More floors than a grid can have.
		assert.equal(
			pack(mapOf(
				70,
				60,
				ground(70, 60, function(i: number): number
					return i
				end)
			)),
			nil
		)
		-- Only the blocks' runs: every other floor is another.
		local tiles = ground(20, 20, function(i: number): number
			return i % 2
		end)
		assert.equal(pack(mapOf(20, 20, tiles, 100)), nil)
		-- What comes after the map isn't its end.
		local raw, marks = streamOf(mapOf(20, 20, tiles))
		assert.equal(WorldPack.pack(raw, { marks[1], marks[2], marks[3] + 1 }, sizeOf), nil)
	end,

	["links to what is near go as how far it is, and all else as it is"] = function()
		local function linked(link: (x: number, y: number, i: number) -> string): number
			local width = 80
			local tiles = ground(width, 80, function(): number
				return 1
			end)
			local i = 0
			for y = 0, 79, 4 do
				for x = 0, 79, 4 do
					i += 1
					place(tiles, width, x, y, 14, `ab{link(x, y, i)}cd`)
				end
			end
			return same(mapOf(width, 80, tiles), "links")
		end
		local rand = Rand.new(4)
		local near = linked(function(x, y)
			return u16(x + 3) .. u16(y + 2)
		end)
		local far = linked(function(x, y)
			return u16((x + 7 * y + 200) % 1000 + 500) .. u16((y * 13 + x * 5) % 1000 + 500)
		end)
		-- As distances they are all the same, and take no more than four bytes that are.
		local constant = linked(function()
			return "wxyz"
		end)
		assert.truthy(near <= constant + 6, `{near} and {constant}`)
		assert.truthy(far > constant + 250, `{far} and {constant}`)
		-- Some near, some none, some at the very end of what counts as near, some past it.
		linked(function(x, y, i)
			local by = ({ 30, -30, 31, -31, 0 })[i % 5 + 1]
			return if i % 7 == 0 then u32(Num.int32(-1) % 2 ^ 32) else u16((x + by) % 65536) .. u16((y - by) % 65536)
		end)
		-- What looks like a distance already, beside true links.
		linked(function(x, y, i)
			return if i % 9 == 0 then u16(0x7e80 + 3) .. u16(0x7e80 - 30) else u16(x + 1) .. u16(y)
		end)
		linked(function(x, y, i)
			return if i % 9 == 0 then u16(0x7e80 + 3) .. u16(5) else u16(x + 1) .. u16(y)
		end)
		linked(function(x, y, i)
			return if i % 9 == 0 then u16(5) .. u16(0x7e80 + 3) else u16(x + 1) .. u16(y)
		end)
		linked(function(x, y)
			return if rand:randomInt(1) == 0 then u16(x + rand:randomInt(9)) .. u16(y) else noise(rand, 4)
		end)
	end,

	["names that the client has aren't sent, and others are"] = function()
		local map = mapOf(
			4,
			4,
			ground(4, 4, function(): number
				return 1
			end)
		)
		local raw = buffer.tostring((streamOf(map)))
		local names = buffer.fromstring(NAMES)
		local id = WorldPack.id(names)
		local without = pack(map, id) :: buffer
		assert.truthy(buffer.len(without) < buffer.len(pack(map) :: buffer) - 15)
		assert.equal(buffer.tostring(WorldPack.unpack(without, names)), raw)
		-- Whoever has others, or none, or says nonsense, gets them.
		for _, has in { WorldPack.id(buffer.fromstring("the names of all contend")), "", "24" } do
			local packet = pack(map, has) :: buffer
			assert.equal(buffer.tostring(WorldPack.unpack(packet)), raw)
			assert.equal(buffer.tostring(WorldPack.unpack(packet, buffer.fromstring("others"))), raw)
		end
		for _, other in { false, buffer.fromstring("the name") } :: { any } do
			local ok, why = pcall(WorldPack.unpack, without, other or nil)
			assert.equal({ ok, why } :: { any }, { false, "WorldPack: other names were left out" } :: { any })
		end
		-- One that says another length than it has: 118 bytes here.
		assert.equal(buffer.readu8(without, 1), #raw)
		buffer.writeu8(without, 1, #raw + 1)
		local ok, why = pcall(WorldPack.unpack, without, names)
		assert.equal({ ok, why } :: { any }, { false, "WorldPack: the map has another length" } :: { any })
	end,

	-- What is kept from one packet for the next may only ever stand for the same grid.
	["a packet is the same whatever was packed before it"] = function()
		local function map(width: number, height: number, change: (tiles: { Tile }) -> ()): string
			local tiles = ground(width, height, function(i: number): number
				return i // 7 % 3
			end)
			for i = 1, #tiles, 5 do
				tiles[i].overlay = 3 + i % 2
			end
			place(tiles, width, 1, 1, 11, "two")
			change(tiles)
			return mapOf(width, #tiles // width, tiles)
		end
		local last = 360
		-- Two by two tiles of one block, with no other building.
		local function square(block: number): (tiles: { Tile }) -> ()
			return function(tiles)
				for _, tile in tiles do
					tile.block, tile.build, tile.bytes = 0, nil, nil
				end
				for k = 0, if sizeOf(block) == 1 then 3 else 0 do
					place(tiles, 10, 4 + k % 2, 4 + k // 2, block, "four")
				end
			end
		end
		local maps = {
			map(10, 36, function() end),
			map(10, 36, function() end),
			-- One tile of each grid, the first or the last.
			map(10, 36, function(tiles)
				tiles[last].floor = 1 + tiles[last].floor % 2
			end),
			map(10, 36, function(tiles)
				tiles[1].floor = 1
			end),
			map(10, 36, function() end),
			map(10, 36, function(tiles)
				tiles[2].floor = 1
			end),
			map(10, 36, function(tiles)
				tiles[last].overlay = 4
			end),
			map(10, 36, function(tiles)
				tiles[last].block = 1
			end),
			map(10, 36, function(tiles)
				place(tiles, 10, 1, 1, 11, "others")
				tiles[1].block = 1
			end),
			-- The same bytes in rows of another length.
			map(12, 30, function() end),
			map(10, 36, function() end),
			-- What it has and a row more.
			map(10, 37, function() end),
			-- An odd number of tiles, and another last one.
			map(9, 7, function() end),
			map(9, 7, function(tiles)
				tiles[63].floor = 1 - tiles[63].floor % 2
			end),
			-- The same cells: four blocks of one tile, and one block of four.
			map(10, 36, square(10)),
			map(10, 36, square(11)),
			map(10, 36, square(10)),
		}
		local kept: WorldPack.Kept = {}
		for i, one in maps do
			local raw, marks = streamOf(one)
			local grids = table.clone(kept)
			local packet = WorldPack.pack(raw, marks, sizeOf, nil, kept) :: buffer
			assert.equal(buffer.tostring(packet) == buffer.tostring(pack(one) :: buffer), true, `map {i}`)
			assert.equal(buffer.tostring(WorldPack.unpack(packet)) == buffer.tostring(raw), true, `map {i}`)
			if i == 2 then
				-- Nothing is coded again for the same map.
				for k = 1, 3 do
					assert.truthy(rawequal(kept[k], grids[k]))
				end
			end
		end
		-- The same cells, where a block is of another size: only the third grid says so.
		local tiles = ground(4, 4, function(): number
			return 1
		end)
		tiles[6].block, tiles[6].build, tiles[6].bytes = 10, true, "one"
		local raw, marks = streamOf(mapOf(4, 4, tiles))
		for _, size in { 1, 2, 1, 3 } do
			local function wide(block: number): number
				return if block == 10 then size else 1
			end
			local packet = WorldPack.pack(raw, marks, wide, nil, kept) :: buffer
			assert.equal(buffer.tostring(packet) == buffer.tostring(WorldPack.pack(raw, marks, wide) :: buffer), true)
		end
	end,

	["streams with one map share what is made of it, and each packet is the same as alone"] = function()
		local tiles = ground(20, 15, function(i: number): number
			return i // 7 % 3
		end)
		place(tiles, 20, 1, 1, 11, "two")
		place(tiles, 20, 5, 5, 12, "three")
		local function stream(before: string, map: string, after: string): (buffer, { number })
			local from = #before + #NAMES
			return buffer.fromstring(before .. NAMES .. map .. after), { #before, from, from + #map }
		end
		local names = WorldPack.id(buffer.fromstring(NAMES))
		local asked = 0
		local function counted(block: number): number
			asked += 1
			return sizeOf(block)
		end
		local shared: WorldPack.Shared = {}
		local once = 0
		-- Each has another player before the names, some shorter and some longer, and not all have the names.
		for i, before in { "rules and Ana", "rules and Bartholomew", "rules and C", string.rep("rules ", 60), "" } do
			for _, has in { "", names } do
				local raw, marks = stream(before, mapOf(20, 15, tiles), "units and markers")
				local packet = WorldPack.pack(raw, marks, counted, has, nil, shared) :: buffer
				once = if once == 0 then asked else once
				local alone = WorldPack.pack(raw, marks, sizeOf, has) :: buffer
				assert.equal(buffer.tostring(packet) == buffer.tostring(alone), true, `player {i}`)
				local back = WorldPack.unpack(packet, buffer.fromstring(NAMES))
				assert.equal(buffer.tostring(back) == buffer.tostring(raw), true, `player {i}`)
			end
		end
		assert.truthy(once > 0)
		assert.equal(asked, once, "the map was looked at once")

		-- One that isn't as writeMap has it leaves nothing.
		local none: WorldPack.Shared = {}
		local raw, marks = stream("rules", mapOf(20, 15, tiles, 1), "units")
		assert.equal(WorldPack.pack(raw, marks, sizeOf, nil, nil, none), nil)
		assert.equal(none.map, nil)
	end,

	["packed with rests, while another is, each packet is the same"] = function()
		local function map(shift: number): string
			local tiles = ground(150, 150, function(i: number): number
				return (i + shift) // 7 % 3
			end)
			for i = 1, #tiles, 5 do
				tiles[i].overlay = 3 + i % 2
			end
			for i = 1, 70 do
				place(tiles, 150, i * 2, 3 + shift, 11, `building {i}`)
			end
			return mapOf(150, 150, tiles)
		end
		local maps = { map(0), map(1), map(0) }
		local kept: WorldPack.Kept = {}
		local out: { buffer }, threads: { thread }, rests = {}, {}, 0
		for i, one in maps do
			threads[i] = coroutine.create(function()
				local raw, marks = streamOf(one)
				out[i] = WorldPack.pack(raw, marks, sizeOf, nil, kept) :: buffer
			end)
		end
		Threads.setRest(function()
			rests += 1
			coroutine.yield()
		end)
		local ok, err: any = pcall(function()
			local going = true
			while going do
				going = false
				for _, thread in threads do
					if coroutine.status(thread) ~= "dead" then
						going = true
						assert.equal({ coroutine.resume(thread) }, { true })
					end
				end
			end
		end)
		Threads.setRest(nil)
		assert.equal({ ok, err }, { true } :: { any })
		-- Each of a map's grids alone has a rest for each of its rows.
		assert.truthy(rests > #maps * 150 * 3, `{rests}`)
		for i, one in maps do
			assert.equal(buffer.tostring(out[i]) == buffer.tostring(pack(one) :: buffer), true, `map {i}`)
		end
	end,

	["it is told from the other packets"] = function()
		assert.equal(WorldPack.is(buffer.create(0)), false)
		assert.equal(WorldPack.is(Zlib.deflate(buffer.create(3))), false)
		for _, first in { 0, 2, 251, 253, 254, 255 } do
			assert.equal(WorldPack.is(buffer.fromstring(string.char(first))), false)
		end
	end,
}
