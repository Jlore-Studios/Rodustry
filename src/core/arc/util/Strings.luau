--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/Strings.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: partial: the number parsers and their canParse checks.
--
-- Arc's string utilities. So far this has the parsers, which never throw on bad text: parseInt, parseLong, parseDouble
-- and parseFloat, each returning a default where the text isn't a number, and canParseInt, canParsePositiveInt,
-- canParseFloat and canParsePositiveFloat.
--
-- The translation:
-- - A string is read as Java holds it, as UTF-16 code units (Obj.utf16): start and end count those, from 0, and a
--   digit is whatever Java's Character.digit takes (src/core/java/Character.luau), Unicode's other digits among them.
--   A range past the string's end errors, as Java's charAt does.
-- - Java's overloads by arity are one function each: parseInt(s), parseInt(s, defaultValue), parseInt(s, radix,
--   defaultValue) and parseInt(s, radix, defaultValue, start, end); parseLong(s, default), parseLong(s, radix,
--   default) and parseLong(s, radix, start, end, default), whose default and result are longs (hi, lo; Long.luau);
--   parseFloat(s) and parseFloat(s, defaultValue).
-- - The parsers work in Java's int and long arithmetic step for step: the long ones through Long, so a long's 64 bits
--   are exact, and parseDouble rounds where Java's long-to-double conversions do.
--
-- Not yet ported: sha256, formatByteCount, bytesToHex, getFileExtension, getFileName, getFileNameWithoutExtension,
-- matches, count, truncate, getCauses, getSimpleMessage, getSimpleMessages, getFinalMessage, getFinalCause,
-- getStackTrace, neatError, stripColors, stripGlyphs, sanitizeFilename, isSafeFilename, encode, format, join,
-- levenshtein, biasedLevenshtein, animated, kebabToCamel, camelToKebab, capitalize, insertSpaces, camelize,
-- parseColor, parseColorOrNull, autoFixed, fixed, fixedBuilder, formatMillis, replace, sanitizeVersion,
-- checkNewerSemver, deflate, undeflate, and the utf8 and ascii charsets. Calling one errors: it isn't there.
local Character = require("../../java/Character")
local Long = require("../../java/Long")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")

local Strings = {}

local INT_MIN = -2147483648
local INT_MAX = 2147483647
-- Long.MIN_VALUE and Long.MAX_VALUE, hi and lo.
local LONG_MIN_HI, LONG_MIN_LO = 0x80000000, 0
local LONG_MAX_HI, LONG_MAX_LO = 0x7fffffff, 0xffffffff

local CHAR_PLUS, CHAR_MINUS, CHAR_DOT = 43, 45, 46
local CHAR_0, CHAR_9 = 48, 57
local CHAR_UPPER_E, CHAR_LOWER_E, CHAR_UPPER_F, CHAR_LOWER_F = 69, 101, 70, 102

-- (-Integer.MAX_VALUE) / 36, in Java's truncating division.
local LIMIT_FOR_MAX_RADIX = Num.idiv(-INT_MAX, 36)

