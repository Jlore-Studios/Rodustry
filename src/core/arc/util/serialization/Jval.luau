--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/serialization/Jval.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: strings read as UTF-16 units; numbers tagged with their Java box; renames below.
--
-- An Hjson parser (Hjson's Java implementation, trimmed), whose values can be used as standard JSON values and
-- written out as JSON or Hjson. Mindustry reads its mods' and its patches' JSON and Hjson through it.
--
-- The translation:
-- - A Java String is a Luau string in UTF-8. The parser reads its text as Java does, as UTF-16 code units, so its
--   offsets, columns, indents and error messages count those. A string can hold what Java's can, a surrogate on its
--   own included: such a surrogate is written as utf8.char writes it (three bytes), and a high surrogate followed by
--   a low one as the code point they make. Text that isn't UTF-8 at all is read a byte to a unit, as Obj.utf16 does.
-- - A Jval holds a nil, a string, a boolean, a JsonMap, a JsonArray or a number. A number keeps the Java class it was
--   boxed as (numberType: "int", "long", "float" or "double"), since that decides how it is written, converted and
--   compared: Integer, Long, Float and Double. A long is two halves, hi and lo (src/core/java/Long.luau).
-- - Java's overloads by type: valueOf(float) keeps the name; valueOf(int), valueOf(long), valueOf(double),
--   valueOf(String) and valueOf(boolean) are valueOfInt, valueOfLong(hi, lo), valueOfDouble, valueOfString and
--   valueOfBool. add(name, val) is add(String, Jval) and add(String, String); add(value) is add(Jval), add(String),
--   add(boolean) and add(Number) as a Float (nil adds a Jval of null, as add((String)null) does), with addInt,
--   addLong(hi, lo) and addDouble for the other Numbers; add returns this array after add(value), and nothing after
--   add(name, val). put(name, val) is put(String, Jval), put(String, String), put(String, boolean) and
--   put(String, Number) as a Float, with putInt, putLong(name, hi, lo) and putDouble. asLong, getLong(name, hi, lo)
--   and valueOfLong take or return a long as hi, lo. getString(name) defaults to "", getString(name, default) to
--   default, nil included. toString() and toString(format) are one method. read(Reader) and read(String) are
--   read(text); read(byte[]) is read(bytes) with a buffer, decoded as Java's UTF-8 decoder does (each malformed
--   sequence one U+FFFD). writeTo(writer, format?) hands the text to writer, a function, in one piece: Java's
--   WritingBuffer only groups its writes.
-- - Jtype's nil is Jtype.nil_ (nil is a Luau keyword); its name is still "nil".
-- - Java's exceptions are errors: JsonParseException is a table with Java's message, offset, line and column, and
--   the rest are strings, "NumberFormatException: For input string: ..." and the like, as Java's toString writes them.
--   asInt and the other conversions of a string parse it as Java's Integer.parseInt, Long.parseLong,
--   Double.parseDouble and the like do, Unicode digits, hexadecimal floats and their errors included.
-- - JsonMap is ArrayMap's subclass and JsonArray Seq's, as in Java. Hparser, Hwriter and Jwriter, package-private in
--   Java, are fields here; Hwriter and Jwriter write into a table of pieces.
local ArrayMap = require("../../struct/ArrayMap")
local Character = require("../../../java/Character")
local JavaEnum = require("../../../java/JavaEnum")
local Long = require("../../../java/Long")
local Num = require("../../../java/Num")
local Obj = require("../../../java/Obj")
local Seq = require("../../struct/Seq")

-- Character codes.
local BS, TAB, LF, FF, CR, SPACE = 8, 9, 10, 12, 13, 32
local QUOTE, HASH, APOS, STAR, PLUS, COMMA, MINUS, DOT, SLASH = 34, 35, 39, 42, 43, 44, 45, 46, 47
local ZERO, ONE, NINE, COLON = 48, 49, 57, 58
local UPPER_A, UPPER_D, UPPER_E, UPPER_F, UPPER_I, UPPER_N, UPPER_X = 65, 68, 69, 70, 73, 78, 88
local LBRACKET, BACKSLASH, RBRACKET = 91, 92, 93
local LOWER_A, LOWER_B, LOWER_D, LOWER_E, LOWER_F = 97, 98, 100, 101, 102
local LOWER_N, LOWER_R, LOWER_T, LOWER_U, LOWER_X = 110, 114, 116, 117, 120
local LBRACE, RBRACE = 123, 125

local TWO32 = 4294967296
local INT_MIN, INT_MAX = -2147483648, 2147483647

local Jval = {}
Jval.__index = Jval

export type NumberType = "int" | "long" | "float" | "double"

type Fields = {
	value: any,
	numberType: NumberType?,
	hi: number?,
	lo: number?,
}

export type Jval = typeof(setmetatable({} :: Fields, Jval))

------------------------------------------------------------------------------------------------------------------------
-- Java's strings.

local function isAscii(s: string): boolean
	return not string.find(s, "[\128-\255]")
end

local function isContinuation(b: number?): boolean
	return b ~= nil and b >= 0x80 and b < 0xc0
end

