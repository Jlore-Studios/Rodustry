--!strict
-- Rodustry: original file (GPL-3.0).
-- SaveFileReader's regions, chunks and string maps (src/core/io/SaveFileReader.luau) against what Java's write and read
-- (data/upstream/vectors/save-chunks.json, tools/extract/VectorsSaves.java's chunks()): each case there is here under
-- its name, doing the same calls. Its errors, with their causes, must be Java's.

local fs = require("@lune/fs")
local assert = require("../../assert")
local calls = require("../../calls")
local io = require("../../io")
local json = require("../../../tools/json")
local ByteArrayInputStream = require("../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../src/core/java/ByteArrayOutputStream")
local CounterInputStream = require("../../../src/core/arc/util/io/CounterInputStream")
local DataInputStream = require("../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../src/core/java/DataOutputStream")
local SaveFileReader = require("../../../src/core/io/SaveFileReader")
local StringMap = require("../../../src/core/arc/struct/StringMap")
local Throwable = require("../../../src/core/java/Throwable")

local cases = json.decode(fs.readFile("data/upstream/vectors/save-chunks.json"))

local ver: any = setmetatable({}, SaveFileReader)

local KEYS = {
	"name",
	"author",
	"rules",
	"width",
	"height",
	"wave",
	"description",
	"steamid",
	"build",
	"saved",
	"",
	"kéy",
}

local WRITES: { [string]: (out: any) -> () } = {
	["region"] = function(out)
		ver:writeRegion("meta", out, function(o)
			o:writeInt(77)
			o:writeUTF("hello")
		end)
	end,
	["nested"] = function(out)
		ver:writeRegion("a", out, function(o)
			o:writeByte(1)
			ver:writeChunk(o, function(w)
				w:str("inner")
			end)
			ver:writeChunk(o, function(w)
				w:f(1.5)
			end)
			o:writeByte(2)
		end)
		ver:writeChunk(out, function(w)
			w:b(9)
		end)
	end,
	["three deep"] = function(out)
		ver:writeChunk(out, function(a)
			a:i(1)
			ver:writeChunk(a.output, function(b)
				b:i(2)
				ver:writeChunk(b.output, function(c)
					c:i(3)
				end)
				b:i(4)
			end)
			a:i(5)
		end)
	end,
	["two regions"] = function(out)
		out:writeByte(3)
		ver:writeRegion("a", out, function(o)
			o:writeShort(4)
		end)
		ver:writeRegion("b", out, function(o)
			o:writeLong(0, 5)
		end)
	end,
	["write fails"] = function(out)
		ver:writeRegion("map", out, function(o)
			o:writeInt(1)
			error("IOException: no tile", 0)
		end)
	end,
	["write fails nested"] = function(out)
		ver:writeRegion("map", out, function(o)
			ver:writeRegion("in", o, function()
				error("IllegalStateException", 0)
			end)
		end)
	end,
	["after a failure"] = function(out)
		ver:writeChunk(out, function(w)
			w:i(6)
		end)
	end,
	["string map"] = function(out)
		local map = StringMap.new()
		for i, key in KEYS do
			map:put(key, if (i - 1) % 4 == 3 then "" else `value {i - 1}`)
		end
		ver:writeStringMap(out, map)
	end,
	["empty map"] = function(out)
		ver:writeStringMap(out, StringMap.new())
	end,
}

local READS: { [string]: (in_: any, counter: any) -> any } = {
	["region"] = function(in_, c)
		local s = ""
		ver:readRegion("meta", in_, c, function(i)
			s = `{i:readInt()}{i:readUTF()}`
		end)
		return s
	end,
	["region read short"] = function(in_, c)
		ver:readRegion("meta", in_, c, function(i)
			i:readInt()
		end)
	end,
	["region cut"] = function(in_, c)
		ver:readRegion("meta", in_, c, function(i)
			i:readInt()
			i:readUTF()
		end)
	end,
	["no region"] = function(in_, c)
		ver:readRegion("content", in_, c, function() end)
	end,
	["nested"] = function(in_, c)
		local s = ""
		ver:readRegion("a", in_, c, function(i)
			s ..= i:readByte()
			local n = ver:readChunkReads(i, function(r, len)
				s ..= `{r:str()}{len}`
			end)
			s ..= n
			ver:skipChunk(i)
			s ..= i:readByte()
		end)
		local n = ver:readChunk(in_, function(i, len)
			s ..= `{i:readByte()}{len}`
		end)
		return s .. n
	end,
	["two regions"] = function(in_, c)
		local s = `{in_:readByte()}`
		ver:readRegion("a", in_, c, function(i)
			s ..= i:readShort()
		end)
		ver:readRegion("b", in_, c, function(i)
			s ..= `{i:readInt()}{i:readInt()}`
		end)
		return s
	end,
	["skip too far"] = function(in_)
		ver:skipChunk(in_)
	end,
	["short chunks"] = function(in_, c)
		local s = ""
		local n = ver:readLegacyShortChunk(in_, function(r, len)
			s ..= `{r:b()}{r:b()}{len}`
		end)
		s ..= n
		ver:skipLegacyShortChunk(in_)
		s ..= c.count
		ver:skipLegacyShortChunk(in_)
		return s
	end,
	["string map"] = function(in_)
		return ver:readStringMap(in_):toString()
	end,
	["string map cut"] = function(in_)
		return ver:readStringMap(in_):toString()
	end,
}

-- An error and its causes, each its simple class name and message, as VectorsSaves.java's errors writes them.
local function errors(err: any): { string }
	local list = {}
	local at: any = Throwable.of(err)
	while at ~= nil do
		local message = at:getMessage()
		table.insert(list, Throwable.simpleName(at.className) .. (if message ~= nil then `: {message}` else ""))
		at = at:getCause()
	end
	return list
end

return {
	["it writes and reads what Java does, and fails as Java does"] = function()
		local failures: { string } = {}
		local seen: { [string]: boolean } = {}
		for _, case in cases do
			local bytes = ByteArrayOutputStream.new()
			local counter: any = nil
			local reads = case.input ~= nil
			local ok, got
			if reads then
				seen[`read {case.name}`] = true
				counter = CounterInputStream.new(ByteArrayInputStream.new(io.unhex(case.input)))
				ok, got = pcall(READS[case.name], DataInputStream.new(counter), counter)
			else
				seen[`write {case.name}`] = true
				ok, got = pcall(WRITES[case.name], DataOutputStream.new(bytes))
			end
			if ok ~= (case.error == nil) then
				table.insert(failures, `{case.name}: {if ok then "no error" else tostring(got)}`)
			elseif not ok then
				local list, want = table.concat(errors(got), " | "), table.concat(case.error, " | ")
				if list ~= want then
					table.insert(failures, `{case.name}: raised {list}, Java's {want}`)
				end
			elseif reads and tostring(if got == nil then "null" else got) ~= case.got then
				table.insert(failures, `{case.name}: got {tostring(got)}, Java's {case.got}`)
			end
			if reads and counter.count ~= case.count then
				table.insert(failures, `{case.name}: count {counter.count}, Java's {case.count}`)
			elseif not reads and io.hex(bytes:toByteArray()) ~= case.hex then
				table.insert(failures, `{case.name}: wrote {io.hex(bytes:toByteArray())}, Java's {case.hex}`)
			end
		end
		for name in WRITES do
			assert.truthy(seen[`write {name}`], `Java writes {name}`)
		end
		for name in READS do
			assert.truthy(seen[`read {name}`], `Java reads {name}`)
		end
		assert.none(failures, calls.summary(failures))
	end,

	["read and write are each version's own"] = function()
		assert.errors(function()
			ver:read(nil, nil, nil)
		end, "AbstractMethodError")
		assert.errors(function()
			ver:write(nil, nil)
		end, "AbstractMethodError")
	end,

	["a custom chunk is written, to clients too, unless it says otherwise"] = function()
		local chunk = SaveFileReader.customChunk({})
		assert.equal(chunk:shouldWrite(), true)
		assert.equal(chunk:writeNet(), true)
		local quiet = SaveFileReader.customChunk({
			shouldWrite = function()
				return false
			end,
		})
		assert.equal(quiet:shouldWrite(), false)
		assert.equal(quiet:writeNet(), true)
	end,

	["old names of content lead to the new ones"] = function()
		assert.equal(SaveFileReader.mapFallback("titan-factory"), "legacy-unit-factory-ground")
		assert.equal(SaveFileReader.mapFallback("router"), "router")
		assert.equal(SaveFileReader.fallback.size, 51)
		assert.equal(SaveFileReader.modContentNameMap.size, 4)
	end,
}
