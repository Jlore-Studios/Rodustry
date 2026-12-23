--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/Json.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial: value-level API only; no field reflection.
--
-- Reads and writes Lua values to and from JSON, automatically. A Java Class is a class module table (a ported
-- class), a registered tag (addClassTag), or one of the type names: "string", "boolean", "byte", "short", "char",
-- "int", "long", "float", "double", "array" or "collection". A Java long reads and writes as one number, exact
-- within 2^53 (as JsonValue's asLong is).
--
-- The translation:
-- - Settings, class tags, custom serializers and the default serializer are all here. A class that handles its own
--   reading and writing, as JsonSerializable does, sets Class[Json.JsonSerializable] = true (as Poolable does) and
--   defines write(json) and read(json, jsonData). Serializers are tables with write(json, object, knownType) and
--   read(json, jsonData, type).
-- - A Java array is a Luau array; an element type rides along where Java's generics gave it. A Collection reads as
--   a Seq. An enum reads by name through JavaEnum.values, and writes through convertToString (name or toString).
-- - readValue and writeValue come in the forms Java's overloads do, named for their arguments: readValue(type,
--   jsonData), readValueElement(type, elementType, jsonData), readValueDefault(type, elementType, defaultValue,
--   jsonData), readValueKeyed(type, elementType, jsonData, keyType), and readValueNamed, readValueNamedElement,
--   readValueNamedDefault and readValueNamedFull with a name first; writeValue(value, knownType?, elementType?)
--   and writeValueNamed(name, value, knownType?, elementType?).
-- - Reflection waits for the M4 design note (HANDOFF.md, Next 3) that decides how Luau classes expose their fields:
--   getFields, setElementType, writeFields, writeField, readFields, readField, copyFields and newInstance on a
--   class without a no-arg new error notPorted, as does resolveClass of an unregistered name. Reading Java's saves
--   resolves their class names through ContentData's registry then.
-- - toJson writes a string; toUBJson writes to a DataOutputStream (or an OutputStream stand-in, which it wraps).
--   fromJson reads a string; prettyPrint parses and prints. Reading from a Reader, an InputStream, a Fi or a file,
--   and writing to one, waits for those ports.
-- - Errors are SerializationException tables (src/core/arc/util/serialization/SerializationException.luau).
local JavaEnum = require("../../../java/JavaEnum")
local Seq = require("../../struct/Seq")

