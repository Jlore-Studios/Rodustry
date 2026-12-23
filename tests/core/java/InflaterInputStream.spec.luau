--!strict
-- Rodustry: original file (GPL-3.0).
-- InflaterInputStream (src/core/java/InflaterInputStream.luau): the zlib scripts of data/upstream/vectors/io.json
-- (tools/extract/Vectors.java's io(), replayed by tests/io.luau) read what Java's DeflaterOutputStream and Arc's
-- FastDeflaterOutputStream wrote back through it, under a CounterInputStream and a DataInputStream, with Java's
-- results and counts, and the errors Java's gives for a stream cut short or corrupt. inflater.json (VectorsArc.java) has
-- each read of streams cut short and damaged at many places. By hand: what it does past the
-- end, skip, available and close.

local fs = require("@lune/fs")
local assert = require("../../assert")
local io = require("../../io")
local json = require("../../../tools/json")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local InflaterInputStream = require("../../../src/core/java/InflaterInputStream")
local Num = require("../../../src/core/java/Num")
local Zlib = require("../../../src/core/java/Zlib")

local inflater = json.decode(fs.readFile("data/upstream/vectors/inflater.json"))

local function stream(text: string): any
	return InflaterInputStream.new(ByteArrayInputStream.new(Zlib.deflate(buffer.fromstring(text))))
end

return {
	["it reads what Java deflated, as Java's reads it"] = function()
		local failures = {}
		for i, script in io.vectors.zlib do
			io.replayZlib(script, `zlib script {i}`, failures)
		end
		assert.none(failures, io.summary(failures))
	end,

	["whole, cut short or damaged, each read gives Java's bytes or its error"] = function()
		local ended: { [string]: number } = {}
		for i, case in inflater.streams do
			local s = InflaterInputStream.new(ByteArrayInputStream.new(io.unhex(case.data)))
			for j, row in case.reads do
				local call, ask, want = row[1], row[2], row[3]
				local at = `stream {i}, {call} {j}`
				local b = buffer.create(ask)
				local ok, got = pcall(function()
					if call == "skip" then
						return s:skip(ask)
					elseif #case.data <= 2 * 512 then
						return s:read(b, 0, ask)
					end
					-- readNBytes, for a stream Java inflates in pieces
					local n = 0
					while n < ask do
						local more = s:read(b, n, ask - n)
						if more == -1 then
							break
						end
						n += more
					end
					return if n == 0 then -1 else n
				end)
				if type(want) == "string" then
					assert.equal(if ok then `{got}` else got, want, at)
					local class = string.match(want, "^%a+") :: string
					ended[class] = (ended[class] or 0) + 1
					continue
				end
				if not ok then
					error(`{at}: {got}`, 0)
				end
				assert.equal(got, want, at)
				local sum = 0
				for k = 0, if call == "skip" then -1 else got - 1 do
					sum = Num.int32(sum * 31 + buffer.readu8(b, k))
				end
				assert.equal(sum, row[4], at)
			end
		end
		assert.truthy(ended.EOFException > 80 and ended.ZipException > 60, "errors")
	end,

	["a block's codes, good and bad, are read as zlib reads them"] = function()
		local ended: { [string]: number } = {}
		for i, row in inflater.codes do
			local s = InflaterInputStream.new(ByteArrayInputStream.new(io.unhex(row[1])))
			local count, sum = 0, 0
			local ok, e = pcall(function()
				while true do
					local c = s:read()
					if c == -1 then
						break
					end
					count += 1
					sum = Num.int32(sum * 31 + c)
				end
			end)
			local ending = if ok then "end" else tostring(e)
			assert.equal({ count, sum, ending } :: { any }, { row[2], row[3], row[4] } :: { any }, `block {i}`)
			local class = string.match(ending, "^%a+") :: string
			ended[class] = (ended[class] or 0) + 1
		end
		assert.truthy(ended.EOFException > 50 and ended.ZipException > 100, "errors")
	end,

	["what a stream starts with that can't be one"] = function()
		for i, row in inflater.headers do
			local s = InflaterInputStream.new(ByteArrayInputStream.new(io.unhex(row[1])))
			local _, got = pcall(s.read, s)
			assert.equal(tostring(got), row[2], `header {i}, {row[1]}`)
		end
	end,

	["it hands out the inflated bytes, then -1"] = function()
		local s = stream("hello")
		assert.equal(s:available(), 1)
		assert.equal(s:read(), string.byte("h"))
		local b = buffer.create(10)
		assert.equal(s:read(b, 2, 0), 0)
		assert.equal(s:read(b, 2, 8), 4)
		assert.equal(buffer.readstring(b, 2, 4), "ello")
		assert.equal(s:available(), 0)
		assert.equal(s:read(b), -1)
		assert.equal(s:read(), -1)
		assert.equal(s:read(b, 0, 0), 0, "nothing asked, nothing read, even at the end")
		assert.equal(s:available(), 0)
		assert.errors(function()
			s:read(b, 8, 3)
		end, "IndexOutOfBoundsException")
	end,

	["nothing asked reads nothing, so it doesn't inflate"] = function()
		-- Zlib reads this as a block of a type that doesn't exist.
		local corrupt = buffer.fromstring(string.char(0x78, 0x9c, 0x07, 0, 0, 0, 0, 0, 0, 0))
		local s = InflaterInputStream.new(ByteArrayInputStream.new(corrupt))
		assert.equal(s:read(buffer.create(4), 0, 0), 0)
		assert.equal(s:skip(0), 0)
		assert.equal(s:available(), 1)
		io.raises(function()
			s:read()
		end, "ZipException: invalid block type", "then a read errors with zlib's message")
	end,

	["a stream that stops in its checksum ends early, after its last byte"] = function()
		local data = Zlib.deflate(buffer.fromstring("hello"))
		for cut = 1, 4 do
			local short = buffer.create(buffer.len(data) - cut)
			buffer.copy(short, 0, data, 0, buffer.len(short))
			local s = InflaterInputStream.new(ByteArrayInputStream.new(short))
			local b = buffer.create(5)
			assert.equal(s:read(b), 5, "every byte is there")
			assert.equal(buffer.tostring(b), "hello")
			io.raises(function()
				s:read()
			end, "EOFException: Unexpected end of ZLIB input stream", `{cut} bytes short`)
		end
	end,

	["skip skips inflated bytes"] = function()
		local s = stream("abcdefgh")
		assert.equal(s:skip(0), 0)
		assert.equal(s:skip(1), 1)
		assert.equal(s:skip(2), 2)
		assert.equal(s:read(), string.byte("d"))
		assert.equal(s:skip(4), 4)
		assert.equal(s:available(), 0, "every byte skipped or read")
		assert.equal(s:skip(5), 0)
		io.raises(function()
			s:skip(-1)
		end, "IllegalArgumentException: negative skip length")
		local whole = stream("xyz")
		assert.equal(whole:skip(10), 3)
		assert.equal(whole:available(), 0)
	end,

	["it reads everything left of the stream it wraps, once"] = function()
		local data = Zlib.deflate(buffer.fromstring("payload"))
		local trailing = buffer.create(buffer.len(data) + 3)
		buffer.copy(trailing, 0, data, 0)
		local inner = ByteArrayInputStream.new(trailing)
		local s = InflaterInputStream.new(inner)
		assert.equal(s:read(), string.byte("p"))
		assert.equal(inner:available(), 0, "the bytes after the zlib stream are read too")
		assert.equal(buffer.tostring(s:readAllBytes()), "ayload")
	end,

	["a stream with a preset dictionary reads as empty, as Java's does"] = function()
		-- CMF 0x78, FLG with FDICT, a dictionary id, then a block.
		local s = InflaterInputStream.new(
			ByteArrayInputStream.new(
				buffer.fromstring(string.char(0x78, 0xbb, 0x00, 0x00, 0x00, 0x01, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01))
			)
		)
		assert.equal(s:read(), -1)
	end,

	["closed, it closes what it wraps and errors"] = function()
		local inner = ByteArrayInputStream.new(Zlib.deflate(buffer.fromstring("a")))
		local closed = 0
		inner.close = function()
			closed += 1
		end
		local s = InflaterInputStream.new(inner)
		s:close()
		s:close()
		assert.equal(closed, 1)
		for _, call in
			{
				function()
					s:read()
				end,
				function()
					s:read(buffer.create(2))
				end,
				function()
					s:read(buffer.create(2), 0, 1)
				end,
				function()
					s:available()
				end,
				function()
					s:skip(1)
				end,
			}
		do
			io.raises(call, "IOException: Stream closed")
		end
	end,

	["it has no marks"] = function()
		local s = stream("a")
		assert.equal(s:markSupported(), false)
		s:mark(10)
		io.raises(function()
			s:reset()
		end, "IOException: mark/reset not supported")
	end,
}
