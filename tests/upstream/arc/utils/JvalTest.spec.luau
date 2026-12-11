--!strict
-- Rodustry: derived from Arc arc-core/test/utils/JvalTest.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: parseLongRules reads its text and JsonReader's output (JsonReader isn't ported) from the vectors; a long is compared as hex.

local fs = require("@lune/fs")
local assert = require("../../../assert")
local json = require("../../../../tools/json")
local Long = require("../../../../src/core/java/Long")
local Num = require("../../../../src/core/java/Num")
local Jval = require("../../../../src/core/arc/util/serialization/Jval")

local Jformat, Jtype = Jval.Jformat, Jval.Jtype

-- The long text parseLongRules reads, and what Arc's JsonReader writes of it, as Vectors.java recorded them.
local jsonReader = json.decode(fs.readFile("data/upstream/vectors/jval.json")).jsonReader

return {
	parseExponential = function()
		local val = Jval.read("{a: 1e-4, b: 1e92}")
		assert.near(val:getDouble("a", 0), Num.f32(1e-4), Num.f32(0.00001))
		assert.near(val:getDouble("b", 0), 1e92, Num.f32(0.00001))
	end,

	parseUnquotedStringArray = function()
		local val = Jval.read("{\nkey: [result, result2]\n}")
		assert.equal(val:get("key"):asArray():get(0):asString(), "result")
		assert.equal(val:get("key"):asArray():get(1):asString(), "result2")
	end,

	parseUnquotedComma = function()
		-- unlike the official spec, this JVal implementation discards commas in unquoted strings
		local val = Jval.read("[\n" .. "O, T,\n" .. "]")

		assert.equal(val:asArray():get(0):asString(), "O")
		assert.equal(val:asArray():get(1):asString(), "T")

		local comma = Jval.read("it: it,")

		assert.equal(comma:getString("it"), "it")
	end,

	parseUnquotedString = function()
		local val = Jval.read(
			"name: Molten Silver\n"
				.. "description: Imagine silver, but not solid at all.\n"
				.. "temperature: 0.9,//comment\n"
				.. "viscosity: 0.8\n"
				.. "effect: melting\n"
				.. "color: a4a2bd\n"
				.. 'empty: ""'
		)

		assert.equal(val:getString("description"), "Imagine silver, but not solid at all.")
		assert.near(val:getFloat("viscosity", 0), Num.f32(0.8), Num.f32(0.0001))
		assert.equal(val:getString("empty", "not empty"), "")
	end,

	parseWithComma = function()
		local val = Jval.read("name: always,")

		assert.equal(val:get("name"):getType(), Jtype.string)
		assert.equal(val:getString("name"), "always")
	end,

	parseJson = function()
		-- taken from hjson site
		local val = Jval.read(
			"\n"
				.. "\n"
				.. "  // Live demo.\n"
				.. "  // Type either into the Hjson or JSON input\n"
				.. "  // to convert to the other format.\n"
				.. "  // Reload to reset.\n"
				.. "\n"
				.. "  # comments are useful\n"
				.. "  # specify rate in requests/second\n"
				.. '  "rate": 1000\n'
				.. "\n"
				.. "  // maybe you prefer js style comments\n"
				.. "  /* or if you feel old fashioned */\n"
				.. "\n"
				.. "  # key names do not need to be placed in quotes\n"
				.. '  key: "value"\n'
				.. "\n"
				.. "  # you don't need quotes for strings\n"
				.. "  text: comma, no quotes!\n"
				.. "\n"
				.. "  # note that for quoteless strings everything up\n"
				.. "  # to the next line is part of the string!\n"
				.. "\n"
				.. "  # commas are optional\n"
				.. "  commas:\n"
				.. "  {\n"
				.. "    one: 1//comment\n"
				.. "    two: 2\n"
				.. "  }\n"
				.. "\n"
				.. "  # trailing commas are allowed\n"
				.. "  trailing:\n"
				.. "  {\n"
				.. "    one: 1,//comment\n"
				.. "    two: 2,\n"
				.. "  }\n"
				.. "\n"
				.. "  # multiline string\n"
				.. "  haiku:\n"
				.. "    '''\n"
				.. "    aba1111111111111111111111111111111111basb\n"
				.. "    ddddddddddddd1111111dyfh3289gh2goui3ho3hgohjgo3hghddddddddddddddddddddddddddddddddddddddddd\n"
				.. "    eeeeeeeeeeeeeeesehshhhsher5hysghyr5yherd5yhg5edhy5syhedyhedyhedyhesdyhgeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeekkkkkllllbvbbbcbZzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee\n"
				.. "    '''\n"
				.. "\n"
				.. "  # Obviously you can always use standard JSON syntax as well:\n"
				.. "  favNumbers: [ 1, 2, 3, 6, 42 ]\n"
				.. "\n"
				.. "  "
		)

		local expected =
			'{"rate":1000,"key":"value","text":"comma, no quotes!","commas":{"one":1,"two":2},"trailing":{"one":1,"two":2},"haiku":"aba1111111111111111111111111111111111basb\\nddddddddddddd1111111dyfh3289gh2goui3ho3hgohjgo3hghddddddddddddddddddddddddddddddddddddddddd\\neeeeeeeeeeeeeeesehshhhsher5hysghyr5yherd5yhg5edhy5syhedyhedyhedyhesdyhgeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeekkkkkllllbvbbbcbZzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee","favNumbers":[1,2,3,6,42]}'

		assert.equal(val:toString(Jformat.plain), expected)
	end,

	parseTrickyKeyNames = function()
		local val = Jval.read(
			'"key with spaces": spaced key\n'
				.. '"key.with.dots": dotted key\n'
				.. '"123numericKey": value\n'
				.. "unquoted_key: regular value"
		)

		assert.equal(val:getString("key with spaces"), "spaced key")
		assert.equal(val:getString("key.with.dots"), "dotted key")
		assert.equal(val:getString("123numericKey"), "value")
		assert.equal(val:getString("unquoted_key"), "regular value")
	end,

	parseCommentsInTrickyPlaces = function()
		local val = Jval.read(
			"// Header comment\n"
				.. "# Hash comment\n"
				.. "/* Block comment */\n"
				.. "item: value // inline JS comment\n"
				.. "item2: value2 # inline Hash comment\n"
				.. "array: [\n"
				.. "  /* block in array */ 1,\n"
				.. "  2 // inline in array\n"
				.. "]"
		)

		assert.equal(val:getString("item"), "value")
		assert.equal(val:getString("item2"), "value2")
		assert.equal(val:get("array"):asArray():get(0):asInt(), 1)
		assert.equal(val:get("array"):asArray():get(1):asInt(), 2)
	end,

	parseEdgeCasesAndLiteralTypes = function()
		local val = Jval.read(
			"boolTrue: true\n"
				.. "boolFalse: false\n"
				.. "nullVal: null\n"
				.. 'stringTrue: "true"\n'
				.. 'stringNumber: "12345"\n'
				.. "negativeNum: -987.654\n"
				.. "zeroNum: 0"
		)

		assert.truthy(val:get("boolTrue"):asBool())
		assert.equal(val:get("boolFalse"):asBool(), false)
		assert.truthy(val:get("nullVal"):isNull())
		assert.equal(val:get("stringTrue"):getType(), Jtype.string)
		assert.equal(val:get("stringNumber"):getType(), Jtype.string)
		assert.near(val:getFloat("negativeNum", 0), Num.f32(-987.654), Num.f32(0.001))
		assert.equal(val:getInt("zeroNum", -1), 0)
	end,

	parseEmptyContainersAndWhitespace = function()
		local val = Jval.read(
			"emptyObj: {}\n"
				.. "emptyArr: []\n"
				.. "commentObj: {\n"
				.. "  // empty\n"
				.. "}\n"
				.. "commentArr: [\n"
				.. "  # empty\n"
				.. "]"
		)

		assert.equal(val:get("emptyObj"):asObject().size, 0)
		assert.equal(val:get("emptyArr"):asArray().size, 0)
		assert.equal(val:get("commentObj"):asObject().size, 0)
		assert.equal(val:get("commentArr"):asArray().size, 0)
	end,

	parseUnicodeEscapes = function()
		local val = Jval.read('smiley: "\\u263A"\n' .. 'combined: "caf\\u00e9"\n' .. 'emoji: "\\ud83d\\ude00"\n')

		assert.equal(val:getString("smiley"), utf8.char(0x263A))
		assert.equal(val:getString("combined"), "café")
		assert.equal(val:getString("emoji"), "😀")
	end,

	parseExponentialAndLargeNumbers = function()
		local val = Jval.read(
			"sci1: 1.5e10\n"
				.. "sci2: 2E-5\n"
				.. "sci3: 1e+3\n"
				.. "maxLong: 9223372036854775807\n"
				.. "minLong: -9223372036854775808\n"
				.. "overflow: 99999999999999999999\n"
				.. "tiny: 0.0000001\n"
		)

		assert.near(val:getDouble("sci1", 0), 1.5e10, 0.001)
		assert.near(val:getDouble("sci2", 0), 2E-5, 1e-10)
		assert.near(val:getDouble("sci3", 0), 1000.0, 0.001)
		assert.equal(Long.toHex(val:get("maxLong"):asLong()), "7fffffffffffffff")
		assert.equal(Long.toHex(val:get("minLong"):asLong()), "8000000000000000")
		assert.near(val:getDouble("overflow", 0), 1.0E20, 1e15) -- too big for long, falls back to double
		assert.near(val:getDouble("tiny", 0), 0.0000001, 1e-12)
	end,

	parseNumberFormatsThatLookTricky = function()
		local val = Jval.read(
			"leadingZero: 0123\n"
				.. "justDot: .5\n"
				.. "trailingDot: 5.\n"
				.. "plusSign: +5\n"
				.. "notANumber: 5-5\n"
				.. "versionString: 1.2.3\n"
				.. "negZero: -0\n"
				.. "onlyMinus: -\n"
		)

		assert.equal(val:get("leadingZero"):getType(), Jtype.string)
		assert.equal(val:getString("leadingZero"), "0123")
		assert.equal(val:getString("justDot"), ".5")
		assert.equal(val:getString("trailingDot"), "5.")
		assert.equal(val:getString("plusSign"), "+5")
		assert.equal(val:getString("notANumber"), "5-5")
		assert.equal(val:getString("versionString"), "1.2.3")
		assert.equal(val:get("negZero"):asInt(), 0)
		assert.equal(val:getString("onlyMinus"), "-")
	end,

	parseBooleanAndNullLookalikes = function()
		local val = Jval.read(
			"truthy: trueish\n"
				.. "falsey: falsely\n"
				.. "nully: nullable\n"
				.. "exactTrue: true\n"
				.. "exactFalse: false\n"
				.. "exactNull: null\n"
		)

		assert.equal(val:get("truthy"):getType(), Jtype.string)
		assert.equal(val:getString("truthy"), "trueish")
		assert.equal(val:getString("falsey"), "falsely")
		assert.equal(val:getString("nully"), "nullable")
		assert.truthy(val:get("exactTrue"):asBool())
		assert.equal(val:get("exactFalse"):asBool(), false)
		assert.truthy(val:get("exactNull"):isNull())
	end,

	parseEscapedCharactersInStrings = function()
		local val = Jval.read(
			'escaped: "line1\\nline2\\ttabbed"\n'
				.. 'backslash: "C:\\\\Users\\\\test"\n'
				.. 'quotes: "It said \\"hi\\""\n'
		)

		assert.equal(val:getString("escaped"), "line1\nline2\ttabbed")
		assert.equal(val:getString("backslash"), "C:\\Users\\test")
		assert.equal(val:getString("quotes"), 'It said "hi"')
	end,

	parseSingleLineTripleQuoteString = function()
		local val = Jval.read("note: '''single line note'''\n")

		assert.equal(val:getString("note"), "single line note")
	end,

	parseArraysWithMixedQuotelessAndQuoted = function()
		local val = Jval.read(
			"items: [\n"
				.. "  bare word,\n"
				.. '  "quoted string",\n'
				.. "  42,\n"
				.. "  true,\n"
				.. "  null\n"
				.. "]\n"
		)

		assert.equal(val:get("items"):asArray():get(0):asString(), "bare word")
		assert.equal(val:get("items"):asArray():get(1):asString(), "quoted string")
		assert.equal(val:get("items"):asArray():get(2):asInt(), 42)
		assert.truthy(val:get("items"):asArray():get(3):asBool())
		assert.truthy(val:get("items"):asArray():get(4):isNull())
	end,

	parseNestedObjectsAndArrays = function()
		local val = Jval.read(
			"outer: {\n" .. "  inner: {\n" .. "    deep: value\n" .. "  }\n" .. "  list: [1, 2, [3, 4]]\n" .. "}\n"
		)

		assert.equal(val:get("outer"):get("inner"):getString("deep"), "value")
		assert.equal(val:get("outer"):get("list"):asArray():get(2):asArray():get(1):asInt(), 4)
	end,

	parseEmptyContainersAndStrings = function()
		local val = Jval.read("emptyObj: {}\n" .. "emptyArr: []\n" .. 'emptyString: ""\n')

		assert.equal(val:get("emptyObj"):getType(), Jtype.object)
		assert.equal(val:get("emptyArr"):getType(), Jtype.array)
		assert.equal(val:get("emptyArr"):asArray().size, 0)
		assert.equal(val:getString("emptyString"), "")
	end,

	parseKeyNamesEdgeCases = function()
		local val = Jval.read(
			'"": emptyKeyName\n'
				.. "_underscore_key: value1\n"
				.. "key-with-dashes: value2\n"
				.. "key123: value3\n"
				.. "café: value4\n"
				.. "日本語: japanese value\n"
		)

		assert.equal(val:getString(""), "emptyKeyName")
		assert.equal(val:getString("_underscore_key"), "value1")
		assert.equal(val:getString("key-with-dashes"), "value2")
		assert.equal(val:getString("key123"), "value3")
		assert.equal(val:getString("café"), "value4")
		assert.equal(val:getString("日本語"), "japanese value")
	end,

	parseTrailingCommasAndNoTrailingNewline = function()
		local val = Jval.read("a: 1,\n" .. "b: two,\n" .. "noNewlineAtEnd: last value without newline")

		assert.equal(val:getInt("a", -1), 1)
		assert.equal(val:getString("b"), "two")
		assert.equal(val:getString("noNewlineAtEnd"), "last value without newline")
	end,

	parseQuotelessStringsWithInternalWhitespace = function()
		local val = Jval.read("spaced:   value   with   spaces   \n" .. "single: word\n")

		assert.equal(val:getString("spaced"), "value   with   spaces")
		assert.equal(val:getString("single"), "word")
	end,

	parseLongRules = function()
		local str = jsonReader[1]
		local val = Jval.read(str)
		assert.equal(val:getString("planet"), "sun")

		assert.equal(val:toString(Jformat.minimal), jsonReader[2])
	end,

	parseLongRules2 = function()
		local val = Jval.read("{fog:true,planet:sun}")
		assert.equal(val:getString("planet"), "sun")
	end,
}
