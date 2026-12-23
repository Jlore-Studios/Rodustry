--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/UBJsonWriter.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: overloads by type take the value's suffix; longs are hi and lo.
--
-- Builder style API for emitting UBJSON. It writes through a DataOutputStream (src/core/java/DataOutputStream.luau),
-- wrapping another output if one is given, as Java's constructor does. A Java byte[] is a buffer here, a char[] an
-- array of codes, and a char a code.
--
-- The translation:
-- - value overloads tell types apart where Luau can't: valueByte, valueShort, valueInt, valueLong(hi, lo),
--   valueFloat, valueDouble, valueChar(code) and valueJson write exactly one type each. value(v) writes nil as
--   null, a boolean, a string, or a number: an integral number in int range as an int, an integral number past it
--   as a long, anything else as a double (a 32-bit float writes as its exact double; pass it to valueFloat for
--   the 4-byte form). A table is not a value: Java throws "Unknown object type." for one.
-- - valueBytes takes a buffer, and valueInts, valueShorts, valueLongs (flat hi and lo pairs, as LongSeq's items
--   are), valueFloats, valueDoubles, valueBools, valueChars (codes) and valueStrings take arrays.
-- - set(name, value) writes a named value the same way value does; Java's set of one type is
--   name(name) and then that type's value.
-- - setOutputType and setQuoteLongValues do nothing, as Java's do (they are irrelevant to UBJSON).
local DataOutputStream = require("../../../java/DataOutputStream")
local JavaString = require("../../../java/JavaString")
local Long = require("../../../java/Long")
local Seq = require("../../struct/Seq")

local UBJsonWriter = {}
UBJsonWriter.__index = UBJsonWriter

export type UBJsonWriter = typeof(setmetatable(
	{} :: {
		out: DataOutputStream.DataOutputStream,
		stack: Seq.Seq,
		current: JsonObject?,
		named: boolean,
	},
	UBJsonWriter
))

type JsonObject = {
	array: boolean,
}

function UBJsonWriter.new(out: any): UBJsonWriter
	local stream = if DataOutputStream.instanceOf(out) then out else DataOutputStream.new(out)
	return setmetatable({
		out = stream,
		stack = Seq.new(),
		current = nil,
		named = false,
	}, UBJsonWriter)
end

function UBJsonWriter.reset(self: UBJsonWriter)
	self.stack:clear()
	self.current = nil
	self.named = false
end

local function checkName(self: UBJsonWriter)
	local current = self.current
	if current ~= nil and not current.array then
		if not self.named then
			error("IllegalStateException: Name must be set.", 0)
		end
		self.named = false
	end
end

