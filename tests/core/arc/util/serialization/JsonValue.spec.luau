--!strict
-- Rodustry: original file (GPL-3.0).
-- JsonValue (src/core/arc/util/serialization/JsonValue.luau): its constructors and setters, every conversion and
-- test of values in every type, arrays, the named and indexed getters, edits, output, trace and iteration.

local assert = require("../../../../assert")
local Long = require("../../../../../src/core/java/Long")
local Num = require("../../../../../src/core/java/Num")
local JsonReader = require("../../../../../src/core/arc/util/serialization/JsonReader")
local JsonValue = require("../../../../../src/core/arc/util/serialization/JsonValue")
local JsonWriter = require("../../../../../src/core/arc/util/serialization/JsonWriter")

local OutputType = JsonWriter.OutputType
local ValueType = JsonValue.ValueType

-- f's error message, without the position error() puts before it.
local function message(f: () -> ()): string
	local ok, err = pcall(f)
	assert.equal(ok, false, "errors")
	return (string.gsub(tostring(err), "^[^:]*:%d+: ", ""))
end

return {
	["constructors make each type"] = function()
		assert.equal(JsonValue.new(ValueType.object):type(), ValueType.object)
		assert.equal(JsonValue.newString("x"):asString(), "x")
		assert.truthy(JsonValue.newString(nil):isNull())
		assert.equal(JsonValue.newDouble(1.5, "1.5"):asDouble(), 1.5)
		assert.equal(JsonValue.newLong(0, 7, "7"):asLong(), 7)
		assert.equal(JsonValue.newBool(true):asBoolean(), true)
		assert.truthy(JsonValue.new(ValueType.array):isArray())
		assert.truthy(JsonValue.new(ValueType.object):isObject())
		assert.truthy(JsonValue.newDouble(0):isNumber())
		assert.truthy(JsonValue.newLong(0, 0):isNumber())
		assert.truthy(JsonValue.newLong(0, 0):isLong())
		assert.truthy(JsonValue.newDouble(0):isDouble())
		assert.truthy(JsonValue.newBool(false):isBoolean())
		assert.truthy(JsonValue.newString(nil):isNull())
		assert.truthy(JsonValue.newString(nil):isValue())
		assert.equal(JsonValue.new(ValueType.object):isValue(), false)
	end,

	["setters switch the type"] = function()
		local v = JsonValue.new(ValueType.object)
		v:setString("a")
		assert.truthy(v:isString())
		v:setDouble(2, nil)
		assert.truthy(v:isDouble())
		assert.equal(v:asString(), "2.0")
		v:setLong(0, 3, nil)
		assert.truthy(v:isLong())
		assert.equal(v:asString(), "3")
		v:setBool(false)
		assert.truthy(v:isBoolean())
		v:setString(nil)
		assert.truthy(v:isNull())
		assert.equal(v:asString(), nil)
	end,

	["asString keeps the text or writes the value"] = function()
		assert.equal(JsonValue.newString("s"):asString(), "s")
		assert.equal(JsonValue.newDouble(0.5, "00.5"):asString(), "00.5")
		assert.equal(JsonValue.newLong(0, 9, nil):asString(), "9")
		assert.equal(JsonValue.newLong(0xFFFFFFFF, 0xFFFFFFFF, nil):asString(), "-1")
		assert.equal(JsonValue.newBool(true):asString(), "true")
	end,

	["longs read as one number and exactly as halves"] = function()
		local hi, lo = Long.fromNumber(2 ^ 60 + 123)
		local v = JsonValue.newLong(hi, lo, nil)
		assert.equal(v:asLong(), 2 ^ 60 + 123)
		local rhi, rlo = v:longHalves()
		assert.equal(rhi, hi)
		assert.equal(rlo, lo)
		-- Past 2^53 the single number is the nearest double, but the halves stay exact.
		local big = JsonValue.newString("9223372036854775807")
		assert.equal(big:asLong(), 9223372036854775807)
		local bhi, blo = big:longHalves()
		assert.equal(Long.toDecimal(bhi, blo), "9223372036854775807")
	end,

	["strings convert as Java's parsers do"] = function()
		assert.equal(JsonValue.newString("007"):asInt(), 7)
		assert.equal(JsonValue.newString("-0"):asInt(), 0)
		assert.equal(JsonValue.newString("1.5"):asFloat(), Num.f32(1.5))
		assert.equal(JsonValue.newString("1e2"):asDouble(), 100)
		assert.equal(JsonValue.newString("-Infinity"):asDouble(), -math.huge)
		assert.equal(JsonValue.newString("NaN"):asDouble() ~= 0, true)
		assert.equal(JsonValue.newString("127"):asByte(), 127)
		assert.equal(JsonValue.newString("32767"):asShort(), 32767)
		assert.equal(JsonValue.newString("A"):asChar(), 65)
		assert.equal(JsonValue.newString(""):asChar(), 0)
		assert.equal(JsonValue.newString("TRUE"):asBoolean(), true)
		assert.equal(JsonValue.newString("yes"):asBoolean(), false)
		assert.equal(
			message(function()
				JsonValue.newString(""):asInt()
			end),
			'For input string: ""'
		)
		assert.equal(
			message(function()
				JsonValue.newString("12a"):asLong()
			end),
			'For input string: "12a"'
		)
		assert.equal(
			message(function()
				JsonValue.newString("1.5x"):asDouble()
			end),
			'For input string: "1.5x"'
		)
		assert.equal(
			message(function()
				JsonValue.newString("128"):asByte()
			end),
			'Value out of range. Value:"128" Radix:10'
		)
	end,

	["numbers narrow as Java's casts do"] = function()
		assert.equal(JsonValue.newDouble(1.9):asInt(), 1)
		assert.equal(JsonValue.newDouble(-1.9):asInt(), -1)
		assert.equal(JsonValue.newDouble(300):asByte(), 44)
		assert.equal(JsonValue.newLong(0, 70000):asShort(), 4464)
		assert.equal(JsonValue.newBool(true):asInt(), 1)
		assert.equal(JsonValue.newDouble(0):asBoolean(), false)
		assert.equal(JsonValue.newDouble(0.5):asBoolean(), true)
	end,

	["get walks the list by index or case-insensitive name"] = function()
		local root = JsonValue.new(ValueType.object)
		local a = JsonValue.newString("1")
		root:addChild("Count", a)
		local b = JsonValue.newDouble(2, nil)
		root:addChild("other", b)
		assert.equal(root:get(0), a)
		assert.equal(root:get("count"), a)
		assert.equal(root:get("COUNT"), a)
		assert.equal(root:get(5), nil)
		assert.equal(root:has("count"), true)
		assert.equal(root:has("missing"), false)
		assert.equal(root:require(1), b)
		assert.equal(
			message(function()
				root:require("missing")
			end),
			"IllegalArgumentException: Child not found with name: missing"
		)
		-- Java's index has come down by one for each of the two children.
		assert.equal(
			message(function()
				root:require(9)
			end),
			"IllegalArgumentException: Child not found with index: 7"
		)
		assert.equal(root:getString("count"), "1")
	end,

	["remove unlinks the child and shrinks"] = function()
		local root = JsonValue.new(ValueType.object)
		local a = JsonValue.newString("1")
		local b = JsonValue.newString("2")
		root:addChild("a", a)
		root:addChild("b", b)
		assert.equal(root.size, 0)
		assert.equal(root:remove("a"), a)
		assert.equal(root:get("a"), nil)
		assert.equal(root:remove(5), nil)
		assert.equal(b:prev(), nil)
		assert.equal(root:child(), b)
	end,

	["typed getters read children with or without defaults"] = function()
		local root = JsonValue.new(ValueType.object)
		root:addChild("n", JsonValue.newDouble(1.5, nil))
		root:addChild("s", JsonValue.newString("x"))
		root:addChild("t", JsonValue.newBool(true))
		assert.equal(root:getDouble("n"), 1.5)
		assert.equal(root:getDouble(0), 1.5)
		assert.equal(root:getDouble("missing", 2.5), 2.5)
		assert.equal(root:getString("s", "d"), "x")
		assert.equal(root:getString("missing", "d"), "d")
		assert.equal(root:getInt("n"), 1)
		assert.equal(root:getBoolean("t"), true)
		assert.equal(root:getBoolean("n"), true)
		assert.equal(
			message(function()
				root:getInt("missing")
			end),
			"IllegalArgumentException: Named value not found: missing"
		)
	end,

	["arrays convert their children"] = function()
		-- Read, not made with addChild: that doesn't count the children, so Java converts none of them.
		local array = JsonReader.new():parse('["1",2,true]') :: JsonValue.JsonValue
		assert.equal(#array:asIntArray(), 3)
		assert.equal(array:asIntArray()[2], 2)
		assert.equal(array:asDoubleArray()[1], 1)
		assert.equal(array:asBooleanArray()[3], true)
		assert.equal(array:asStringArray()[1], "1")
		assert.equal(#array:asLongArray(), 6)
		assert.equal(
			message(function()
				JsonValue.new(ValueType.object):asIntArray()
			end),
			"IllegalStateException: Value is not an array: object"
		)
		assert.equal(
			message(function()
				array:asFloat()
			end),
			'IllegalStateException: "value" should be a float, but it is a array.'
		)
	end,

	["toJson writes the tree in the output type"] = function()
		local root = JsonValue.new(ValueType.object)
		root:addChild("a", JsonValue.newLong(0, 1, nil))
		root:addChild("b", JsonValue.newString("x y"))
		local array = JsonValue.new(ValueType.array)
		array:addChild(JsonValue.newDouble(0.5, nil))
		root:addChild("c", array)
		assert.equal(root:toJson(OutputType.json), '{"a":1,"b":"x y","c":[0.5]}')
		-- Minimal leaves the space bare, as its value pattern allows it.
		assert.equal(root:toJson(OutputType.minimal), "{a:1,b:x y,c:[0.5]}")
		assert.equal(JsonValue.newString("s"):toJson(OutputType.json), "s")
		assert.equal(JsonValue.new(ValueType.object):toJson(OutputType.json), "{}")
	end,

	["prettyPrint wraps past the column count"] = function()
		local root = JsonValue.new(ValueType.object)
		root:addChild("a", JsonValue.newLong(0, 1, nil))
		root:addChild("b", JsonValue.newLong(0, 2, nil))
		assert.equal(root:prettyPrint(OutputType.minimal, 1000), "{ a: 1, b: 2 }")
		assert.equal(root:prettyPrint(OutputType.minimal, 5), "{\na: 1\nb: 2\n}")
		local opts = { outputType = OutputType.json, singleLineColumns = 1000, wrapNumericArrays = false }
		assert.equal(root:prettyPrint(opts), '{ "a": 1, "b": 2 }')
		local pieces = {}
		root:prettyPrint(OutputType.minimal, function(text: string)
			table.insert(pieces, text)
		end)
		assert.equal(table.concat(pieces), "{ a: 1, b: 2 }")
	end,

	["trace names the path from the root"] = function()
		local root = JsonValue.new(ValueType.object)
		local array = JsonValue.new(ValueType.array)
		root:addChild("list", array)
		local item = JsonValue.newString("x")
		array:addChild(item)
		assert.equal(root:trace(), "{}")
		assert.equal(item:trace(), "{}.list[0]")
		assert.equal(JsonValue.new(ValueType.array):trace(), "[]")
		assert.equal(JsonValue.newString("x"):trace(), "")
	end,

	["iteration and the iterator walk the children"] = function()
		local root = JsonValue.new(ValueType.object)
		local a = JsonValue.newString("1")
		local b = JsonValue.newString("2")
		root:addChild("a", a)
		root:addChild("b", b)
		local want = { a, b }
		local count = 0
		for i, child in root do
			assert.equal(child, want[i + 1])
			count += 1
		end
		assert.equal(count, 2)
		local it = root:iterator()
		assert.truthy(it:hasNext())
		assert.equal(it:next(), a)
		it:remove()
		assert.equal(it:hasNext(), true)
		assert.equal(it:next(), b)
		assert.equal(root:get("a"), nil)
		assert.equal(it:hasNext(), false)
	end,
}
