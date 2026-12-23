--!strict
-- Rodustry: original file (GPL-3.0).
-- Java's Double.parseDouble(s) and Float.parseFloat(s), to the bit: decimals of any length, NaN, Infinity, hexadecimal floats
-- (0x1.8p1), a suffix of f, F, d or D, and whitespace at either end. What Java throws is an error, "NumberFormatException:
-- For input string: ..." and the like. A decimal is rounded once, to the nearest double or float, ties to even.
-- (jdk.internal.math.FloatingDecimal is where Java has them.) Num.parseFloat gives nil in place of an error.
local FloatingDecimal = {}

-- Character codes.
local PLUS, MINUS, DOT, ZERO, ONE, NINE = 43, 45, 46, 48, 49, 57
local UPPER_D, UPPER_E, UPPER_F, UPPER_I, UPPER_N, UPPER_X = 68, 69, 70, 73, 78, 88
local LOWER_D, LOWER_E, LOWER_F, LOWER_X = 100, 101, 102, 120

local INT_MAX = 2147483647

-- Java's String.trim(): s without the chars at or below ' ' at either end.
local function trim(s: string): string
	return string.match(s, "^[%z\1- ]*(.-)[%z\1- ]*$") :: string
end

local function numberFormat(message: string): never
	error(`NumberFormatException: {message}`, 0)
end

local function forInputString(s: string): never
	return numberFormat(`For input string: "{s}"`)
end

-- Everything here is steps that IEEE 754 gives one answer for (sums, products and quotients of doubles, and their bits),
-- since a platform's own tonumber, pow and ldexp can be a bit off: on Windows, 27338924255001.173828125 was.
local scratch = buffer.create(8)

-- 2^n as a double, for n from -1074 to 1023.
local function pow2(n: number): number
	buffer.writef64(scratch, 0, 0)
	if n >= -1022 then
		buffer.writeu32(scratch, 4, bit32.lshift(n + 1023, 20))
	elseif n >= -1042 then
		buffer.writeu32(scratch, 4, bit32.lshift(1, n + 1042))
	else
		buffer.writeu32(scratch, 0, bit32.lshift(1, n + 1074))
	end
	return buffer.readf64(scratch, 0)
end

-- 10^n for n from 0 to 22: the powers of ten that are doubles, so each product is exact.
local TENS: { [number]: number } = { [0] = 1 }
for n = 1, 22 do
	TENS[n] = TENS[n - 1] * 10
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
	return bigMul(a, bit32.lshift(1, n))
end

-- a times 10^n.
local function bigPow10(a: { number }, n: number): { number }
	while n >= 6 do
		bigMul(a, 1000000)
		n -= 6
	end
	return bigMul(a, TENS[n])
end

-- The sign of a - b. Neither has a zero for its last limb.
local function bigCompare(a: { number }, b: { number }): number
	local na, nb = #a, #b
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

-- The whole number of some decimal digits' codes, the first of them not a zero.
local function bigDigits(digits: { number }, n: number): { number }
	local out: { number } = {}
	for stop = n, 1, -7 do
		local limb = 0
		for i = math.max(1, stop - 6), stop do
			limb = limb * 10 + (digits[i] - ZERO)
		end
		table.insert(out, limb)
	end
	return out
end

-- The sign of digits * 10^exp10 - (m + 1/2) * 2^exp2, exactly, for whole m from 0 to 2^53.
local function compareHalf(digits: { number }, n: number, exp10: number, m: number, exp2: number): number
	local left = bigDigits(digits, n)
	local right = { m % LIMB }
	m //= LIMB
	while m > 0 do
		table.insert(right, m % LIMB)
		m //= LIMB
	end
	bigMul(right, 2)
	right[1] += 1 -- it was even, so nothing carries
	exp2 -= 1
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

