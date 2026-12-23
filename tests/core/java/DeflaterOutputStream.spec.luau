--!strict
-- Rodustry: original file (GPL-3.0).
-- DeflaterOutputStream (src/core/java/DeflaterOutputStream.luau) and Arc's FastDeflaterOutputStream on top of it:
-- what is written reaches the wrapped stream as the zlib stream Java's wrote in data/upstream/vectors/io.json's zlib
-- scripts ("hex"), which Lune's own zlib (an independent implementation) and the port's InflaterInputStream inflate
-- back to what was written ("raw"). By hand: finish, flush, close and writes after them.

local serde = require("@lune/serde")
local assert = require("../../assert")
local io = require("../../io")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local DeflaterOutputStream = require("../../../src/core/java/DeflaterOutputStream")
local FastDeflaterOutputStream = require("../../../src/core/arc/util/io/FastDeflaterOutputStream")
local InflaterInputStream = require("../../../src/core/java/InflaterInputStream")
local OutputStream = require("../../../src/core/java/OutputStream")
local Rand = require("../../../src/core/arc/math/Rand")
local Threads = require("../../../src/core/arc/util/Threads")

-- An OutputStream that counts its flushes and closes.
local Counting = setmetatable({}, OutputStream)
Counting.__index = Counting

local function counting(): any
	local self: any = setmetatable({ inner = ByteArrayOutputStream.new(), flushes = 0, closes = 0 }, Counting)
	return self
end

function Counting.write(self: any, b: any, off: number?, len: number?)
	self.inner:write(b, off, len)
end

function Counting.flush(self: any)
	self.flushes += 1
end

function Counting.close(self: any)
	self.closes += 1
end

return {
	["it writes Java's bytes, and they inflate back by Lune's zlib and by the port"] = function()
		local count = 0
		for i, script in io.vectors.zlib do
			if script.raw ~= nil then
				local raw = io.unhex(script.raw)
				local out = ByteArrayOutputStream.new()
				local s = if script.fast then FastDeflaterOutputStream.new(out) else DeflaterOutputStream.new(out)
				if script.fast then
					for k = 0, buffer.len(raw) - 1 do
						s:write(buffer.readi8(raw, k))
					end
				else
					s:write(raw)
				end
				s:close()
				local deflated = out:toByteArray()
				assert.equal(
					buffer.tostring(deflated),
					buffer.tostring(io.unhex(script.hex)),
					`script {i}, Java's bytes`
				)
				assert.equal(
					serde.decompress("zlib", buffer.tostring(deflated)),
					buffer.tostring(raw),
					`script {i}, Lune`
				)
				local back = InflaterInputStream.new(ByteArrayInputStream.new(deflated)):readAllBytes()
				assert.equal(buffer.tostring(back), buffer.tostring(raw), `script {i}, the port`)
				count += 1
			end
		end
		assert.truthy(count >= 10, `{count} scripts`)
	end,

	["finish writes the stream once; close finishes and closes"] = function()
		local out = counting()
		local s = DeflaterOutputStream.new(out)
		s:write(buffer.fromstring("abc"))
		s:write(buffer.fromstring("xdefx"), 1, 3)
		s:write(0x167)
		s:flush()
		assert.equal(out.flushes, 1, "flush flushes the wrapped stream")
		assert.equal(out.inner:size(), 0, "nothing is written before finish")
		s:finish()
		local size = out.inner:size()
		assert.equal(serde.decompress("zlib", buffer.tostring(out.inner:toByteArray())), "abcdefg")
		s:finish()
		assert.equal(out.inner:size(), size, "a second finish writes nothing")
		io.raises(function()
			s:write(1)
		end, "IOException: write beyond end of stream")
		s:close()
		s:close()
		assert.equal(out.closes, 1, "close closes the wrapped stream once")
		assert.equal(out.inner:size(), size)
	end,

	["it checks a range, and writes nothing for an empty one"] = function()
		local out = counting()
		local s = DeflaterOutputStream.new(out)
		for _, range in { { -1, 1 }, { 0, -1 }, { 2, 2 } } do
			io.raises(function()
				s:write(buffer.create(3), range[1], range[2])
			end, "IndexOutOfBoundsException")
		end
		s:write(buffer.create(3), 3, 0)
		s:close()
		assert.equal(serde.decompress("zlib", buffer.tostring(out.inner:toByteArray())), "")
	end,

	["it deflates at Java's default level, whose header Java's streams start with"] = function()
		local java = string.sub(io.vectors.zlib[1].hex, 1, 4)
		assert.equal(java, "789c", "Java's default level")
		for _, make in { DeflaterOutputStream.new, FastDeflaterOutputStream.new } do
			local out = ByteArrayOutputStream.new()
			local s = make(out)
			s:write(buffer.fromstring(string.rep("level", 50)))
			s:close()
			assert.equal(io.hex(out:toByteArray()):sub(1, 4), java)
		end
	end,

	["one write can be many times its first buffer"] = function()
		local out = ByteArrayOutputStream.new()
		local s = DeflaterOutputStream.new(out)
		local text = string.rep("abcdefghij", 500)
		s:write(buffer.fromstring(text))
		s:close()
		assert.equal(serde.decompress("zlib", buffer.tostring(out:toByteArray())), text)
	end,

	["it grows past its first buffer"] = function()
		local out = ByteArrayOutputStream.new()
		local s = FastDeflaterOutputStream.new(out)
		local text = string.rep("0123456789", 300)
		for k = 1, #text do
			s:write(string.byte(text, k) + 256)
		end
		s:write(buffer.fromstring(text))
		s:close()
		assert.equal(serde.decompress("zlib", buffer.tostring(out:toByteArray())), text .. text)
	end,

	["a host may rest while it writes, and gets the same bytes"] = function()
		local rand = Rand.new(3)
		local data = buffer.create(200000)
		for i = 0, buffer.len(data) - 1 do
			buffer.writeu8(data, i, rand:randomInt(40))
		end
		local function deflated(): string
			local out = ByteArrayOutputStream.new()
			local s = FastDeflaterOutputStream.new(out)
			s:write(data)
			s:close()
			return buffer.tostring(out:toByteArray())
		end

		local plain = deflated()
		local rests, inside = 0, false
		Threads.setRest(function()
			rests += 1
			if not inside then
				-- What goes on meanwhile can write a stream of its own.
				inside = true
				assert.truthy(deflated() == plain, "the same bytes in a rest")
			end
		end)
		local ok, rested: any = pcall(deflated)
		Threads.setRest(nil)
		assert.equal(ok, true)
		assert.truthy(rested == plain, "the same bytes")
		-- one for each 8192 bytes, and that twice
		assert.truthy(rests >= 2 * (200000 // 8192), `{rests} rests`)
	end,
}
