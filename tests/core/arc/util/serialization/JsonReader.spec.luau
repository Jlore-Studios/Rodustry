--!strict
-- Rodustry: original file (GPL-3.0).
-- JsonReader (src/core/arc/util/serialization/JsonReader.luau): values in every type, nesting, escapes, comments,
-- unquoted text, the error cases, and the rules text Java read, against what Java wrote of it
-- (data/upstream/vectors/jval.json, from tools/extract/Vectors.java).

local fs = require("@lune/fs")
local assert = require("../../../../assert")
local json = require("../../../../../tools/json")
local JsonReader = require("../../../../../src/core/arc/util/serialization/JsonReader")
local JsonValue = require("../../../../../src/core/arc/util/serialization/JsonValue")
local JsonWriter = require("../../../../../src/core/arc/util/serialization/JsonWriter")
local SerializationException = require("../../../../../src/core/arc/util/serialization/SerializationException")

local OutputType = JsonWriter.OutputType

local recorded = json.decode(fs.readFile("data/upstream/vectors/jval.json")).jsonReader

local function parse(text: string): JsonValue.JsonValue
	return JsonReader.new():parse(text) :: JsonValue.JsonValue
end

-- The child at the index or name, which the test knows is there.
local function child(value: JsonValue.JsonValue, indexOrName: number | string): JsonValue.JsonValue
	return value:get(indexOrName) :: JsonValue.JsonValue
end

return {
	["objects, arrays and values in every type"] = function()
		local root = parse('{"s":"x","d":1.5,"l":7,"b":true,"f":false,"n":null,"o":{},"a":[]}')
		assert.equal(root:getString("s"), "x")
		assert.equal(root:getDouble("d"), 1.5)
		assert.equal(root:getLong("l"), 7)
		assert.equal(root:getBoolean("b"), true)
		assert.equal(root:getBoolean("f"), false)
		assert.truthy(child(root, "n"):isNull())
		assert.truthy(child(root, "o"):isObject())
		assert.truthy(child(root, "a"):isArray())
	end,

	["numbers keep their text"] = function()
		local array = parse("[1,1.5,1e2,-0.5,007,2147483648,9223372036854775807]")
		assert.equal(child(array, 0):asString(), "1")
		assert.equal(child(array, 1):asString(), "1.5")
		assert.equal(child(array, 2):asDouble(), 100)
		assert.equal(child(array, 4):asString(), "007")
		assert.equal(child(array, 4):asLong(), 7)
		assert.equal(child(array, 5):asString(), "2147483648")
		assert.equal(child(array, 6):asString(), "9223372036854775807")
	end,

	["escapes read as Java's unescape does"] = function()
		local root = parse('{"q":"a\\"b\\\\c\\/d\\be\\ff\\ng\\rh\\ti\\u00e9","u":"\\ud835\\udfce"}')
		assert.equal(root:getString("q"), 'a"b\\c/d\be\ff\ng\rh\tié')
		assert.equal(root:getString("u"), "𝟎")
		local ok, err = pcall(parse, '{"bad":"\\x"}')
		assert.equal(ok, false)
		local cause = (err :: any):getCause()
		assert.truthy(cause ~= nil)
		assert.truthy(string.find(cause:getMessage(), "Illegal escaped character", 1, true) ~= nil, tostring(err))
	end,

	["comments and unquoted text read, and commas stay optional in minimal"] = function()
		local root = parse("// leading\n{name: value, /* mid */ list: [a, b, c], num: 5 // trailing\n}")
		assert.equal(root:getString("name"), "value")
		assert.equal(child(child(root, 1), 1):asString(), "b")
		assert.equal(root:getLong("num"), 5)
		assert.equal(root:getString("yes", "d"), "d")
	end,

	["unquoted true, false and null are their values"] = function()
		local root = parse("{a: true, b: false, c: null}")
		assert.equal(root:getBoolean("a"), true)
		assert.equal(root:getBoolean("b"), false)
		assert.truthy(child(root, "c"):isNull())
	end,

	["malformed text errors as Java's SerializationException does"] = function()
		local ok, err = pcall(parse, '{"a":1')
		assert.equal(ok, false)
		local message = SerializationException.getMessage(err :: any)
		assert.truthy(string.find(message, "unmatched brace", 1, true) ~= nil, message)
		local ok2, err2 = pcall(parse, "[1,2")
		assert.equal(ok2, false)
		assert.truthy(string.find(SerializationException.getMessage(err2 :: any), "unmatched bracket", 1, true) ~= nil)
		local ok3, err3 = pcall(parse, "]")
		assert.equal(ok3, false)
		assert.truthy(
			string.find(SerializationException.getMessage(err3 :: any), "Error parsing JSON on line 1", 1, true) ~= nil,
			SerializationException.getMessage(err3 :: any)
		)
		-- Java's reader steps back past the start of this one, and its message for that errors in its turn.
		local ok4, err4 = pcall(parse, "}")
		assert.equal(ok4, false)
		assert.equal(err4, "StringIndexOutOfBoundsException: Range [0, 0 + -1) out of bounds for length 1")
		-- A cause is an exception to ask, not a text.
		local ok5, err5 = pcall(parse, "[1]/*")
		assert.equal(ok5, false)
		assert.equal((err5 :: any):getCause():getMessage(), "Index 6 out of bounds for length 5")
	end,

	["the rules text reads as Java's JsonReader wrote it"] = function()
		local text = recorded[1] :: string
		local root = parse(text)
		assert.equal(root:toJson(OutputType.minimal), recorded[2])
	end,

	["event subclasses see the same calls"] = function()
		local seen = {}
		local Reader = setmetatable({}, JsonReader)
		Reader.__index = Reader;
		(Reader :: any).string = function(_self: any, name: string?, value: string?)
			table.insert(seen, `string:{tostring(name)}={tostring(value)}`)
		end
		(Reader :: any).numberDouble = function(_self: any, name: string?, value: number, _stringValue: string?)
			table.insert(seen, `double:{tostring(name)}={value}`)
		end
		local reader = setmetatable(JsonReader.new(), Reader)
		local root = reader:parse('{"a": "x", "b": 1.5}')
		-- The overridden calls build nothing, but the rest of the tree still does.
		assert.truthy(root ~= nil and (root :: JsonValue.JsonValue):isObject())
		assert.equal(#seen, 2)
		assert.equal(seen[1], "string:a=x")
		assert.equal(seen[2], "double:b=1.5")
	end,
}
