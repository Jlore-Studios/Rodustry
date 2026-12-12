--!strict
-- Rodustry: original file (GPL-3.0).
-- UBJsonWriter and UBJsonReader (src/core/arc/util/serialization/UBJson*): the exact bytes of each type, and
-- round-trips of trees through a buffer.

local assert = require("../../../../assert")
local ByteArrayInputStream = require("../../../../../src/core/java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../../../../src/core/java/ByteArrayOutputStream")
local DataInputStream = require("../../../../../src/core/java/DataInputStream")
local DataOutputStream = require("../../../../../src/core/java/DataOutputStream")
local JsonValue = require("../../../../../src/core/arc/util/serialization/JsonValue")
local UBJsonReader = require("../../../../../src/core/arc/util/serialization/UBJsonReader")
local UBJsonWriter = require("../../../../../src/core/arc/util/serialization/UBJsonWriter")

local function bytesOf(build: (UBJsonWriter.UBJsonWriter) -> ()): buffer
	local out = ByteArrayOutputStream.new()
	local writer = UBJsonWriter.new(DataOutputStream.new(out))
	build(writer)
	writer:flush()
	return out:toByteArray()
end

local function bytesToString(b: buffer): string
	local parts = {}
	for i = 0, buffer.len(b) - 1 do
		table.insert(parts, string.char(buffer.readu8(b, i)))
	end
	return table.concat(parts)
end

local function readBack(b: buffer): JsonValue.JsonValue?
	local input = DataInputStream.new(ByteArrayInputStream.new(b))
	return UBJsonReader.new():parseWihoutClosing(input)
end

return {
	["each type writes its marker and bytes"] = function()
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:valueNull()
			end)),
			"Z"
		)
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:valueBool(true)
				w:valueBool(false)
			end)),
			"TF"
		)
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:valueInt(5)
			end)),
			"l\0\0\0\5"
		)
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:valueLong(0, 7)
			end)),
			"L\0\0\0\0\0\0\0\7"
		)
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:valueString("hi")
			end)),
			"Si\2hi"
		)
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:object()
				w:pop()
			end)),
			"{}"
		)
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:array()
				w:pop()
			end)),
			"[]"
		)
	end,

	["names write a length-prefixed string"] = function()
		local b = bytesOf(function(w)
			w:object()
			w:set("a", 1)
			w:pop()
		end)
		assert.equal(bytesToString(b), "{i\1al\0\0\0\1}")
	end,

	["value writes numbers by size, and errors on tables"] = function()
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:value(5)
			end)),
			"l\0\0\0\5"
		)
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:value(5.5)
			end)),
			"D@\22\0\0\0\0\0\0"
		)
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:value("s")
			end)),
			"Si\1s"
		)
		assert.errors(function()
			bytesOf(function(w)
				w:value({})
			end)
		end, "IOException: Unknown object type.")
	end,

	["optimized arrays write one marker and count"] = function()
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:valueInts({ 1, 2 })
			end)),
			"[$l#l\0\0\0\2\0\0\0\1\0\0\0\2"
		)
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:valueBools({ true, false })
			end)),
			"[TF]"
		)
		assert.equal(
			bytesToString(bytesOf(function(w)
				w:valueShorts({})
			end)),
			"[$I#l\0\0\0\0"
		)
	end,

	["trees round-trip through a buffer"] = function()
		local root = JsonValue.new(JsonValue.ValueType.object)
		root:addChild("n", JsonValue.newLong(0, 42, nil))
		root:addChild("s", JsonValue.newString("héllo"))
		root:addChild("t", JsonValue.newBool(true))
		local array = JsonValue.new(JsonValue.ValueType.array)
		array:addChild(JsonValue.newDouble(0.5, nil))
		array:addChild(JsonValue.new(JsonValue.ValueType.nullValue))
		root:addChild("a", array)
		local b = bytesOf(function(w)
			w:valueJson(root)
		end)
		local back = readBack(b) :: JsonValue.JsonValue
		assert.equal(back:getLong("n"), 42)
		assert.equal(back:getString("s"), "héllo")
		assert.equal(back:getBoolean("t"), true)
		assert.equal(back:get(3):get(0):asDouble(), 0.5)
		assert.truthy(back:get(3):get(1):isNull())
		-- And the tree writes back to the same bytes.
		local again = bytesOf(function(w)
			w:valueJson(back)
		end)
		assert.equal(buffer.len(again), buffer.len(b))
		for i = 0, buffer.len(b) - 1 do
			assert.equal(buffer.readu8(again, i), buffer.readu8(b, i), `byte {i}`)
		end
	end,

	["unrecognized data errors"] = function()
		local input = DataInputStream.new(ByteArrayInputStream.new(buffer.fromstring("Q")))
		local ok, err = pcall(function()
			UBJsonReader.new():parseWihoutClosing(input)
		end)
		assert.equal(ok, false)
		assert.truthy(string.find(tostring(err), "Unrecognized data type", 1, true) ~= nil, tostring(err))
	end,
}
