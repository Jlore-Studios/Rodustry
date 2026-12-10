--!strict
-- Rodustry: original file (GPL-3.0).
-- zlib (src/core/java/Zlib.luau): it inflates what java.util.zip's Deflater wrote at levels 0, 1, 6 and 9
-- (data/upstream/vectors/zlib.json, from tools/extract/Vectors.java), and what it deflates inflates back, both by
-- itself and by Lune's own zlib, an independent implementation.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local assert = require("../../assert")
local base64 = require("../../base64")
local json = require("../../../tools/json")
local Zlib = require("../../../src/core/java/Zlib")

local vectors = json.decode(fs.readFile("data/upstream/vectors/zlib.json"))

local function same(a: buffer, b: buffer): boolean
	return buffer.len(a) == buffer.len(b) and buffer.tostring(a) == buffer.tostring(b)
end

return {
	["it inflates what Java deflated, at every level"] = function()
		for _, sample in vectors.samples do
			local data = base64(sample.data)
			for level, deflated in sample.deflated do
				local got = Zlib.inflate(base64(deflated))
				assert.truthy(same(got, data), `{sample.name} at level {level}: {buffer.len(got)} bytes`)
			end
		end
	end,

	["what it deflates inflates back, by itself and by another zlib"] = function()
		for _, sample in vectors.samples do
			local data = base64(sample.data)
			for _, level in { 0, 1, 6, 9 } do
				local deflated = Zlib.deflate(data, level)
				assert.truthy(same(Zlib.inflate(deflated), data), `{sample.name} at level {level}, by itself`)
				local other = serde.decompress("zlib", buffer.tostring(deflated))
				assert.truthy(other == buffer.tostring(data), `{sample.name} at level {level}, by Lune's zlib`)
			end
		end
	end,

	["it compresses what repeats"] = function()
		for _, sample in vectors.samples do
			if sample.name == "text" or sample.name == "zeros" or sample.name == "tiles" then
				local data = base64(sample.data)
				local size = buffer.len(Zlib.deflate(data))
				assert.truthy(size < buffer.len(data) // 4, `{sample.name}: {size} of {buffer.len(data)} bytes`)
			end
		end
	end,

	["what doesn't compress is stored, never grown"] = function()
		for _, sample in vectors.samples do
			if sample.name == "noise" then
				local data = base64(sample.data)
				local size = buffer.len(Zlib.deflate(data))
				assert.truthy(size <= buffer.len(data) + 11, `noise: {size} of {buffer.len(data)} bytes`)
			end
		end
	end,

	["adler32 is the zlib checksum"] = function()
		assert.equal(Zlib.adler32(buffer.fromstring("Wikipedia")), 0x11E60398)
		assert.equal(Zlib.adler32(buffer.create(0)), 1)
	end,

	["it refuses a broken stream"] = function()
		local good = Zlib.deflate(buffer.fromstring("hello hello hello hello"))
		local badHeader = buffer.create(buffer.len(good))
		buffer.copy(badHeader, 0, good)
		buffer.writeu8(badHeader, 1, 0x00)
		assert.errors(function()
			Zlib.inflate(badHeader)
		end, "bad header")
		local badSum = buffer.create(buffer.len(good))
		buffer.copy(badSum, 0, good)
		local last = buffer.len(badSum) - 1
		buffer.writeu8(badSum, last, (buffer.readu8(badSum, last) + 1) % 256)
		assert.errors(function()
			Zlib.inflate(badSum)
		end, "checksum")
		assert.errors(function()
			Zlib.inflate(buffer.create(3))
		end, "too short")
	end,
}
