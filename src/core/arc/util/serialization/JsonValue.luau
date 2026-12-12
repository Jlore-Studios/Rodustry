--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/JsonValue.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-12. Changes: partial (single numbers stand in for Java's ints, floats, doubles and bytes; see below).
--
-- A container for a JSON object, array, string, double, long, boolean or null. Children are a linked list, as in
-- Java: get walks it, and iteration goes child by child.
--
-- The translation:
-- - Constructors: new(type) makes an object, array or null; newString(value?), newDouble(value, stringValue?),
--   newLong(hi, lo, stringValue?) and newBool(value) make the rest. A Java long is two halves, hi and lo
--   (src/core/java/Long.luau); a double or a boolean is one number. The setters are setString, setDouble, setLong
--   and setBool the same way.
-- - get, remove, require and every get and getChild form take an index (a number) or a name (a string) and tell them
--   apart as they run, since a call site reads the same either way. The forms with a default take it as an optional
--   last argument.
-- - A long reads as one number (Long.toNumber): exact within 2^53, the nearest double past it. longHalves gives its
--   exact hi and lo, and asLongArray a flat array of hi and lo pairs, as LongSeq's items are.
-- - String conversions parse as Java's do, with Java's messages. A double parses as Strings.parseDouble does;
--   hexadecimal floats error (Num.parseFloat, which it uses, doesn't read those yet).
-- - toJson writes a value as its string; prettyPrint takes an OutputType and a column count, a PrettyPrintSettings,
--   or a sink function, told apart as they run. A sink takes each piece of text, as JsonWriter's does.
-- - Errors are strings with Java's class and message ("IllegalStateException: ...").
local Character = require("../../../java/Character")
local Integer = require("../../../java/Integer")
local JavaEnum = require("../../../java/JavaEnum")
local Long = require("../../../java/Long")
local Num = require("../../../java/Num")
local SerializationException = require("./SerializationException")
local Strings = require("../../util/Strings")
local JsonWriter = require("./JsonWriter")

local JsonValue = {}
JsonValue.__index = JsonValue

export type ValueType = JavaEnum.Value

local JsonIterator = {}
JsonIterator.__index = JsonIterator

local ValueType = {
	object = JavaEnum.value("object", 0),
	array = JavaEnum.value("array", 1),
	stringValue = JavaEnum.value("stringValue", 2),
	doubleValue = JavaEnum.value("doubleValue", 3),
	longValue = JavaEnum.value("longValue", 4),
	booleanValue = JavaEnum.value("booleanValue", 5),
	nullValue = JavaEnum.value("nullValue", 6),
}
JsonValue.ValueType = ValueType

type Fields = {
	nameField: string?,
	childField: JsonValue?,
	nextField: JsonValue?,
	prevField: JsonValue?,
	parentField: JsonValue?,
	size: number,
	valueType: ValueType,
	stringValue: string?,
	doubleValue: number?,
	hi: number?,
	lo: number?,
	boolValue: boolean?,
}

export type JsonValue = typeof(setmetatable({} :: Fields, JsonValue))

export type PrettyPrintSettings = {
	outputType: ValueType,
	singleLineColumns: number,
	wrapNumericArrays: boolean,
}

-- The string's UTF-16 units, as Jval reads them: valid UTF-8 decodes, and text that isn't UTF-8 is a unit per byte.
local function toUnits(s: string): { number }
	local n = #s
	local units = table.create(n)
	local function isContinuation(b: number?): boolean
		return b ~= nil and b >= 0x80 and b < 0xc0
	end
	local function ascii(): { number }?
		for i = 1, n do
			local b = string.byte(s, i)
			if b >= 128 then
				return nil
			end
			units[i] = b
		end
		return units
	end
	if ascii() then
		return units
	end
	local i, count = 1, 0
	while i <= n do
		local b = string.byte(s, i)
		local cp = -1
		local width = 1
		if b < 0x80 then
			cp = b
		elseif b >= 0xc2 and b < 0xe0 then
			local b2 = string.byte(s, i + 1)
			if isContinuation(b2) then
				cp, width = (b - 0xc0) * 64 + (b2 :: number - 0x80), 2
			end
		elseif b >= 0xe0 and b < 0xf0 then
			local b2, b3 = string.byte(s, i + 1, i + 2)
			if isContinuation(b2) and isContinuation(b3) then
				cp, width = (b - 0xe0) * 4096 + (b2 :: number - 0x80) * 64 + (b3 :: number - 0x80), 3
				if cp < 0x800 then
					cp = -1
				end
			end
		elseif b >= 0xf0 and b < 0xf5 then
			local b2, b3, b4 = string.byte(s, i + 1, i + 3)
			if isContinuation(b2) and isContinuation(b3) and isContinuation(b4) then
				cp = (b - 0xf0) * 262144
					+ (b2 :: number - 0x80) * 4096
					+ (b3 :: number - 0x80) * 64
					+ (b4 :: number - 0x80)
				width = 4
				if cp < 0x10000 or cp > 0x10ffff then
					cp = -1
				end
			end
		end
		if cp < 0 then
			table.clear(units)
			for j = 1, n do
				units[j] = string.byte(s, j)
			end
			return units
		end
		if cp >= 0x10000 then
			cp -= 0x10000
			units[count + 1] = 0xd800 + cp // 0x400
			units[count + 2] = 0xdc00 + cp % 0x400
			count += 2
		else
			units[count + 1] = cp
			count += 1
		end
		i += width
	end
	return units
end

-- Java's String.equalsIgnoreCase: the same units, or units whose uppercases or lowercases match.
local function equalsIgnoreCase(a: string, b: string): boolean
	local ua, ub = toUnits(a), toUnits(b)
	if #ua ~= #ub then
		return false
	end
	for i = 1, #ua do
		local c1, c2 = ua[i], ub[i]
		if c1 ~= c2 then
			local u1, u2 = Character.toUpperCase(c1), Character.toUpperCase(c2)
			if u1 ~= u2 and Character.toLowerCase(u1) ~= Character.toLowerCase(u2) then
				return false
			end
		end
	end
	return true
end

function JsonValue.new(valueType: ValueType): JsonValue
	return setmetatable({
		nameField = nil,
		childField = nil,
		nextField = nil,
		prevField = nil,
		parentField = nil,
		size = 0,
		valueType = valueType,
		stringValue = nil,
		doubleValue = nil,
		hi = nil,
		lo = nil,
		boolValue = nil,
	}, JsonValue)
end

function JsonValue.newString(value: string?): JsonValue
	local self = JsonValue.new(if value == nil then ValueType.nullValue else ValueType.stringValue)
	self.stringValue = value
	return self
end

function JsonValue.newDouble(value: number, stringValue: string?): JsonValue
	local self = JsonValue.new(ValueType.doubleValue)
	self.doubleValue = value
	self.hi, self.lo = Long.fromDouble(value)
	self.stringValue = stringValue
	return self
end

function JsonValue.newLong(hi: number, lo: number, stringValue: string?): JsonValue
	local self = JsonValue.new(ValueType.longValue)
	self.hi, self.lo = hi, lo
	self.doubleValue = Long.toNumber(hi, lo)
	self.stringValue = stringValue
	return self
end

function JsonValue.newBool(value: boolean): JsonValue
	local self = JsonValue.new(ValueType.booleanValue)
	self.boolValue = value
	return self
end

-- Java's set(String): null makes a null.
function JsonValue.setString(self: JsonValue, value: string?)
	self.stringValue = value
	self.doubleValue, self.hi, self.lo, self.boolValue = nil, nil, nil, nil
	self.valueType = if value == nil then ValueType.nullValue else ValueType.stringValue
end

function JsonValue.setDouble(self: JsonValue, value: number, stringValue: string?)
	self.doubleValue = value
	self.hi, self.lo = Long.fromDouble(value)
	self.stringValue = stringValue
	self.boolValue = nil
	self.valueType = ValueType.doubleValue
end

function JsonValue.setLong(self: JsonValue, hi: number, lo: number, stringValue: string?)
	self.hi, self.lo = hi, lo
	self.doubleValue = Long.toNumber(hi, lo)
	self.stringValue = stringValue
	self.boolValue = nil
	self.valueType = ValueType.longValue
end

function JsonValue.setBool(self: JsonValue, value: boolean)
	self.boolValue = value
	self.doubleValue, self.hi, self.lo, self.stringValue = nil, nil, nil, nil
	self.valueType = ValueType.booleanValue
end

local function typeMismatch(self: JsonValue, want: string): never
	error(
		`IllegalStateException: "{if self.nameField == nil then "value" else self.nameField}" should be a {want}, but it is a {self.valueType.name}.`,
		0
	)
end

-- Java's Long.parseLong(s), with its message: the long s writes, hi and lo. It accumulates negative, as Java
-- does, so the minimum fits, and checks each multiply and subtract against the limit first.
local function parseLongThrow(s: string): (number, number)
	local units = toUnits(s)
	local len = #units
	if len == 0 then
		error(`For input string: "{s}"`, 0)
	end
	local negative = false
	local i = 1
	local first = units[1]
	if first == 45 then
		negative, i = true, 2
	elseif first == 43 then
		i = 2
	end
	if i > len then
		error(`For input string: "{s}"`, 0)
	end
	-- The limit and the limit over the radix, as Long.MIN_VALUE and -Long.MAX_VALUE are.
	local limitHi = 0x80000000
	local limitLo = if negative then 0 else 1
	local multHi, multLo = Long.div(limitHi, limitLo, 0, 10)
	local hi, lo = 0, 0
	while i <= len do
		local digit = Character.digit(units[i], 10)
		i += 1
		if digit < 0 or Long.compare(hi, lo, multHi, multLo) < 0 then
			error(`For input string: "{s}"`, 0)
		end
		hi, lo = Long.mul(hi, lo, 0, 10)
		local boundHi, boundLo = Long.add(limitHi, limitLo, 0, digit)
		if Long.compare(hi, lo, boundHi, boundLo) < 0 then
			error(`For input string: "{s}"`, 0)
		end
		hi, lo = Long.sub(hi, lo, 0, digit)
	end
	if not negative then
		hi, lo = Long.neg(hi, lo)
	end
	return hi, lo
end

-- Java's Double.parseDouble(s), with its message, through Strings.parseDouble (Num.parseFloat's exactness, without
-- hexadecimal floats yet). Anything Strings won't take errors first.
local function parseDoubleThrow(s: string): number
	if #s == 0 then
		error(`For input string: "{s}"`, 0)
	end
	local sign = 1
	local rest = s
	local first = string.sub(s, 1, 1)
	if first == "+" or first == "-" then
		sign = if first == "-" then -1 else 1
		rest = string.sub(s, 2)
	end
	if rest == "NaN" then
		return 0 / 0
	end
	if rest == "Infinity" then
		return sign * math.huge
	end
	local stripped = rest
	local last = string.sub(stripped, -1)
	if last == "f" or last == "F" or last == "d" or last == "D" then
		stripped = string.sub(stripped, 1, -2)
	end
	-- What Strings.parseDouble takes: digits with one dot and one exponent, or nothing but a dot and digits.
	if not string.find(stripped, "^%.?%d", 1) and not string.find(stripped, "^%d", 1) then
		error(`For input string: "{s}"`, 0)
	end
	local seenDot, seenExp, seenDigit = false, false, false
	local i = 1
	while i <= #stripped do
		local c = string.sub(stripped, i, i)
		if c >= "0" and c <= "9" then
			seenDigit = true
		elseif c == "." and not seenDot and not seenExp then
			seenDot = true
		elseif (c == "e" or c == "E") and not seenExp and seenDigit then
			seenExp, seenDigit = true, false
			local n = string.sub(stripped, i + 1, i + 1)
			if n == "+" or n == "-" then
				i += 1
			end
		else
			error(`For input string: "{s}"`, 0)
		end
		i += 1
	end
	if not seenDigit then
		error(`For input string: "{s}"`, 0)
	end
	-- The sign rides along: parseDouble reads it as Java does.
	local unsigned = (if sign < 0 then "-" else "") .. stripped
	return Strings.parseDouble(unsigned, 0)
end

-- Java's Byte.parseByte and Short.parseShort, with their messages: an int in range, or an error.
local function parseByteThrow(s: string): number
	local v = Integer.parseInt(s)
	if v < -128 or v > 127 then
		error(`Value out of range. Value:"{s}" Radix:10`, 0)
	end
	return v
end

local function parseShortThrow(s: string): number
	local v = Integer.parseInt(s)
	if v < -32768 or v > 32767 then
		error(`Value out of range. Value:"{s}" Radix:10`, 0)
	end
	return v
end

-- Java's (float), (int), (byte), (short) and (char) of a double or a long: what the value narrows to.
local function doubleToInt(d: number): number
	return Num.toInt(d)
end

local function halvesToInt(hi: number, lo: number): number
	return Long.toInt(hi, lo)
end

-- The child at the index (from 0), or nil.
local function childAt(self: JsonValue, index: number): JsonValue?
	local current: JsonValue? = self.childField
	while current ~= nil and index > 0 do
		index -= 1
		current = current.nextField
	end
	return current
end

-- The child with the name, or nil.
local function childNamed(self: JsonValue, name: string): JsonValue?
	local current: JsonValue? = self.childField
	while current ~= nil and (current.nameField == nil or not equalsIgnoreCase(current.nameField, name)) do
		current = current.nextField
	end
	return current
end

-- The child at the index (a number, from 0) or with the name (a string), or nil.
function JsonValue.get(self: JsonValue, indexOrName: number | string): JsonValue?
	if type(indexOrName) == "number" then
		return childAt(self, indexOrName)
	end
	return childNamed(self, indexOrName)
end

function JsonValue.has(self: JsonValue, name: string): boolean
	return self:get(name) ~= nil
end

function JsonValue.require(self: JsonValue, indexOrName: number | string): JsonValue
	local child = self:get(indexOrName)
	if child == nil then
		if type(indexOrName) == "number" then
			error(`IllegalArgumentException: Child not found with index: {indexOrName}`, 0)
		else
			error(`IllegalArgumentException: Child not found with name: {indexOrName}`, 0)
		end
	end
	return child
end

-- The child with the name removed, or nil. An index removes the child there.
function JsonValue.remove(self: JsonValue, indexOrName: number | string): JsonValue?
	local child = self:get(indexOrName)
	if child == nil then
		return nil
	end
	if child.prevField == nil then
		self.childField = child.nextField
		if self.childField ~= nil then
			self.childField.prevField = nil
		end
	else
		child.prevField.nextField = child.nextField
		if child.nextField ~= nil then
			child.nextField.prevField = child.prevField
		end
	end
	self.size -= 1
	return child
end

-- This value as a string, or nil for a null.
function JsonValue.asString(self: JsonValue): string?
	local t = self.valueType
	if t == ValueType.stringValue then
		return self.stringValue
	elseif t == ValueType.doubleValue then
		return if self.stringValue ~= nil then self.stringValue else Num.doubleToString(self.doubleValue :: number)
	elseif t == ValueType.longValue then
		return if self.stringValue ~= nil
			then self.stringValue
			else Long.toDecimal(self.hi :: number, self.lo :: number)
	elseif t == ValueType.booleanValue then
		return if self.boolValue then "true" else "false"
	elseif t == ValueType.nullValue then
		return nil
	end
	return typeMismatch(self, "string")
end

function JsonValue.asFloat(self: JsonValue): number
	local t = self.valueType
	if t == ValueType.stringValue then
		return Num.f32(parseDoubleThrow(self.stringValue :: string))
	elseif t == ValueType.doubleValue then
		return Num.f32(self.doubleValue :: number)
	elseif t == ValueType.longValue then
		return Num.f32(Long.toNumber(self.hi :: number, self.lo :: number))
	elseif t == ValueType.booleanValue then
		return if self.boolValue then 1 else 0
	end
	return typeMismatch(self, "float")
end

function JsonValue.asDouble(self: JsonValue): number
	local t = self.valueType
	if t == ValueType.stringValue then
		return parseDoubleThrow(self.stringValue :: string)
	elseif t == ValueType.doubleValue then
		return self.doubleValue :: number
	elseif t == ValueType.longValue then
		return Long.toNumber(self.hi :: number, self.lo :: number)
	elseif t == ValueType.booleanValue then
		return if self.boolValue then 1 else 0
	end
	return typeMismatch(self, "double")
end

-- A long reads as one number: exact within 2^53, the nearest double past it. longHalves is exact.
function JsonValue.asLong(self: JsonValue): number
	local t = self.valueType
	if t == ValueType.stringValue then
		local hi, lo = parseLongThrow(self.stringValue :: string)
		return Long.toNumber(hi, lo)
	elseif t == ValueType.doubleValue then
		return Long.toNumber(Long.fromDouble(self.doubleValue :: number))
	elseif t == ValueType.longValue then
		return Long.toNumber(self.hi :: number, self.lo :: number)
	elseif t == ValueType.booleanValue then
		return if self.boolValue then 1 else 0
	end
	return typeMismatch(self, "long")
end

-- This long's exact hi and lo.
function JsonValue.longHalves(self: JsonValue): (number, number)
	local t = self.valueType
	if t == ValueType.stringValue then
		return parseLongThrow(self.stringValue :: string)
	elseif t == ValueType.doubleValue then
		return Long.fromDouble(self.doubleValue :: number)
	elseif t == ValueType.longValue then
		return self.hi :: number, self.lo :: number
	elseif t == ValueType.booleanValue then
		return 0, if self.boolValue then 1 else 0
	end
	return typeMismatch(self, "long")
end

function JsonValue.asInt(self: JsonValue): number
	local t = self.valueType
	if t == ValueType.stringValue then
		return Integer.parseInt(self.stringValue :: string)
	elseif t == ValueType.doubleValue then
		return doubleToInt(self.doubleValue :: number)
	elseif t == ValueType.longValue then
		return halvesToInt(self.hi :: number, self.lo :: number)
	elseif t == ValueType.booleanValue then
		return if self.boolValue then 1 else 0
	end
	return typeMismatch(self, "int")
end

function JsonValue.asBoolean(self: JsonValue): boolean
	local t = self.valueType
	if t == ValueType.stringValue then
		return equalsIgnoreCase(self.stringValue :: string, "true")
	elseif t == ValueType.doubleValue then
		return self.doubleValue ~= 0
	elseif t == ValueType.longValue then
		return self.hi ~= 0 or self.lo ~= 0
	elseif t == ValueType.booleanValue then
		return self.boolValue :: boolean
	end
	return typeMismatch(self, "boolean")
end

function JsonValue.asByte(self: JsonValue): number
	local t = self.valueType
	if t == ValueType.stringValue then
		return parseByteThrow(self.stringValue :: string)
	elseif t == ValueType.doubleValue then
		return Num.int8(doubleToInt(self.doubleValue :: number))
	elseif t == ValueType.longValue then
		return Num.int8(halvesToInt(self.hi :: number, self.lo :: number))
	elseif t == ValueType.booleanValue then
		return if self.boolValue then 1 else 0
	end
	return typeMismatch(self, "byte")
end

function JsonValue.asShort(self: JsonValue): number
	local t = self.valueType
	if t == ValueType.stringValue then
		return parseShortThrow(self.stringValue :: string)
	elseif t == ValueType.doubleValue then
		return Num.int16(doubleToInt(self.doubleValue :: number))
	elseif t == ValueType.longValue then
		return Num.int16(halvesToInt(self.hi :: number, self.lo :: number))
	elseif t == ValueType.booleanValue then
		return if self.boolValue then 1 else 0
	end
	return typeMismatch(self, "short")
end

-- The first UTF-16 unit of the string, or 0 for an empty one, as Java's charAt(0) gives.
local function firstUnit(s: string): number
	if #s == 0 then
		return 0
	end
	local b = string.byte(s, 1)
	if b < 0x80 then
		return b
	end
	return toUnits(s)[1]
end

function JsonValue.asChar(self: JsonValue): number
	local t = self.valueType
	if t == ValueType.stringValue then
		return firstUnit(self.stringValue :: string)
	elseif t == ValueType.doubleValue then
		return doubleToInt(self.doubleValue :: number) % 0x10000
	elseif t == ValueType.longValue then
		return halvesToInt(self.hi :: number, self.lo :: number) % 0x10000
	elseif t == ValueType.booleanValue then
		return if self.boolValue then 1 else 0
	end
	return typeMismatch(self, "char")
end

-- Each child's conversion, in order. A null child is nil in a string array.
function JsonValue.asStringArray(self: JsonValue): { string? }
	if self.valueType ~= ValueType.array then
		error(`IllegalStateException: Value is not an array: {self.valueType.name}`, 0)
	end
	local out = table.create(self.size)
	local i = 1
	local child: JsonValue? = self.childField
	while child ~= nil do
		out[i] = child:asString()
		i += 1
		child = child.nextField
	end
	return out
end

function JsonValue.asFloatArray(self: JsonValue): { number }
	if self.valueType ~= ValueType.array then
		error(`IllegalStateException: Value is not an array: {self.valueType.name}`, 0)
	end
	local out = table.create(self.size)
	local i = 1
	local child: JsonValue? = self.childField
	while child ~= nil do
		out[i] = child:asFloat()
		i += 1
		child = child.nextField
	end
	return out
end

function JsonValue.asDoubleArray(self: JsonValue): { number }
	if self.valueType ~= ValueType.array then
		error(`IllegalStateException: Value is not an array: {self.valueType.name}`, 0)
	end
	local out = table.create(self.size)
	local i = 1
	local child: JsonValue? = self.childField
	while child ~= nil do
		out[i] = child:asDouble()
		i += 1
		child = child.nextField
	end
	return out
end

-- A flat array of hi and lo pairs, as LongSeq's items are.
function JsonValue.asLongArray(self: JsonValue): { number }
	if self.valueType ~= ValueType.array then
		error(`IllegalStateException: Value is not an array: {self.valueType.name}`, 0)
	end
	local out = table.create(self.size * 2)
	local i = 1
	local child: JsonValue? = self.childField
	while child ~= nil do
		local hi, lo = child:longHalves()
		out[i], out[i + 1] = hi, lo
		i += 2
		child = child.nextField
	end
	return out
end

function JsonValue.asIntArray(self: JsonValue): { number }
	if self.valueType ~= ValueType.array then
		error(`IllegalStateException: Value is not an array: {self.valueType.name}`, 0)
	end
	local out = table.create(self.size)
	local i = 1
	local child: JsonValue? = self.childField
	while child ~= nil do
		out[i] = child:asInt()
		i += 1
		child = child.nextField
	end
	return out
end

function JsonValue.asBooleanArray(self: JsonValue): { boolean }
	if self.valueType ~= ValueType.array then
		error(`IllegalStateException: Value is not an array: {self.valueType.name}`, 0)
	end
	local out = table.create(self.size)
	local i = 1
	local child: JsonValue? = self.childField
	while child ~= nil do
		out[i] = child:asBoolean()
		i += 1
		child = child.nextField
	end
	return out
end

function JsonValue.asByteArray(self: JsonValue): { number }
	if self.valueType ~= ValueType.array then
		error(`IllegalStateException: Value is not an array: {self.valueType.name}`, 0)
	end
	local out = table.create(self.size)
	local i = 1
	local child: JsonValue? = self.childField
	while child ~= nil do
		out[i] = child:asByte()
		i += 1
		child = child.nextField
	end
	return out
end

function JsonValue.asShortArray(self: JsonValue): { number }
	if self.valueType ~= ValueType.array then
		error(`IllegalStateException: Value is not an array: {self.valueType.name}`, 0)
	end
	local out = table.create(self.size)
	local i = 1
	local child: JsonValue? = self.childField
	while child ~= nil do
		out[i] = child:asShort()
		i += 1
		child = child.nextField
	end
	return out
end

function JsonValue.asCharArray(self: JsonValue): { number }
	if self.valueType ~= ValueType.array then
		error(`IllegalStateException: Value is not an array: {self.valueType.name}`, 0)
	end
	local out = table.create(self.size)
	local i = 1
	local child: JsonValue? = self.childField
	while child ~= nil do
		out[i] = child:asChar()
		i += 1
		child = child.nextField
	end
	return out
end

-- The child the no-default get forms read, or an error naming it. Java's indexed message carries the parent's
-- name (even Java's own bug), and a missing parent name writes "null", as Java's string concat does.
local function required(self: JsonValue, indexOrName: number | string): JsonValue
	local child = self:get(indexOrName)
	if child == nil then
		if type(indexOrName) == "number" then
			local parent = if self.nameField == nil then "null" else self.nameField
			error(`IllegalArgumentException: Indexed value not found: {parent}`, 0)
		else
			error(`IllegalArgumentException: Named value not found: {indexOrName}`, 0)
		end
	end
	return child
end

-- Each get form: with a default it returns the default when the child is missing, null or not a value; without
-- one it errors when the child is missing. The arity tells them apart, as Java's overloads do.
function JsonValue.getString(self: JsonValue, indexOrName: number | string, ...: string?): string?
	if select("#", ...) == 0 then
		return required(self, indexOrName):asString()
	end
	local defaultValue = ...
	local child = self:get(indexOrName)
	if child == nil or not child:isValue() or child:isNull() then
		return defaultValue
	end
	return child:asString()
end

function JsonValue.getFloat(self: JsonValue, indexOrName: number | string, ...: number): number
	if select("#", ...) == 0 then
		return required(self, indexOrName):asFloat()
	end
	local defaultValue = ...
	local child = self:get(indexOrName)
	if child == nil or not child:isValue() or child:isNull() then
		return defaultValue
	end
	return child:asFloat()
end

function JsonValue.getDouble(self: JsonValue, indexOrName: number | string, ...: number): number
	if select("#", ...) == 0 then
		return required(self, indexOrName):asDouble()
	end
	local defaultValue = ...
	local child = self:get(indexOrName)
	if child == nil or not child:isValue() or child:isNull() then
		return defaultValue
	end
	return child:asDouble()
end

function JsonValue.getLong(self: JsonValue, indexOrName: number | string, ...: number): number
	if select("#", ...) == 0 then
		return required(self, indexOrName):asLong()
	end
	local defaultValue = ...
	local child = self:get(indexOrName)
	if child == nil or not child:isValue() or child:isNull() then
		return defaultValue
	end
	return child:asLong()
end

function JsonValue.getInt(self: JsonValue, indexOrName: number | string, ...: number): number
	if select("#", ...) == 0 then
		return required(self, indexOrName):asInt()
	end
	local defaultValue = ...
	local child = self:get(indexOrName)
	if child == nil or not child:isValue() or child:isNull() then
		return defaultValue
	end
	return child:asInt()
end

function JsonValue.getBoolean(self: JsonValue, indexOrName: number | string, ...: boolean): boolean
	if select("#", ...) == 0 then
		return required(self, indexOrName):asBoolean()
	end
	local defaultValue = ...
	local child = self:get(indexOrName)
	if child == nil or not child:isValue() or child:isNull() then
		return defaultValue
	end
	return child:asBoolean()
end

function JsonValue.getByte(self: JsonValue, indexOrName: number | string, ...: number): number
	if select("#", ...) == 0 then
		return required(self, indexOrName):asByte()
	end
	local defaultValue = ...
	local child = self:get(indexOrName)
	if child == nil or not child:isValue() or child:isNull() then
		return defaultValue
	end
	return child:asByte()
end

function JsonValue.getShort(self: JsonValue, indexOrName: number | string, ...: number): number
	if select("#", ...) == 0 then
		return required(self, indexOrName):asShort()
	end
	local defaultValue = ...
	local child = self:get(indexOrName)
	if child == nil or not child:isValue() or child:isNull() then
		return defaultValue
	end
	return child:asShort()
end

function JsonValue.getChar(self: JsonValue, indexOrName: number | string, ...: number): number
	if select("#", ...) == 0 then
		return required(self, indexOrName):asChar()
	end
	local defaultValue = ...
	local child = self:get(indexOrName)
	if child == nil or not child:isValue() or child:isNull() then
		return defaultValue
	end
	return child:asChar()
end

function JsonValue.hasChild(self: JsonValue, name: string): boolean
	return self:getChild(name) ~= nil
end

function JsonValue.getChild(self: JsonValue, name: string): JsonValue?
	local child = self:get(name)
	if child == nil then
		return nil
	end
	return child.childField
end

function JsonValue.type(self: JsonValue): ValueType
	return self.valueType
end

function JsonValue.setType(self: JsonValue, valueType: ValueType)
	if valueType == nil then
		error("IllegalArgumentException: type cannot be null.", 0)
	end
	self.valueType = valueType
end

function JsonValue.isArray(self: JsonValue): boolean
	return self.valueType == ValueType.array
end

function JsonValue.isObject(self: JsonValue): boolean
	return self.valueType == ValueType.object
end

function JsonValue.isString(self: JsonValue): boolean
	return self.valueType == ValueType.stringValue
end

-- True for a double or a long.
function JsonValue.isNumber(self: JsonValue): boolean
	return self.valueType == ValueType.doubleValue or self.valueType == ValueType.longValue
end

function JsonValue.isDouble(self: JsonValue): boolean
	return self.valueType == ValueType.doubleValue
end

function JsonValue.isLong(self: JsonValue): boolean
	return self.valueType == ValueType.longValue
end

function JsonValue.isBoolean(self: JsonValue): boolean
	return self.valueType == ValueType.booleanValue
end

function JsonValue.isNull(self: JsonValue): boolean
	return self.valueType == ValueType.nullValue
end

-- True for anything but an array or an object.
function JsonValue.isValue(self: JsonValue): boolean
	local t = self.valueType
	return t == ValueType.stringValue
		or t == ValueType.doubleValue
		or t == ValueType.longValue
		or t == ValueType.booleanValue
		or t == ValueType.nullValue
end

function JsonValue.name(self: JsonValue): string?
	return self.nameField
end

function JsonValue.setName(self: JsonValue, name: string?)
	self.nameField = name
end

function JsonValue.parent(self: JsonValue): JsonValue?
	return self.parentField
end

function JsonValue.child(self: JsonValue): JsonValue?
	return self.childField
end

function JsonValue.next(self: JsonValue): JsonValue?
	return self.nextField
end

function JsonValue.setNext(self: JsonValue, next: JsonValue?)
	self.nextField = next
end

function JsonValue.prev(self: JsonValue): JsonValue?
	return self.prevField
end

function JsonValue.setPrev(self: JsonValue, prev: JsonValue?)
	self.prevField = prev
end

-- The value named, added after the last child.
function JsonValue.addChild(self: JsonValue, nameOrValue: string | JsonValue, value: JsonValue?)
	local child: JsonValue
	if type(nameOrValue) == "string" then
		-- A missing value errors indexing nil, as Java's NullPointerException does.
		child = value :: any
		child.nameField = nameOrValue
	else
		child = nameOrValue
	end
	child.parentField = self
	if self.childField == nil then
		self.childField = child
	else
		local current: JsonValue? = self.childField
		while current ~= nil do
			if current.nextField == nil then
				current.nextField = child
				child.prevField = current
				return
			end
			current = current.nextField
		end
	end
end

-- Forward: toJson reads before writeJson's definition.
local writeJson: (JsonValue, { string }, ValueType) -> ()

function JsonValue.toJson(self: JsonValue, outputType: ValueType): string
	if self:isValue() then
		return if self:asString() == nil then "null" else self:asString() :: string
	end
	local pieces = {}
	writeJson(self, pieces, outputType)
	return table.concat(pieces)
end

-- Java's StringBuilder for prettyPrint: pieces with a length, so text past singleLineColumns rewinds to start.
type Pieces = {
	pieces: { string },
	lengths: { number },
	length: number,
}

local function piecesAppend(p: Pieces, s: string)
	table.insert(p.pieces, s)
	table.insert(p.lengths, #s)
	p.length += #s
end

local function piecesSetLength(p: Pieces, n: number)
	while p.length > n do
		local lastLen = p.lengths[#p.lengths]
		if p.length - lastLen >= n then
			p.length -= lastLen
			table.remove(p.pieces)
			table.remove(p.lengths)
		else
			-- Cut inside the last piece.
			local keep = n - (p.length - lastLen)
			p.pieces[#p.pieces] = string.sub(p.pieces[#p.pieces], 1, keep)
			p.lengths[#p.lengths] = keep
			p.length = n
		end
	end
end

local function piecesText(p: Pieces): string
	return table.concat(p.pieces)
end

local function isFlat(object: JsonValue): boolean
	local child: JsonValue? = object.childField
	while child ~= nil do
		if child:isObject() or child:isArray() then
			return false
		end
		child = child.nextField
	end
	return true
end

local function isNumeric(object: JsonValue): boolean
	local child: JsonValue? = object.childField
	while child ~= nil do
		if not child:isNumber() then
			return false
		end
		child = child.nextField
	end
	return true
end

local function indentPieces(p: Pieces, count: number)
	for _ = 1, count do
		piecesAppend(p, "\t")
	end
end

local quoteName = JsonWriter.OutputType.quoteName
local quoteValue = JsonWriter.OutputType.quoteValue

writeJson = function(object: JsonValue, pieces: { string }, outputType: ValueType)
	if object:isObject() then
		if object.childField == nil then
			table.insert(pieces, "{}")
		else
			table.insert(pieces, "{")
			local child: JsonValue? = object.childField
			while child ~= nil do
				table.insert(pieces, quoteName(outputType, child.nameField :: string))
				table.insert(pieces, ":")
				writeJson(child, pieces, outputType)
				if child.nextField ~= nil then
					table.insert(pieces, ",")
				end
				child = child.nextField
			end
			table.insert(pieces, "}")
		end
	elseif object:isArray() then
		if object.childField == nil then
			table.insert(pieces, "[]")
		else
			table.insert(pieces, "[")
			local child: JsonValue? = object.childField
			while child ~= nil do
				writeJson(child, pieces, outputType)
				if child.nextField ~= nil then
					table.insert(pieces, ",")
				end
				child = child.nextField
			end
			table.insert(pieces, "]")
		end
	elseif object:isString() then
		table.insert(pieces, quoteValue(outputType, object:asString()))
	elseif object:isDouble() then
		table.insert(pieces, Num.doubleToString(object.doubleValue :: number))
	elseif object:isLong() then
		table.insert(pieces, Long.toDecimal(object.hi :: number, object.lo :: number))
	elseif object:isBoolean() then
		table.insert(pieces, if object.boolValue then "true" else "false")
	elseif object:isNull() then
		table.insert(pieces, "null")
	else
		error(SerializationException.new(`Unknown object type: {tostring(object)}`))
	end
end

local function prettyPrintPieces(object: JsonValue, p: Pieces, indent: number, settings: PrettyPrintSettings)
	local outputType = settings.outputType
	if object:isObject() then
		if object.childField == nil then
			piecesAppend(p, "{}")
		else
			local newLines = not isFlat(object)
			local start = p.length
			while true do
				piecesAppend(p, if newLines then "{\n" else "{ ")
				local child: JsonValue? = object.childField
				local rewound = false
				while child ~= nil do
					if newLines then
						indentPieces(p, indent)
					end
					piecesAppend(p, quoteName(outputType, child.nameField :: string))
					piecesAppend(p, ": ")
					prettyPrintPieces(child, p, indent + 1, settings)
					if (not newLines or outputType ~= JsonWriter.OutputType.minimal) and child.nextField ~= nil then
						piecesAppend(p, ",")
					end
					piecesAppend(p, if newLines then "\n" else " ")
					if not newLines and p.length - start > settings.singleLineColumns then
						piecesSetLength(p, start)
						newLines = true
						rewound = true
						break
					end
					child = child.nextField
				end
				if not rewound then
					break
				end
			end
			if newLines then
				indentPieces(p, indent - 1)
			end
			piecesAppend(p, "}")
		end
	elseif object:isArray() then
		if object.childField == nil then
			piecesAppend(p, "[]")
		else
			local newLines = not isFlat(object)
			local wrap = settings.wrapNumericArrays or not isNumeric(object)
			local start = p.length
			while true do
				piecesAppend(p, if newLines then "[\n" else "[ ")
				local child: JsonValue? = object.childField
				local rewound = false
				while child ~= nil do
					if newLines then
						indentPieces(p, indent)
					end
					prettyPrintPieces(child, p, indent + 1, settings)
					if (not newLines or outputType ~= JsonWriter.OutputType.minimal) and child.nextField ~= nil then
						piecesAppend(p, ",")
					end
					piecesAppend(p, if newLines then "\n" else " ")
					if wrap and not newLines and p.length - start > settings.singleLineColumns then
						piecesSetLength(p, start)
						newLines = true
						rewound = true
						break
					end
					child = child.nextField
				end
				if not rewound then
					break
				end
			end
			if newLines then
				indentPieces(p, indent - 1)
			end
			piecesAppend(p, "]")
		end
	elseif object:isString() then
		piecesAppend(p, quoteValue(outputType, object:asString()))
	elseif object:isDouble() then
		piecesAppend(p, Num.doubleToString(object.doubleValue :: number))
	elseif object:isLong() then
		piecesAppend(p, Long.toDecimal(object.hi :: number, object.lo :: number))
	elseif object:isBoolean() then
		piecesAppend(p, if object.boolValue then "true" else "false")
	elseif object:isNull() then
		piecesAppend(p, "null")
	else
		error(SerializationException.new(`Unknown object type: {tostring(object)}`))
	end
end

local function prettyPrintSink(
	object: JsonValue,
	sink: (text: string) -> (),
	indent: number,
	settings: PrettyPrintSettings
)
	local outputType = settings.outputType
	if object:isObject() then
		if object.childField == nil then
			sink("{}")
		else
			local newLines = not isFlat(object) or object.size > 6
			sink(if newLines then "{\n" else "{ ")
			local child: JsonValue? = object.childField
			while child ~= nil do
				if newLines then
					for _ = 1, indent do
						sink("\t")
					end
				end
				sink(quoteName(outputType, child.nameField :: string))
				sink(": ")
				prettyPrintSink(child, sink, indent + 1, settings)
				if (not newLines or outputType ~= JsonWriter.OutputType.minimal) and child.nextField ~= nil then
					sink(",")
				end
				sink(if newLines then "\n" else " ")
				child = child.nextField
			end
			if newLines then
				for _ = 1, indent - 1 do
					sink("\t")
				end
			end
			sink("}")
		end
	elseif object:isArray() then
		if object.childField == nil then
			sink("[]")
		else
			local newLines = not isFlat(object)
			sink(if newLines then "[\n" else "[ ")
			local child: JsonValue? = object.childField
			while child ~= nil do
				if newLines then
					for _ = 1, indent do
						sink("\t")
					end
				end
				prettyPrintSink(child, sink, indent + 1, settings)
				if (not newLines or outputType ~= JsonWriter.OutputType.minimal) and child.nextField ~= nil then
					sink(",")
				end
				sink(if newLines then "\n" else " ")
				child = child.nextField
			end
			if newLines then
				for _ = 1, indent - 1 do
					sink("\t")
				end
			end
			sink("]")
		end
	elseif object:isString() then
		sink(quoteValue(outputType, object:asString()))
	elseif object:isDouble() then
		sink(Num.doubleToString(object.doubleValue :: number))
	elseif object:isLong() then
		sink(Long.toDecimal(object.hi :: number, object.lo :: number))
	elseif object:isBoolean() then
		sink(if object.boolValue then "true" else "false")
	elseif object:isNull() then
		sink("null")
	else
		error(SerializationException.new(`Unknown object type: {tostring(object)}`))
	end
end

-- prettyPrint(outputType, columns) and prettyPrint(settings) write a string; prettyPrint(outputType, sink) hands
-- each piece to the sink, as JsonWriter's does. Told apart as they run.
function JsonValue.prettyPrint(self: JsonValue, a: ValueType | PrettyPrintSettings, b: any): string?
	if type(a) == "table" and (a :: any).singleLineColumns ~= nil then
		local settings = a :: PrettyPrintSettings
		local p: Pieces = { pieces = {}, lengths = {}, length = 0 }
		prettyPrintPieces(self, p, 0, settings)
		return piecesText(p)
	end
	local outputType = a :: ValueType
	if type(b) == "function" then
		prettyPrintSink(self, b, 0, {
			outputType = outputType,
			singleLineColumns = 0,
			wrapNumericArrays = false,
		})
		return nil
	end
	local p: Pieces = { pieces = {}, lengths = {}, length = 0 }
	prettyPrintPieces(self, p, 0, {
		outputType = outputType,
		singleLineColumns = b :: number,
		wrapNumericArrays = false,
	})
	return piecesText(p)
end

function JsonValue.toString(self: JsonValue): string
	if self:isValue() then
		if self.nameField == nil then
			return if self:asString() == nil then "null" else self:asString() :: string
		end
		return self.nameField .. ": " .. (if self:asString() == nil then "null" else self:asString() :: string)
	end
	return (if self.nameField == nil then "" else self.nameField .. ": ")
		.. self:prettyPrint(JsonWriter.OutputType.minimal, 0) :: string
end

JsonValue.__tostring = JsonValue.toString

JsonValue.__iter = function(self: JsonValue)
	local child: JsonValue? = self.childField
	local index = 0
	return function(): (number?, JsonValue?)
		if child == nil then
			return nil, nil
		end
		local out = child
		child = child.nextField
		local i = index
		index += 1
		return i, out
	end
end

-- A human readable string for the path from the root to this value.
function JsonValue.trace(self: JsonValue): string
	if self.parentField == nil then
		if self.valueType == ValueType.array then
			return "[]"
		end
		if self.valueType == ValueType.object then
			return "{}"
		end
		return ""
	end
	local parent = self.parentField
	local piece: string
	if parent.valueType == ValueType.array then
		piece = "[]"
		local i = 0
		local child: JsonValue? = parent.childField
		while child ~= nil do
			if child == self then
				piece = `[{i}]`
				break
			end
			i += 1
			child = child.nextField
		end
	elseif string.find(self.nameField :: string, ".", 1, true) ~= nil then
		piece = `."{(string.gsub(self.nameField :: string, '"', '\\"'))}"`
	else
		piece = "." .. (self.nameField :: string)
	end
	return parent:trace() .. piece
end

export type JsonIterator = typeof(setmetatable(
	{} :: { owner: JsonValue, entry: JsonValue?, current: JsonValue? },
	JsonIterator
))

JsonValue.JsonIterator = JsonIterator

function JsonValue.iterator(self: JsonValue): JsonIterator
	return setmetatable({ owner = self, entry = self.childField, current = nil }, JsonIterator)
end

function JsonIterator.hasNext(self: JsonIterator): boolean
	return self.entry ~= nil
end

function JsonIterator.next(self: JsonIterator): JsonValue
	local current: JsonValue? = self.entry
	if current == nil then
		error("NoSuchElementException", 0)
	end
	self.current = current
	self.entry = current.nextField
	return current
end

function JsonIterator.remove(self: JsonIterator)
	local owner = self.owner
	local current = self.current :: JsonValue
	if current.prevField == nil then
		owner.childField = current.nextField
		if owner.childField ~= nil then
			owner.childField.prevField = nil
		end
	else
		current.prevField.nextField = current.nextField
		if current.nextField ~= nil then
			current.nextField.prevField = current.prevField
		end
	end
	owner.size -= 1
end

function JsonIterator.iterator(self: JsonIterator): JsonIterator
	return self
end

return table.freeze(JsonValue)
