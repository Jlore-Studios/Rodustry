--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/Json.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a Class is a java/Class; no reading from or writing to files and streams.
--
-- Reads and writes Lua values to and from JSON, automatically.
--
-- The translation:
-- - A Java Class is one of src/core/java/Class.luau's, which knows upstream's classes and their fields. Where a method
--   takes one it also takes a ported class's table, a registered tag's class (addClassTag), or a name: "string",
--   "boolean", "byte", "short", "char", "int", "long", "float", "double", "array" (Object[]), "collection" and "Seq".
--   Serializers, ignoreUnknownField and newInstance are given the Class. A Java long reads and writes as one number,
--   exact within 2^53 (as JsonValue's asLong is).
-- - A class table no Java class matches, as a test makes, reads and writes only as a JsonSerializable or through a
--   serializer, unless Class.define describes it.
-- - A class that handles its own reading and writing, as JsonSerializable does, sets Class[Json.JsonSerializable] =
--   true (as Poolable does) and defines write(json) and read(json, jsonData). Serializers are tables with write(json,
--   object, knownType) and read(json, jsonData, type).
-- - Where the known type doesn't say a string's or a boolean's class, Java writes { class, value }, and so does this. A
--   number that a float holds writes bare there, since Luau can't tell an Integer from a Float: it reads back as the
--   same number. A whole one that a float doesn't hold is an Integer or a Long, and writes its class.
-- - A Java array is a Luau array, whose element type Luau can't tell: elementType, or the known type's component, is
--   what it writes its elements by, and an untyped array of strings alone is a String[]. The java.util collections
--   aren't ported, so a Collection reads as a Seq.
-- - An enum reads and writes through convertToString: its name, or with enumNames off what its toString gives, a
--   function on the constant if upstream's enum overrides it.
-- - readValue and writeValue come in the forms Java's overloads do, named for their arguments: readValue(type,
--   jsonData), readValueElement(type, elementType, jsonData), readValueDefault(type, elementType, defaultValue,
--   jsonData), readValueKeyed(type, elementType, jsonData, keyType), and readValueNamed, readValueNamedElement,
--   readValueNamedDefault and readValueNamedFull with a name first; writeValue(value, knownType?, elementType?)
--   and writeValueNamed(name, value, knownType?, elementType?). readValueKeyed is the one the others call, so a
--   subclass that overrides it (ContentParser's parser) sees every value.
-- - writeValueNamed(name, value) without a known type writes no class, as Java's writeValue(String, Object) doesn't.
-- - A subclass is a table whose metatable is Json, as any class's is: resolveClass, newInstance, ignoreUnknownField,
--   convertToString and readValueKeyed are Java's overridable methods.
-- - toJson(object, knownType?, elementType?) gives a string, and with a Writer or a Fi after those writes to it.
--   fromJson(type, elementType?, input) reads a string, a Reader, an InputStream or a Fi; fromJsonUnits(type, elementType,
--   units, offset, length) reads a char[].
-- - toUBJson writes nothing, as Java's: it makes a UBJsonWriter and then calls the toJson that makes its own writer. Set a
--   UBJsonWriter with setWriter and call writeValue instead, as upstream does.
-- - Errors are SerializationException tables (src/core/arc/util/serialization/SerializationException.luau).
local Class = require("../../../java/Class")
local Fi = require("../../files/Fi")
local Integer = require("../../../java/Integer")
local JavaEnum = require("../../../java/JavaEnum")
local Long = require("../../../java/Long")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local OrderedMap = require("../../struct/OrderedMap")
local Streams = require("../io/Streams")
local StringWriter = require("../../../java/StringWriter")
local Throwable = require("../../../java/Throwable")
local Writer = require("../../../java/Writer")
local Seq = require("../../struct/Seq")

local SerializationException = require("./SerializationException")
local JsonReader = require("./JsonReader")
local JsonValue = require("./JsonValue")
local JsonWriter = require("./JsonWriter")
local UBJsonWriter = require("./UBJsonWriter")

-- The builtin, under a name no parameter shadows (readValueKeyed's type parameter would).
local luaType = type

local OutputType = JsonWriter.OutputType

local Json = {}
Json.__index = Json

-- The key a class that handles its own reading and writing sets to true on its class table.
Json.JsonSerializable = table.freeze({})

export type Serializer = {
	write: (json: Json, object: any, knownType: any) -> (),
	read: (json: Json, jsonData: JsonValue.JsonValue, type: any) -> any,
}

export type Json = typeof(setmetatable(
	{} :: {
		tagToClass: { [string]: any },
		classToTag: { [any]: string },
		classToSerializer: { [any]: Serializer },
		typeToFields: { [any]: any },
		classToDefaultValues: { [any]: any },
		defaultSerializer: Serializer?,
		writer: any,
		typeName: string?,
		usePrototypes: boolean,
		outputType: JsonValue.ValueType,
		quoteLongValues: boolean,
		ignoreUnknownFields: boolean,
		ignoreDeprecated: boolean,
		readDeprecated: boolean,
		enumNames: boolean,
	},
	Json
))

local PRIMITIVES = {
	string = true,
	boolean = true,
	byte = true,
	short = true,
	char = true,
	int = true,
	long = true,
	float = true,
	double = true,
}

-- Java's valueOf(String) of each number class, which JsonValue's conversions of a string are.
local PARSERS: { [string]: (JsonValue.JsonValue) -> number } = {
	int = JsonValue.asInt,
	float = JsonValue.asFloat,
	long = JsonValue.asLong,
	double = JsonValue.asDouble,
	short = JsonValue.asShort,
	byte = JsonValue.asByte,
}

local function err(message: string, cause: any?): never
	error(SerializationException.new(message, cause), 0)
end

-- The class each class table outside upstream stands for, and the names Json's own type names go by.
local ownClasses: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any
local ownCount = 0
local NAMES: { [string]: string } = {
	string = "java.lang.String",
	array = "[Ljava.lang.Object;",
	collection = "java.util.Collection",
	Seq = "arc.struct.Seq",
}

-- The Class a type argument stands for (the header lists what it may be).
local function classOf(self: any, type: any): any
	if type == nil or Class.isInstanceOfClass(type) then
		return type
	end
	if luaType(type) == "string" then
		if PRIMITIVES[type] ~= nil or NAMES[type] ~= nil then
			return Class.forName(NAMES[type] or type)
		end
		return classOf(self, self:resolveClass(type))
	end
	local class = Class.ofModule(type) or ownClasses[type]
	if class == nil then
		ownCount += 1
		class = Class.define(type, { name = `luau.Class{ownCount}`, kind = "class", make = "0", opaque = true })
		ownClasses[type] = class
	end
	return class
end

-- The port's own: the Class of a type argument, for a subclass that overrides readValueKeyed.
function Json.toClass(self: Json, type: any): any
	return classOf(self, type)
end

local OBJECT = Class.forName("java.lang.Object")
local STRING = Class.forName("java.lang.String")
local FLOAT = Class.forName("float")
local INT = Class.forName("int")
local SERIALIZABLE = Class.forName("arc.util.serialization.Json$JsonSerializable")
local COLLECTION = Class.forName("java.util.Collection")

-- Whether a class is, or extends, the class with this name.
local function isKind(class: any, name: string): boolean
	return Class.forName(name):isAssignableFrom(class)
end

-- What Java's catch of a RuntimeException around a field gives: a SerializationException of it, with the trace the
-- caller adds. One that already is a SerializationException is itself.
local function asSerialization(thrown: any): (any, boolean)
	if SerializationException.instanceOf(thrown) then
		return thrown, true
	end
	return SerializationException.new(Throwable.of(thrown)), false
end

function Json.new(outputType: any?): Json
	return setmetatable({
		tagToClass = {},
		classToTag = {},
		classToSerializer = {},
		typeToFields = {},
		classToDefaultValues = {},
		defaultSerializer = nil,
		writer = nil,
		typeName = "class",
		usePrototypes = true,
		outputType = if outputType == nil then OutputType.minimal else outputType,
		quoteLongValues = false,
		ignoreUnknownFields = true,
		ignoreDeprecated = false,
		readDeprecated = false,
		enumNames = true,
	}, Json)
end

function Json.getIgnoreUnknownFields(self: Json): boolean
	return self.ignoreUnknownFields
end

function Json.setIgnoreUnknownFields(self: Json, ignoreUnknownFields: boolean)
	self.ignoreUnknownFields = ignoreUnknownFields
end

function Json.setIgnoreDeprecated(self: Json, ignoreDeprecated: boolean)
	self.ignoreDeprecated = ignoreDeprecated
end

function Json.setReadDeprecated(self: Json, readDeprecated: boolean)
	self.readDeprecated = readDeprecated
end

function Json.setOutputType(self: Json, outputType: any)
	self.outputType = outputType
end

function Json.setQuoteLongValues(self: Json, quoteLongValues: boolean)
	self.quoteLongValues = quoteLongValues
end

function Json.setEnumNames(self: Json, enumNames: boolean)
	self.enumNames = enumNames
end

function Json.addClassTag(self: Json, tag: string, type: any)
	self.tagToClass[tag] = type
	self.classToTag[type] = tag
	self.classToTag[classOf(self, type)] = tag
end

function Json.getClass(self: Json, tag: string): any
	return self.tagToClass[tag]
end

function Json.getTag(self: Json, type: any): string?
	return self.classToTag[type] or self.classToTag[classOf(self, type)]
end

function Json.setTypeName(self: Json, typeName: string?)
	self.typeName = typeName
end

function Json.setDefaultSerializer(self: Json, defaultSerializer: Serializer?)
	self.defaultSerializer = defaultSerializer
end

function Json.setSerializer(self: Json, type: any, serializer: Serializer)
	self.classToSerializer[classOf(self, type)] = serializer
end

function Json.getSerializer(self: Json, type: any): Serializer?
	return self.classToSerializer[classOf(self, type)]
end

function Json.setUsePrototypes(self: Json, usePrototypes: boolean)
	self.usePrototypes = usePrototypes
end

-- Sets the type of elements in a struct. When the element type is known, the class for each element in the struct does
-- not need to be written unless different from the element type.
function Json.setElementType(self: Json, type: any, fieldName: string, elementType: any)
	local class = classOf(self, type)
	local metadata = self:getFields(class):get(fieldName)
	if metadata == nil then
		err(`Field not found: {fieldName} ({class.name})`)
	end
	metadata.elementType = classOf(self, elementType)
end

-- FieldMetadata(field): the field, with the element and key types its generic type gives.
local function fieldMetadata(field: any): any
	return { field = field, elementType = field.elementType, keyType = field.keyType }
end

-- Every field of a class that JSON holds, by name: the superclass's first, each class's in declaration order. The value
-- is Java's FieldMetadata: { field, elementType, keyType }. (Luau has no fields to list for an enum or a wrapper.)
function Json.getFields(self: Json, type: any): any
	local class = classOf(self, type)
	local fields = if class ~= nil then self.typeToFields[class] else nil
	if fields ~= nil then
		return fields
	end
	if class == nil then
		return err(`Not yet ported: fields of {tostring(type)}`)
	end

	local classHierarchy = {}
	local nextClass = class
	while nextClass ~= nil and nextClass ~= OBJECT do
		table.insert(classHierarchy, nextClass)
		nextClass = nextClass:getSuperclass()
	end

	local nameToField = OrderedMap.new()
	if not (class:isEnum() or class:isWrapper() or class == STRING or class:isArray() or class:isPrimitive()) then
		for i = #classHierarchy, 1, -1 do
			local ok, declared = pcall(classHierarchy[i].getDeclaredFields, classHierarchy[i])
			if not ok then
				err(`Not yet ported: fields of {class.name}`)
			end
			for _, field in declared do
				if self.ignoreDeprecated and not self.readDeprecated and field.deprecated then
					continue
				end
				nameToField:put(field.name, fieldMetadata(field))
			end
		end
	end
	self.typeToFields[class] = nameToField
	return nameToField
end

-- An instance of a class, by its no-argument constructor.
function Json.newInstance(self: Json, type: any): any
	local class = classOf(self, type)
	if class == nil then
		err("Not yet ported: a new instance of an unknown type")
	end
	local ok, result = pcall(class.newInstance, class)
	if ok then
		return result
	end
	if luaType(result) == "string" and string.find(result, "not yet ported", 1, true) then
		error(result, 0)
	end
	return err(`Error constructing instance of class: {class.name}`, Throwable.of(result))
end

-- Calls the writer's f, and turns an IOException into the SerializationException Java's Json catches it into.
local function attempt(f: (...any) -> any, ...: any)
	local ok, thrown = pcall(f, ...)
	if not ok then
		error(if Throwable.isIOException(thrown) then SerializationException.new(Throwable.of(thrown)) else thrown, 0)
	end
end

-- toJson(Object, Class, Class, Writer), with the types that were given: a writeValue without one takes the object's own.
local function writeTo(self: Json, writer: any, object: any, ...: any)
	self:setWriter(JsonWriter.new(writer))
	local ok, result = pcall((self :: any).writeValue, self, object, ...)
	Streams.close(self.writer)
	self.writer = nil
	if not ok then
		error(result, 0)
	end
end

-- toJson(object), whose known type is the object's own class, and toJson(object, knownType, elementType?): the JSON. With a
-- Writer or a Fi as the last argument the JSON goes to that, which is closed, and nil is returned.
function Json.toJson(self: Json, object: any, ...: any): any
	local count = select("#", ...)
	local target = if count > 0 then (select(count, ...)) else nil
	if Writer.instanceOf(target) then
		writeTo(self, target, object, table.unpack({ ... }, 1, count - 1))
		return nil
	elseif Fi.instanceOf(target) then
		local writer: any = nil
		local types = table.pack(...)
		local ok, result = pcall(function()
			writer = target:writer(false, "UTF-8")
			writeTo(self, writer, object, table.unpack(types, 1, count - 1))
		end)
		Streams.close(writer)
		if not ok then
			err(`Error writing file: {target:toString()}`, Throwable.of(result))
		end
		return nil
	end
	local text = StringWriter.new()
	writeTo(self, text, object, ...)
	return text:toString()
end

-- Writes nothing to the stream, as Java's: toJson makes a writer of its own.
function Json.toUBJson(self: Json, object: any, knownType: any, stream: any)
	self.writer = UBJsonWriter.new(stream)
	self:toJson(object, knownType, nil)
end

function Json.getWriter(self: Json): any
	return self.writer
end

function Json.setWriter(self: Json, writer: any)
	self.writer = writer
	writer:setOutputType(self.outputType)
	writer:setQuoteLongValues(self.quoteLongValues)
end

-- The class name a value writes when its type must be named: its tag, or its Java name.
local function writeType(self: Json, type: any)
	if self.typeName == nil then
		return
	end
	local class = classOf(self, type)
	attempt(self.writer.set, self.writer, self.typeName, self.classToTag[class] or class.name)
end

-- Java's writeObjectStart() and its named and typed forms: a name writes first, then the object, with the
-- actual type named when it differs from the known one.
function Json.writeObjectStart(self: Json, nameOrActual: string?, actualType: any?, knownType: any?)
	if luaType(nameOrActual) == "string" then
		attempt(self.writer.name, self.writer, nameOrActual)
		nameOrActual, actualType = actualType, knownType
	end
	attempt(self.writer.object, self.writer)
	local actual, known = classOf(self, nameOrActual), classOf(self, actualType)
	if actual ~= nil and (known == nil or known ~= actual) then
		writeType(self, actual)
	end
end

function Json.writeObjectEnd(self: Json)
	attempt(self.writer.pop, self.writer)
end

function Json.writeArrayStart(self: Json, name: string?)
	if name ~= nil then
		attempt(self.writer.name, self.writer, name)
	end
	attempt(self.writer.array, self.writer)
end

function Json.writeArrayEnd(self: Json)
	attempt(self.writer.pop, self.writer)
end

function Json.writeType(self: Json, type: any)
	writeType(self, type)
end

local fieldLists: any = setmetatable({}, { __mode = "k" })

-- fields.values().toSeq() of what getFields gave, kept: the rules write 256 teams' with the same 24 fields.
local function listOf(fields: any): any
	local list = fieldLists[fields]
	if list == nil or #list ~= fields.size then
		list = {}
		for _, metadata in fields:values():toSeq() do
			table.insert(list, metadata)
		end
		fieldLists[fields] = list
	end
	return list
end

-- The values a new instance of a class has, by field, or nil if it can't be made or prototypes aren't used.
local function getDefaultValues(self: Json, class: any): any
	if not self.usePrototypes then
		return nil
	end
	local values = self.classToDefaultValues[class]
	if values ~= nil then
		return values or nil
	end
	local ok, object = pcall(self.newInstance, self, class)
	if not ok then
		-- Java's catch: no defaults, so every field is written. A class not ported yet can't say, so that error stays.
		if string.find(tostring(Throwable.of(object):printStackTrace()), "[Nn]ot yet ported") then
			error(object, 0)
		end
		self.classToDefaultValues[class] = false
		return nil
	end
	values = {}
	self.classToDefaultValues[class] = values
	for _, metadata in listOf(self:getFields(class)) do
		values[metadata.field.name] = metadata.field:get(object)
	end
	return values
end

-- Arrays.deepEquals for two Luau arrays.
local function deepEquals(a: any, b: any): boolean
	if luaType(a) == "table" and luaType(b) == "table" and getmetatable(a) == nil and getmetatable(b) == nil then
		-- An array with nulls has its length in n.
		local length = a.n or #a
		if a.name ~= nil or b.name ~= nil or length ~= (b.n or #b) then
			return a == b
		end
		for i = 1, length do
			if not deepEquals(a[i], b[i]) then
				return false
			end
		end
		return true
	end
	return Obj.equals(a, b)
end

-- Writes all fields of the specified object to the current JSON object.
function Json.writeFields(self: Json, object: any)
	local class = Class.of(object)
	if class == nil or Class.isArray(class) then
		err(`Not yet ported: writeFields of {tostring(object)}, whose class Luau can't tell`)
	end
	local fields = self:getFields(class)
	local defaultValues = getDefaultValues(self, class)
	for _, metadata in listOf(fields) do
		local field = metadata.field
		if self.readDeprecated and self.ignoreDeprecated and field.deprecated then
			continue
		end
		local value = field:get(object)
		if defaultValues ~= nil then
			local defaultValue = defaultValues[field.name]
			if value == nil and defaultValue == nil then
				continue
			end
			if value ~= nil and defaultValue ~= nil and deepEquals(value, defaultValue) then
				continue
			end
		end
		local ok, thrown = pcall(function()
			attempt(self.writer.name, self.writer, field.name)
			self:writeValue(value, field.type, metadata.elementType)
		end)
		if not ok then
			local ex = asSerialization(thrown)
			ex:addTrace(`{field:toString()} ({(class :: any).name})`)
			error(ex, 0)
		end
	end
end

-- Writes the specified field to the current JSON object. Java's overloads by arity: jsonName is the field's name and
-- elementType the field's own unless given.
function Json.writeField(self: Json, object: any, fieldName: string, jsonName: string?, elementType: any?)
	local class = Class.of(object)
	if class == nil then
		err(`Not yet ported: writeField {fieldName}`)
	end
	local metadata = self:getFields(class):get(fieldName)
	if metadata == nil then
		err(`Field not found: {fieldName} ({(class :: any).name})`)
	end
	local field = metadata.field
	local ok, thrown = pcall(function()
		attempt(self.writer.name, self.writer, jsonName or fieldName)
		self:writeValue(field:get(object), field.type, classOf(self, elementType) or metadata.elementType)
	end)
	if not ok then
		local ex = asSerialization(thrown)
		ex:addTrace(`{field:toString()} ({(class :: any).name})`)
		error(ex, 0)
	end
end

-- How UBJSON writes a number of each type that isn't an int or a float.
local UBJSON_FORMS: { [any]: (writer: any, value: number) -> () } = {
	byte = function(writer, value)
		writer:valueByte(value)
	end,
	short = function(writer, value)
		writer:valueShort(value)
	end,
}

-- Writes a number as Java's writer writes one of the known type. A float is its own shortest text (0.1, where the double
-- it is has more digits), and in UBJSON each type has its own form. With no known type, a fraction a float holds
-- exactly is taken for a float, as Obj.toString takes it.
local function writeNumber(writer: any, value: number, known: any)
	local primitive = if known ~= nil then known:primitiveName() else nil
	if primitive == "float" or (primitive == nil and value % 1 ~= 0 and Num.f32(value) == value) then
		writer:valueFloat(value)
	elseif primitive == "char" then
		writer:valueChar(value)
	elseif primitive == "long" then
		writer:valueLong(Long.fromDouble(value))
	elseif primitive == "double" then
		writer:valueDouble(value)
	elseif getmetatable(writer) == UBJsonWriter and UBJSON_FORMS[primitive or "none"] ~= nil then
		UBJSON_FORMS[primitive :: any](writer, value)
	else
		writer:value(value)
	end
end

-- Writes a whole number no float holds where nothing tells its class: with it, as Java does, or it would read as a
-- float. A fraction can't be: Java writes a Double's class too, but resolveClass refuses to read it.
local function writeBoxed(json: Json, value: number)
	local isInt = value >= -2 ^ 31 and value < 2 ^ 31
	local class = Class.forName(if isInt then "java.lang.Integer" else "java.lang.Long")
	json:writeObjectStart(class, nil)
	json:writeValueNamed("value", value, class)
	json:writeObjectEnd()
end

-- Java's writeValue(Object, Class, Class): the value, writing its class when it differs from the known type. A nil
-- known type is Java's null: the value's class is always written. writeValue(value) alone is Java's writeValue(Object),
-- whose known type is the value's own class; told apart by the arguments given.
function Json.writeValue(self: Json, value: any, ...: any)
	local writer = self.writer
	if value == nil then
		attempt(writer.value, writer, nil)
		return
	end
	local knownType, elementType = ...
	local valueType = luaType(value)
	local known = classOf(self, knownType)
	if valueType == "string" or valueType == "boolean" or valueType == "number" then
		if
			select("#", ...) == 0
			or (known ~= nil and (known:primitiveName() ~= nil or known == STRING))
			or valueType == "number"
		then
			local told = select("#", ...) == 0 or (known ~= nil and known:primitiveName() ~= nil)
			if valueType == "number" and not told and Num.f32(value) ~= value and value % 1 == 0 then
				writeBoxed(self, value)
			elseif valueType == "number" then
				attempt(writeNumber, writer, value, known)
			else
				attempt(writer.value, writer, value)
			end
			return
		end
		-- A boxed value the known type doesn't tell the class of: Java writes both.
		self:writeObjectStart(Class.of(value), nil)
		self:writeValueNamed("value", value)
		self:writeObjectEnd()
		return
	end
	elementType = classOf(self, elementType)
	if self:isJsonSerializable(value) then
		local actualType = classOf(self, getmetatable(value))
		self:writeObjectStart(actualType, if select("#", ...) == 0 then actualType else known)
		value:write(self)
		self:writeObjectEnd()
		return
	end
	local actualType: any = Class.of(value)
	if actualType == nil then
		actualType = classOf(self, getmetatable(value))
	end
	if select("#", ...) == 0 then
		known = actualType
	end
	local serializer = self.classToSerializer[actualType]
	if serializer ~= nil then
		serializer.write(self, value, known)
		return
	end

	local function is(name: string): boolean
		return isKind(actualType, name)
	end

	-- JSON array special cases.
	if is("arc.struct.Seq") then
		if known ~= nil and actualType ~= known and actualType.name ~= "arc.struct.Seq" then
			err(
				"Serialization of an Array other than the known type is not supported.\n"
					.. `Known type: {known:toString()}\nActual type: {actualType:toString()}`
			)
		end
		self:writeArrayStart()
		for i = 0, value.size - 1 do
			self:writeValue(value:get(i), elementType, nil)
		end
		self:writeArrayEnd()
		return
	end
	if is("arc.struct.ObjectSet") or is("arc.struct.IntSet") then
		local ints = is("arc.struct.IntSet")
		self:writeObjectStart(
			actualType,
			known or Class.forName(if ints then "arc.struct.IntSet" else "arc.struct.ObjectSet")
		)
		attempt(writer.name, writer, "values")
		self:writeArrayStart()
		if ints then
			local iter = value:iterator()
			while iter.hasNext do
				self:writeValue(iter:next(), "int", nil)
			end
		else
			for _, entry in value do
				self:writeValue(entry, elementType, nil)
			end
		end
		self:writeArrayEnd()
		self:writeObjectEnd()
		return
	end
	if is("arc.struct.IntSeq") then
		self:writeArrayStart()
		for i = 0, value.size - 1 do
			self:writeValue(value:get(i), "int", nil)
		end
		self:writeArrayEnd()
		return
	end
	if is("arc.struct.Queue") then
		if known ~= nil and actualType ~= known and actualType.name ~= "arc.struct.Queue" then
			err(
				"Serialization of a Queue other than the known type is not supported.\n"
					.. `Known type: {known:toString()}\nActual type: {actualType:toString()}`
			)
		end
		self:writeArrayStart()
		for i = 0, value.size - 1 do
			self:writeValue(value:get(i), elementType, nil)
		end
		self:writeArrayEnd()
		return
	end
	if actualType:isArray() then
		if elementType == nil then
			-- Java's falls back on the array's own class, which a Luau array doesn't tell: with no type given at all,
			-- strings alone are taken for a String[], and booleans alone for a boolean[].
			local first = luaType(value[1])
			local alike = (first == "string" or first == "boolean")
			for i = 2, value.n or #value do
				alike = alike and luaType(value[i]) == first
			end
			if alike and select("#", ...) == 0 then
				elementType = if first == "string" then STRING else Class.forName("boolean")
			elseif known ~= nil and known:isArray() then
				elementType = known:getComponentType()
			end
		end
		self:writeArrayStart()
		for i = 1, value.n or #value do
			self:writeValue(value[i], elementType, nil)
		end
		self:writeArrayEnd()
		return
	end

	-- JSON object special cases.
	if is("arc.struct.ObjectMap") then
		self:writeObjectStart(actualType, known or Class.forName("arc.struct.ObjectMap"))
		for _, entry in value:entries() do
			attempt(writer.name, writer, self:convertToString(entry.key))
			self:writeValue(entry.value, elementType, nil)
		end
		self:writeObjectEnd()
		return
	end
	if is("arc.struct.ObjectIntMap") or is("arc.struct.ObjectFloatMap") then
		local ints = is("arc.struct.ObjectIntMap")
		local map = if ints then "arc.struct.ObjectIntMap" else "arc.struct.ObjectFloatMap"
		self:writeObjectStart(actualType, known or Class.forName(map))
		for _, entry in value:entries() do
			attempt(writer.name, writer, self:convertToString(entry.key))
			attempt(writeNumber, writer, entry.value, if ints then INT else FLOAT)
		end
		self:writeObjectEnd()
		return
	end
	if is("arc.struct.IntMap") then
		self:writeObjectStart(actualType, known or Class.forName("arc.struct.IntMap"))
		for _, entry in value:entries() do
			attempt(writer.name, writer, string.format("%d", entry.key))
			self:writeValue(entry.value, elementType, nil)
		end
		self:writeObjectEnd()
		return
	end
	if is("arc.struct.ArrayMap") then
		self:writeObjectStart(actualType, known or Class.forName("arc.struct.ArrayMap"))
		for i = 0, value.size - 1 do
			attempt(writer.name, writer, self:convertToString(value:getKeyAt(i)))
			self:writeValue(value:getValueAt(i), elementType, nil)
		end
		self:writeObjectEnd()
		return
	end

	-- Enum special case.
	if actualType:isEnum() then
		if self.typeName ~= nil and (known == nil or known ~= actualType) then
			self:writeObjectStart(actualType, nil)
			attempt(writer.name, writer, "value")
			attempt(writer.value, writer, self:convertToString(value))
			self:writeObjectEnd()
		else
			attempt(writer.value, writer, self:convertToString(value))
		end
		return
	end

	self:writeObjectStart(actualType, known)
	self:writeFields(value)
	self:writeObjectEnd()
end

-- Whether the value handles its own reading and writing: its class says so, as Poolable does.
function Json.isJsonSerializable(_self: Json, value: any): boolean
	local class = if luaType(value) == "table" then getmetatable(value) else nil
	return luaType(class) == "table" and (class :: any)[Json.JsonSerializable] == true
end

-- Whether a class does: its class table says so, or upstream's class implements JsonSerializable.
function Json.isJsonSerializableType(self: Json, type: any): boolean
	local class = classOf(self, type)
	if class == nil then
		return false
	end
	if SERIALIZABLE:isAssignableFrom(class) then
		return true
	end
	return luaType(class.loaded) == "table" and class.loaded[Json.JsonSerializable] == true
end

function Json.writeValueNamed(self: Json, name: string, value: any, ...: any)
	attempt(self.writer.name, self.writer, name)
	self:writeValue(value, ...)
end

-- Java's readField(Object, String, String, Class, JsonValue): jsonName is the field's name and elementType the field's
-- own unless given.
function Json.readField(
	self: Json,
	object: any,
	fieldName: string,
	jsonName: string?,
	elementType: any?,
	jsonMap: JsonValue.JsonValue
)
	local class = Class.of(object)
	if class == nil then
		err(`Not yet ported: readField {fieldName}`)
	end
	local metadata = self:getFields(class):get(fieldName)
	if metadata == nil then
		err(`Field not found: {fieldName} ({(class :: any).name})`)
	end
	self:readFieldField(
		object,
		metadata.field,
		jsonName or fieldName,
		classOf(self, elementType) or metadata.elementType,
		jsonMap
	)
end

-- Java's readField(Object, Field, String, Class, JsonValue).
function Json.readFieldField(
	self: Json,
	object: any,
	field: any,
	jsonName: string,
	elementType: any?,
	jsonMap: JsonValue.JsonValue
)
	local jsonValue = jsonMap:get(jsonName)
	if jsonValue == nil then
		return
	end
	local ok, thrown = pcall(function()
		field:set(object, self:readValueKeyed(field.type, elementType, jsonValue, nil))
	end)
	if not ok then
		local ex, own = asSerialization(thrown)
		if not own then
			ex:addTrace(jsonValue:trace())
		end
		ex:addTrace(`{field.name} ({field.declaringClass.name})`)
		error(ex, 0)
	end
end

function Json.readFields(self: Json, object: any, jsonMap: JsonValue.JsonValue)
	local class = Class.of(object) :: any
	if class == nil or Class.isArray(class) then
		err(`Not yet ported: readFields of {tostring(object)}, whose class Luau can't tell`)
	end
	local fields = self:getFields(class)
	local child = jsonMap:child()
	while child ~= nil do
		local childName = child:name() :: string
		local metadata = fields:get((string.gsub(childName, " ", "_")))
		if metadata == nil then
			if childName ~= self.typeName then
				if not (self.ignoreUnknownFields or self:ignoreUnknownField(class, childName)) then
					local ex = SerializationException.new(`Field not found: {childName} ({class.name})`) :: any
					ex:addTrace(child:trace())
					error(ex, 0)
				end
			end
		else
			local field = metadata.field
			local value = child
			local ok, thrown = pcall(function()
				field:set(object, self:readValueKeyed(field.type, metadata.elementType, value, metadata.keyType))
			end)
			if not ok then
				local ex, own = asSerialization(thrown)
				if not own then
					ex:addTrace(child:trace())
				end
				ex:addTrace(`{field.name} ({class.name})`)
				error(ex, 0)
			end
		end
		child = child:next()
	end
end

-- Called for each unknown field name while reading, when unknown fields aren't ignored: true ignores this one.
function Json.ignoreUnknownField(_self: Json, _type: any, _fieldName: string): boolean
	return false
end

-- Each field on the to object is set to the value for the field with the same name on the from object. Both objects
-- must be of the same class. A final field is left alone unless setFinals.
function Json.copyFields(self: Json, from: any, to: any, setFinals: boolean?)
	local class = Class.of(from)
	if class == nil then
		err(`Not yet ported: copyFields of {tostring(from)}`)
	end
	for _, metadata in self:getFields(class):values():toSeq() do
		local field = metadata.field
		if field.final and not setFinals then
			continue
		end
		field:set(to, field:get(from))
	end
end

-- The class a name resolves to: a registered tag, or one of upstream's classes that says it may be read by name.
function Json.resolveClass(self: Json, className: string): any
	local type = self.tagToClass[className]
	if type ~= nil then
		return type
	end
	local class = Class.find(className)
	if class ~= nil then
		local primitive = class:primitiveName()
		if
			isKind(class, "arc.util.serialization.Json$JsonSerializable")
			or isKind(class, "arc.util.serialization.AllowSerialization")
			or class == STRING
			or (class:isWrapper() and primitive ~= "float" and primitive ~= "double")
		then
			return class
		end
	end
	local thrown = if class ~= nil or string.find(className, "^java%.")
		then SerializationException.new(`Class must implement JsonSerializable or AllowSerialization: {className}`)
		else Throwable.new("java.lang.ClassNotFoundException", className)
	return error(SerializationException.new(thrown), 0)
end

function Json.convertToString(self: Json, object: any): string
	if luaType(object) == "table" then
		local class = Class.of(object)
		if class ~= nil and class:isEnum() then
			return if self.enumNames or object.toString == nil then object.name else object:toString()
		end
		if Class.isInstanceOfClass(object) then
			return object.name
		end
		if self.classToTag[object] ~= nil then
			return self.classToTag[object]
		end
	end
	return Obj.toString(object)
end

-- Java's readValue(Class, Class, JsonValue, Class): the value as the type says, with the element and key types
-- for structs.
function Json.readValueKeyed(
	self: Json,
	type: any,
	elementType: any?,
	jsonData: JsonValue.JsonValue?,
	keyType: any?
): any
	if jsonData == nil then
		return nil
	end
	type, elementType, keyType = classOf(self, type), classOf(self, elementType), classOf(self, keyType)

	if jsonData:isObject() then
		local className: string? = if self.typeName == nil then nil else jsonData:getString(self.typeName, nil)
		if className ~= nil then
			type = classOf(self, self:resolveClass(className))
		end
		if type == nil then
			if self.defaultSerializer ~= nil then
				return self.defaultSerializer.read(self, jsonData, type)
			end
			return jsonData
		end
		if self.typeName ~= nil and COLLECTION:isAssignableFrom(type) then
			-- JSON object wrapper to specify type.
			local items = jsonData:get("items")
			if items == nil then
				err(`Unable to convert object to struct: null ({type.name})`)
			end
			jsonData = items
		else
			local serializer = self.classToSerializer[type]
			if serializer ~= nil then
				return serializer.read(self, jsonData, type)
			end
			if type == STRING or type:isWrapper() or type:isEnum() then
				return self:readValueNamed("value", type, jsonData)
			end
			local object = self:newInstance(type)
			if self:isJsonSerializable(object) then
				object:read(self, jsonData)
				return object
			end
			return self:readStruct(type, elementType, jsonData, keyType, object)
		end
	end
	local data = jsonData :: JsonValue.JsonValue

	if type ~= nil then
		local serializer = self.classToSerializer[type]
		if serializer ~= nil then
			return serializer.read(self, data, type)
		end
		if self:isJsonSerializableType(type) then
			-- A Serializable may be read as an array, string, etc, even though it will be written as an object.
			local object = self:newInstance(type)
			object:read(self, data)
			return object
		end
	end
	if data:isArray() then
		return self:readArray(type, elementType, data)
	end
	if data:isNumber() then
		-- A conversion that fails falls through to the string, as Java's catch of NumberFormatException does.
		local ok, done, result = pcall(self.readNumber, self, type, data)
		if ok and done then
			return result
		end
		data = JsonValue.newString(data:asString())
	end
	if data:isBoolean() then
		if type == nil or type:primitiveName() == "boolean" then
			return data:asBoolean()
		end
		data = JsonValue.newString(data:asString())
	end
	if data:isString() then
		return self:readString(type, data:asString() :: string, data:toString())
	end
	return nil
end

-- Whether the type is an enum's.
function Json.isEnumType(self: Json, type: any): boolean
	if luaType(type) == "table" and not Class.isInstanceOfClass(type) and Class.ofModule(type) == nil then
		return (pcall(JavaEnum.values, type))
	end
	local class = classOf(self, type)
	return class ~= nil and class:isEnum()
end

-- The struct cases of readValue on an object: a map by its keys, a set by its values, else the object by its fields.
function Json.readStruct(
	self: Json,
	type: any,
	elementType: any?,
	jsonData: JsonValue.JsonValue,
	keyType: any?,
	object: any
): any
	local function each(first: JsonValue.JsonValue?, read: (JsonValue.JsonValue) -> ())
		local child = first
		while child ~= nil do
			read(child)
			child = child:next()
		end
		return object
	end
	local function key(child: any, of: any): any
		return if of ~= nil then self:readValueKeyed(of, nil, JsonValue.newString(child:name()), nil) else child:name()
	end
	local class = classOf(self, type)
	if isKind(class, "arc.struct.ObjectMap") then
		return each(jsonData:child(), function(child)
			object:put(key(child, keyType), self:readValueKeyed(elementType, nil, child, nil))
		end)
	elseif isKind(class, "arc.struct.ObjectIntMap") then
		return each(jsonData:child(), function(child)
			object:put(key(child, elementType), child:asInt())
		end)
	elseif isKind(class, "arc.struct.ObjectFloatMap") then
		return each(jsonData:child(), function(child)
			object:put(key(child, elementType), child:asFloat())
		end)
	elseif isKind(class, "arc.struct.IntMap") then
		return each(jsonData:child(), function(child)
			local parsed = Integer.parseInt(child:name() :: string)
			object:put(parsed, self:readValueKeyed(elementType, nil, child, nil))
		end)
	elseif isKind(class, "arc.struct.ObjectSet") then
		return each(jsonData:getChild("values"), function(child)
			object:add(self:readValueKeyed(elementType, nil, child, nil))
		end)
	elseif isKind(class, "arc.struct.IntSet") then
		return each(jsonData:getChild("values"), function(child)
			object:add(child:asInt())
		end)
	elseif isKind(class, "arc.struct.IntSeq") then
		return each(jsonData:child(), function(child)
			object:add(child:asInt())
		end)
	elseif isKind(class, "arc.struct.ArrayMap") then
		return each(jsonData:child(), function(child)
			object:put(child:name(), self:readValueKeyed(elementType, nil, child, nil))
		end)
	end
	self:readFields(object, jsonData)
	return object
end

-- The array cases of readValue: a list, a set or an array of the type, or an error naming conversion.
function Json.readArray(self: Json, type: any, elementType: any?, jsonData: JsonValue.JsonValue): any
	type, elementType = classOf(self, type), classOf(self, elementType)
	if type == nil or type == OBJECT then
		type = Class.forName("arc.struct.Seq")
	end
	local function each(object: any, add: (any, any) -> (), ints: boolean?): any
		local child = jsonData:child()
		while child ~= nil do
			add(object, if ints then child:asInt() else self:readValueKeyed(elementType, nil, child, nil))
			child = child:next()
		end
		return object
	end
	if isKind(type, "arc.struct.Seq") then
		local result = if type.name == "arc.struct.Seq" then Seq.new() else self:newInstance(type)
		return each(result, result.add)
	elseif isKind(type, "arc.struct.IntSeq") then
		local result = self:newInstance(type)
		return each(result, result.add, true)
	elseif isKind(type, "arc.struct.ObjectSet") then
		local result = self:newInstance(type)
		return each(result, result.add)
	elseif isKind(type, "arc.struct.Queue") then
		local result = self:newInstance(type)
		return each(result, result.addLast)
	elseif COLLECTION:isAssignableFrom(type) then
		local result = Seq.new()
		return each(result, result.add)
	elseif type:isArray() then
		if elementType == nil then
			elementType = type:getComponentType()
		end
		local result: { any } = {}
		local i = 0
		each(result, function(_, value)
			i += 1
			if value ~= nil then
				result[i] = value
			elseif type:getComponentType():isPrimitive() then
				error("java.lang.IllegalArgumentException", 0)
			else
				-- Java's array holds the null: n tells how long it is, as table.pack's does.
				(result :: any).n = jsonData.size
			end
		end)
		return result
	end
	return err(`Unable to convert value to required type: {jsonData:toString()} ({type.name})`)
end

-- A number as the type says: whether the type is a number's or a string's, then the value.
function Json.readNumber(self: Json, type: any, jsonData: JsonValue.JsonValue): (boolean, any)
	local class = classOf(self, type)
	local primitive = if class == nil then "float" else class:primitiveName()
	if primitive == "float" then
		return true, jsonData:asFloat()
	elseif primitive == "int" then
		return true, jsonData:asInt()
	elseif primitive == "long" then
		return true, jsonData:asLong()
	elseif primitive == "double" then
		return true, jsonData:asDouble()
	elseif class == STRING then
		return true, jsonData:asString()
	elseif primitive == "short" then
		return true, jsonData:asShort()
	elseif primitive == "byte" then
		return true, jsonData:asByte()
	end
	return false, nil
end

-- A string as the type says: parsed, matched to an enum constant, or an error naming conversion. A parse
-- that fails falls through, as Java's catch of NumberFormatException does. The error shows the JSON value, name and all.
function Json.readString(self: Json, type: any, text: string, display: string?): any
	local class = classOf(self, type)
	if class == nil or class == STRING or class.name == "java.lang.CharSequence" then
		return text
	end
	local primitive = class:primitiveName()
	if primitive == "boolean" then
		return string.lower(text) == "true"
	elseif primitive == "char" then
		if text == "" then
			error("StringIndexOutOfBoundsException: Index 0 out of bounds for length 0", 0)
		end
		return JsonValue.newString(text):asChar()
	elseif primitive ~= nil then
		local source = text
		if primitive == "float" then
			-- Java's: a float may end in "f" or "f,".
			source = string.match(text, "^(.*)f,?$") or text
		end
		local ok, result = pcall(PARSERS[primitive], JsonValue.newString(source))
		if ok then
			return result
		end
	elseif class:isEnum() then
		for _, constant in class:getEnumConstants() do
			if text == self:convertToString(constant) then
				return constant
			end
		end
	end
	local component = if class:isArray() then class:getComponentType() else nil
	local to = if component ~= nil then `{component:toString()}[]` else class.name
	return err(`Unable to convert '{display or text}' to {to}`)
end

function Json.readValue(self: Json, type: any, jsonData: JsonValue.JsonValue?): any
	return self:readValueKeyed(type, nil, jsonData, nil)
end

function Json.readValueElement(self: Json, type: any, elementType: any?, jsonData: JsonValue.JsonValue?): any
	return self:readValueKeyed(type, elementType, jsonData, nil)
end

function Json.readValueDefault(
	self: Json,
	type: any,
	elementType: any?,
	defaultValue: any,
	jsonData: JsonValue.JsonValue?
): any
	if jsonData == nil then
		return defaultValue
	end
	return self:readValueKeyed(type, elementType, jsonData, nil)
end

function Json.readValueNamed(self: Json, name: string, type: any, jsonMap: JsonValue.JsonValue): any
	return self:readValueKeyed(type, nil, jsonMap:get(name), nil)
end

function Json.readValueNamedElement(
	self: Json,
	name: string,
	type: any,
	elementType: any?,
	jsonMap: JsonValue.JsonValue
): any
	return self:readValueKeyed(type, elementType, jsonMap:get(name), nil)
end

function Json.readValueNamedDefault(
	self: Json,
	name: string,
	type: any,
	defaultValue: any,
	jsonMap: JsonValue.JsonValue
): any
	local jsonValue = jsonMap:get(name)
	if jsonValue == nil then
		return defaultValue
	end
	return self:readValueKeyed(type, nil, jsonValue, nil)
end

function Json.readValueNamedFull(
	self: Json,
	name: string,
	type: any,
	elementType: any?,
	defaultValue: any,
	jsonMap: JsonValue.JsonValue
): any
	local jsonValue = jsonMap:get(name)
	if jsonValue == nil then
		return defaultValue
	end
	return self:readValueKeyed(type, elementType, jsonValue, nil)
end

-- fromJson(type, input) and fromJson(type, elementType, input): input is a string, a Reader, an InputStream or a Fi.
function Json.fromJson(self: Json, type: any, elementTypeOrInput: any, input: any?): any
	local elementType = elementTypeOrInput
	if input == nil then
		elementType, input = nil, elementTypeOrInput
	end
	if Fi.instanceOf(input) then
		local ok, result = pcall(function()
			return self:readValueKeyed(type, elementType, JsonReader.new():parse(input), nil)
		end)
		if not ok then
			err(`Error reading file: {(input :: any):toString()}`, Throwable.of(result))
		end
		return result
	end
	return self:readValueKeyed(type, elementType, JsonReader.new():parse(input), nil)
end

-- fromJson(Class, Class, char[], int, int): the units from offset for length.
function Json.fromJsonUnits(
	self: Json,
	type: any,
	elementType: any,
	units: { number },
	offset: number,
	length: number
): any
	return self:readValueKeyed(type, elementType, JsonReader.new():parseUnits(units, offset, length), nil)
end

-- Java's prettyPrint: the object or text, whole or wrapped to the column count, in settings or not.
function Json.prettyPrint(self: Json, objectOrText: any, columnsOrSettings: any?): string
	if type(objectOrText) == "string" then
		local parsed = JsonReader.new():parse(objectOrText) :: JsonValue.JsonValue
		if columnsOrSettings == nil then
			return parsed:prettyPrint(self.outputType, 0) :: string
		elseif type(columnsOrSettings) == "number" then
			return parsed:prettyPrint(self.outputType, columnsOrSettings) :: string
		else
			return parsed:prettyPrint(columnsOrSettings) :: string
		end
	end
	return self:prettyPrint(self:toJson(objectOrText), columnsOrSettings)
end

return table.freeze(Json)