-- A Java String's chars, its UTF-16 code units, from the string's UTF-8. A surrogate on its own, which utf8.char
-- writes as three bytes, reads back as itself (Obj.utf16 can't read it). Text that isn't UTF-8 is a unit per byte.
local function toUnits(s: string): { number }
	local n = #s
	local units = table.create(n)
	if isAscii(s) then
		for i = 1, n do
			units[i] = string.byte(s, i)
		end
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
			-- Not UTF-8: a unit per byte.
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

-- The Java String of units from index from up to to (from 0, to excluded), as a Luau string: a surrogate pair is the
-- code point it makes, and a surrogate on its own is written as utf8.char writes it.
local function fromUnits(units: { number }, from: number, to: number): string
	local parts = {}
	local i = from + 1
	while i <= to do
		local u = units[i]
		if u >= 0xd800 and u < 0xdc00 and i < to then
			local v = units[i + 1]
			if v >= 0xdc00 and v < 0xe000 then
				table.insert(parts, utf8.char(0x10000 + (u - 0xd800) * 0x400 + (v - 0xdc00)))
				i += 2
				continue
			end
		end
		table.insert(parts, utf8.char(u))
		i += 1
	end
	return table.concat(parts)
end

-- Java's String.trim(): s without the chars at or below ' ' at either end.
local function trim(s: string): string
	return string.match(s, "^[%z\1- ]*(.-)[%z\1- ]*$") :: string
end

------------------------------------------------------------------------------------------------------------------------
-- Java's number parsers, which Jval's conversions of strings call. Each errors as Java throws.

local function numberFormat(message: string): never
	error(`NumberFormatException: {message}`, 0)
end

local function forInputString(s: string): never
	return numberFormat(`For input string: "{s}"`)
end

-- Integer.parseInt(s): an optional sign, then digits as Character.digit reads them (Unicode's other digits too).
local function parseInt(s: string): number
	local units = toUnits(s)
	local len = #units
	local negative = false
	local i = 0
	local limit = -INT_MAX
	if len == 0 then
		return forInputString(s)
	end
	local firstChar = units[1]
	if firstChar < ZERO then
		if firstChar == MINUS then
			negative = true
			limit = INT_MIN
		elseif firstChar ~= PLUS then
			return forInputString(s)
		end
		if len == 1 then
			return forInputString(s)
		end
		i += 1
	end
	local multmin = Num.idiv(limit, 10)
	local result = 0
	while i < len do
		local digit = Character.digit(units[i + 1], 10)
		i += 1
		if digit < 0 or result < multmin then
			return forInputString(s)
		end
		result *= 10
		if result < limit + digit then
			return forInputString(s)
		end
		result -= digit
	end
	-- 0 - result, not -result, which would make 0 into -0.
	return if negative then result else 0 - result
end

-- Long.parseLong's loop on units[from + 1 .. to], radix 10: the long's halves, or nil where Java throws.
local function parseLongUnits(units: { number }, from: number, to: number): (number?, number?)
	local negative = false
	local i = from
	local len = to - from
	-- -Long.MAX_VALUE
	local limitHi, limitLo = 0x80000000, 1
	if len <= 0 then
		return nil, nil
	end
	local firstChar = units[i + 1]
	if firstChar < ZERO then
		if firstChar == MINUS then
			negative = true
			limitHi, limitLo = 0x80000000, 0
		elseif firstChar ~= PLUS then
			return nil, nil
		end
		if len == 1 then
			return nil, nil
		end
		i += 1
	end
	local multminHi, multminLo = Long.div(limitHi, limitLo, 0, 10)
	local resultHi, resultLo = 0, 0
	while i < to do
		local digit = Character.digit(units[i + 1], 10)
		i += 1
		if digit < 0 or Long.compare(resultHi, resultLo, multminHi, multminLo) < 0 then
			return nil, nil
		end
		resultHi, resultLo = Long.mul(resultHi, resultLo, 0, 10)
		local boundHi, boundLo = Long.add(limitHi, limitLo, 0, digit)
		if Long.compare(resultHi, resultLo, boundHi, boundLo) < 0 then
			return nil, nil
		end
		resultHi, resultLo = Long.sub(resultHi, resultLo, 0, digit)
	end
	if negative then
		return resultHi, resultLo
	end
	return Long.neg(resultHi, resultLo)
end

-- Long.parseLong(s), as hi, lo.
local function parseLong(s: string): (number, number)
	local units = toUnits(s)
	local hi, lo = parseLongUnits(units, 0, #units)
	if hi == nil or lo == nil then
		return forInputString(s)
	end
	return hi, lo
end

-- Short.parseShort and Byte.parseByte: Integer.parseInt, then a range check.
local function parseSmall(s: string, min: number, max: number): number
	local i = parseInt(s)
	if i < min or i > max then
		return numberFormat(`Value out of range. Value:"{s}" Radix:10`)
	end
	return i
end

-- A positive integer of base-10^7 limbs, least significant first, for comparing a decimal with a double exactly.
local LIMB = 10000000

local function bigMul(a: { number }, m: number): { number }
	local carry = 0
	for i = 1, #a do
		local v = a[i] * m + carry
		a[i] = v % LIMB
		carry = v // LIMB
	end
	while carry > 0 do
		table.insert(a, carry % LIMB)
		carry //= LIMB
	end
	return a
end

-- a times 2^n.
local function bigShift(a: { number }, n: number): { number }
	while n >= 20 do
		bigMul(a, 1048576)
		n -= 20
	end
	return bigMul(a, 2 ^ n)
end

-- a times 10^n.
local function bigPow10(a: { number }, n: number): { number }
	while n >= 6 do
		bigMul(a, 1000000)
		n -= 6
	end
	return bigMul(a, 10 ^ n)
end

local function bigCompare(a: { number }, b: { number }): number
	local na, nb = #a, #b
	while na > 0 and a[na] == 0 do
		na -= 1
	end
	while nb > 0 and b[nb] == 0 do
		nb -= 1
	end
	if na ~= nb then
		return if na < nb then -1 else 1
	end
	for i = na, 1, -1 do
		if a[i] ~= b[i] then
			return if a[i] < b[i] then -1 else 1
		end
	end
	return 0
end

-- The sign of digits * 10^exp10 - x, for decimal digits (a string of them) and a positive finite double x, exactly.
local function compareDecimal(digits: string, exp10: number, x: number): number
	local left: { number } = {}
	local n = #digits
	local stop = n
	while stop > 0 do
		local start = math.max(1, stop - 6)
		table.insert(left, tonumber(string.sub(digits, start, stop)) :: number)
		stop = start - 1
	end
	-- x = m * 2^e, m an integer below 2^53.
	local mantissa, e = math.frexp(x)
	local m, exp2 = mantissa * 2 ^ 53, e - 53
	local right = bigMul({ 0 }, 1)
	right[1] = m % LIMB
	if m >= LIMB then
		right[2] = (m // LIMB) % LIMB
		if m >= LIMB * LIMB then
			right[3] = m // (LIMB * LIMB)
		end
	end
	if exp10 >= 0 then
		bigPow10(left, exp10)
	else
		bigPow10(right, -exp10)
	end
	if exp2 >= 0 then
		bigShift(right, exp2)
	else
		bigShift(left, -exp2)
	end
	return bigCompare(left, right)
end

local scratch = buffer.create(8)

-- The float d's bits moved by step units of its last place: the next float up or down from it, for d >= 0.
local function floatStep(f: number, step: number): number
	buffer.writef32(scratch, 0, f)
	buffer.writeu32(scratch, 0, buffer.readu32(scratch, 0) + step)
	return buffer.readf32(scratch, 0)
end

-- The float nearest the decimal digits * 10^exp10, which reads as d, a positive double: Java rounds the decimal to a
-- float in one step, where Num.f32(d) rounds twice. They differ only when d lies exactly halfway between two floats
-- and the decimal doesn't: then the decimal's side decides.
local function decimalToFloat(digits: string, exp10: number, d: number): number
	local f = Num.f32(d)
	if f == d then
		return f
	end
	local other = if f < d then floatStep(f, 1) else floatStep(f, -1)
	-- Past Float.MAX_VALUE the next float up is infinity, which rounds as 2^128 would.
	local fValue = if f == math.huge then 2 ^ 128 else f
	if (fValue + other) / 2 ~= d then
		return f
	end
	local side = compareDecimal(digits, exp10, d)
	if side == 0 then
		return f
	end
	return if side > 0 then math.max(f, other) else math.min(f, other)
end

-- The nearest double (precision 53, exponents down to -1022) or float (24, -126) to the binary significand bits (an
-- array of 0s and 1s, first 1 first) times 2^lead, where lead is the exponent of the first bit: rounded once, to
-- nearest, ties to even, as Java's hexadecimal floats are.
local function roundBinary(bits: { number }, lead: number, precision: number, minExponent: number): number
	local keep = precision
	if lead < minExponent then
		keep = precision - (minExponent - lead)
	end
	if keep < 0 then
		return 0
	end
	local m = 0
	for i = 1, keep do
		m = m * 2 + (bits[i] or 0)
	end
	local round = bits[keep + 1] == 1
	local sticky = false
	for i = keep + 2, #bits do
		if bits[i] == 1 then
			sticky = true
			break
		end
	end
	if round and (sticky or m % 2 == 1) then
		m += 1
	end
	return math.ldexp(m, lead - keep + 1)
end

-- Java's parseHexString: s, trimmed, matches ([-+])?0[xX](hex+\.?|hex*\.hex+)[pP]([-+])?digits[fFdD]?, or Java throws.
local function parseHex(s: string, isFloat: boolean): number
	local sign, whole, fraction, expSign, expDigits =
		string.match(s, "^([-+]?)0[xX](%x*)%.?(%x*)[pP]([-+]?)(%d+)[fFdD]?$")
	-- Java's pattern wants a digit on one side of the point at least.
	if sign == nil or (whole == "" and fraction == "") then
		return forInputString(s)
	end
	local negative = sign == "-"
	local bits: { number } = {}
	local digits = (whole :: string) .. (fraction :: string)
	local first = string.find(digits, "[^0]")
	local value: number
	if first == nil then
		value = 0
	else
		for i = first :: number, #digits do
			local v = tonumber(string.sub(digits, i, i), 16) :: number
			table.insert(bits, v // 8)
			table.insert(bits, (v // 4) % 2)
			table.insert(bits, (v // 2) % 2)
			table.insert(bits, v % 2)
		end
		-- Drop the leading zero bits of the first digit.
		local skip = 0
		while bits[skip + 1] == 0 do
			skip += 1
		end
		local trimmed = table.move(bits, skip + 1, #bits, 1, {})
		local exponent = tonumber(expDigits) :: number
		if exponent > INT_MAX then
			-- Java's Integer.parseInt of the exponent throws, and the result is an infinity or a zero.
			value = if expSign == "-" then 0 else math.huge
		else
			if expSign == "-" then
				exponent = -exponent
			end
			-- The first kept bit's exponent: the digits before the point are worth 4 bits each.
			local lead = exponent + 4 * (#(whole :: string) - (first :: number)) + (3 - skip)
			if isFloat then
				value = Num.f32(roundBinary(trimmed, lead, 24, -126))
			else
				value = roundBinary(trimmed, lead, 53, -1022)
			end
		end
	end
	return if negative then -value else value
end

-- Java's FloatingDecimal.readJavaFormatString and its doubleValue or floatValue: Double.parseDouble(s) and
-- Float.parseFloat(s).
local function parseFloating(input: string, isFloat: boolean): number
	local s = trim(input)
	local units = toUnits(s)
	local len = #units
	if len == 0 then
		return numberFormat("empty String")
	end
	local i = 0
	local isNegative, signSeen = false, false
	local first = units[1]
	if first == MINUS then
		isNegative = true
	end
	if first == MINUS or first == PLUS then
		i += 1
		signSeen = true
	end
	if i >= len then
		return forInputString(s)
	end
	local c = units[i + 1]
	if c == UPPER_N then
		if len - i == 3 and string.sub(s, i + 1) == "NaN" then
			return 0 / 0
		end
		return forInputString(s)
	elseif c == UPPER_I then
		if len - i == 8 and string.sub(s, i + 1) == "Infinity" then
			return if isNegative then -math.huge else math.huge
		end
		return forInputString(s)
	elseif c == ZERO and len > i + 1 then
		local ch = units[i + 2]
		if ch == LOWER_X or ch == UPPER_X then
			return parseHex(s, isFloat)
		end
	end

	local digits: { string } = {}
	local decSeen = false
	local nDigits, decPt, nLeadZero, nTrailZero = 0, 0, 0, 0
	while i < len do
		c = units[i + 1]
		if c == ZERO then
			nLeadZero += 1
		elseif c == DOT then
			if decSeen then
				return numberFormat("multiple points")
			end
			decPt = i
			if signSeen then
				decPt -= 1
			end
			decSeen = true
		else
			break
		end
		i += 1
	end
	while i < len do
		c = units[i + 1]
		if c >= ONE and c <= NINE then
			nDigits += 1
			digits[nDigits] = string.char(c)
			nTrailZero = 0
		elseif c == ZERO then
			nDigits += 1
			digits[nDigits] = "0"
			nTrailZero += 1
		elseif c == DOT then
			if decSeen then
				return numberFormat("multiple points")
			end
			decPt = i
			if signSeen then
				decPt -= 1
			end
			decSeen = true
		else
			break
		end
		i += 1
	end
	nDigits -= nTrailZero
	local isZero = nDigits == 0
	if isZero and nLeadZero == 0 then
		return forInputString(s)
	end
	local decExp
	if decSeen then
		decExp = decPt - nLeadZero
	else
		decExp = nDigits + nTrailZero
	end

	if i < len and (units[i + 1] == LOWER_E or units[i + 1] == UPPER_E) then
		local expSign = 1
		local expVal = 0
		local reallyBig = Num.idiv(INT_MAX, 10)
		local expOverflow = false
		i += 1
		if i >= len then
			return forInputString(s)
		end
		local signChar = units[i + 1]
		if signChar == MINUS then
			expSign = -1
		end
		if signChar == MINUS or signChar == PLUS then
			i += 1
		end
		local expAt = i
		while i < len do
			if expVal >= reallyBig then
				expOverflow = true
			end
			c = units[i + 1]
			i += 1
			if c >= ZERO and c <= NINE then
				expVal = Num.int32(expVal * 10 + (c - ZERO))
			else
				i -= 1
				break
			end
		end
		-- BIG_DECIMAL_EXPONENT is 324.
		local expLimit = 324 + nDigits + nTrailZero
		if expOverflow or expVal > expLimit then
			if not expOverflow and (expSign == 1 and decExp < 0) and (expVal + decExp) < expLimit then
				decExp += expVal
			else
				decExp = expSign * expLimit
			end
		else
			decExp += expSign * expVal
		end
		if i == expAt then
			return forInputString(s)
		end
	end
	if i < len then
		local last = units[i + 1]
		if i ~= len - 1 or (last ~= LOWER_F and last ~= UPPER_F and last ~= LOWER_D and last ~= UPPER_D) then
			return forInputString(s)
		end
	end
	if isZero then
		return if isNegative then -0.0 else 0.0
	end
	local digitText = table.concat(digits, "", 1, nDigits)
	local d = tonumber(`0.{digitText}e{decExp}`) :: number
	if isFloat then
		d = decimalToFloat(digitText, decExp - nDigits, d)
	end
	return if isNegative then -d else d
end

-- Boolean.parseBoolean: "true", in any case.
local function parseBoolean(s: string): boolean
	return string.lower(s) == "true" and #s == 4
end

------------------------------------------------------------------------------------------------------------------------
-- Jtype and Jformat.

-- The ToString format.
local Jformat = table.freeze({
	-- JSON (no whitespace).
	plain = JavaEnum.value("plain", 0),
	-- Minimal quote-less JSON. Equivalent to libGDX's minimal output type.
	minimal = JavaEnum.value("minimal", 1),
	-- Formatted JSON.
	formatted = JavaEnum.value("formatted", 2),
	-- Formatted HJSON.
	hjson = JavaEnum.value("hjson", 3),
})
Jval.Jformat = Jformat
export type Jformat = JavaEnum.Value

-- The known json types. There is no null type as the primitive will be null instead of the JsonValue containing null.
local Jtype = table.freeze({
	string = JavaEnum.value("string", 0),
	number = JavaEnum.value("number", 1),
	object = JavaEnum.value("object", 2),
	array = JavaEnum.value("array", 3),
	bool = JavaEnum.value("bool", 4),
	nil_ = JavaEnum.value("nil", 5),
})
Jval.Jtype = Jtype
export type Jtype = JavaEnum.Value

------------------------------------------------------------------------------------------------------------------------
-- JsonMap and JsonArray.

-- Alias class of whatever is used to store json maps (objects).
local JsonMap = setmetatable({}, ArrayMap)
JsonMap.__index = JsonMap
JsonMap.__iter = ArrayMap.__iter
JsonMap.__tostring = ArrayMap.__tostring
Jval.JsonMap = JsonMap

export type JsonMap = any

function JsonMap.new(): JsonMap
	return setmetatable(ArrayMap.new() :: any, JsonMap)
end

-- Puts a value without checking if it's in the map first. This is unsafe, but prevents O(n) put.
function JsonMap.putAdd(self: JsonMap, key: string, value: Jval)
	if self.size == self.capacity then
		self:resize(math.max(8, Num.toInt(Num.f32(self.size * 1.75))))
	end
	local index = self.size
	self.size += 1
	self.keysField[index + 1] = key
	self.valuesField[index + 1] = value
end

-- Alias class of json arrays.
local JsonArray = setmetatable({}, Seq)
JsonArray.__index = JsonArray
JsonArray.__iter = Seq.__iter
JsonArray.__tostring = Seq.__tostring
Jval.JsonArray = JsonArray

export type JsonArray = any

function JsonArray.new(): JsonArray
	return setmetatable(Seq.new() :: any, JsonArray)
end

local function instanceOf(x: any, class: any): boolean
	if type(x) ~= "table" then
		return false
	end
	local mt = getmetatable(x)
	while type(mt) == "table" do
		if rawequal(mt, class) then
			return true
		end
		mt = getmetatable(mt)
	end
	return false
end

------------------------------------------------------------------------------------------------------------------------
-- Values.

-- Java's package-private new Jval(value), for a nil, a string, a boolean, a JsonMap or a JsonArray.
function Jval.new(value: any): Jval
	return setmetatable({ value = value } :: Fields, Jval)
end

local function newNumber(numberType: NumberType, x: number): Jval
	return setmetatable({ value = x, numberType = numberType } :: Fields, Jval)
end

local function newLong(hi: number, lo: number): Jval
	return setmetatable({ value = Long.toNumber(hi, lo), numberType = "long", hi = hi, lo = lo } :: Fields, Jval)
end

local TRUE = Jval.new(true)
local FALSE = Jval.new(false)
local NULL = Jval.new(nil)
Jval.TRUE = TRUE
Jval.FALSE = FALSE
Jval.NULL = NULL

function Jval.newObject(): Jval
	return Jval.new(JsonMap.new())
end

function Jval.newArray(): Jval
	return Jval.new(JsonArray.new())
end

function Jval.getType(self: Jval): Jtype
	local value = self.value
	if self.numberType ~= nil then
		return Jtype.number
	elseif value == nil then
		return Jtype.nil_
	elseif type(value) == "string" then
		return Jtype.string
	elseif type(value) == "boolean" then
		return Jtype.bool
	elseif instanceOf(value, JsonMap) then
		return Jtype.object
	elseif instanceOf(value, JsonArray) then
		return Jtype.array
	end
	return nil :: any
end

-- valueOf(float): a Float.
function Jval.valueOf(value: number): Jval
	return newNumber("float", Num.f32(value))
end

-- valueOf(int): an Integer.
function Jval.valueOfInt(value: number): Jval
	return newNumber("int", value + 0)
end

-- valueOf(long): a Long, as hi, lo.
function Jval.valueOfLong(hi: number, lo: number): Jval
	return newLong(hi, lo)
end

-- valueOf(double): a Double.
function Jval.valueOfDouble(value: number): Jval
	return newNumber("double", value)
end

function Jval.valueOfString(string: string?): Jval
	return if string == nil then NULL else Jval.new(string)
end

function Jval.valueOfBool(value: boolean): Jval
	return if value then TRUE else FALSE
end

function Jval.isObject(self: Jval): boolean
	return instanceOf(self.value, JsonMap)
end

function Jval.isArray(self: Jval): boolean
	return instanceOf(self.value, JsonArray)
end

function Jval.isNumber(self: Jval): boolean
	return self.numberType ~= nil
end

function Jval.isString(self: Jval): boolean
	return type(self.value) == "string"
end

function Jval.isBoolean(self: Jval): boolean
	return type(self.value) == "boolean"
end

function Jval.isTrue(self: Jval): boolean
	return self.value == true
end

function Jval.isFalse(self: Jval): boolean
	return self.value == false
end

function Jval.isNull(self: Jval): boolean
	return self.value == nil
end

local function unsupported(what: string, self: Jval): never
	error(`UnsupportedOperationException: {what}{(self :: any):toString()}`, 0)
end

function Jval.asObject(self: Jval): JsonMap
	if not instanceOf(self.value, JsonMap) then
		return unsupported("Not an object: ", self)
	end
	return self.value
end

function Jval.asArray(self: Jval): JsonArray
	if not instanceOf(self.value, JsonArray) then
		return unsupported("Not an array: ", self)
	end
	return self.value
end

-- The number's Java toString: Integer's, Long's, Float's or Double's.
local function numberString(self: Jval): string
	local numberType = self.numberType
	if numberType == "int" then
		return string.format("%d", self.value)
	elseif numberType == "long" then
		return Long.toDecimal(self.hi :: number, self.lo :: number)
	elseif numberType == "float" then
		return Num.floatToString(self.value)
	end
	return Num.doubleToString(self.value)
end

-- Java's (float) cast of a long: rounded once. A long past 2^53 is first cut to 53 bits with the bits it drops folded
-- into the last (rounding to odd), which then rounds to a float as the whole long would.
local function longToFloat(hi: number, lo: number): number
	local negative = hi >= 0x80000000
	if negative then
		hi, lo = Long.neg(hi, lo)
	end
	local value
	if hi < 0x200000 then
		value = hi * TWO32 + lo
	else
		-- hi has bitLength bits, at least 22 here.
		local bitLength = 22
		while hi >= 2 ^ bitLength do
			bitLength += 1
		end
		local drop = bitLength + 32 - 53
		local dropped = lo % 2 ^ drop
		local kept = lo - dropped
		if dropped ~= 0 then
			kept = bit32.bor(kept, 2 ^ drop)
		end
		value = hi * TWO32 + kept
	end
	value = Num.f32(value)
	return if negative then -value else value
end

-- Number's intValue, longValue (hi, lo), floatValue and doubleValue, for the Number's class.
local function intValue(self: Jval): number
	local numberType = self.numberType
	if numberType == "int" then
		return self.value
	elseif numberType == "long" then
		return Long.toInt(self.hi :: number, self.lo :: number)
	end
	return Num.toInt(self.value)
end

local function longValue(self: Jval): (number, number)
	local numberType = self.numberType
	if numberType == "int" then
		return Long.fromNumber(self.value)
	elseif numberType == "long" then
		return self.hi :: number, self.lo :: number
	end
	return Long.fromDouble(self.value)
end

local function floatValue(self: Jval): number
	if self.numberType == "long" then
		return longToFloat(self.hi :: number, self.lo :: number)
	end
	return Num.f32(self.value)
end

local function doubleValue(self: Jval): number
	return self.value
end

-- shortValue and byteValue: an int's or a long's low bits, or a float's or a double's (int) cast's.
local function narrowValue(self: Jval): number
	if self.numberType == "long" then
		return self.lo :: number
	elseif self.numberType == "int" then
		return self.value
	end
	return Num.toInt(self.value)
end

function Jval.asByte(self: Jval): number
	local value = self.value
	if self.numberType ~= nil then
		return Num.int8(narrowValue(self))
	elseif type(value) == "string" then
		return parseSmall(value, -128, 127)
	end
	return unsupported("Not a number: ", self)
end

function Jval.asShort(self: Jval): number
	local value = self.value
	if self.numberType ~= nil then
		return Num.int16(narrowValue(self))
	elseif type(value) == "string" then
		return parseSmall(value, -32768, 32767)
	end
	return unsupported("Not a number: ", self)
end

function Jval.asInt(self: Jval): number
	local value = self.value
	if self.numberType ~= nil then
		return intValue(self)
	elseif type(value) == "string" then
		return parseInt(value)
	end
	return unsupported("Not a number: ", self)
end

-- asLong(): hi, lo.
function Jval.asLong(self: Jval): (number, number)
	local value = self.value
	if self.numberType ~= nil then
		return longValue(self)
	elseif type(value) == "string" then
		return parseLong(value)
	end
	return unsupported("Not a number: ", self)
end

function Jval.asFloat(self: Jval): number
	local value = self.value
	if self.numberType ~= nil then
		return floatValue(self)
	elseif type(value) == "string" then
		return parseFloating(value, true)
	end
	return unsupported("Not a number: ", self)
end

function Jval.asDouble(self: Jval): number
	local value = self.value
	if self.numberType ~= nil then
		return doubleValue(self)
	elseif type(value) == "string" then
		return parseFloating(value, false)
	end
	return unsupported("Not a number: ", self)
end

-- A string, or a number as its Java toString writes it ("1.0", not Jval's "1").
function Jval.asString(self: Jval): string
	local value = self.value
	if self.numberType ~= nil then
		return numberString(self)
	elseif type(value) ~= "string" then
		return unsupported("Not a string: ", self)
	end
	return value
end

function Jval.asBool(self: Jval): boolean
	local value = self.value
	if type(value) == "boolean" then
		return value
	elseif type(value) == "string" then
		return parseBoolean(value)
	end
	return unsupported("Not a bool: ", self)
end

local function checkName(name: string?)
	if name == nil then
		error("NullPointerException: name is null", 0)
	end
end

function Jval.get(self: Jval, name: string): Jval?
	checkName(name)
	return self:asObject():get(name)
end

-- A new Jval of what Java's add(value) and put(name, Number) box: a string, a boolean, nil, or a number as a Float.
local function boxed(value: any): Jval
	if type(value) == "number" then
		return Jval.valueOf(value)
	end
	return Jval.new(value)
end

-- add(name, val): sets name in this object to val, a Jval or a string (valueOf), or NULL for nil. add(value): adds
-- value to this array, a Jval as it is and anything else in a new Jval (a number as a Float), and returns this.
function Jval.add(self: Jval, ...: any): Jval?
	if select("#", ...) >= 2 then
		local name: string?, val: any = ...
		if type(val) == "string" then
			val = Jval.valueOfString(val)
		end
		checkName(name)
		self:asObject():put(name, if val == nil then NULL else val)
		return nil
	end
	local value = ...
	if getmetatable(value :: any) == Jval then
		self:asArray():add(value)
	else
		local array = self:asArray()
		array:add(boxed(value))
	end
	return self
end

-- add(Number) with an Integer.
function Jval.addInt(self: Jval, value: number): Jval
	self:asArray():add(Jval.valueOfInt(value))
	return self
end

-- add(Number) with a Long, as hi, lo.
function Jval.addLong(self: Jval, hi: number, lo: number): Jval
	self:asArray():add(newLong(hi, lo))
	return self
end

-- add(Number) with a Double.
function Jval.addDouble(self: Jval, value: number): Jval
	self:asArray():add(Jval.valueOfDouble(value))
	return self
end

-- put(name, val): sets name to val, a Jval, a string, a boolean or a number (a Float), unless val is nil. Returns this.
function Jval.put(self: Jval, name: string, val: any): Jval
	if type(val) == "boolean" or type(val) == "number" then
		self:add(name, boxed(val))
	elseif val ~= nil then
		self:add(name, val)
	end
	return self
end

-- put(String, Number) with an Integer.
function Jval.putInt(self: Jval, name: string, val: number?): Jval
	if val ~= nil then
		self:add(name, Jval.valueOfInt(val))
	end
	return self
end

-- put(String, Number) with a Long, as hi, lo.
function Jval.putLong(self: Jval, name: string, hi: number, lo: number): Jval
	self:add(name, newLong(hi, lo))
	return self
end

-- put(String, Number) with a Double.
function Jval.putDouble(self: Jval, name: string, val: number?): Jval
	if val ~= nil then
		self:add(name, Jval.valueOfDouble(val))
	end
	return self
end

function Jval.remove(self: Jval, name: string): Jval?
	checkName(name)
	return self:asObject():removeKey(name)
end

function Jval.has(self: Jval, name: string): boolean
	checkName(name)
	return self:asObject():containsKey(name)
end

function Jval.getInt(self: Jval, name: string, defaultValue: number): number
	local value = self:get(name)
	return if value ~= nil then value:asInt() else defaultValue
end

-- getLong(name, defaultValue): hi, lo, with defaultValue as hi, lo.
function Jval.getLong(self: Jval, name: string, defaultHi: number, defaultLo: number): (number, number)
	local value = self:get(name)
	if value ~= nil then
		return value:asLong()
	end
	return defaultHi, defaultLo
end

function Jval.getFloat(self: Jval, name: string, defaultValue: number): number
	local value = self:get(name)
	return if value ~= nil then value:asFloat() else defaultValue
end

function Jval.getDouble(self: Jval, name: string, defaultValue: number): number
	local value = self:get(name)
	return if value ~= nil then value:asDouble() else defaultValue
end

function Jval.getBool(self: Jval, name: string, defaultValue: boolean): boolean
	local value = self:get(name)
	return if value ~= nil then value:asBool() else defaultValue
end

-- getString(name): getString(name, ""). getString(name, defaultValue): the value as a string, or defaultValue when
-- there is none or it is null.
function Jval.getString(self: Jval, name: string, ...: string?): string?
	local defaultValue = if select("#", ...) == 0 then "" else ...
	local value = self:get(name)
	return if value ~= nil and not value:isNull() then value:asString() else defaultValue
end

function Jval.equals(self: Jval, object: any): boolean
	if object == nil or getmetatable(object) ~= Jval then
		return false
	end
	local other = object :: Jval
	local numberType = self.numberType
	if numberType ~= other.numberType then
		return false
	elseif numberType == "long" then
		return self.hi == other.hi and self.lo == other.lo
	elseif numberType ~= nil then
		-- Integer's, Float's and Double's equals: NaN equals NaN, and 0 is not -0.
		local a, b = self.value, other.value
		if a ~= a then
			return b ~= b
		end
		return a == b and (a ~= 0 or 1 / a == 1 / b)
	end
	local a, b = self.value, other.value
	return (a == nil and b == nil) or (b ~= nil and a ~= nil and Obj.equals(a, b))
end

------------------------------------------------------------------------------------------------------------------------
-- The parser.

local JsonParseException = {}
JsonParseException.__index = JsonParseException
Jval.JsonParseException = JsonParseException

export type JsonParseException = typeof(setmetatable(
	{} :: { message: string, offset: number, line: number, column: number },
	JsonParseException
))

-- An unchecked exception to indicate that an input does not qualify as valid JSON.
function JsonParseException.new(message: string, offset: number, line: number, column: number): JsonParseException
	return setmetatable(
		{ message = `{message} at {line}:{column}`, offset = offset, line = line, column = column },
		JsonParseException
	)
end

function JsonParseException.getMessage(self: JsonParseException): string
	return self.message
end

function JsonParseException.toString(self: JsonParseException): string
	return `JsonParseException: {self.message}`
end

JsonParseException.__tostring = JsonParseException.toString

local Hwriter = {}
Jval.Hwriter = Hwriter
local Jwriter = {}
Jval.Jwriter = Jwriter

local Hparser = {}
Hparser.__index = Hparser
Jval.Hparser = Hparser

type Parser = {
	buffer: { number },
	text: string?,
	index: number,
	bufferLength: number,
	line: number,
	lineOffset: number,
	current: number,
	captureBuffer: { number }?,
	captureStart: number,
	rawStart: number,
	escaped: boolean,
	isArray: boolean,
}

-- A parser of units, the text's chars. text, when given, is the same text in ASCII, which substrings are cut from.
function Hparser.new(units: { number }, text: string?): any
	local self = setmetatable(
		{
			buffer = units,
			text = text,
			bufferLength = #units,
			index = 0,
			line = 1,
			lineOffset = 0,
			current = 0,
			captureBuffer = nil,
			captureStart = 0,
			rawStart = 0,
			escaped = false,
			isArray = false,
		} :: Parser,
		Hparser
	)
	self:reset()
	return self
end

function Hparser.isWhiteSpace(ch: number): boolean
	return ch == SPACE or ch == TAB or ch == LF or ch == CR
end

local isWhiteSpace = Hparser.isWhiteSpace

function Hparser.reset(self: any)
	self.index = 0
	self.lineOffset = 0
	self.current = 0
	self.line = 1
	self.captureBuffer = nil
	self.escaped = false
end

-- The Java String of the buffer's chars from from up to to.
function Hparser.substring(self: any, from: number, to: number): string
	local text = self.text
	if text ~= nil then
		return string.sub(text, from + 1, to)
	end
	return fromUnits(self.buffer, from, to)
end

function Hparser.parse(self: any): Jval
	-- braces for the root object are optional

	self:read()
	self:skipWhiteSpace()

	local current = self.current
	if current == LBRACKET or current == LBRACE then
		return self:checkTrailing(self:readValue())
	end
	-- assume we have a root object without braces
	local ok, result = pcall(function()
		return self:checkTrailing(self:readObject(true))
	end)
	if ok then
		return result
	end
	local exception = result
	-- test if we are dealing with a single JSON value instead (true/false/null/num/"")
	self:reset()
	self:read()
	self:skipWhiteSpace()
	local ok2, result2 = pcall(function()
		return self:checkTrailing(self:readValue())
	end)
	if ok2 then
		return result2
	end
	error(exception, 0) -- throw original error
end

function Hparser.checkTrailing(self: any, v: Jval): Jval
	self:skipWhiteSpace()
	if not self:isEndOfText() then
		error(self:error(`Extra characters in input: {self.current}`), 0)
	end
	return v
end

function Hparser.readValue(self: any): Jval
	local current = self.current
	if current == APOS or current == QUOTE then
		return self:readString()
	elseif current == LBRACKET then
		return self:readArray()
	elseif current == LBRACE then
		return self:readObject(false)
	end
	return self:readTfnns()
end

-- Matches String.trim()'s definition (chars <= 0x20), used where the original relied on .trim().
local function isTrimChar(c: number): boolean
	return c <= SPACE
end

function Hparser.regionMatches(self: any, off: number, kw: string): boolean
	local buffer = self.buffer
	for i = 1, #kw do
		if buffer[off + i] ~= string.byte(kw, i) then
			return false
		end
	end
	return true
end

function Hparser.readTfnns(self: any): Jval
	local start = self.index - 1
	local first = self.current
	if Hwriter.isPunctuatorChar(first) then
		error(
			self:error(
				`Found a punctuator character '{utf8.char(first)}' when expecting a quoteless string (check your syntax)`
			),
			0
		)
	end

	local buffer = self.buffer
	while true do
		self:read()
		local current = self.current
		local isComment = current == HASH or (current == SLASH and (self:peek() == SLASH or self:peek() == STAR))
		local isEol = current < 0
			or current == CR
			or current == LF
			or (current == COMMA and self.isArray)
			or current == RBRACKET
			or current == RBRACE
			or isComment
		if isEol or current == COMMA then
			-- position of the stopping char, not yet part of the value
			local stop = if current < 0 then self.index else self.index - 1

			if first == LOWER_F or first == LOWER_N or first == LOWER_T then
				local s, e = start, stop
				while s < e and isTrimChar(buffer[s + 1]) do
					s += 1
				end
				while e > s and isTrimChar(buffer[e]) do
					e -= 1
				end
				local len = e - s
				if len == 5 and self:regionMatches(s, "false") then
					return FALSE
				end
				if len == 4 and self:regionMatches(s, "null") then
					return NULL
				end
				if len == 4 and self:regionMatches(s, "true") then
					return TRUE
				end
			elseif first == MINUS or first >= ZERO and first <= NINE then
				local n = Hparser.tryParseNumber(buffer, start, stop, false)
				if n ~= nil then
					return n
				end
			end
			if isEol then
				local finish = stop
				-- remove trailing comma
				if finish > start and buffer[finish] == COMMA then
					finish -= 1
				end
				-- trim like String.trim() (<= 0x20), matching original .trim() behavior
				local s, e = start, finish
				while s < e and isTrimChar(buffer[s + 1]) do
					s += 1
				end
				while e > s and isTrimChar(buffer[e]) do
					e -= 1
				end
				return Jval.new(self:substring(s, e))
			end
		end
	end
end

local function isDigit(ch: number): boolean
	return ch >= ZERO and ch <= NINE
end

-- Java's two tryParseNumber, on buf's chars from from up to to (a char[] and its range, or a StringBuilder's chars,
-- all of them): a number in JSON's syntax, maybe followed by whitespace and, if stopAtNext, by what ends a value;
-- a Long if it has no point or exponent and fits, else a Double. nil if it isn't one.
function Hparser.tryParseNumber(buf: { number }, from: number, to: number, stopAtNext: boolean): Jval?
	local idx, len = from, to
	if idx < len and buf[idx + 1] == MINUS then
		idx += 1
	end

	if idx >= len then
		return nil
	end
	local first = buf[idx + 1]
	idx += 1
	if not isDigit(first) then
		return nil
	end

	if first == ZERO and idx < len and isDigit(buf[idx + 1]) then
		return nil -- leading zero is not allowed
	end

	while idx < len and isDigit(buf[idx + 1]) do
		idx += 1
	end

	-- frac
	if idx < len and buf[idx + 1] == DOT then
		idx += 1
		if idx >= len then
			return nil
		end
		local digit = buf[idx + 1]
		idx += 1
		if not isDigit(digit) then
			return nil
		end
		while idx < len and isDigit(buf[idx + 1]) do
			idx += 1
		end
	end

	-- exp
	if idx < len and (buf[idx + 1] == LOWER_E or buf[idx + 1] == UPPER_E) then
		idx += 1
		if idx < len and (buf[idx + 1] == PLUS or buf[idx + 1] == MINUS) then
			idx += 1
		end
		if idx >= len then
			return nil
		end
		local digit = buf[idx + 1]
		idx += 1
		if not isDigit(digit) then
			return nil
		end
		while idx < len and isDigit(buf[idx + 1]) do
			idx += 1
		end
	end

	local last = idx
	while idx < len and isWhiteSpace(buf[idx + 1]) do
		idx += 1
	end

	local foundStop = false
	if idx < len and stopAtNext then
		local ch = buf[idx + 1]
		if
			ch == COMMA
			or ch == RBRACE
			or ch == RBRACKET
			or ch == HASH
			or ch == SLASH and (len > idx + 1 and (buf[idx + 2] == SLASH or buf[idx + 2] == STAR))
		then
			foundStop = true
		end
	end

	if idx < len and not foundStop then
		return nil
	end

	local isDecimal = false
	for i = from, last - 1 do
		local c = buf[i + 1]
		if c == DOT or c == LOWER_E or c == UPPER_E then
			isDecimal = true
			break
		end
	end

	if not isDecimal then
		local hi, lo = parseLongUnits(buf, from, last)
		if hi ~= nil and lo ~= nil then
			return newLong(hi, lo)
		end
	end

	-- The text is all ASCII digits, signs, points and exponents, which tonumber reads as Java's parseDouble does.
	local chunks = {}
	for i = from + 1, last, 4096 do
		table.insert(chunks, string.char(table.unpack(buf, i, math.min(i + 4095, last))))
	end
	return newNumber("double", tonumber(table.concat(chunks)) :: number)
end

function Hparser.readArray(self: any): Jval
	self.isArray = true
	self:read()
	local array = JsonArray.new()
	self:skipWhiteSpace()
	if self:readIf(RBRACKET) then
		return Jval.new(array)
	end
	while true do
		self:skipWhiteSpace()
		array:add(self:readValue())
		self:skipWhiteSpace()
		if self:readIf(COMMA) then
			self:skipWhiteSpace() -- , is optional
		end
		if self:readIf(RBRACKET) then
			break
		elseif self:isEndOfText() then
			error(self:error("End of input while parsing an array (did you forget a closing ']'?)"), 0)
		end
	end
	self.isArray = false
	return Jval.new(array)
end

function Hparser.readObject(self: any, objectWithoutBraces: boolean): Jval
	if not objectWithoutBraces then
		self:read()
	end
	local object = JsonMap.new()
	self:skipWhiteSpace()
	while true do
		if objectWithoutBraces then
			if self:isEndOfText() then
				break
			end
		else
			if self:isEndOfText() then
				error(self:error("End of input while parsing an object (did you forget a closing '}'?)"), 0)
			end
			if self:readIf(RBRACE) then
				break
			end
		end
		local name = self:readName()
		self:skipWhiteSpace()
		if not self:readIf(COLON) then
			error(self:expected("':'"), 0)
		end
		self:skipWhiteSpace()
		object:putAdd(name, self:readValue())
		self:skipWhiteSpace()
		if self:readIf(COMMA) then
			self:skipWhiteSpace() -- , is optional
		end
	end
	return Jval.new(object)
end

function Hparser.readName(self: any): string
	local current = self.current
	if current == QUOTE or current == APOS then
		return self:readStringInternal(false)
	end

	local name: { number } = {}
	local space, start = -1, self.index
	while true do
		current = self.current
		if current == COLON then
			if #name == 0 then
				error(self:error("Found ':' but no key name (for an empty key name use quotes)"), 0)
			elseif space >= 0 and space ~= #name then
				self.index = start + space
				error(self:error("Found whitespace in your key name (use quotes to include)"), 0)
			end
			return fromUnits(name, 0, #name)
		elseif isWhiteSpace(current) then
			if space < 0 then
				space = #name
			end
		elseif current < SPACE then
			error(self:error("Name is not closed"), 0)
		elseif Hwriter.isPunctuatorChar(current) then
			error(
				self:error(
					`Found '{utf8.char(current)}' where a key name was expected (check your syntax or use quotes if the key name includes \{\}[],: or whitespace)`
				),
				0
			)
		else
			table.insert(name, current)
		end
		self:read()
	end
end

function Hparser.readMlString(self: any): string
	-- Parse a multiline string value.
	local sb: { number } = {}
	local triple = 0

	-- we are at '''
	local indent = self.index - self.lineOffset - 4

	-- skip white/to (newline)
	while isWhiteSpace(self.current) and self.current ~= LF do
		self:read()
	end
	if self.current == LF then
		self:read()
		self:skipIndent(indent)
	end

	-- When parsing for string values, we must look for " and \ characters.
	while true do
		local current = self.current
		if current < 0 then
			error(self:error("Bad multiline string"), 0)
		elseif current == APOS then
			triple += 1
			self:read()
			if triple == 3 then
				local length = #sb
				if length == 0 then
					-- Java's sb.charAt(-1).
					error("StringIndexOutOfBoundsException: Index -1 out of bounds for length 0", 0)
				end
				if sb[length] == LF then
					sb[length] = nil
				end
				return fromUnits(sb, 0, #sb)
			else
				continue
			end
		else
			while triple > 0 do
				table.insert(sb, APOS)
				triple -= 1
			end
		end
		if current == LF then
			table.insert(sb, LF)
			self:read()
			self:skipIndent(indent)
		else
			if current ~= CR then
				table.insert(sb, current)
			end
			self:read()
		end
	end
end

function Hparser.skipIndent(self: any, indent: number)
	while indent > 0 do
		indent -= 1
		if isWhiteSpace(self.current) and self.current ~= LF then
			self:read()
		else
			break
		end
	end
end

function Hparser.readString(self: any): Jval
	return Jval.new(self:readStringInternal(true))
end

function Hparser.readStringInternal(self: any, allowML: boolean): string
	-- callees make sure that (current=='"' || current=='\'')
	local exitCh = self.current
	self:read()
	self:startCapture()
	while self.current >= 0 and self.current ~= exitCh do
		if self.current == BACKSLASH then
			self:readEscape()
		else
			self:read()
		end
	end
	local string = self:endCapture()
	self:read()

	if allowML and exitCh == APOS and self.current == APOS and string == "" then
		-- ''' indicates a multiline string
		self:read()
		return self:readMlString()
	end
	return string
end

function Hparser.startCapture(self: any)
	self.captureStart = self.index - 1 -- current already holds buffer[index-1]
	self.rawStart = self.captureStart
	self.escaped = false
end

local function appendRange(sb: { number }, buffer: { number }, from: number, count: number)
	table.move(buffer, from + 1, from + count, #sb + 1, sb)
end

function Hparser.readEscape(self: any)
	-- flush the raw (unescaped) run seen so far, up to this backslash
	local backslashPos = self.index - 1
	if self.captureBuffer == nil then
		self.captureBuffer = {}
	end
	local captureBuffer = self.captureBuffer :: { number }
	appendRange(captureBuffer, self.buffer, self.rawStart, backslashPos - self.rawStart)
	self.escaped = true

	self:read() -- consume '\', current -> escape designator
	local current = self.current
	if current == QUOTE or current == APOS or current == HASH or current == SLASH or current == BACKSLASH then
		table.insert(captureBuffer, current)
	elseif current == LOWER_B then
		table.insert(captureBuffer, BS)
	elseif current == LOWER_F then
		table.insert(captureBuffer, FF)
	elseif current == LOWER_N then
		table.insert(captureBuffer, LF)
	elseif current == LOWER_R then
		table.insert(captureBuffer, CR)
	elseif current == LOWER_T then
		table.insert(captureBuffer, TAB)
	elseif current == LOWER_U then
		local hexChars = {}
		for i = 1, 4 do
			self:read()
			if not self:isHexDigit() then
				error(self:expected("hexadecimal digit"), 0)
			end
			hexChars[i] = string.char(self.current)
		end
		table.insert(captureBuffer, tonumber(table.concat(hexChars), 16) :: number)
	else
		error(self:expected("valid escape sequence"), 0)
	end
	self:read() -- advance past the escape sequence
	self.rawStart = self.index - 1 -- next raw run starts here
end

function Hparser.endCapture(self: any): string
	local finish = self.index - 1 -- current is exitCh (or -1 on unterminated input, pre-existing edge case)
	if self.escaped then
		local captureBuffer = self.captureBuffer :: { number }
		appendRange(captureBuffer, self.buffer, self.rawStart, finish - self.rawStart)
		local result = fromUnits(captureBuffer, 0, #captureBuffer)
		table.clear(captureBuffer) -- reuse the builder for the next escaped string, if any
		return result
	end
	return self:substring(self.captureStart, finish) -- single copy, common case
end

-- tryParseNumber(String value): the StringBuilder form, stopping at what ends a value.
function Hparser.tryParseNumberString(value: string): Jval?
	local units = toUnits(value)
	return Hparser.tryParseNumber(units, 0, #units, true)
end

function Hparser.readIf(self: any, ch: number): boolean
	if self.current ~= ch then
		return false
	end
	self:read()
	return true
end

function Hparser.skipWhiteSpace(self: any)
	while not self:isEndOfText() do
		while isWhiteSpace(self.current) do
			self:read()
		end
		local current = self.current
		if current == HASH or current == SLASH and self:peek() == SLASH then
			repeat
				self:read()
			until not (self.current >= 0 and self.current ~= LF)
		elseif current == SLASH and self:peek() == STAR then
			self:read()
			repeat
				self:read()
			until not (self.current >= 0 and not (self.current == STAR and self:peek() == SLASH))
			self:read()
			self:read()
		else
			break
		end
	end
end

function Hparser.read(self: any)
	if self.current == LF then
		self.line += 1
		self.lineOffset = self.index
	end
	local index = self.index
	if index < self.bufferLength then
		self.current = self.buffer[index + 1]
		self.index = index + 1
	else
		self.current = -1
	end
end

-- peek(idx): the char idx past the next one to read, or -1 past the end. peek(): peek(0).
function Hparser.peek(self: any, idx: number?): number
	local p = self.index + (idx or 0)
	return if p < self.bufferLength then self.buffer[p + 1] else -1
end

function Hparser.expected(self: any, expected: string): JsonParseException
	if self:isEndOfText() then
		return self:error("Unexpected end of input")
	end
	return self:error(`Expected {expected}`)
end

function Hparser.error(self: any, message: string): JsonParseException
	local column = self.index - self.lineOffset
	local offset = if self:isEndOfText() then self.index else self.index - 1
	return JsonParseException.new(message, offset, self.line, column - 1)
end

function Hparser.isHexDigit(self: any): boolean
	local current = self.current
	return current >= ZERO and current <= NINE
		or current >= LOWER_A and current <= LOWER_F
		or current >= UPPER_A and current <= UPPER_F
end

function Hparser.isEndOfText(self: any): boolean
	return self.current == -1
end

------------------------------------------------------------------------------------------------------------------------
-- Reading.

-- Java's UTF-8 decoder, as InputStreamReader runs it with the default charset (UTF-8 since Java 18): bytes to chars,
-- each malformed sequence replaced by one U+FFFD, over as many bytes as Java's decoder takes for it.
local REPLACEMENT = 0xfffd

local function decodeUtf8(bytes: buffer): { number }
	local units: { number } = {}
	local n = buffer.len(bytes)
	local sp = 0
	local function at(i: number): number
		return buffer.readu8(bytes, i)
	end
	local function notCont(b: number): boolean
		return bit32.band(b, 0xc0) ~= 0x80
	end
	while sp < n do
		local b1 = at(sp)
		local remaining = n - sp
		if b1 < 0x80 then
			table.insert(units, b1)
			sp += 1
		elseif b1 >= 0xc2 and b1 < 0xe0 then
			if remaining < 2 then
				table.insert(units, REPLACEMENT)
				sp = n
			elseif notCont(at(sp + 1)) then
				table.insert(units, REPLACEMENT)
				sp += 1
			else
				table.insert(units, bit32.lshift(bit32.band(b1, 0x1f), 6) + bit32.band(at(sp + 1), 0x3f))
				sp += 2
			end
		elseif b1 >= 0xe0 and b1 < 0xf0 then
			local function malformed3_2(b2: number): boolean
				return (b1 == 0xe0 and bit32.band(b2, 0xe0) == 0x80) or notCont(b2)
			end
			if remaining < 3 then
				table.insert(units, REPLACEMENT)
				if remaining > 1 and malformed3_2(at(sp + 1)) then
					sp += 1
				else
					sp = n
				end
			else
				local b2, b3 = at(sp + 1), at(sp + 2)
				if malformed3_2(b2) then
					table.insert(units, REPLACEMENT)
					sp += 1
				elseif notCont(b3) then
					table.insert(units, REPLACEMENT)
					sp += 2
				else
					local c = bit32.band(b1, 0x0f) * 4096 + bit32.band(b2, 0x3f) * 64 + bit32.band(b3, 0x3f)
					if c >= 0xd800 and c < 0xe000 then
						table.insert(units, REPLACEMENT)
						sp += 3
					else
						table.insert(units, c)
						sp += 3
					end
				end
			end
		elseif b1 >= 0xf0 and b1 < 0xf8 then
			local function malformed4_2(b2: number): boolean
				return (b1 == 0xf0 and (b2 < 0x90 or b2 > 0xbf))
					or (b1 == 0xf4 and bit32.band(b2, 0xf0) ~= 0x80)
					or notCont(b2)
			end
			if remaining < 4 then
				table.insert(units, REPLACEMENT)
				if b1 > 0xf4 or remaining > 1 and malformed4_2(at(sp + 1)) then
					sp += 1
				elseif remaining > 2 and notCont(at(sp + 2)) then
					sp += 2
				else
					sp = n
				end
			else
				local b2, b3, b4 = at(sp + 1), at(sp + 2), at(sp + 3)
				local uc = bit32.band(b1, 0x07) * 262144
					+ bit32.band(b2, 0x3f) * 4096
					+ bit32.band(b3, 0x3f) * 64
					+ bit32.band(b4, 0x3f)
				if notCont(b2) or notCont(b3) or notCont(b4) or uc < 0x10000 or uc > 0x10ffff then
					table.insert(units, REPLACEMENT)
					if b1 > 0xf4 or malformed4_2(b2) then
						sp += 1
					elseif notCont(b3) then
						sp += 2
					else
						sp += 3
					end
				else
					uc -= 0x10000
					table.insert(units, 0xd800 + uc // 0x400)
					table.insert(units, 0xdc00 + uc % 0x400)
					sp += 4
				end
			end
		else
			table.insert(units, REPLACEMENT)
			sp += 1
		end
	end
	return units
end

Jval.decodeUtf8 = decodeUtf8

-- read(text): reads a Hjson value from the given string (Java's read(String), and read(Reader) on the Reader's
-- text). read(bytes): from a buffer of UTF-8 (Java's read(byte[])).
function Jval.read(input: string | buffer): Jval
	if type(input) == "string" then
		if isAscii(input) then
			return Hparser.new(toUnits(input), input):parse()
		end
		return Hparser.new(toUnits(input)):parse()
	end
	return Hparser.new(decodeUtf8(input)):parse()
end

------------------------------------------------------------------------------------------------------------------------
-- Writing.

local function write(tw: { string }, s: string)
	table.insert(tw, s)
end

function Hwriter.nl(tw: { string }, level: number)
	write(tw, "\n")
	for _ = 1, level do
		write(tw, "  ")
	end
end

-- Hwriter.save(value, tw, level, separator, noIndent): value as Hjson, at level (-1 for the root, whose braces are
-- left out).
function Hwriter.save(value: Jval?, tw: { string }, level: number, separator: string, noIndent: boolean)
	if value == nil then
		write(tw, separator)
		write(tw, "null")
		return
	end

	local valueType = value:getType()
	if valueType == Jtype.object then
		local obj = value:asObject()
		if not noIndent then
			write(tw, " ")
		end
		if level >= 0 then
			write(tw, "{")
		end
		local index = 0

		for _, pair in obj do
			local first = index == 0
			index += 1
			if not (first and level < 0) then
				Hwriter.nl(tw, level + 1)
			end
			write(tw, Hwriter.escapeName(pair.key))
			write(tw, ":")
			Hwriter.save(pair.value, tw, level + 1, " ", false)
		end

		if obj.size > 0 then
			Hwriter.nl(tw, level)
		end
		if level >= 0 then
			write(tw, "}")
		end
	elseif valueType == Jtype.array then
		local arr = value:asArray()
		local n = arr.size
		if not noIndent then
			write(tw, " ")
		end
		write(tw, "[")
		for i = 0, n - 1 do
			Hwriter.nl(tw, level + 1)
			Hwriter.save(arr:get(i), tw, level + 1, "", true)
		end
		if n > 0 then
			Hwriter.nl(tw, level)
		end
		write(tw, "]")
	elseif valueType == Jtype.bool then
		write(tw, separator)
		write(tw, if value:isTrue() then "true" else "false")
	elseif valueType == Jtype.string then
		Hwriter.writeString(value:asString(), tw, level, separator)
	else
		write(tw, separator)
		write(tw, value:toString())
	end
end

-- Every char these look for is ASCII, and UTF-8 writes every other char with bytes above 0x7f, so they read the
-- string's bytes where Java reads its chars: a byte matches exactly where a char would.

function Hwriter.escapeName(name: string): string
	if #name == 0 or Hwriter.needsEscapeName(name) then
		return `"{Jwriter.escapeString(name)}"`
	end
	return name
end

function Hwriter.needsEscapeName(name: string): boolean
	return string.find(name, "[,{%[}%]:\"' \t\n\v\f\r]") ~= nil or string.find(name, "/[/*]") ~= nil
end

function Hwriter.writeString(value: string, tw: { string }, level: number, separator: string)
	local len = #value
	if len == 0 then
		write(tw, separator)
		write(tw, '""')
		return
	end

	local left, right = string.byte(value, 1), string.byte(value, len)
	local left1 = if len > 1 then string.byte(value, 2) else 0

	if
		isWhiteSpace(left)
		or isWhiteSpace(right)
		or left == QUOTE
		or left == APOS
		or left == HASH
		or left == SLASH and (left1 == STAR or left1 == SLASH)
		or Hwriter.isPunctuatorChar(left)
		or Hwriter.startsWithKeyword(value)
		or Hparser.tryParseNumberString(value) ~= nil
		or Hwriter.containsQuoteChar(value)
	then
		local noEscape, noEscapeML, allWhite = true, true, true
		for i = 1, len do
			if not (noEscape or noEscapeML or allWhite) then
				break
			end
			local ch = string.byte(value, i)
			if noEscape and Hwriter.needsEscape(ch) then
				noEscape = false
			end
			if noEscapeML and Hwriter.needsEscapeML(ch) then
				noEscapeML = false
			end
			if allWhite and not isWhiteSpace(ch) then
				allWhite = false
			end
		end

		if noEscape then
			write(tw, separator)
			write(tw, '"')
			write(tw, value)
			write(tw, '"')
			return
		end

		if noEscapeML and not allWhite and not string.find(value, "'''", 1, true) then
			Hwriter.writeMLString(value, tw, level, separator)
		else
			write(tw, separator)
			write(tw, '"')
			write(tw, Jwriter.escapeString(value) :: string)
			write(tw, '"')
		end
	else
		write(tw, separator)
		write(tw, value)
	end
end

function Hwriter.containsQuoteChar(value: string): boolean
	return string.find(value, "[\t\f\b\n\r%]%[,]") ~= nil
end

function Hwriter.writeMLString(value: string, tw: { string }, level: number, separator: string)
	local lines = string.split((string.gsub(value, "\r", "")), "\n")

	if #lines == 1 then
		write(tw, separator .. "'''")
		write(tw, lines[1])
		write(tw, "'''")
	else
		level += 1
		Hwriter.nl(tw, level)
		write(tw, "'''")

		for _, line in lines do
			Hwriter.nl(tw, if #line > 0 then level else 0)
			write(tw, line)
		end
		Hwriter.nl(tw, level)
		write(tw, "'''")
	end
end

-- Whether text is true, false or null, then maybe whitespace and what ends a value.
function Hwriter.startsWithKeyword(text: string): boolean
	local p
	if string.sub(text, 1, 4) == "true" or string.sub(text, 1, 4) == "null" then
		p = 4
	elseif string.sub(text, 1, 5) == "false" then
		p = 5
	else
		return false
	end
	local len = #text
	while p < len and isWhiteSpace(string.byte(text, p + 1)) do
		p += 1
	end
	if p == len then
		return true
	end
	local ch = string.byte(text, p + 1)
	return ch == COMMA
		or ch == RBRACE
		or ch == RBRACKET
		or ch == HASH
		or ch == SLASH and (len > p + 1 and (string.byte(text, p + 2) == SLASH or string.byte(text, p + 2) == STAR))
end

function Hwriter.isPunctuatorChar(c: number): boolean
	return c == LBRACE or c == RBRACE or c == LBRACKET or c == RBRACKET or c == COMMA or c == COLON
end

function Hwriter.needsQuotes(c: number): boolean
	return c == TAB or c == FF or c == BS or c == LF or c == CR or c == RBRACKET or c == LBRACKET or c == COMMA
end

function Hwriter.needsEscape(c: number): boolean
	return c == QUOTE or c == BACKSLASH or Hwriter.needsQuotes(c)
end

function Hwriter.needsEscapeML(c: number): boolean
	if c == LF or c == CR or c == TAB then
		return false
	end
	return Hwriter.needsQuotes(c)
end

function Jwriter.nl(tw: { string }, level: number)
	write(tw, "\n")
	for _ = 1, level do
		write(tw, "  ")
	end
end

-- Jwriter.save(value, format, includeQuotes, tw, level): value as JSON, indented if format, its names and strings
-- quoted if includeQuotes.
function Jwriter.save(value: Jval, format: boolean, includeQuotes: boolean, tw: { string }, level: number)
	local following = false
	local valueType = value:getType()
	if valueType == Jtype.object then
		local obj = value:asObject()
		write(tw, "{")
		for _, pair in obj do
			if following then
				write(tw, ",")
			end
			if format then
				Jwriter.nl(tw, level + 1)
			end
			if includeQuotes then
				write(tw, '"')
				write(tw, Jwriter.escapeString(pair.key) :: string)
				write(tw, '":')
			else
				write(tw, Hwriter.escapeName(pair.key))
				write(tw, ":")
			end

			local v = pair.value
			local vType = v:getType()
			if format and vType ~= Jtype.array and vType ~= Jtype.object then
				write(tw, " ")
			end
			Jwriter.save(v, format, includeQuotes, tw, level + 1)
			following = true
		end
		if following and format then
			Jwriter.nl(tw, level)
		end
		write(tw, "}")
	elseif valueType == Jtype.array then
		local arr = value:asArray()
		local n = arr.size
		write(tw, "[")
		for i = 0, n - 1 do
			if following then
				write(tw, ",")
			end
			local v = arr:get(i)
			local vType = v:getType()
			if vType ~= Jtype.array and format then
				Jwriter.nl(tw, level + 1)
			end
			Jwriter.save(v, format, includeQuotes, tw, level + 1)
			following = true
		end
		if following and format then
			Jwriter.nl(tw, level)
		end
		write(tw, "]")
	elseif valueType == Jtype.bool then
		write(tw, if value:isTrue() then "true" else "false")
	elseif valueType == Jtype.string then
		if includeQuotes then
			write(tw, '"')
			write(tw, Jwriter.escapeString(value:asString()) :: string)
			write(tw, '"')
		else
			write(tw, Hwriter.escapeName(value:asString()))
		end
	else
		write(tw, value:toString())
	end
end

local ESCAPED: { [string]: string } = {
	['"'] = '\\"',
	["\t"] = "\\t",
	["\n"] = "\\n",
	["\r"] = "\\r",
	["\f"] = "\\f",
	["\b"] = "\\b",
	["\\"] = "\\\\",
}

function Jwriter.escapeString(src: string?): string?
	if src == nil then
		return nil
	end
	return (string.gsub(src, '["\t\n\r\f\b\\]', ESCAPED))
end

-- Writes this value in format (plain by default) and hands the text to writer.
function Jval.writeTo(self: Jval, writer: (string) -> (), format: Jformat?)
	local tw: { string } = {}
	local chosen = format or Jformat.plain
	if chosen == Jformat.plain then
		Jwriter.save(self, false, true, tw, 0)
	elseif chosen == Jformat.minimal then
		Jwriter.save(self, false, false, tw, 0)
	elseif chosen == Jformat.formatted then
		Jwriter.save(self, true, true, tw, 0)
	elseif chosen == Jformat.hjson then
		Hwriter.save(self, tw, -1, "", true)
	end
	writer(table.concat(tw))
end

-- toString(): the JSON string for this value in its minimal form, without any additional whitespace: a number as
-- Java writes it without a trailing ".0" and with e for E, a string as it is. toString(format): the JSON or Hjson
-- string for this value in that format.
function Jval.toString(self: Jval, format: Jformat?): string
	if format == nil then
		local valueType = self:getType()
		if valueType == Jtype.nil_ then
			return "null"
		elseif valueType == Jtype.number then
			local s = numberString(self)
			if string.sub(s, -2) == ".0" then
				s = string.sub(s, 1, -3)
			end
			return (string.gsub(s, "E", "e"))
		elseif valueType == Jtype.string then
			return self.value
		elseif valueType == Jtype.bool then
			return if self.value then "true" else "false"
		end
		format = Jformat.plain
	end
	local text = ""
	self:writeTo(function(s: string)
		text = s
	end, format)
	return text
end

Jval.__tostring = function(self: Jval): string
	return self:toString()
end

return Jval
