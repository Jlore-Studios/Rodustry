--!strict
-- Rodustry: original file (GPL-3.0).
-- Streams (src/core/arc/util/io/Streams.luau): sha256 gives Java's MessageDigest's SHA-256 at the edges of its blocks
-- and copyProgress reports Java's floats (data/upstream/vectors/io.json, from tools/extract/Vectors.java's io()); the
-- copies, close and OptimizedByteArrayOutputStream by hand. The ByteBuffer copies aren't ported.

local assert = require("../../../../assert")
local calls = require("../../../../calls")
local io = require("../../../../io")
local ByteArrayInputStream = require("../../../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../../../src/core/java/ByteArrayOutputStream")
local InputStream = require("../../../../../src/core/java/InputStream")
local Streams = require("../../../../../src/core/arc/util/io/Streams")

-- Streams' names the tests below cover.
local COVERED = {
	copy = true,
	copyProgress = true,
	copyBytes = true,
	copyString = true,
	close = true,
	sha256 = true,
	defaultBufferSize = true,
	emptyBytes = true,
	OptimizedByteArrayOutputStream = true,
}

local function bytes(text: string): any
	return ByteArrayInputStream.new(buffer.fromstring(text))
end

-- An InputStream that hands out at most `step` bytes per read, and records each read's length.
local Trickle = setmetatable({}, InputStream)
Trickle.__index = Trickle

function Trickle.read(self: any, b: buffer?, off: number?, len: number?): number
	if b == nil then
		return self.inner:read()
	end
	if off == nil or len == nil then
		return self:read(b, 0, buffer.len(b))
	end
	table.insert(self.lengths, len)
	return self.inner:read(b, off, math.min(len, self.step))
end

return {
	["sha256 is Java's SHA-256"] = function()
		for _, case in io.vectors.sha256 do
			local data = io.unhex(case.hex)
			assert.equal(io.hex(Streams.sha256(data)), case.digest, `{buffer.len(data)} bytes`)
		end
	end,

	["copyProgress reports Java's fractions"] = function()
		for _, case in io.vectors.progress do
			local got = {}
			local out = ByteArrayOutputStream.new()
			Streams.copyProgress(
				ByteArrayInputStream.new(buffer.create(case.length)),
				out,
				case.totalLength,
				case.bufferSize,
				function(p: number)
					table.insert(got, p)
				end
			)
			assert.equal(#got, #case.progress, `{case.length} bytes by {case.bufferSize}: reports`)
			for k, bits in case.progress do
				assert.truthy(
					calls.same(got[k], calls.float(bits)),
					`{case.length} bytes by {case.bufferSize}: report {k}`
				)
			end
			assert.equal(out:size(), case.length)
		end
	end,

	["copyProgress rounds both counts to floats before it divides, as Java's long / float does"] = function()
		-- A stream that says it read 2^24 + 1 bytes: no float holds that count, nor 2^24 + 3.
		local claims = setmetatable({ left = 1 }, InputStream)
		function claims.read(self: any, _b: buffer): number
			if self.left == 0 then
				return -1
			end
			self.left -= 1
			return 16777217
		end
		local sink = setmetatable({}, ByteArrayOutputStream)
		function sink.write() end
		local got = {}
		Streams.copyProgress(claims, sink, 16777219, 4, function(p: number)
			table.insert(got, p)
		end)
		-- (float) 16777217 / (float) 16777219 is 16777216f / 16777220f.
		assert.equal(got, { 0.9999997615814209 })
	end,

	["copy copies everything, through a buffer of the size asked"] = function()
		local text = string.rep("abcdefghij", 1000)
		local out = ByteArrayOutputStream.new()
		local trickle: any = setmetatable({ inner = bytes(text), step = 100000, lengths = {} }, Trickle)
		Streams.copy(trickle, out)
		assert.equal(buffer.tostring(out:toByteArray()), text)
		assert.equal(Streams.defaultBufferSize, 8192, "Arc's")
		assert.equal(trickle.lengths[1], 8192, "a buffer of defaultBufferSize")
		trickle = setmetatable({ inner = bytes("xyz"), step = 2, lengths = {} }, Trickle)
		out = ByteArrayOutputStream.new()
		Streams.copy(trickle, out, 7)
		assert.equal(buffer.tostring(out:toByteArray()), "xyz")
		assert.equal(trickle.lengths, { 7, 7, 7 }, "a buffer of the size given, until the end")
		local given = buffer.create(4)
		out = ByteArrayOutputStream.new()
		Streams.copy(bytes("hello"), out, given)
		assert.equal(buffer.tostring(out:toByteArray()), "hello")
		assert.equal(buffer.tostring(given), "oell", "the buffer given is the one used")
		io.raisesEnding(function()
			Streams.copy(bytes("a"), {})
		end, "Not yet ported: Streams.copy into a ByteBuffer")
	end,

	["copyBytes copies the rest, uncopied when the estimate was exact"] = function()
		assert.equal(buffer.tostring(Streams.copyBytes(bytes("abc"))), "abc")
		assert.equal(buffer.tostring(Streams.copyBytes(bytes("abcdef"), 2)), "abcdef")
		assert.equal(buffer.tostring(Streams.copyBytes(bytes("ab"), -5)), "ab")
		assert.equal(buffer.len(Streams.copyBytes(bytes(""))), 0)
		local o = Streams.OptimizedByteArrayOutputStream.new(3)
		o:write(buffer.fromstring("abc"))
		assert.truthy(rawequal(o:toByteArray(), o:getBuffer()), "a full buffer is handed out as it is")
		o:write(1)
		local copy = o:toByteArray()
		assert.truthy(not rawequal(copy, o:getBuffer()), "else a copy")
		assert.equal(buffer.tostring(copy), "abc\1")
	end,

	["close ignores nil and errors"] = function()
		Streams.close(nil)
		local closed = 0
		Streams.close({
			close = function()
				closed += 1
				error("failed")
			end,
		})
		assert.equal(closed, 1)
		assert.equal(buffer.len(Streams.emptyBytes), 0)
	end,

	["copyString reads the rest as text, in UTF-8 or the charset"] = function()
		local text = "a" .. utf8.char(0xe9)
		assert.equal(Streams.copyString(bytes(text)), text)
		assert.equal(Streams.copyString(bytes(text), -1), text)
		assert.equal(Streams.copyString(bytes(text), 1, "ISO-8859-1"), "a" .. utf8.char(0xc3, 0xa9))
		assert.equal(Streams.copyString(bytes("")), "")
	end,

	["every name is tested"] = function()
		local missing = {}
		for name in Streams :: any do
			if not COVERED[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Streams names no test covers")
	end,
}
