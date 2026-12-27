--!strict
-- Rodustry: original file (GPL-3.0).
-- zlib (src/core/java/Zlib.luau): it inflates what java.util.zip's Deflater wrote at levels 0, 1, 6 and 9
-- (data/upstream/vectors/zlib.json, from tools/extract/Vectors.java) and writes the same bytes itself at levels 1 to 9,
-- those samples and save-deflate.json's (tools/extract/VectorsSaves.java, which keeps a recipe for each input and the
-- size and SHA-256 of what Java wrote). What it deflates inflates back, both by itself and by Lune's own zlib, an
-- independent implementation.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local assert = require("../../assert")
local base64 = require("../../base64")
local json = require("../../../tools/json")
local Rand = require("../../../src/core/arc/math/Rand")
local Threads = require("../../../src/core/arc/util/Threads")
local Zlib = require("../../../src/core/java/Zlib")

local vectors = json.decode(fs.readFile("data/upstream/vectors/zlib.json"))

local function same(a: buffer, b: buffer): boolean
	return buffer.len(a) == buffer.len(b) and buffer.tostring(a) == buffer.tostring(b)
end

-- The inputs save-deflate.json's recipes make, as VectorsSaves.java's recipe makes them.
local RECIPES: { [string]: (r: any, b: buffer, length: number, param: number) -> () } = {
	noise = function(r, b, length)
		for i = 0, length - 1 do
			buffer.writeu8(b, i, r:nextInt(256))
		end
	end,
	skew = function(r, b, length, param)
		for i = 0, length - 1 do
			local v = 0
			while v < 255 and r:nextInt(param) ~= 0 do
				v += 1
			end
			buffer.writeu8(b, i, v)
		end
	end,
	words = function(r, b, length, param)
		local words = {}
		for w = 1, param do
			local word = table.create(13, 0)
			local size = 2 + r:nextInt(12)
			for k = 1, size do
				word[k] = 97 + r:nextInt(26)
			end
			words[w] = { word = word, size = size }
		end
		local i = 0
		while i < length do
			local word = words[r:nextInt(1 + r:nextInt(param)) + 1]
			for k = 1, word.size do
				if i < length then
					buffer.writeu8(b, i, word.word[k])
					i += 1
				end
			end
			if i < length then
				buffer.writeu8(b, i, 32)
				i += 1
			end
		end
	end,
	far = function(r, b, length, param)
		local i = 0
		while i < length do
			local n = 3 + r:nextInt(40)
			local copy = i >= param and r:nextInt(3) ~= 0
			for _ = 1, math.min(n, length - i) do
				buffer.writeu8(b, i, if copy then buffer.readu8(b, i - param) else r:nextInt(256))
				i += 1
			end
		end
	end,
	runs = function(r, b, length, param)
		local i = 0
		while i < length do
			local n = 1 + r:nextInt(param)
			local v = r:nextInt(12)
			for _ = 1, math.min(n, length - i) do
				buffer.writeu8(b, i, v)
				i += 1
			end
		end
	end,
	fib = function(r, b, length, param)
		for i = 0, length - 1 do
			local v = 0
			while v < param - 1 and r:nextInt(1000) >= 382 do
				v += 1
			end
			buffer.writeu8(b, i, v * 7)
		end
	end,
	mixed = function(r, b, length, param)
		local i = 0
		while i < length do
			local n, what = 1000 + r:nextInt(30000), r:nextInt(3)
			local v = r:nextInt(256)
			for _ = 1, math.min(n, length - i) do
				if what == 1 and r:nextInt(param) == 0 then
					v = r:nextInt(256)
				end
				buffer.writeu8(
					b,
					i,
					if what == 0 then r:nextInt(256) elseif what == 1 then v else r:nextInt(16) * r:nextInt(16)
				)
				i += 1
			end
		end
	end,
}

