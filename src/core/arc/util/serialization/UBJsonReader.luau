--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/UBJsonReader.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: a byte[] is a buffer; overloads get names.
--
-- Lightweight UBJSON parser. The default behavior parses the stream into JsonValues; a subclass overrides the
-- parse methods for event-driven parsing, as Java's does. A Java byte[] is a buffer here.
--
-- The translation:
-- - parse(din) closes the stream, as Java's does; parseWihoutClosing (Java's typo kept) does not. Both take a
--   DataInputStream (src/core/java/DataInputStream.luau), which is what saves read through, and parse any other
--   InputStream or a Fi too, told apart as it runs.
-- - A string decodes as Java's UTF-8 decoder does, with U+FFFD for what is malformed (JavaString.fromBytes).
local DataInputStream = require("../../../java/DataInputStream")
local Fi = require("../../files/Fi")
local InputStream = require("../../../java/InputStream")
local JavaString = require("../../../java/JavaString")
local Long = require("../../../java/Long")
local Num = require("../../../java/Num")
local SerializationException = require("./SerializationException")
local Streams = require("../io/Streams")
local JsonValue = require("./JsonValue")
local Throwable = require("../../../java/Throwable")

local ValueType = JsonValue.ValueType

local UBJsonReader = {}
UBJsonReader.__index = UBJsonReader

export type UBJsonReader = typeof(setmetatable({} :: {}, UBJsonReader))

function UBJsonReader.new(): UBJsonReader
	return setmetatable({}, UBJsonReader)
end

-- Java's parse(DataInputStream), parse(InputStream) and parse(Fi), which close the stream.
function UBJsonReader.parse(self: UBJsonReader, input: any): JsonValue.JsonValue?
	if Fi.instanceOf(input) then
		local ok, result = pcall(function()
			return self:parse(input:read(8192))
		end)
		if not ok then
			error(SerializationException.new(`Error parsing file: {input:toString()}`, Throwable.of(result)), 0)
		end
		return result
	elseif InputStream.instanceOf(input) and not InputStream.instanceOf(input, DataInputStream) then
		local ok, result = pcall(self.parse, self, DataInputStream.new(input))
		if not ok then
			error(
				if Throwable.isIOException(result) then SerializationException.new(Throwable.of(result)) else result,
				0
			)
		end
		return result
	end
	local din = input
	local ok, result = pcall(function()
		return self:parseTyped(din, din:readByte())
	end)
	Streams.close(din)
	if not ok then
		error(result, 0)
	end
	return result
end

-- Java's parseWihoutClosing, typo kept: the value at the stream, without closing it. Event-driven
-- subclasses return nil instead, as Java's parse methods do.
function UBJsonReader.parseWihoutClosing(self: UBJsonReader, din: DataInputStream.DataInputStream): JsonValue.JsonValue?
	return self:parseTyped(din, din:readByte())
end

function UBJsonReader.parseTyped(
	self: UBJsonReader,
	din: DataInputStream.DataInputStream,
	marker: number
): JsonValue.JsonValue
	if marker == 91 then -- [
		return self:parseArray(din)
	elseif marker == 123 then -- {
		return self:parseObject(din)
	elseif marker == 90 then -- Z
		return JsonValue.new(ValueType.nullValue)
	elseif marker == 84 then -- T
		return JsonValue.newBool(true)
	elseif marker == 70 then -- F
		return JsonValue.newBool(false)
	elseif marker == 66 or marker == 85 then -- B, U
		return JsonValue.newLong(0, self:readUChar(din))
	else
		return self:parseNumbered(din, marker)
	end
end

-- The numbered markers, split out so Luau's type checker sees each branch return.
function UBJsonReader.parseNumbered(
	self: UBJsonReader,
	din: DataInputStream.DataInputStream,
	marker: number
): JsonValue.JsonValue
	if marker == 105 then -- i
		return JsonValue.newLong(Long.fromNumber(din:readByte()))
	elseif marker == 73 then -- I
		return JsonValue.newLong(Long.fromNumber(din:readShort()))
	elseif marker == 108 then -- l
		return JsonValue.newLong(Long.fromNumber(din:readInt()))
	elseif marker == 76 then -- L
		local hi, lo = din:readLong()
		return JsonValue.newLong(hi, lo)
	elseif marker == 100 then -- d
		return JsonValue.newDouble(din:readFloat(), nil)
	elseif marker == 68 then -- D
		return JsonValue.newDouble(din:readDouble(), nil)
	elseif marker == 115 or marker == 83 then -- s, S
		return JsonValue.newString(self:parseString(din, marker))
	elseif marker == 97 or marker == 65 then -- a, A
		return self:parseData(din, marker)
	elseif marker == 67 then -- C
		return JsonValue.newLong(0, din:readChar())
	else
		error("ArcRuntimeException: Unrecognized data type", 0)
	end
end

function UBJsonReader.parseArray(self: UBJsonReader, din: DataInputStream.DataInputStream): JsonValue.JsonValue
	local result = JsonValue.new(ValueType.array)
	local marker = din:readByte()
	local valueType = 0
	if marker == 36 then -- $
		valueType = din:readByte()
		marker = din:readByte()
	end
	local size: number? = nil
	if marker == 35 then -- #
		size = self:parseSize(din, false, -1)
		if size ~= nil and size < 0 then
			error("ArcRuntimeException: Unrecognized data type", 0)
		end
		if size == 0 then
			return result
		end
		marker = if valueType == 0 then din:readByte() else valueType
	end
	local prev: JsonValue.JsonValue? = nil
	local count = 0
	while din:available() > 0 and marker ~= 93 do -- ]
		local value = self:parseTyped(din, marker) :: JsonValue.JsonValue
		value.parentField = result
		if prev ~= nil then
			value.prevField = prev
			prev.nextField = value
			result.size += 1
		else
			result.childField = value
			result.size = 1
		end
		prev = value
		if size ~= nil then
			count += 1
			if count >= size then
				break
			end
		end
		marker = if valueType == 0 then din:readByte() else valueType
	end
	return result
end

function UBJsonReader.parseObject(self: UBJsonReader, din: DataInputStream.DataInputStream): JsonValue.JsonValue
	local result = JsonValue.new(ValueType.object)
	local marker = din:readByte()
	local valueType = 0
	if marker == 36 then -- $
		valueType = din:readByte()
		marker = din:readByte()
	end
	local size: number? = nil
	if marker == 35 then -- #
		size = self:parseSize(din, false, -1)
		if size ~= nil and size < 0 then
			error("ArcRuntimeException: Unrecognized data type", 0)
		end
		if size == 0 then
			return result
		end
		marker = din:readByte()
	end
	local prev: JsonValue.JsonValue? = nil
	local count = 0
	while din:available() > 0 and marker ~= 125 do -- }
		local key = self:parseString(din, true, marker)
		local child = self:parseTyped(din, if valueType == 0 then din:readByte() else valueType) :: JsonValue.JsonValue
		child:setName(key)
		child.parentField = result
		if prev ~= nil then
			child.prevField = prev
			prev.nextField = child
			result.size += 1
		else
			result.childField = child
			result.size = 1
		end
		prev = child
		if size ~= nil then
			count += 1
			if count >= size then
				break
			end
		end
		marker = din:readByte()
	end
	return result
