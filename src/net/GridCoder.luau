--!strict
--!native
-- Rodustry: original file (GPL-3.0).
-- Grids of a world's tiles in few bytes: which floor, which ore and which block each has. A tile is nearly always what one
-- beside it is, and where it isn't, how the tiles around it lie says how likely that is. So for each tile, row by row, a few
-- questions are answered with yes or no: is it as the one on its left; if not, as the one of the row before; if not, which.
-- Each answer costs as much of a byte as it was unlikely, by what the answers were in the same surroundings so far. (It is what
-- image formats do: an adaptive binary arithmetic coder, whose probabilities both ends learn alike.) A world's floor takes a
-- third of what zlib makes of upstream's runs.
--
-- A cell is a number from 1 to `kinds`, a u16 of a buffer. A kind may fill a square, as a block of several tiles does: the
-- first cell of it that is met says which it is, and nothing is said of the others.
--
-- Encoder and decoder are the same function (run), which asks `answer` for each question: one end knows, the other reads it.
local Threads = require("../core/arc/util/Threads")

local GridCoder = {}

-- The most kinds a grid has.
GridCoder.MOST = 4095

-- How many different surroundings are told apart for the first two questions, and for the third. More of them share.
local AROUND, TREES = 1024 * 64, 64
-- After so many answers in the same surroundings, each further one counts for a thirtieth.
local COUNTS = 30
-- What an answer counts for after n others, of 65536.
local RATES = buffer.create((COUNTS + 1) * 2)
for n = 0, COUNTS do
	buffer.writeu16(RATES, n * 2, math.floor(65536 / (n + 1.6)))
end
-- No answer is ever certain.
local LEAST = 32
local TOP = 2 ^ 24

-- The probabilities: for each of `count` surroundings how likely a yes is, of 65536, and how many answers there were.
type Learned = { likely: buffer, seen: buffer }

local function learned(count: number): Learned
	local likely = buffer.create(count * 2)
	-- Each is about a half: 32896.
	buffer.fill(likely, 0, 128)
	return { likely = likely, seen = buffer.create(count) }
end

local function learn(from: Learned, i: number, yes: boolean)
	local likely, seen = from.likely, from.seen
	local p, n = buffer.readu16(likely, i * 2), buffer.readu8(seen, i)
	local rate = buffer.readu16(RATES, n * 2)
	if yes then
		p += (65536 - p) * rate // 65536
	else
		p -= p * rate // 65536
	end
	buffer.writeu16(likely, i * 2, math.clamp(p, LEAST, 65536 - LEAST))
	if n < COUNTS then
		buffer.writeu8(seen, i, n + 1)
	end
end

-- Whether the answer to a question is yes. An encoder is told it, and gives it back.
type Answer = (from: Learned, i: number, yes: boolean) -> boolean