local function sha256(b: buffer): string
	return serde.hash("sha256", buffer.tostring(b))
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

	["it writes the bytes Java's Deflater does"] = function()
		local count = 0
		for _, sample in vectors.samples do
			for _, level in { 1, 6, 9 } do
				local got = Zlib.deflate(base64(sample.data), level)
				local want = base64(sample.deflated[tostring(level)])
				assert.truthy(same(got, want), `{sample.name} at level {level}: {buffer.len(got)} bytes`)
				count += 1
			end
		end
		assert.equal(count, 18)
	end,

	["it writes the bytes Java's Deflater does at every level, past one block and one window"] = function()
		local cases = json.decode(fs.readFile("data/upstream/vectors/save-deflate.json"))
		assert.truthy(#cases >= 25, `{#cases} cases`)
		for _, case in cases do
			local label = `{case.kind} {case.length} {case.param}`
			local data = buffer.create(case.length)
			RECIPES[case.kind](Rand.new(case.seed), data, case.length, case.param)
			assert.equal(sha256(data), case.sha256, `{label}: the input`)
			assert.equal(#case.levels, 9)
			for level, want in case.levels do
				local got = Zlib.deflate(data, level)
				assert.equal(buffer.len(got), want[1], `{label} at level {level}: size`)
				assert.equal(sha256(got), want[2], `{label} at level {level}`)
			end
		end
	end,

	["it takes levels 0 to 9"] = function()
		for _, level in { -1, 10, 1.5 } do
			assert.errors(function()
				Zlib.deflate(buffer.create(1), level)
			end, "level")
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

	["what doesn't compress is stored, in the blocks Java stores it in"] = function()
		for _, sample in vectors.samples do
			if sample.name == "noise" then
				local data = base64(sample.data)
				local size = buffer.len(Zlib.deflate(data))
				-- zlib ends a block every 16383 symbols, and a stored one costs 5 bytes; 6 more are the zlib wrapper.
				assert.equal(size, buffer.len(data) + 6 + 5 * 4, `noise: {size} of {buffer.len(data)} bytes`)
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
		end, "incorrect header check")
		local badSum = buffer.create(buffer.len(good))
		buffer.copy(badSum, 0, good)
		local last = buffer.len(badSum) - 1
		buffer.writeu8(badSum, last, (buffer.readu8(badSum, last) + 1) % 256)
		assert.errors(function()
			Zlib.inflate(badSum)
		end, "incorrect data check")
		assert.errors(function()
			Zlib.inflate(buffer.create(3))
		end, "too short")
	end,

	["a stream that grows past what it may be is stopped there"] = function()
		local zeros = buffer.create(1000000)
		local small = Zlib.deflate(zeros)
		assert.truthy(buffer.len(small) < 1100)
		for _, most in { 0, 1, 1023, 1024, 5000, 999999 } do
			local result, problem = Zlib.inflatePrefix(small, nil, nil, most)
			assert.equal(problem, "too large", tostring(most))
			assert.truthy(buffer.len(result) <= most)
		end
		local result, problem = Zlib.inflatePrefix(small, nil, nil, 1000000)
		assert.equal(problem, nil)
		assert.truthy(same(result, zeros))
		-- One that is stored as it is.
		local stored = Zlib.deflate(buffer.fromstring("ab"), 0)
		assert.equal(select(2, Zlib.inflatePrefix(stored, nil, nil, 1)), "too large")
		assert.equal(select(2, Zlib.inflatePrefix(stored, nil, nil, 2)), nil)
	end,

	["two that are deflated by turns come out as each does alone"] = function()
		local function text(seed: number): buffer
			local data = buffer.create(150000)
			for at = 0, buffer.len(data) - 1 do
				seed = (seed * 1103515245 + 12345) % 2147483648
				buffer.writeu8(data, at, if seed // 65536 % 3 == 0 then seed // 65536 % 40 else at // 50 % 7)
			end
			return data
		end
		local a, b = text(1), text(2)
		local aloneA, aloneB = Zlib.deflate(a), Zlib.deflate(b)
		local results: { buffer } = {}
		local threads: { thread } = {}
		for i, data in { a, b } do
			threads[i] = coroutine.create(function()
				results[i] = Zlib.deflate(data)
			end)
		end
		local turns = 0
		while coroutine.status(threads[1]) ~= "dead" or coroutine.status(threads[2]) ~= "dead" do
			for _, thread in threads do
				if coroutine.status(thread) ~= "dead" then
					Threads.restingBy(coroutine.yield :: any, function()
						assert.truthy(coroutine.resume(thread))
					end)
					turns += 1
				end
			end
		end
		assert.truthy(turns > 40, `{turns} turns`)
		assert.truthy(same(results[1], aloneA))
		assert.truthy(same(results[2], aloneB))
	end,

	["it says of a damaged stream what Java's Inflater does"] = function()
		-- [the stream, its message or null, how many bytes come out]
		local said = 0
		for i, row in json.decode(fs.readFile("data/upstream/vectors/save-inflate.json")) do
			local stream = buffer.fromstring((string.gsub(row[1], "..", function(byte)
				return string.char(tonumber(byte, 16) :: number)
			end)))
			local result, problem = Zlib.inflatePrefix(stream)
			local want = row[2]
			if want == "more" then
				assert.truthy(problem == "unexpected end of stream" or problem == "missing checksum", `{i}: {problem}`)
			elseif want == "a dictionary" then
				assert.equal(problem, "preset dictionaries are not supported", `{i}`)
			else
				assert.equal(problem, want, `{i}`)
			end
			if want == nil or want == "more" then
				assert.equal(buffer.len(result), row[3], `{i}: bytes`)
			end
			said += 1
		end
		assert.equal(said, 700)
	end,
}