end

function UBJsonReader.parseData(
	self: UBJsonReader,
	din: DataInputStream.DataInputStream,
	blockType: number
): JsonValue.JsonValue
	local dataType = din:readByte()
	local size: number
	if blockType == 65 then -- A
		size = self:readUInt(din)
	else
		size = self:readUChar(din)
	end
	local result = JsonValue.new(ValueType.array)
	local prev: JsonValue.JsonValue? = nil
	for _ = 1, size do
		local value = self:parseTyped(din, dataType) :: JsonValue.JsonValue
		value.parentField = result
		if prev ~= nil then
			prev.nextField = value
			result.size += 1
		else
			result.childField = value
			result.size = 1
		end
		prev = value
	end
	return result
end

-- Java's parseString overloads: parseString(din, type) and parseString(din, sOptional, type).
function UBJsonReader.parseString(
	self: UBJsonReader,
	din: DataInputStream.DataInputStream,
	a: number | boolean,
	b: number?
): string
	if b == nil then
		return self:parseStringSized(din, false, a :: number)
	end
	return self:parseStringSized(din, a :: boolean, b)
end

function UBJsonReader.parseStringSized(
	self: UBJsonReader,
	din: DataInputStream.DataInputStream,
	sOptional: boolean,
	marker: number
): string
	local size: number = -1
	if marker == 83 then -- S
		size = self:parseSize(din, true, -1)
	elseif marker == 115 then -- s
		size = self:readUChar(din)
	elseif sOptional then
		size = self:parseSize(din, marker, false, -1)
	end
	if size < 0 then
		error("ArcRuntimeException: Unrecognized data type, string expected", 0)
	end
	if size == 0 then
		return ""
	end
	return self:readString(din, size)
end

-- Java's parseSize overloads: parseSize(din, useIntOnError, default) reads the marker itself, and
-- parseSize(din, type, useIntOnError, default) takes it.
function UBJsonReader.parseSize(
	self: UBJsonReader,
	din: DataInputStream.DataInputStream,
	a: number | boolean,
	b: number | boolean,
	c: number?
): number
	if c == nil then
		return self:parseSizeSized(din, din:readByte(), a :: boolean, b :: number)
	end
	return self:parseSizeSized(din, a :: number, b :: boolean, c)
end

function UBJsonReader.parseSizeSized(
	_self: UBJsonReader,
	din: DataInputStream.DataInputStream,
	marker: number,
	useIntOnError: boolean,
	defaultValue: number
): number
	if marker == 105 then -- i
		return _self:readUChar(din)
	elseif marker == 73 then -- I
		return _self:readUShort(din)
	elseif marker == 108 then -- l
		return _self:readUInt(din)
	elseif marker == 76 then -- L
		return Long.toNumber(din:readLong())
	end
	if useIntOnError then
		-- An int without a marker: the byte read for one is its first.
		local b1 = din:readByte()
		local b2 = din:readByte()
		local b3 = din:readByte()
		return ((marker % 256) * 0x1000000) + ((b1 % 256) * 0x10000) + ((b2 % 256) * 0x100) + (b3 % 256)
	end
	return defaultValue
end

function UBJsonReader.readUChar(_self: UBJsonReader, din: DataInputStream.DataInputStream): number
	local b = din:readByte()
	return b % 256
end

function UBJsonReader.readUShort(_self: UBJsonReader, din: DataInputStream.DataInputStream): number
	return din:readShort() % 65536
end

-- Signed, whatever its name says: Java casts the int to a long as it is.
function UBJsonReader.readUInt(_self: UBJsonReader, din: DataInputStream.DataInputStream): number
	return din:readInt()
end

function UBJsonReader.readString(_self: UBJsonReader, din: DataInputStream.DataInputStream, size: number): string
	-- (int)size
	size = Num.int32(size)
	if size < 0 then
		error(`NegativeArraySizeException: {size}`, 0)
	end
	local data = buffer.create(size)
	din:readFully(data, 0, size)
	return JavaString.fromBytes(buffer.tostring(data))
end

return table.freeze(UBJsonReader)
