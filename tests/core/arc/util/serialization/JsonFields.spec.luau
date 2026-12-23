--!strict
-- Rodustry: original file (GPL-3.0).
-- Json's reading and writing of objects by their fields, against Java's (data/upstream/vectors/mod-json.json, from
-- tools/extract/VectorsMod.java, whose sample classes these are): every primitive, collection and enum, the class names
-- it writes and reads, readField, writeField and copyFields, and the errors with their traces and causes.

local fs = require("@lune/fs")

local assert = require("../../../../assert")
local classes = require("../../../../../tools/classes/lib")
local json = require("../../../../../tools/json")

local Class = require("../../../../../src/core/java/Class")
local IntMap = require("../../../../../src/core/arc/struct/IntMap")
local IntSeq = require("../../../../../src/core/arc/struct/IntSeq")
local IntSet = require("../../../../../src/core/arc/struct/IntSet")
local JavaEnum = require("../../../../../src/core/java/JavaEnum")
local Json = require("../../../../../src/core/arc/util/serialization/Json")
local JsonReader = require("../../../../../src/core/arc/util/serialization/JsonReader")
local JsonWriter = require("../../../../../src/core/arc/util/serialization/JsonWriter")
local ObjectFloatMap = require("../../../../../src/core/arc/struct/ObjectFloatMap")
local ObjectIntMap = require("../../../../../src/core/arc/struct/ObjectIntMap")
local ObjectMap = require("../../../../../src/core/arc/struct/ObjectMap")
local ObjectSet = require("../../../../../src/core/arc/struct/ObjectSet")
local Queue = require("../../../../../src/core/arc/struct/Queue")
local Seq = require("../../../../../src/core/arc/struct/Seq")
local SerializationException = require("../../../../../src/core/arc/util/serialization/SerializationException")
local Throwable = require("../../../../../src/core/java/Throwable")

local vectors = json.decode(fs.readFile("data/upstream/vectors/mod-json.json"))

-- The sample classes ---------------------------------------------------------------------------------------------------

local Kind = {
	one = JavaEnum.value("one", 0),
	two = table.freeze({
		name = "two",
		ordinal = 1,
		toString = function()
			return "deux"
		end,
	}),
	three = JavaEnum.value("three", 2),
}

local Sample = {}
Sample.__index = Sample

local function fill(self: any): any
	self.i = 3
	self.f = 1.5
	self.d = 2.25
	self.l = 5
	self.sh = 6
	self.by = 7
	self.b = true
	self.boxed = 8
	self.s = "hi"
	self.kind = Kind.one
	self.ints = { 1, 2 }
	self.floats = { 0.10000000149011612, 2 }
	self.strings = { "a", "b" }
	self.children = {}
	self.grid = { { 1 }, { 2, 3 } }
	self.names = Seq.with("x")
	self.samples = Seq.new()
	self.map = ObjectMap.of("a", 1)
	self.kinds = ObjectMap.new()
	self.set = ObjectSet.new()
	self.intSeq = IntSeq.new()
	self.intSet = IntSet.new()
	self.intMap = IntMap.new()
	self.counts = ObjectIntMap.new()
	self.weights = ObjectFloatMap.new()
	self.queue = Queue.new()
	self.fixed = 12
	self.guarded = 9
	self.hidden = 10
	self.old = 11
	self.ignoredTransient = 5
	return self
end

function Sample.new(): any
	return fill(setmetatable({}, Sample))
end

local SubSample = setmetatable({}, Sample) :: any
SubSample.__index = SubSample

function SubSample.new(): any
	local self: any = fill(setmetatable({}, SubSample))
	self.extra = 1
	self.more = "more"
	return self
end

local Closed = {}
Closed.__index = Closed

function Closed.new(x: number): any
	return setmetatable({ x = x }, Closed)
end

local Broken = {}
Broken.__index = Broken

function Broken.new(): any
	return error("IllegalStateException: broken", 0)
end

local Box = {}
Box.__index = Box
Box[Json.JsonSerializable] = true

function Box.new(): any
	return setmetatable({ held = 0 }, Box)
end

function Box.write(self: any, j: any)
	j:writeValueNamed("held", self.held)
end

function Box.read(self: any, j: any, data: any)
	self.held = if data:isNumber() then data:asInt() else j:readValueNamed("held", "int", data)
end

for simple, module in
	{ Kind = Kind, Sample = Sample, SubSample = SubSample, Closed = Closed, Broken = Broken, Box = Box } :: any
do
	local name = `rodustry.VectorsMod${simple}`
	local entry = classes.entry(vectors.classes[name])
	entry.name = name
	Class.define(module, entry)
end

-- Helpers --------------------------------------------------------------------------------------------------------------

local function has(flags: string, flag: string): boolean
	return string.find(flags, flag, 1, true) ~= nil
end

local function settings(flags: string): any
	local j = Json.new()
	j:addClassTag("tagged", SubSample)
	j:setUsePrototypes(not has(flags, "f"))
	j:setIgnoreUnknownFields(not has(flags, "u"))
	j:setEnumNames(not has(flags, "e"))
	if has(flags, "t") then
		j:setTypeName(nil)
	end
	return j
end

-- VectorsMod's error(Throwable).
local function describe(thrown: any): string
	local parts = {}
	local t: any = Throwable.of(thrown)
	while t ~= nil do
		table.insert(parts, t:toString())
		t = t:getCause()
	end
	return "!" .. table.concat(parts, " <- ")
end

local function run(step: () -> string): string
	local ok, result = pcall(step)
	return if ok then result else describe(result)
end

local function parse(text: string): any
	return JsonReader.new():parse(text)
end

