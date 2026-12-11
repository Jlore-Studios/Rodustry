--!strict
-- Rodustry: original file (GPL-3.0).
-- Writes (src/core/arc/util/io/Writes.luau) over the port's DataOutputStream and Arc's ReusableByteOutStream: the
-- write scripts of data/upstream/vectors/io.json (tools/extract/Vectors.java's io(), replayed by tests/io.luau) write
-- Java's bytes, call for call, with Java's size(), capacity and errors. The values cover each type's edges: -0, NaNs
-- with payloads (written as Java's one NaN), the extremes, longs that carry, strings with NUL, every UTF-8 length,
-- pairs and lone surrogates, null, and writeUTF's 65535-byte limit from both sides.

local assert = require("../../../../assert")
local io = require("../../../../io")
local ByteArrayInputStream = require("../../../../../src/core/java/ByteArrayInputStream")
local DataInputStream = require("../../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../../src/core/java/DataOutputStream")
local JavaString = require("../../../../../src/core/java/JavaString")
local Reads = require("../../../../../src/core/arc/util/io/Reads")
local ReusableByteOutStream = require("../../../../../src/core/arc/util/io/ReusableByteOutStream")
local Writes = require("../../../../../src/core/arc/util/io/Writes")

-- Writes' names the hand tests below cover.
local ELSEWHERE = { get = true, close = true }

-- s as Java's chars, back as a Luau string: one spelling for each Java string.
local function normal(s: string): string
	local chars, count = JavaString.toChars(s)
	return JavaString.fromChars(chars, 0, count)
end

return {
	["it writes Java's bytes"] = function()
		local failures = {}
		for i, script in io.vectors.writes do
			io.replayWrite(script, `script {i}`, failures)
		end
		assert.none(failures, io.summary(failures))
	end,

	["what it writes, the port reads back"] = function()
		-- The long strings, whose bytes the vectors hold only as a digest: readUTF and str read them back.
		for i, script in io.vectors.writes do
			if script.hex == nil then
				local out = io.replayWrite(script, `script {i}`, {})
				local input = DataInputStream.new(ByteArrayInputStream.new(out:toByteArray()))
				local r = Reads.new(input)
				local written = {}
				for _, op in script.ops do
					if op.error == nil and (op.op == "str" or op.op == "writeUTF") then
						table.insert(written, normal(io.str(op) :: string))
					end
				end
				for k, want in written do
					local got = if k % 2 == 1 then r:str() else r:str(65535)
					assert.truthy(normal(got) == want, `script {i}: string {k} reads back as written`)
				end
				assert.equal(r:i(), 7, `script {i}: the int after the strings`)
			end
		end
	end,

	["every method is replayed or tested by hand"] = function()
		local covered = {}
		for _, name in io.writesCovered do
			covered[name] = true
		end
		local missing = {}
		for name, value in Writes :: any do
			if type(value) == "function" and not covered[name] and not ELSEWHERE[name] then
				table.insert(missing, name)
			end
		end
		table.sort(missing)
		assert.none(missing, "Writes methods no vector or hand test covers")
	end,

	["get is the constructor, and close closes what it can"] = function()
		local out = ReusableByteOutStream.new()
		local w = Writes.get(DataOutputStream.new(out))
		w:i(1)
		assert.equal(out:size(), 4)
		local closed = 0
		local closing = Writes.new({
			writeInt = function() end,
			close = function()
				closed += 1
			end,
		})
		closing:close()
		assert.equal(closed, 1, "close() closes an output that has close")
		Writes.new({ writeInt = function() end }):close()
	end,

	["b with an array and no range writes all of it"] = function()
		local out = ReusableByteOutStream.new(1)
		local w = Writes.new(DataOutputStream.new(out))
		w:b(buffer.fromstring("abc"))
		w:b(buffer.fromstring("xyz"), 1, 2)
		assert.equal(buffer.tostring(out:toByteArray()), "abcyz")
	end,
}
