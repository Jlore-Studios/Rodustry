--!strict
-- Rodustry: original file (GPL-3.0).
-- src/net/GridCoder.luau: whatever a grid has, the same comes out, and what is alike takes next to nothing.
local GridCoder = require("../../src/net/GridCoder")
local Rand = require("../../src/core/arc/math/Rand")
local assert = require("../assert")

local function grid(width: number, height: number, of: (x: number, y: number) -> number): buffer
	local cells = buffer.create(width * height * 2)
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			buffer.writeu16(cells, (y * width + x) * 2, of(x, y))
		end
	end
	return cells
end

-- There and back, between bytes that aren't the grid's. Returns how many it took.
local function same(cells: buffer, width: number, height: number, kinds: number, sizes: buffer?): number
	local before = buffer.tostring(cells)
	local coded = GridCoder.encode(cells, width, height, kinds, sizes)
	assert.equal(buffer.tostring(cells) == before, true, "the encoder only reads")
	local size = buffer.len(coded)
	local data = buffer.create(size + 20)
	buffer.fill(data, 0, 255)
	buffer.copy(data, 10, coded)
	local back = GridCoder.decode(data, 10, 10 + size, width, height, kinds, sizes)
	assert.equal(buffer.tostring(back) == before, true, `{width} by {height} of {kinds}`)
	return size
end

return {
	["what is all one kind takes a few bytes"] = function()
		for _, kind in { 1, 7, 300 } do
			local size = same(
				grid(500, 400, function()
					return kind
				end),
				500,
				400,
				300
			)
			assert.truthy(size < 40, size)
		end
	end,

	["noise comes back as it was, in any width"] = function()
		local rand = Rand.new(5)
		for _, shape in { { 1, 1 }, { 1, 9 }, { 9, 1 }, { 2, 2 }, { 7, 5 }, { 8, 8 }, { 16, 3 }, { 33, 40 } } do
			for _, kinds in { 1, 2, 3, 255, 256, GridCoder.MOST } do
				local width, height = shape[1], shape[2]
				same(
					grid(width, height, function()
						return rand:randomInt(kinds - 1) + 1
					end),
					width,
					height,
					kinds
				)
			end
		end
	end,

	["patches with sharp edges come back, in far less than noise"] = function()
		local rand = Rand.new(9)
		local width, height = 120, 90
		local kinds = 12
		local patches: { { number } } = {}
		for i = 1, 60 do
			patches[i] = {
				rand:randomInt(width - 1),
				rand:randomInt(height - 1),
				rand:randomInt(20),
				rand:randomInt(20),
				rand:randomInt(kinds - 1) + 1,
			}
		end
		local size = same(
			grid(width, height, function(x, y)
				local kind = 1
				for _, one in patches do
					if x >= one[1] and x <= one[1] + one[3] and y >= one[2] and y <= one[2] + one[4] then
						kind = one[5]
					end
				end
				return kind
			end),
			width,
			height,
			kinds
		)
		assert.truthy(size < 1000, size)
	end,

	["a square is said once, whatever is beside it"] = function()
		local rand = Rand.new(3)
		local sizes = buffer.fromstring("\0\1\2\3\1\4\2")
		local function made(width: number, height: number, tries: number): buffer
			local cells = grid(width, height, function()
				return if rand:randomInt(9) == 0 then 4 else 1
			end)
			local taken = buffer.create(width * height)
			for _ = 1, tries do
				local kind = ({ 2, 3, 5, 6 })[rand:randomInt(3) + 1]
				local size = buffer.readu8(sizes, kind)
				local x, y = rand:randomInt(width - size), rand:randomInt(height - size)
				local free = true
				for k = 0, size * size - 1 do
					free = free and buffer.readu8(taken, (y + k // size) * width + x + k % size) == 0
				end
				for k = 0, if free then size * size - 1 else -1 do
					local cell = (y + k // size) * width + x + k % size
					buffer.writeu8(taken, cell, 1)
					buffer.writeu16(cells, cell * 2, kind)
				end
			end
			return cells
		end
		for _ = 1, 20 do
			same(made(20, 13, 40), 20, 13, 6, sizes)
		end
		same(made(4, 4, 30), 4, 4, 6, sizes)
		-- Squares of two in even rows, and right below them something else.
		same(
			grid(44, 7, function(_, y)
				return if y < 6 then 2 else 1
			end),
			44,
			7,
			6,
			sizes
		)
		-- Squares of four in even rows: as few bytes as if each were one cell.
		local rows = same(
			grid(400, 400, function()
				return 5
			end),
			400,
			400,
			6,
			sizes
		)
		assert.truthy(rows < 120, rows)
	end,

	["bytes that are no grid give an error or another grid, and none is read past its end"] = function()
		local rand = Rand.new(11)
		local sizes = buffer.fromstring("\0\1\2\3")
		local failed = 0
		for _ = 1, 60 do
			local data = buffer.create(30)
			for i = 0, 29 do
				buffer.writeu8(data, i, rand:randomInt(255))
			end
			local ok, why = pcall(GridCoder.decode, data, 0, 30, 25, 25, 3, sizes)
			if not ok then
				failed += 1
				assert.equal(
					why == "GridCoder: no such kind" or why == "GridCoder: a block is over the edge",
					true,
					tostring(why)
				)
			end
		end
		assert.truthy(failed > 0)
		-- With five kinds, three bits could say seven.
		for _ = 1, 20 do
			local data = buffer.create(30)
			for i = 0, 29 do
				buffer.writeu8(data, i, rand:randomInt(255))
			end
			local ok, cells = pcall(GridCoder.decode, data, 0, 30, 9, 9, 5, nil)
			for i = 0, if ok then 80 else -1 do
				assert.truthy(buffer.readu16(cells, i * 2) <= 5)
			end
		end
		-- A block that hangs over the last row: the grid was one row higher.
		local tall = GridCoder.encode(
			grid(6, 6, function()
				return 2
			end),
			6,
			6,
			3,
			sizes
		)
		local ok, why = pcall(GridCoder.decode, tall, 0, buffer.len(tall), 6, 5, 3, sizes)
		assert.equal({ ok, why } :: { any }, { false, "GridCoder: a block is over the edge" } :: { any })
		assert.equal(buffer.len(GridCoder.decode(buffer.create(0), 0, 0, 25, 25, 3, nil)), 1250)
	end,
}