-- Goes over all cells. `sizes` has for each kind (its byte) how many cells wide the square is that it fills.
local function run(
	cells: buffer,
	width: number,
	height: number,
	kinds: number,
	sizes: buffer,
	encoding: boolean,
	answer: Answer
)
	local bits = 1
	while 2 ^ bits <= kinds do
		bits += 1
	end
	local like, eight = learned(AROUND * 2), learned(AROUND)
	local which = learned(TREES * 2 ^ bits)
	-- 1 for a cell that a square met before fills
	local filled = buffer.create(width * height)
	local row = width * 2

	-- The kind of cell i was found: its square is, too.
	local function fill(i: number, x: number, y: number, kind: number)
		local size = buffer.readu8(sizes, kind)
		if size <= 1 then
			return
		elseif x + size > width or y + size > height then
			error("GridCoder: a block is over the edge", 0)
		end
		for other = i, i + (size - 1) * width, width do
			buffer.fill(filled, other, 1, size)
			for k = other, other + size - 1 do
				buffer.writeu16(cells, k * 2, kind)
			end
		end
	end

	for y = 0, height - 1 do
		Threads.rest()
		local x = 0
		while x < width do
			local i = y * width + x
			if buffer.readu8(filled, i) == 1 then
				x += 1
				continue
			end
			local at = i * 2
			-- the cells to the left, in the row before, before and after that one, and one further each way: 0 for none
			local left = if x > 0 then buffer.readu16(cells, at - 2) else 0
			local up = if y > 0 then buffer.readu16(cells, at - row) else 0
			local before = if x > 0 and y > 0 then buffer.readu16(cells, at - row - 2) else 0
			local after = if x < width - 1 and y > 0 then buffer.readu16(cells, at - row + 2) else 0
			local left2 = if x > 1 then buffer.readu16(cells, at - 4) else 0
			local up2 = if y > 1 then buffer.readu16(cells, at - row * 2) else 0
			local shape = (if left == up then 1 else 0)
				+ (if left == before then 2 else 0)
				+ (if up == before then 4 else 0)
				+ (if up == after then 8 else 0)
				+ (if left == left2 then 16 else 0)
				+ (if up == up2 then 32 else 0)
			local around = (left * 37 + up) % 1024 * 64 + shape

			-- Where all is alike, eight at once.
			if shape == 63 and left ~= 0 and x + 8 <= width and buffer.readu8(sizes, left) <= 1 then
				local four = left * 65537
				local above, here = at - row, i
				if
					buffer.readu32(cells, above) == four
					and buffer.readu32(cells, above + 4) == four
					and buffer.readu32(cells, above + 8) == four
					and buffer.readu32(cells, above + 12) == four
					and buffer.readu32(filled, here) == 0
					and buffer.readu32(filled, here + 4) == 0
				then
					local all = encoding
						and buffer.readu32(cells, at) == four
						and buffer.readu32(cells, at + 4) == four
						and buffer.readu32(cells, at + 8) == four
						and buffer.readu32(cells, at + 12) == four
					if answer(eight, around, all) then
						if not encoding then
							for k = at, at + 12, 4 do
								buffer.writeu32(cells, k, four)
							end
						end
						x += 8
						continue
					end
				end
			end

			local kind = if encoding then buffer.readu16(cells, at) else 0
			if left ~= 0 and answer(like, around, kind == left) then
				kind = left
			elseif up ~= 0 and up ~= left and answer(like, AROUND + around, kind == up) then
				kind = up
			else
				local tree, node = up % TREES * 2 ^ bits, 1
				for bit = bits - 1, 0, -1 do
					local yes = answer(which, tree + node, bit32.btest(kind, 2 ^ bit))
					node = node * 2 + (if yes then 1 else 0)
				end
				kind = node - 2 ^ bits
				if kind == 0 or kind > kinds then
					error("GridCoder: no such kind", 0)
				end
			end
			if not encoding then
				buffer.writeu16(cells, at, kind)
			end
			fill(i, x, y, kind)
			x += 1
		end
	end
end

-- The grid as bytes. Every cell of a square has the square's kind.
function GridCoder.encode(cells: buffer, width: number, height: number, kinds: number, sizes: buffer): buffer
	local out, size = buffer.create(1024), 0
	-- What the answers so far leave of all numbers of 32 bits: from low to high. The first byte is known once both have it.
	local low, high = 0, 2 ^ 32 - 1
	local function put(byte: number)
		if size == buffer.len(out) then
			local more = buffer.create(size * 2)
			buffer.copy(more, 0, out)
			out = more
		end
		buffer.writeu8(out, size, byte)
		size += 1
	end
	run(cells, width, height, kinds, sizes, true, function(from, i, yes)
		local middle = low + (high - low) * buffer.readu16(from.likely, i * 2) // 65536
		if yes then
			high = middle
		else
			low = middle + 1
		end
		learn(from, i, yes)
		while low // TOP == high // TOP do
			put(high // TOP)
			low = low % TOP * 256
			high = high % TOP * 256 + 255
		end
		return yes
	end)
	-- One number between the two. What a decoder reads after the end is 0.
	put(high // TOP)
	local exact = buffer.create(size)
	buffer.copy(exact, 0, out, 0, size)
	return exact
end

-- The grid that `data` has from `from` to before `to`.
function GridCoder.decode(
	data: buffer,
	from: number,
	to: number,
	width: number,
	height: number,
	kinds: number,
	sizes: buffer
): buffer
	local cells = buffer.create(width * height * 2)
	local at = from
	local function byte(): number
		at += 1
		return if at <= to then buffer.readu8(data, at - 1) else 0
	end
	local low, high, number = 0, 2 ^ 32 - 1, 0
	for _ = 1, 4 do
		number = number * 256 + byte()
	end
	run(cells, width, height, kinds, sizes, false, function(learnt, i)
		local middle = low + (high - low) * buffer.readu16(learnt.likely, i * 2) // 65536
		local yes = number <= middle
		if yes then
			high = middle
		else
			low = middle + 1
		end
		learn(learnt, i, yes)
		while low // TOP == high // TOP do
			low = low % TOP * 256
			high = high % TOP * 256 + 255
			number = number % TOP * 256 + byte()
		end
		return yes
	end)
	return cells
end

return table.freeze(GridCoder)