-- A Java String's chars: its UTF-16 code units.
local function chars(s: string): { number }
	if Obj.isAscii(s) then
		local units = table.create(#s)
		for i = 1, #s do
			units[i] = string.byte(s, i)
		end
		return units
	end
	return Obj.utf16(s)
end

-- Java's s.charAt(i), which throws past either end.
local function charAt(units: { number }, i: number): number
	if i < 0 or i >= #units then
		error(`StringIndexOutOfBoundsException: Index {i} out of bounds for length {#units}`, 3)
	end
	return units[i + 1]
end

local function isLongMin(hi: number, lo: number): boolean
	return hi == LONG_MIN_HI and lo == LONG_MIN_LO
end

-- Java's parseInt(s, radix, defaultValue, start, end), on the string's chars. It builds the number negative, where
-- an int has room for Integer.MIN_VALUE, checking before each step that it stays in range: Java's ints never wrap
-- here, so neither do these numbers.
local function parseIntRange(
	units: { number },
	radix: number,
	defaultValue: number,
	start: number,
	finish: number
): number
	local negative = false
	local i, len, limit = start, finish - start, -INT_MAX
	if len <= 0 then
		return defaultValue
	end
	local firstChar = charAt(units, i)
	if firstChar < CHAR_0 then
		if firstChar == CHAR_MINUS then
			negative = true
			limit = INT_MIN
		elseif firstChar ~= CHAR_PLUS then
			return defaultValue
		end
		if len == 1 then
			return defaultValue
		end
		i += 1
	end

	local limitBeforeMul = LIMIT_FOR_MAX_RADIX
	local result = 0
	while i < finish do
		local digit = Character.digit(charAt(units, i), radix)
		i += 1
		if digit < 0 then
			return defaultValue
		end
		if result < limitBeforeMul then
			if limitBeforeMul == LIMIT_FOR_MAX_RADIX then
				limitBeforeMul = Num.idiv(limit, radix)
				if result < limitBeforeMul then
					return defaultValue
				end
			else
				return defaultValue
			end
		end
		result *= radix
		if result < limit + digit then
			return defaultValue
		end
		result -= digit
	end
	-- 0 - result, not -result, which would make 0 into -0.
	return if negative then result else 0 - result
end

-- parseInt(s): Integer.MIN_VALUE if s isn't an int. parseInt(s, defaultValue), parseInt(s, radix, defaultValue) and
-- parseInt(s, radix, defaultValue, start, end): defaultValue if it isn't.
function Strings.parseInt(s: string, ...: number): number
	local count = select("#", ...)
	local units = chars(s)
	if count == 0 then
		return parseIntRange(units, 10, INT_MIN, 0, #units)
	elseif count == 1 then
		local defaultValue = ...
		return parseIntRange(units, 10, defaultValue, 0, #units)
	elseif count == 2 then
		local radix, defaultValue = ...
		return parseIntRange(units, radix, defaultValue, 0, #units)
	elseif count == 4 then
		local radix, defaultValue, start, finish = ...
		return parseIntRange(units, radix, defaultValue, start, finish)
	end
	error(`parseInt takes 1, 2, 3 or 5 arguments, not {count + 1}`, 2)
end

-- Java's parseLong(s, radix, start, end, defaultValue), on the string's chars, as parseIntRange but in longs.
local function parseLongRange(
	units: { number },
	radix: number,
	start: number,
	finish: number,
	defaultHi: number,
	defaultLo: number
): (number, number)
	local negative = false
	local i, len = start, finish - start
	-- -Long.MAX_VALUE
	local limitHi, limitLo = 0x80000000, 1
	if len <= 0 then
		return defaultHi, defaultLo
	end
	local firstChar = charAt(units, i)
	if firstChar < CHAR_0 then
		if firstChar == CHAR_MINUS then
			negative = true
			limitHi, limitLo = LONG_MIN_HI, LONG_MIN_LO
		elseif firstChar ~= CHAR_PLUS then
			return defaultHi, defaultLo
		end
		if len == 1 then
			return defaultHi, defaultLo
		end
		i += 1
	end

	-- Java divides before it reads a digit, so a radix of 0 throws here.
	local radixHi, radixLo = Long.fromNumber(radix)
	local multminHi, multminLo = Long.div(limitHi, limitLo, radixHi, radixLo)
	local resultHi, resultLo = 0, 0
	while i < finish do
		local digit = Character.digit(charAt(units, i), radix)
		i += 1
		if digit < 0 or Long.compare(resultHi, resultLo, multminHi, multminLo) < 0 then
			return defaultHi, defaultLo
		end
		resultHi, resultLo = Long.mul(resultHi, resultLo, radixHi, radixLo)
		local boundHi, boundLo = Long.add(limitHi, limitLo, 0, digit)
		if Long.compare(resultHi, resultLo, boundHi, boundLo) < 0 then
			return defaultHi, defaultLo
		end
		resultHi, resultLo = Long.sub(resultHi, resultLo, 0, digit)
	end
	if negative then
		return resultHi, resultLo
	end
	return Long.neg(resultHi, resultLo)
end

-- parseLong(s, default), parseLong(s, radix, default) and parseLong(s, radix, start, end, default): the long s
-- holds, or the default if it holds none. Each long is two values, hi and lo.
function Strings.parseLong(s: string, ...: number): (number, number)
	local count = select("#", ...)
	local units = chars(s)
	if count == 2 then
		local defaultHi, defaultLo = ...
		return parseLongRange(units, 10, 0, #units, defaultHi, defaultLo)
	elseif count == 3 then
		local radix, defaultHi, defaultLo = ...
		return parseLongRange(units, radix, 0, #units, defaultHi, defaultLo)
	elseif count == 5 then
		local radix, start, finish, defaultHi, defaultLo = ...
		return parseLongRange(units, radix, start, finish, defaultHi, defaultLo)
	end
	error(`parseLong takes a string, then 1, 2 or 4 ints and a long (hi, lo), not {count} numbers`, 2)
end

-- Java's Math.pow(10, exponent) for a long exponent, widened to a double first.
local function pow10(exponentHi: number, exponentLo: number): number
	return 10 ^ Long.toNumber(exponentHi, exponentLo)
end

-- Java's parseDouble: a decimal number, with an optional sign, dot, exponent and trailing f, F or dot, or
-- defaultValue. It reads the whole and decimal parts as longs, as Java's does, so it rounds as Java's does.
function Strings.parseDouble(value: string, defaultValue: number): number
	local units = chars(value)
	local len = #units
	if len == 0 then
		return defaultValue
	end

	local sign = 1
	local start, finish = 0, len
	local last, first = units[len], units[1]
	if last == CHAR_UPPER_F or last == CHAR_LOWER_F or last == CHAR_DOT then
		finish -= 1
	end
	if first == CHAR_PLUS then
		start = 1
	end
	if first == CHAR_MINUS then
		start = 1
		sign = -1
	end
	if start >= finish then
		return defaultValue
	end

	local dot, e = -1, -1
	local dotCount, eCount = 0, 0
	for i = start, finish - 1 do
		local c = units[i + 1]
		if c == CHAR_DOT then
			dot = i
			dotCount += 1
		end
		if c == CHAR_LOWER_E or c == CHAR_UPPER_E then
			e = i
			eCount += 1
		end
	end
	if dotCount > 1 or eCount > 1 then
		return defaultValue
	end
	if dot ~= -1 and e ~= -1 and dot > e then
		return defaultValue
	end

	local mantissaEnd = if e ~= -1 then e else finish

	local exponentHi, exponentLo = 0, 0
	if e ~= -1 then
		if e + 1 >= finish then
			return defaultValue
		end
		exponentHi, exponentLo = parseLongRange(units, 10, e + 1, finish, LONG_MIN_HI, LONG_MIN_LO)
		if isLongMin(exponentHi, exponentLo) then
			return defaultValue
		end
	end

	if dot ~= -1 and dot < finish then
		-- With nothing before the dot, the whole part is 0.
		local wholeHi, wholeLo = 0, 0
		if start ~= dot then
			wholeHi, wholeLo = parseLongRange(units, 10, start, dot, LONG_MIN_HI, LONG_MIN_LO)
		end
		if isLongMin(wholeHi, wholeLo) or Long.isNegative(wholeHi, wholeLo) then
			return defaultValue
		end

		local decDigits = mantissaEnd - (dot + 1)
		if decDigits == 0 then
			return Long.toNumber(wholeHi, wholeLo) * pow10(exponentHi, exponentLo) * sign
		end

		-- A long holds 18 decimal digits, and a double holds no more precision than that.
		local used = math.min(decDigits, 18)
		local decHi, decLo = parseLongRange(units, 10, dot + 1, dot + 1 + used, LONG_MIN_HI, LONG_MIN_LO)
		if Long.isNegative(decHi, decLo) then
			return defaultValue
		end

		-- The digits past those still have to be digits.
		for i = dot + 1 + used, mantissaEnd - 1 do
			local c = units[i + 1]
			if c < CHAR_0 or c > CHAR_9 then
				return defaultValue
			end
		end

		local pow = 10 ^ used
		local pHi, pLo = Long.fromDouble(pow)
		local mantissa
		local roomHi, roomLo = Long.sub(LONG_MAX_HI, LONG_MAX_LO, decHi, decLo)
		local fitHi, fitLo = Long.div(roomHi, roomLo, pHi, pLo)
		if Long.compare(wholeHi, wholeLo, fitHi, fitLo) <= 0 then
			-- whole * p + dec fits in a long: Java's more accurate path.
			local scaledHi, scaledLo = Long.mul(wholeHi, wholeLo, pHi, pLo)
			mantissa = Long.toNumber(Long.add(scaledHi, scaledLo, decHi, decLo)) / pow
		else
			mantissa = Long.toNumber(wholeHi, wholeLo) + Long.toNumber(decHi, decLo) / pow
		end
		return mantissa * pow10(exponentHi, exponentLo) * sign
	end

	-- Scientific notation without a dot.
	if e ~= -1 then
		local wholeHi, wholeLo = parseLongRange(units, 10, start, e, LONG_MIN_HI, LONG_MIN_LO)
		if isLongMin(wholeHi, wholeLo) then
			return defaultValue
		end
		return Long.toNumber(wholeHi, wholeLo) * pow10(exponentHi, exponentLo) * sign
	end

	-- A plain integer: Java multiplies it by sign as a long.
	local outHi, outLo = parseLongRange(units, 10, start, finish, LONG_MIN_HI, LONG_MIN_LO)
	if isLongMin(outHi, outLo) then
		return defaultValue
	end
	local signHi, signLo = Long.fromNumber(sign)
	return Long.toNumber(Long.mul(outHi, outLo, signHi, signLo))
end

-- parseFloat(s): Float.NEGATIVE_INFINITY if s isn't a number. parseFloat(s, defaultValue): defaultValue if it isn't.
-- parseDouble rounded to a float.
function Strings.parseFloat(value: string, defaultValue: number?): number
	return Num.f32(Strings.parseDouble(value, if defaultValue == nil then -math.huge else defaultValue))
end

function Strings.canParseInt(s: string): boolean
	return Strings.parseInt(s) ~= INT_MIN
end

function Strings.canParsePositiveInt(s: string): boolean
	return Strings.parseInt(s) >= 0
end

function Strings.canParseFloat(s: string): boolean
	return Strings.parseFloat(s, -math.huge) ~= -math.huge
end

function Strings.canParsePositiveFloat(s: string): boolean
	return Strings.parseFloat(s) >= 0
end

return Strings