-- The builtin, under a name no parameter shadows (readValueKeyed's type parameter would).
local luaType = type
local SerializationException = require("./SerializationException")
local JsonReader = require("./JsonReader")
local JsonValue = require("./JsonValue")
local JsonWriter = require("./JsonWriter")
local UBJsonWriter = require("./UBJsonWriter")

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

local function err(message: string, cause: any?): never
	error(SerializationException.new(message, cause), 0)
end

function Json.new(outputType: any?): Json
	return setmetatable({
		tagToClass = {},
		classToTag = {},
		classToSerializer = {},
		defaultSerializer = nil,
		writer = nil,
		typeName = "class",
		usePrototypes = true,
		outputType = if outputType == nil then OutputType.json else outputType,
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
end

function Json.getClass(self: Json, tag: string): any
	return self.tagToClass[tag]
end

function Json.getTag(self: Json, type: any): string?
	return self.classToTag[type]
end

function Json.setTypeName(self: Json, typeName: string?)
	self.typeName = typeName
end

function Json.setDefaultSerializer(self: Json, defaultSerializer: Serializer?)
	self.defaultSerializer = defaultSerializer
end

function Json.setSerializer(self: Json, type: any, serializer: Serializer)
	self.classToSerializer[type] = serializer
end

function Json.getSerializer(self: Json, type: any): Serializer?
	return self.classToSerializer[type]
end

function Json.setUsePrototypes(self: Json, usePrototypes: boolean)
	self.usePrototypes = usePrototypes
end

function Json.setElementType(_self: Json, _type: any, fieldName: string, _elementType: any)
	err(`Field not found: {fieldName} (fields wait for the M4 design note)`)
end

function Json.getFields(_self: Json, type: any): never
	return err(`Not yet ported: fields of {tostring(type)} (fields wait for the M4 design note)`)
end

-- A class this port can make: its no-arg new, as Java's no-arg constructor does.
local function newInstance(type: any): any
	if type == nil then
		err("Not yet ported: a new instance of an unknown type")
	end
	if type.new == nil then
		err(`Class cannot be created (missing no-arg constructor): {tostring(type)}`)
	end
	return type.new()
end

function Json.toJson(self: Json, object: any, knownType: any?, elementType: any?): string
	local pieces = {}
	local writer = JsonWriter.new(function(text: string)
		table.insert(pieces, text)
	end)
	self:setWriter(writer)
	local ok, result = pcall(function()
		self:writeValue(object, knownType, elementType)
	end)
	self.writer = nil
	if not ok then
		error(result, 0)
	end
	return table.concat(pieces)
end

function Json.toUBJson(self: Json, object: any, knownType: any, stream: any)
	self:setWriter(UBJsonWriter.new(stream))
	local ok, result = pcall(function()
		self:writeValue(object, knownType, nil)
	end)
	self.writer = nil
	if not ok then
		error(result, 0)
	end
end

function Json.getWriter(self: Json): any
	return self.writer
end

function Json.setWriter(self: Json, writer: any)
	self.writer = writer
	writer:setOutputType(self.outputType)
	writer:setQuoteLongValues(self.quoteLongValues)
end

-- The class name a value writes when its type must be named: a registered tag, or an error naming registration.
local function writeType(self: Json, type: any)
	if self.typeName == nil then
		return
	end
	local className = self.classToTag[type]
	if className == nil then
		err(`No tag registered for {tostring(type)}: addClassTag names the classes a value may write`)
	end
	self.writer:set(self.typeName, className)
end

-- Java's writeObjectStart() and its named and typed forms: a name writes first, then the object, with the
-- actual type named when it differs from the known one.
function Json.writeObjectStart(self: Json, nameOrActual: string?, actualType: any?, knownType: any?)
	if type(nameOrActual) == "string" then
		self.writer:name(nameOrActual)
		nameOrActual, actualType = actualType, knownType
	end
	self.writer:object()
	if nameOrActual ~= nil and (actualType == nil or actualType ~= nameOrActual) then
		writeType(self, nameOrActual)
	end
end

function Json.writeObjectEnd(self: Json)
	self.writer:pop()
end

function Json.writeArrayStart(self: Json, name: string?)
	if name ~= nil then
		self.writer:name(name)
	end
	self.writer:array()
end

function Json.writeArrayEnd(self: Json)
	self.writer:pop()
end

function Json.writeType(self: Json, type: any)
	writeType(self, type)
end

function Json.writeFields(_self: Json, _object: any)
	err("Not yet ported: writeFields (fields wait for the M4 design note)")
end

function Json.writeField(_self: Json, _object: any, fieldName: string, _jsonName: any?, _elementType: any?)
	err(`Not yet ported: writeField {fieldName} (fields wait for the M4 design note)`)
end

-- A writer value for a bare Lua value: nil, a boolean, a string or a number writes directly; anything else
-- needs its class.
local function writeDirect(self: Json, value: any)
	if value == nil then
		self.writer:value(nil)
	elseif type(value) == "string" or type(value) == "boolean" or type(value) == "number" then
		self.writer:value(value)
	else
		err(`No serializer for {tostring(value)}: register one or give its class`)
	end
end

-- Java's writeValue(Object, Class, Class): the value, writing its class when it differs from the known type.
-- A Lua value writes by its own type first: Lune gives even strings a metatable, so the metatable only speaks
-- for tables.
function Json.writeValue(self: Json, value: any, knownType: any?, elementType: any?)
	if knownType == "float" and type(value) == "number" then
		self.writer:valueFloat(value)
		return
	end
	if knownType ~= nil and type(knownType) == "string" and PRIMITIVES[knownType] ~= nil then
		self.writer:value(value)
		return
	end
	if value == nil or type(value) == "string" or type(value) == "boolean" or type(value) == "number" then
		writeDirect(self, value)
		return
	end
	local actualType = getmetatable(value)
	if actualType == nil then
		writeDirect(self, value)
		return
	end
	if actualType == Seq then
		if knownType ~= nil and actualType ~= knownType then
			err("Serialization of an Array other than the known type is not supported.")
		end
		self:writeArrayStart()
		local array = value :: Seq.Seq
		for i = 1, array.size do
			self:writeValue(array.items[i], elementType, nil)
		end
		self:writeArrayEnd()
		return
	end
	local serializer = self.classToSerializer[actualType]
	if serializer ~= nil then
		serializer.write(self, value, knownType)
		return
	end
	if self:isJsonSerializable(value) then
		self:writeObjectStart(actualType, knownType)
		value:write(self)
		self:writeObjectEnd()
		return
	end
	self:writeObjectStart(actualType, knownType)
	self:writeFields(value)
	self:writeObjectEnd()
end

-- Whether the value handles its own reading and writing: its class says so, as Poolable does.
function Json.isJsonSerializable(_self: Json, value: any): boolean
	local class = getmetatable(value)
	return type(class) == "table" and (class :: any)[Json.JsonSerializable] == true
end

function Json.writeValueNamed(self: Json, name: string, value: any, knownType: any?, elementType: any?)
	self.writer:name(name)
	if value == nil then
		self:writeValue(value, nil, nil)
	elseif knownType ~= nil or elementType ~= nil then
		self:writeValue(value, knownType, elementType)
	else
		self:writeValue(value, if type(value) == "table" then getmetatable(value) else nil, nil)
	end
end

function Json.readField(
	_self: Json,
	_object: any,
	fieldName: string,
	_jsonName: any?,
	_elementType: any?,
	_jsonMap: any?
)
	err(`Not yet ported: readField {fieldName} (fields wait for the M4 design note)`)
end

function Json.readFields(_self: Json, _object: any, _jsonMap: JsonValue.JsonValue)
	err("Not yet ported: readFields (fields wait for the M4 design note)")
end

function Json.copyFields(_self: Json, _from: any, _to: any, _setFinals: boolean?)
	err("Not yet ported: copyFields (fields wait for the M4 design note)")
end

-- The class a name resolves to: a registered tag, a type name, or an error naming registration, as Java's
-- Class.forName failure does.
function Json.resolveClass(self: Json, className: string): any
	local type = self.tagToClass[className]
	if type ~= nil then
		return type
	end
	if PRIMITIVES[className] ~= nil then
		return className
	end
	return err(`Class must implement JsonSerializable or AllowSerialization: {className}`)
end

function Json.convertToString(self: Json, object: any): string
	if type(object) == "table" and object.name ~= nil then
		return if self.enumNames then object.name else tostring(object)
	end
	if type(object) == "table" and self.classToTag[object] ~= nil then
		return self.classToTag[object]
	end
	return tostring(object)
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
	if
		luaType(type) == "string"
		and PRIMITIVES[type] == nil
		and type ~= "collection"
		and type ~= "Seq"
		and type ~= "array"
	then
		type = self:resolveClass(type)
	end
	if jsonData:isObject() then
		local className: string? = if self.typeName == nil then nil else jsonData:getString(self.typeName, nil)
		if className ~= nil then
			type = self:resolveClass(className)
		end
		if type == nil then
			if self.defaultSerializer ~= nil then
				return self.defaultSerializer.read(self, jsonData, type)
			end
			return jsonData
		end
		if type == "collection" then
			local items = jsonData:get("items")
			if items == nil then
				error(SerializationException.new("Unable to convert object to struct: null"), 0)
			end
			jsonData = items
		else
			local serializer = self:getSerializer(type)
			if serializer ~= nil then
				return serializer.read(self, jsonData, type)
			end
			if type == "string" then
				return self:readValueKeyed(type, elementType, jsonData:get("value"), keyType)
			end
			if self:isEnumType(type) then
				return self:readValueKeyed(type, elementType, jsonData:get("value"), keyType)
			end
			local object = newInstance(type)
			if self:isJsonSerializable(object) then
				object:read(self, jsonData)
				return object
			end
			return self:readStruct(type, elementType, jsonData, keyType, object)
		end
	end
	if type ~= nil then
		local serializer = self:getSerializer(type)
		if serializer ~= nil then
			return serializer.read(self, jsonData, type)
		end
		if self:isJsonSerializableType(type) then
			local object = newInstance(type)
			object:read(self, jsonData)
			return object
		end
	end
	if jsonData:isArray() then
		return self:readArray(type, elementType, jsonData)
	end
	if jsonData:isNumber() then
		-- A conversion that fails falls through to the string, as Java's catch of NumberFormatException does.
		local ok, result = pcall(self.readNumber, self, type, jsonData)
		if ok then
			return result
		end
		jsonData = JsonValue.newString(jsonData:asString())
	end
	if jsonData:isBoolean() then
		if type == nil or type == "boolean" then
			return jsonData:asBoolean()
		end
		jsonData = JsonValue.newString(jsonData:asString())
	end
	if jsonData:isString() then
		return self:readString(type, jsonData:asString() :: string)
	end
	return nil
end

-- Whether the type is an enum module: its constants read by ordinal, as JavaEnum.values does.
function Json.isEnumType(_self: Json, type: any): boolean
	if type == nil or type == "string" or PRIMITIVES[type] ~= nil then
		return false
	end
	local ok = pcall(JavaEnum.values, type)
	return ok
end

function Json.isJsonSerializableType(_self: Json, type: any): boolean
	return type ~= nil and type ~= "string" and PRIMITIVES[type] == nil and type[Json.JsonSerializable] == true
end

-- The struct cases of readValue on an object: the port's structs by identity, then a map by its keys.
function Json.readStruct(
	self: Json,
	type: any,
	elementType: any?,
	jsonData: JsonValue.JsonValue,
	_keyType: any?,
	object: any
): any
	if Seq.instanceOf(object) then
		local result = object :: Seq.Seq
		local child = jsonData:child()
		while child ~= nil do
			result:add(self:readValueElement(elementType, nil, child))
			child = child:next()
		end
		return result
	end
	return err(`Not yet ported: readValue of {tostring(type)} (fields wait for the M4 design note)`)
end

-- The array cases of readValue: a Seq, or an error naming conversion.
function Json.readArray(self: Json, type: any, elementType: any?, jsonData: JsonValue.JsonValue): any
	if type == nil or type == "collection" or type == "array" or type == "Seq" then
		type = "Seq"
	end
	if type == "Seq" then
		local result = Seq.new()
		local child = jsonData:child()
		while child ~= nil do
			result:add(self:readValueElement(elementType, nil, child))
			child = child:next()
		end
		return result
	end
	return err(`Unable to convert value to required type: {jsonData:toString()}`)
end

-- A number as the type says: the matching conversion, or the string for an unknown type.
function Json.readNumber(_self: Json, type: any, jsonData: JsonValue.JsonValue): any
	if type == nil or type == "float" then
		return jsonData:asFloat()
	elseif type == "int" then
		return jsonData:asInt()
	elseif type == "long" then
		return jsonData:asLong()
	elseif type == "double" then
		return jsonData:asDouble()
	elseif type == "string" then
		return jsonData:asString()
	elseif type == "short" then
		return jsonData:asShort()
	elseif type == "byte" then
		return jsonData:asByte()
	end
	return jsonData:asString()
end

-- A string as the type says: parsed, matched to an enum constant, or an error naming conversion. A parse
-- that fails falls through, as Java's catch of NumberFormatException does.
function Json.readString(self: Json, type: any, text: string): any
	if type == nil or type == "string" then
		return text
	end
	local value: JsonValue.JsonValue = JsonValue.newString(text)
	if type == "int" then
		local ok, result = pcall(value.asInt, value)
		if ok then
			return result
		end
	elseif type == "float" then
		local ok, result = pcall(value.asFloat, value)
		if ok then
			return result
		end
	elseif type == "long" then
		local ok, result = pcall(value.asLong, value)
		if ok then
			return result
		end
	elseif type == "double" then
		local ok, result = pcall(value.asDouble, value)
		if ok then
			return result
		end
	elseif type == "short" then
		local ok, result = pcall(value.asShort, value)
		if ok then
			return result
		end
	elseif type == "byte" then
		local ok, result = pcall(value.asByte, value)
		if ok then
			return result
		end
	elseif type == "boolean" then
		return value:asBoolean()
	elseif type == "char" then
		return value:asChar()
	end
	if
		type ~= "int"
		and type ~= "float"
		and type ~= "long"
		and type ~= "double"
		and type ~= "short"
		and type ~= "byte"
		and self:isEnumType(type)
	then
		for _, constant in JavaEnum.values(type) do
			if text == self:convertToString(constant) then
				return constant
			end
		end
	end
	return err(`Unable to convert '{text}' to {tostring(type)}`)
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

-- Java's fromJson(Class, String) and fromJson(Class, Class, String).
function Json.fromJson(self: Json, type: any, elementTypeOrText: any, text: string?): any
	if text == nil then
		return self:readValueKeyed(type, nil, JsonReader.new():parse(elementTypeOrText), nil)
	end
	return self:readValueKeyed(type, elementTypeOrText, JsonReader.new():parse(text), nil)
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
