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

-- Num.f32, which can't be required here: Num requires this module.
local function f32(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end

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
	local f = f32(d)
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
	local digitText = table.concat(digits, "", 1, nDigits)
	local d = tonumber(`0.{digitText}e{decExp}`) :: number
	if isFloat then
		d = decimalToFloat(digitText, decExp - nDigits, d)
	end
	return if isNegative then -d else d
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