return {
	["a new instance's fields all write, the superclass's first"] = function()
		for name, expected in vectors.defaults do
			local class = Class.forName(name)
			assert.equal(settings("f"):toJson(class:newInstance(), class), expected)
		end
	end,

	["values read by their type and write back as Java's do"] = function()
		local count = 0
		for _, case in vectors.cases do
			local flags, typeName, elementName, text, expected = case[1], case[2], case[3], case[4], case[5]
			local class = Class.forName(typeName)
			local element = if type(elementName) == "string" then Class.forName(elementName) else nil
			local got = run(function()
				local j = settings(flags)
				local value = j:readValueElement(class, element, parse(text))
				return j:toJson(value, if has(flags, "k") then nil else class, element)
			end)
			assert.equal(got, expected, `{flags} {typeName} {text}`)
			count += 1
		end
		assert.truthy(count > 80)
	end,

	["readField, writeField and copyFields take one object's fields"] = function()
		local data = parse("{i: 21, other: 22, names: [a, 1], bad: x}")
		local made = Sample.new()
		local j = settings("")
		local got: { [string]: string } = {}
		got["readField i"] = run(function()
			j:readField(made, "i", nil, nil, data)
			return tostring(made.i)
		end)
		got["readField i other"] = run(function()
			j:readField(made, "i", "other", nil, data)
			return tostring(made.i)
		end)
		got["readField names"] = run(function()
			j:readField(made, "names", nil, nil, data)
			return made.names:toString()
		end)
		got["readField missing"] = run(function()
			j:readField(made, "missing", nil, nil, data)
			return ""
		end)
		got["readField i bad"] = run(function()
			j:readField(made, "i", "bad", nil, data)
			return ""
		end)
		got["readField d"] = run(function()
			j:readField(made, "d", nil, nil, data)
			return tostring(made.d)
		end)
		got["writeField"] = run(function()
			local pieces = {}
			j:setWriter(JsonWriter.new(function(text: string)
				table.insert(pieces, text)
			end))
			j:writeObjectStart()
			j:writeField(made, "i")
			j:writeField(made, "s", "text")
			j:writeObjectEnd()
			return table.concat(pieces)
		end)
		got["writeField missing"] = run(function()
			j:writeField(made, "missing")
			return ""
		end)
		got["copyFields"] = run(function()
			local from, to = SubSample.new(), SubSample.new()
			from.i, from.extra, from.hidden = 40, 41, 42
			j:copyFields(from, to)
			return j:toJson(to, SubSample)
		end)
		for name, expected in vectors.fields do
			assert.equal(got[name], expected, name)
		end
	end,

	["SerializationException's messages are Java's"] = function()
		local cause = SerializationException.new(Throwable.new("java.io.IOException", "gone"))
		local got = { cause:getMessage(), cause:toString() }
		cause:addTrace("here")
		cause:addTrace("there")
		table.insert(got, cause:getMessage())
		table.insert(got, cause:toString())
		local bare = SerializationException.new()
		table.insert(got, bare:toString())
		bare:addTrace("here")
		table.insert(got, bare:toString())
		for i, expected in vectors.exceptions do
			assert.equal(got[i], expected)
		end
	end,

	["a field read or written with no known type errors on an object Luau can't tell the class of"] = function()
		assert.errors(function()
			settings(""):copyFields(setmetatable({}, {}), {})
		end, "Not yet ported")
	end,

	-- Java writes a Number whose double is its long as that long: String.valueOf(242477264), and (long)242477264f.
	["an integral number writes every digit, whether its type is known or not"] = function()
		assert.equal(Json.new():toJson(242477264), "242477264")
		assert.equal(Json.new():toJson({ 242477264, 0.1 }, "array", "float"), "[242477264,0.1]")
		-- Past a long's range it is the float's or the double's own text again.
		assert.equal(Json.new():toJson(18446744073709551616, "float"), "1.8446744E19")
		assert.equal(Json.new():toJson(18446744073709551616, "double"), "1.8446744073709552E19")
	end,

	-- Without its class it would be read as a float, and be another number.
	["a whole number no float holds writes its class where nothing else tells it, and reads back as it was"] = function()
		local cases = {
			{ 1766000000456, "{class:java.lang.Long,value:1766000000456}" },
			{ -1766000000456, "{class:java.lang.Long,value:-1766000000456}" },
			{ 16777217, "{class:java.lang.Integer,value:16777217}" },
			{ 5, "5" },
			{ 0.5, "0.5" },
		} :: { { any } }
		for _, case in cases do
			local number, text = case[1], case[2]
			local map = ObjectMap.new()
			map:put("a", number)
			assert.equal(Json.new():toJson(map), `\{a:{text}}`)
			assert.equal(Json.new():fromJson(ObjectMap, `\{a:{text}}`):get("a"), number)
			assert.equal(Json.new():toJson({ number }, "array"), `[{text}]`)
		end
		assert.equal(Json.new():toJson({ 1766000000456 }, "array", "long"), "[1766000000456]")
		assert.equal(Json.new():toJson({ 0.1 }, "array"), "[0.1]")
	end,

	["an array with no type given is a String[] when it holds strings alone"] = function()
		local writer = Json.new()
		assert.equal(writer:toJson({ "dagger", "nova" }), "[dagger,nova]")
		assert.equal(writer:toJson({ "a", 1 } :: { any }), "[{class:java.lang.String,value:a},1]")
		assert.equal(writer:toJson({ true, false }), "[true,false]")
		local typed = writer:toJson({ "a" }, "array")
		assert.equal(typed, "[{class:java.lang.String,value:a}]", "an Object[] by its given type")
	end,
}
