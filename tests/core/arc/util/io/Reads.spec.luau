--!strict
-- Rodustry: original file (GPL-3.0).
-- Reads (src/core/arc/util/io/Reads.luau) over the port's DataInputStream, Arc's CounterInputStream and
-- ReusableByteInStream: the read scripts of data/upstream/vectors/io.json (tools/extract/Vectors.java's io(), replayed
-- by tests/io.luau) read what Java's read, call for call, with Java's errors, counts and positions. They read back
-- what the write scripts wrote, read random bytes at random, read modified UTF-8 well and badly formed through
-- readUTF, str() and str(maxLen), and meet the end of the input part-way through every kind of value.

local assert = require("../../../../assert")
local io = require("../../../../io")
local ByteArrayInputStream = require("../../../../../src/core/java/ByteArrayInputStream")
local DataInputStream = require("../../../../../src/core/java/DataInputStream")
local Reads = require("../../../../../src/core/arc/util/io/Reads")

-- Reads' names the hand tests below cover.
local ELSEWHERE = { get = true, close = true }

local function reads(text: string): any
	return Reads.new(DataInputStream.new(ByteArrayInputStream.new(buffer.fromstring(text))))
end

return {
	["it reads what Java's reads"] = function()
		local failures = {}
		for i, script in io.vectors.reads do
			io.replayRead(script, `script {i}`, failures)
		end
		assert.none(failures, io.summary(failures))
	end,

	["every method is replayed or tested by hand"] = function()
		local covered = {}
		for _, name in io.readsCovered do
			covered[name] = true
		end
		local missing = {}
		for name, value in Reads :: any do
			if type(value) == "function" and not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Reads methods no vector or hand test covers")
	end,

	["get is the constructor, and close closes what it can"] = function()
		local r = Reads.get(
			DataInputStream.new(ByteArrayInputStream.new(buffer.fromstring(string.char(0x00, 0x00, 0x00, 0x05))))
		)
		assert.equal(r:i(), 5)
		local closed = 0
		Reads.new({
			close = function()
				closed += 1
			end,
		}):close()
		assert.equal(closed, 1, "close() closes an input that has close")
		Reads.new({}):close()
	end,

	["checkEOF is -1 for an input that isn't an InputStream"] = function()
		local r = Reads.new({
			read = function()
				return 7
			end,
		})
		assert.equal(r:checkEOF(), -1)
		assert.equal(reads(string.char(0x09)):checkEOF(), 9)
	end,

	["str(maxLen) keeps its arrays and grows them"] = function()
		local r = reads(
			string.char(0x00, 0x03) .. "abc" .. string.char(0x00, 0x01) .. "d" .. string.char(0x00, 0x05) .. "efghi"
		)
		assert.equal(r:str(10), "abc")
		local held = r.bytearr
		assert.equal(r:str(10), "d")
		assert.truthy(rawequal(r.bytearr, held), "a shorter string reuses the arrays")
		assert.equal(r:str(0), "efghi")
	end,
}