function UBJsonWriter.object(self: UBJsonWriter, name: string?): UBJsonWriter
	if name ~= nil then
		self:name(name)
	end
	checkName(self)
	local opened: JsonObject = { array = false }
	self.out:writeByte(123) -- {
	self.stack:add(opened)
	self.current = opened
	return self
end

function UBJsonWriter.array(self: UBJsonWriter, name: string?): UBJsonWriter
	if name ~= nil then
		self:name(name)
	end
	checkName(self)
	local opened: JsonObject = { array = true }
	self.out:writeByte(91) -- [
	self.stack:add(opened)
	self.current = opened
	return self
end

function UBJsonWriter.name(self: UBJsonWriter, name: string): UBJsonWriter
	local current = self.current
	if current == nil or current.array then
		error("IllegalStateException: Current item must be an object.", 0)
	end
	local bytes = buffer.fromstring(JavaString.getBytes(name))
	local length = buffer.len(bytes)
	if length <= 127 then
		self.out:writeByte(105) -- i
		self.out:writeByte(length)
	elseif length <= 32767 then
		self.out:writeByte(73) -- I
		self.out:writeShort(length)
	else
		self.out:writeByte(108) -- l
		self.out:writeInt(length)
	end
	self.out:write(bytes)
	self.named = true
	return self
end

-- Java's value(byte).
function UBJsonWriter.valueByte(self: UBJsonWriter, value: number): UBJsonWriter
	checkName(self)
	self.out:writeByte(105) -- i
	self.out:writeByte(value)
	return self
end

-- Java's value(short).
function UBJsonWriter.valueShort(self: UBJsonWriter, value: number): UBJsonWriter
	checkName(self)
	self.out:writeByte(73) -- I
	self.out:writeShort(value)
	return self
end

-- Java's value(int).
function UBJsonWriter.valueInt(self: UBJsonWriter, value: number): UBJsonWriter
	checkName(self)
	self.out:writeByte(108) -- l
	self.out:writeInt(value)
	return self
end

-- Java's value(long): the long hi and lo make.
function UBJsonWriter.valueLong(self: UBJsonWriter, hi: number, lo: number): UBJsonWriter
	checkName(self)
	self.out:writeByte(76) -- L
	self.out:writeLong(hi, lo)
	return self
end

-- Java's value(float).
function UBJsonWriter.valueFloat(self: UBJsonWriter, value: number): UBJsonWriter
	checkName(self)
	self.out:writeByte(100) -- d
	self.out:writeFloat(value)
	return self
end

-- Java's value(double).
function UBJsonWriter.valueDouble(self: UBJsonWriter, value: number): UBJsonWriter
	checkName(self)
	self.out:writeByte(68) -- D
	self.out:writeDouble(value)
	return self
end

-- Java's value(boolean).
function UBJsonWriter.valueBool(self: UBJsonWriter, value: boolean): UBJsonWriter
	checkName(self)
	self.out:writeByte(if value then 84 else 70) -- T, F
	return self
end

-- Java's value(char): the character code writes as Java's char does.
function UBJsonWriter.valueChar(self: UBJsonWriter, code: number): UBJsonWriter
	checkName(self)
	self.out:writeByte(73) -- I
	self.out:writeChar(code)
	return self
end

-- Java's value(String).
function UBJsonWriter.valueString(self: UBJsonWriter, value: string): UBJsonWriter
	checkName(self)
	local bytes = buffer.fromstring(JavaString.getBytes(value))
	local length = buffer.len(bytes)
	self.out:writeByte(83) -- S
	if length <= 127 then
		self.out:writeByte(105) -- i
		self.out:writeByte(length)
	elseif length <= 32767 then
		self.out:writeByte(73) -- I
		self.out:writeShort(length)
	else
		self.out:writeByte(108) -- l
		self.out:writeInt(length)
	end
	self.out:write(bytes)
	return self
end

-- Java's value(Object): nil, a boolean, a string, or a number. Anything else errors, as Java's
-- "Unknown object type." does.
function UBJsonWriter.value(self: UBJsonWriter, value: any): UBJsonWriter
	if value == nil then
		return self:valueNull()
	elseif type(value) == "boolean" then
		return self:valueBool(value)
	elseif type(value) == "string" then
		return self:valueString(value)
	elseif type(value) == "number" then
		if value % 1 == 0 then
			if value >= -2147483648 and value <= 2147483647 then
				return self:valueInt(value)
			end
			if value >= -9223372036854775808 and value < 9223372036854775808 then
				local hi, lo = Long.fromNumber(value)
				return self:valueLong(hi, lo)
			end
		end
		return self:valueDouble(value)
	end
	error("IOException: Unknown object type.", 0)
end

-- Java's value(): null.
function UBJsonWriter.valueNull(self: UBJsonWriter): UBJsonWriter
	checkName(self)
	self.out:writeByte(90) -- Z
	return self
end

-- Java's value(JsonValue): the value and its fields, recursively.
function UBJsonWriter.valueJson(self: UBJsonWriter, value: any): UBJsonWriter
	if value:isObject() then
		if value:name() ~= nil then
			self:object(value:name())
		else
			self:object()
		end
		local child = value:child()
		while child ~= nil do
			self:valueJson(child)
			child = child:next()
		end
		self:pop()
	elseif value:isArray() then
		if value:name() ~= nil then
			self:array(value:name())
		else
			self:array()
		end
		local child = value:child()
		while child ~= nil do
			self:valueJson(child)
			child = child:next()
		end
		self:pop()
	elseif value:isBoolean() then
		if value:name() ~= nil then
			self:name(value:name() :: string)
		end
		self:valueBool(value:asBoolean())
	elseif value:isDouble() then
		if value:name() ~= nil then
			self:name(value:name() :: string)
		end
		self:valueDouble(value:asDouble())
	elseif value:isLong() then
		if value:name() ~= nil then
			self:name(value:name() :: string)
		end
		local hi, lo = value:longHalves()
		self:valueLong(hi, lo)
	elseif value:isString() then
		if value:name() ~= nil then
			self:name(value:name() :: string)
		end
		self:valueString(value:asString() :: string)
	elseif value:isNull() then
		if value:name() ~= nil then
			self:name(value:name() :: string)
		end
		self:valueNull()
	else
		error("IOException: Unhandled JsonValue type", 0)
	end
	return self
end

-- Java's value(byte[]): the bytes in one optimized array.
function UBJsonWriter.valueBytes(self: UBJsonWriter, values: buffer): UBJsonWriter
	self:array()
	self.out:writeByte(36) -- $
	self.out:writeByte(105) -- i
	self.out:writeByte(35) -- #
	self:value(buffer.len(values))
	for i = 0, buffer.len(values) - 1 do
		self.out:writeByte(buffer.readu8(values, i))
	end
	self:pop(true)
	return self
end

-- Java's value(short[]): the shorts in one optimized array.
function UBJsonWriter.valueShorts(self: UBJsonWriter, values: { number }): UBJsonWriter
	self:array()
	self.out:writeByte(36) -- $
	self.out:writeByte(73) -- I
	self.out:writeByte(35) -- #
	self:value(#values)
	for _, v in values do
		self.out:writeShort(v)
	end
	self:pop(true)
	return self
end

-- Java's value(int[]): the ints in one optimized array.
function UBJsonWriter.valueInts(self: UBJsonWriter, values: { number }): UBJsonWriter
	self:array()
	self.out:writeByte(36) -- $
	self.out:writeByte(108) -- l
	self.out:writeByte(35) -- #
	self:value(#values)
	for _, v in values do
		self.out:writeInt(v)
	end
	self:pop(true)
	return self
end

-- Java's value(long[]): the longs, flat hi and lo pairs, in one optimized array.
function UBJsonWriter.valueLongs(self: UBJsonWriter, values: { number }): UBJsonWriter
	self:array()
	self.out:writeByte(36) -- $
	self.out:writeByte(76) -- L
	self.out:writeByte(35) -- #
	self:value(#values // 2)
	for i = 1, #values, 2 do
		self.out:writeLong(values[i], values[i + 1])
	end
	self:pop(true)
	return self
end

-- Java's value(float[]): the floats in one optimized array.
function UBJsonWriter.valueFloats(self: UBJsonWriter, values: { number }): UBJsonWriter
	self:array()
	self.out:writeByte(36) -- $
	self.out:writeByte(100) -- d
	self.out:writeByte(35) -- #
	self:value(#values)
	for _, v in values do
		self.out:writeFloat(v)
	end
	self:pop(true)
	return self
end

-- Java's value(double[]): the doubles in one optimized array.
function UBJsonWriter.valueDoubles(self: UBJsonWriter, values: { number }): UBJsonWriter
	self:array()
	self.out:writeByte(36) -- $
	self.out:writeByte(68) -- D
	self.out:writeByte(35) -- #
	self:value(#values)
	for _, v in values do
		self.out:writeDouble(v)
	end
	self:pop(true)
	return self
end

-- Java's value(boolean[]): the booleans, one marker each.
function UBJsonWriter.valueBools(self: UBJsonWriter, values: { boolean }): UBJsonWriter
	self:array()
	for _, v in values do
		self.out:writeByte(if v then 84 else 70) -- T, F
	end
	self:pop()
	return self
end

-- Java's value(char[]): the codes in one optimized array.
function UBJsonWriter.valueChars(self: UBJsonWriter, values: { number }): UBJsonWriter
	self:array()
	self.out:writeByte(36) -- $
	self.out:writeByte(67) -- C
	self.out:writeByte(35) -- #
	self:value(#values)
	for _, v in values do
		self.out:writeChar(v)
	end
	self:pop(true)
	return self
end

-- Java's value(String[]): the strings in one optimized array.
function UBJsonWriter.valueStrings(self: UBJsonWriter, values: { string }): UBJsonWriter
	self:array()
	self.out:writeByte(36) -- $
	self.out:writeByte(83) -- S
	self.out:writeByte(35) -- #
	self:value(#values)
	for _, v in values do
		local bytes = buffer.fromstring(JavaString.getBytes(v))
		local length = buffer.len(bytes)
		if length <= 127 then
			self.out:writeByte(105) -- i
			self.out:writeByte(length)
		elseif length <= 32767 then
			self.out:writeByte(73) -- I
			self.out:writeShort(length)
		else
			self.out:writeByte(108) -- l
			self.out:writeInt(length)
		end
		self.out:write(bytes)
	end
	self:pop(true)
	return self
end

function UBJsonWriter.set(self: UBJsonWriter, name: string, value: any): UBJsonWriter
	self:name(name)
	return self:value(value)
end

function UBJsonWriter.pop(self: UBJsonWriter, silent: boolean?): UBJsonWriter
	if self.named then
		error("IllegalStateException: Expected an object, array, or value since a name was set.", 0)
	end
	if silent then
		self.stack:pop()
	else
		local current = self.stack:pop() :: JsonObject
		self.out:writeByte(if current.array then 93 else 125) -- ], }
	end
	self.current = if self.stack.size == 0 then nil else self.stack:peek()
	return self
end

function UBJsonWriter.flush(self: UBJsonWriter)
	self.out:flush()
end

function UBJsonWriter.close(self: UBJsonWriter)
	while self.stack.size > 0 do
		self:pop()
	end
	self.out:close()
end

function UBJsonWriter.setOutputType(_self: UBJsonWriter, _outputType: any)
	-- Irrelevant to UBJSON, as Java's is.
end

function UBJsonWriter.setQuoteLongValues(_self: UBJsonWriter, _quoteLongValues: boolean)
	-- Irrelevant to UBJSON, as Java's is.
end

return table.freeze(UBJsonWriter)
