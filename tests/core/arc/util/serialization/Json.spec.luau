--!strict
-- Rodustry: original file (GPL-3.0).
-- Json (src/core/arc/util/serialization/Json.luau): settings, tags, serializers, writing values and trees,
-- reading them back, and pretty printing. JsonFields.spec.luau holds what goes through an object's fields.

local assert = require("../../../../assert")
local Json = require("../../../../../src/core/arc/util/serialization/Json")
local JsonReader = require("../../../../../src/core/arc/util/serialization/JsonReader")
local JsonValue = require("../../../../../src/core/arc/util/serialization/JsonValue")
local JsonWriter = require("../../../../../src/core/arc/util/serialization/JsonWriter")

local function read(text: string): JsonValue.JsonValue
	return JsonReader.new():parse(text) :: JsonValue.JsonValue
end

return {
	["settings start at their defaults"] = function()
		local json = Json.new()
		assert.equal(json:getIgnoreUnknownFields(), true)
		assert.equal(json.typeName, "class")
		json:setIgnoreUnknownFields(false)
		assert.equal(json:getIgnoreUnknownFields(), false)
		json:setTypeName(nil)
		assert.equal(json.typeName, nil)
	end,

	["tags round-trip between names and types"] = function()
		local json = Json.new()
		local fake = {}
		json:addClassTag("fake", fake)
		assert.equal(json:getClass("fake"), fake)
		assert.equal(json:getTag(fake), "fake")
		assert.equal(json:getClass("missing"), nil)
		json:setSerializer(fake, {
			write = function(_json: any, _object: any, _knownType: any) end,
			read = function(_json: any, _jsonData: any, _type: any)
				return "made"
			end,
		})
		assert.equal(json:getSerializer(fake).read(json, read("{}"), fake), "made")
	end,

	["toJson writes the value, prettyPrint reads it back"] = function()
		local json = Json.new(JsonWriter.OutputType.json)
		assert.equal(json:toJson(nil), "null")
		assert.equal(json:toJson("x"), '"x"')
		assert.equal(json:toJson(5), "5")
		assert.equal(json:toJson(true), "true")
		assert.equal(json:prettyPrint('{"b": 1}'), '{\n"b": 1\n}')
		assert.equal(json:prettyPrint('{"b": 1}', 100), '{ "b": 1 }')
	end,

	["writeValue names the class only when it differs"] = function()
		local json = Json.new(JsonWriter.OutputType.json)
		local pieces = {}
		json:setWriter(JsonWriter.new(function(text: string)
			table.insert(pieces, text)
		end))
		json:writeObjectStart()
		json:writeValueNamed("n", 1)
		json:writeObjectEnd()
		assert.equal(table.concat(pieces), '{"n":1}')
		assert.truthy(json:getWriter() ~= nil)
	end,

	["readValue reads primitives by name"] = function()
		local json = Json.new()
		local root = read('{"s": "x", "i": 7, "d": 1.5, "b": true}')
		assert.equal(json:readValue("string", root), nil)
		assert.equal(json:readValue(nil, root), root)
		assert.equal(json:readValue("int", root:get("i")), 7)
		assert.equal(json:readValue("double", root:get("d")), 1.5)
		assert.equal(json:readValue("boolean", root:get("b")), true)
		assert.equal(json:readValueDefault("int", nil, 3, root:get("missing")), 3)
		assert.equal(json:readValueNamed("s", "string", root), "x")
		assert.equal(json:readValueNamedDefault("s", "string", "d", root), "x")
		assert.equal(json:readValueNamedDefault("missing", "string", "d", root), "d")
	end,

	["readValue reads a Seq of the element type"] = function()
		local json = Json.new()
		local root = read("[1, 2]")
		local seq = json:readValue("Seq", root)
		assert.equal(seq.size, 2)
		assert.equal(seq:get(0), 1)
		assert.equal(json:readValueElement("Seq", "string", read('["a"]')):get(0), "a")
		assert.equal(json:toJson(seq), "[1,2]")
	end,

	["a JsonSerializable handles its own reading and writing"] = function()
		local json = Json.new(JsonWriter.OutputType.json)
		local box = {}
		box[Json.JsonSerializable] = true
		function box:write(j: any)
			j:writeValueNamed("held", 42)
		end
		function box:read(j: any, jsonData: any)
			self.held = j:readValueNamed("held", "int", jsonData)
		end
		box.__index = box
		function box.new(): any
			return setmetatable({ held = 0 }, box)
		end
		local made = box.new()
		assert.equal(json:toJson(made, box), '{"held":42}')
		local back = json:fromJson(box, '{"held": 7}')
		assert.equal(back.held, 7)
	end,

	["resolveClass fails on names nothing registered"] = function()
		local json = Json.new()
		local ok, err = pcall(function()
			json:resolveClass("mindustry.game.Nope")
		end)
		assert.equal(ok, false)
		-- Java's catch wraps it: a class there isn't, and one that may not be read by name (mod-json.json).
		assert.equal((err :: any):getCause():toString(), "java.lang.ClassNotFoundException: mindustry.game.Nope")
		local _, closed = pcall(function()
			json:resolveClass("mindustry.game.Teams")
		end)
		assert.equal(
			(closed :: any):getCause():getMessage(),
			"Class must implement JsonSerializable or AllowSerialization: mindustry.game.Teams"
		)
	end,

	["a table no class describes errors notPorted"] = function()
		local json = Json.new()
		assert.errors(function()
			json:getFields({})
		end, "Not yet ported")
		assert.errors(function()
			json:writeFields({})
		end, "Not yet ported")
		assert.errors(function()
			json:readFields({}, read("{}"))
		end, "Not yet ported: readFields")
	end,

	["unknown classes and conversions error as Java does"] = function()
		local json = Json.new()
		local _, missing = pcall(function()
			json:readValue("mindustry.game.Nope", read("{}"))
		end)
		assert.equal((missing :: any):getCause().className, "java.lang.ClassNotFoundException")
		assert.errors(function()
			json:readValue("int", read('"abc"'))
		end, "Unable to convert 'abc' to int")
		assert.errors(function()
			json:readString("int", "zz")
		end, "Unable to convert")
	end,
}
