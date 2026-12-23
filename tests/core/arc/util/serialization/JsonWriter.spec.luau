--!strict
-- Rodustry: original file (GPL-3.0).
-- JsonWriter (src/core/arc/util/serialization/JsonWriter.luau): objects, arrays, nesting, the three output types,
-- longs and chars, and the error cases. The sink takes each piece of text.

local assert = require("../../../../assert")
local JsonWriter = require("../../../../../src/core/arc/util/serialization/JsonWriter")

local OutputType = JsonWriter.OutputType

local function written(build: (JsonWriter.JsonWriter) -> ()): string
	local pieces = {}
	local writer = JsonWriter.new(function(text: string)
		table.insert(pieces, text)
	end)
	build(writer)
	return table.concat(pieces)
end

return {
	["an empty object and an empty array"] = function()
		assert.equal(
			written(function(w)
				w:object():pop()
			end),
			"{}"
		)
		assert.equal(
			written(function(w)
				w:array():pop()
			end),
			"[]"
		)
	end,

	["objects name their values and arrays comma them"] = function()
		local json = written(function(w)
			w:object()
			w:set("a", 1)
			w:set("b", "x")
			w:set("c", true)
			w:array("d")
			w:value(1)
			w:value(nil)
			w:pop()
			w:pop()
		end)
		assert.equal(json, '{"a":1,"b":"x","c":true,"d":[1,null]}')
	end,

	["a value in an object needs a name, and a name needs a value"] = function()
		assert.errors(function()
			written(function(w)
				w:object():value(1)
			end)
		end, "IllegalStateException: Name must be set.")
		assert.errors(function()
			written(function(w)
				w:array():name("a")
			end)
		end, "IllegalStateException: Current item must be an object.")
		assert.errors(function()
			written(function(w)
				w:object():name("a"):pop()
			end)
		end, "IllegalStateException: Expected an object, array, or value since a name was set.")
	end,

	["minimal leaves plain names and values unquoted"] = function()
		local writer
		local json = written(function(w)
			writer = w
			w:setOutputType(OutputType.minimal)
			w:object()
			w:set("plain", "value")
			w:set("sp ace", "a:b")
			w:set("yes", true)
			w:pop()
		end)
		-- A space past the first character stays bare, as Java's minimalNamePattern allows it.
		assert.equal(json, "{plain:value,sp ace:a:b,yes:true}")
		assert.truthy(writer ~= nil)
	end,

	["javascript quotes what is not an identifier"] = function()
		local json = written(function(w)
			w:setOutputType(OutputType.javascript)
			w:object()
			w:set("ok", 1)
			w:set("not ok", 2)
			w:pop()
		end)
		assert.equal(json, '{ok:1,"not ok":2}')
	end,

	["quoteValue quotes what minimal cannot leave bare"] = function()
		assert.equal(OutputType.quoteValue(OutputType.json, "a"), '"a"')
		assert.equal(OutputType.quoteValue(OutputType.minimal, "a"), "a")
		assert.equal(OutputType.quoteValue(OutputType.minimal, "true"), '"true"')
		assert.equal(OutputType.quoteValue(OutputType.minimal, "a,b"), '"a,b"')
		assert.equal(OutputType.quoteValue(OutputType.minimal, "a b "), '"a b "')
		assert.equal(OutputType.quoteName(OutputType.minimal, "a:b"), '"a:b"')
		assert.equal(OutputType.quoteName(OutputType.minimal, "ab"), "ab")
		assert.equal(OutputType.quoteName(OutputType.javascript, "$x1"), "$x1")
	end,

	["integral numbers write as longs, the rest as doubles"] = function()
		assert.equal(
			written(function(w)
				w:array()
				w:value(5)
				w:value(5.5)
				w:value(1e21)
				w:pop()
			end),
			"[5,5.5,1.0E21]"
		)
	end,

	["valueLong writes the long hi and lo make, quoted with the flag"] = function()
		assert.equal(
			written(function(w)
				w:array()
				w:valueLong(0, 5)
				w:valueLong(0xFFFFFFFF, 0xFFFFFFFF)
				w:pop()
			end),
			"[5,-1]"
		)
		assert.equal(
			written(function(w)
				w:setQuoteLongValues(true)
				w:array()
				w:valueLong(0, 5)
				w:pop()
			end),
			'["5"]'
		)
	end,

	["valueChar writes the character"] = function()
		assert.equal(
			written(function(w)
				w:array()
				w:valueChar(65)
				w:pop()
			end),
			'["A"]'
		)
	end,

	["object and array take an optional name"] = function()
		assert.equal(
			written(function(w)
				w:object()
				w:object("o"):pop()
				w:array("a"):pop()
				w:pop()
			end),
			'{"o":{},"a":[]}'
		)
	end,

	["close pops everything left open"] = function()
		local pieces = {}
		local writer = JsonWriter.new(function(text: string)
			table.insert(pieces, text)
		end)
		writer:object()
		writer:array("a")
		writer:close()
		assert.equal(table.concat(pieces), '{"a":[]}')
	end,

	["valueFloat writes a float's own text, and an integral one as its long"] = function()
		local pieces = {}
		local writer = JsonWriter.new(function(text: string)
			table.insert(pieces, text)
		end)
		writer:array():valueFloat(0.1):valueFloat(4):valueFloat(-2.5):valueFloat(1e22):value(0.5):pop()
		assert.equal(table.concat(pieces), "[0.1,4,-2.5,1.0E22,0.5]")
	end,
}