-- Num.f32, which can't be required here: Num requires this module.
local function f32(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end

-- The double or the float nearest digits * 10^exp10, ties to even, for n digits, the first and the last not zeros.
local function nearest(digits: { number }, n: number, exp10: number, isFloat: boolean): number
	-- About how much it is: its first digits, times a power of ten in steps.
	local lead = math.min(n, 17)
	local d = 0
	for i = 1, lead do
		d = d * 10 + (digits[i] - ZERO)
	end
	local e = exp10 + n - lead
	if n <= 15 and e >= -22 and e <= 22 then
		-- Both numbers are exact, so this rounds once.
		d = if e < 0 then d / TENS[-e] else d * TENS[e]
		if not isFloat then
			return d
		end
		-- Rounded again it's still the nearest float, unless this is halfway between two, as the decimal may not be.
		buffer.writef64(scratch, 0, d)
		if buffer.readu32(scratch, 0) % 536870912 ~= 268435456 then
			return f32(d)
		end
	else
		-- Out of every range, by the power of ten above it.
		if exp10 + n > 309 then
			return math.huge
		elseif exp10 + n < -323 then
			return 0
		end
		local left = math.abs(e)
		while left > 0 do
			local power = TENS[math.min(left, 22)]
			d = if e > 0 then d * power else d / power
			left -= 22
		end
	end

	-- That as m * 2^exp2, with as many bits as the type has. The smallest exponent is where its last subnormal bit is.
	local precision, minExp2, maxExp2 = 9007199254740992, -1074, 971
	if isFloat then
		precision, minExp2, maxExp2 = 16777216, -149, 104
	end
	buffer.writef64(scratch, 0, math.min(d, 1.7976931348623157e308))
	local high = buffer.readu32(scratch, 4)
	local field = high // 1048576
	local m = (high % 1048576) * 4294967296 + buffer.readu32(scratch, 0)
	local exp2 = math.max(field, 1) - 1075
	if field > 0 then
		m += 4503599627370496
	end
	if isFloat then
		m //= 536870912
		exp2 += 29
		if exp2 > maxExp2 then
			m, exp2 = precision - 1, maxExp2
		end
		while exp2 < minExp2 and m > 0 do
			m //= 2
			exp2 += 1
		end
		exp2 = math.max(exp2, minExp2)
	end

	-- Then up or down until the decimal is within half a step of it.
	local up = false
	while true do
		local side = compareHalf(digits, n, exp10, m, exp2)
		if side < 0 or (side == 0 and m % 2 == 0) then
			break
		end
		up = true
		m += 1
		if m == precision then
			if exp2 == maxExp2 then
				return math.huge
			end
			m, exp2 = precision / 2, exp2 + 1
		end
	end
	while not up and m > 0 do
		local below, belowExp2 = m - 1, exp2
		if m == precision / 2 and exp2 > minExp2 then
			below, belowExp2 = precision - 1, exp2 - 1
		end
		local side = compareHalf(digits, n, exp10, below, belowExp2)
		if side > 0 or (side == 0 and m % 2 == 0) then
			break
		end
		m, exp2 = below, belowExp2
	end
	return m * pow2(exp2)
end

-- The nearest double (precision 53, exponents down to -1022) or float (24, -126) to the binary significand bits (an
-- array of 0s and 1s, first 1 first) times 2^lead, where lead is the exponent of the first bit: rounded once, to
-- nearest, ties to even, as Java's hexadecimal floats are.
local function roundBinary(bits: { number }, lead: number, precision: number, minExponent: number): number
	if lead > 1023 then
		return math.huge
	end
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
	return m * pow2(lead - keep + 1)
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
			local v = (string.find("0123456789abcdef", string.lower(string.sub(digits, i, i)), 1, true) :: number) - 1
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
		local exponent = 0
		for i = 1, #(expDigits :: string) do
			exponent = exponent * 10 + (string.byte(expDigits :: string, i) - ZERO)
		end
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
				value = f32(roundBinary(trimmed, lead, 24, -126))
			else
				value = roundBinary(trimmed, lead, 53, -1022)
			end
		end
	end
	return if negative then -value else value
end

-- readJavaFormatString, and its doubleValue or floatValue. A char is a byte here: one that isn't ASCII is never part of a
-- number.
local function parse(input: string, isFloat: boolean): number
	local s = trim(input)
	local units = { string.byte(s, 1, -1) }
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

	local digits: { number } = {}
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
			digits[nDigits] = c
			nTrailZero = 0
		elseif c == ZERO then
			nDigits += 1
			digits[nDigits] = ZERO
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
		local reallyBig = INT_MAX // 10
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
				expVal = expVal * 10 + (c - ZERO) -- where Java's int wraps, expOverflow is set and it isn't read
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
	local d = nearest(digits, nDigits, decExp - nDigits, isFloat)
	return if isNegative then -d else d
end

-- Math.pow(10, n) for a whole n, which Java gives as the double nearest it.
function FloatingDecimal.pow10(n: number): number
	return TENS[n] or nearest({ ONE }, 1, n, false)
end

-- Double.parseDouble(s).
function FloatingDecimal.parseDouble(s: string): number
	return parse(s, false)
end

-- Float.parseFloat(s).
function FloatingDecimal.parseFloat(s: string): number
	return parse(s, true)
end

return table.freeze(FloatingDecimal)
