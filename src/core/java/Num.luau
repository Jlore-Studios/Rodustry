--!strict
-- Rodustry: original file (GPL-3.0).
-- Java's number semantics on Luau's doubles (CLAUDE.md, rule 3). Luau has one number type, a 64-bit double; Java has
-- 32-bit floats and 32- and 64-bit integers that wrap. Upstream's arithmetic is translated with these wherever the
-- difference can show: f32 after float arithmetic whose rounding a test proves matters, idiv and imod wherever an
-- operand can be negative, int32 wherever an int can overflow.

local Num = {}

local scratch = buffer.create(4)

-- The nearest 32-bit float to x, as Java's (float) cast gives it.
function Num.f32(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end

-- Java's int / int: truncates toward zero, where Luau's // floors.
function Num.idiv(a: number, b: number): number
	if b == 0 then
		error("/ by zero", 2)
	end
	local q = a / b
	-- + 0 turns a -0 (0 / -5, or ceil(-0.5)) into 0: Java's ints have no negative zero.
	return (if q < 0 then math.ceil(q) else math.floor(q)) + 0
end

-- Java's int % int: takes the sign of the dividend, where Luau's % takes the divisor's.
function Num.imod(a: number, b: number): number
	if b == 0 then
		error("/ by zero", 2)
	end
	return a - Num.idiv(a, b) * b
end

-- x wrapped to a signed 32-bit int, as Java's int arithmetic leaves it. x must be an integer.
function Num.int32(x: number): number
	local u = x % 4294967296
	return if u >= 2147483648 then u - 4294967296 else u
end

-- Java's (short) cast of an int: x wrapped to a signed 16-bit short. x must be an integer.
function Num.int16(x: number): number
	local u = x % 65536
	return if u >= 32768 then u - 65536 else u
end

-- Java's (byte) cast of an int: x wrapped to a signed 8-bit byte. x must be an integer.
function Num.int8(x: number): number
	local u = x % 256
	return if u >= 128 then u - 256 else u
end

-- Java's int * int: the product wrapped to 32 bits. a * b in doubles loses the low bits once the product passes 2^53,
-- so this multiplies by 16-bit halves. a and b must be integers.
function Num.imul(a: number, b: number): number
	a %= 4294967296
	b %= 4294967296
	local al, ah = a % 65536, a // 65536
	local bl, bh = b % 65536, b // 65536
	return Num.int32(al * bl + ((ah * bl + al * bh) % 65536) * 65536)
end

-- Java's (int) cast of a float or double: truncates toward zero, saturates at the int range, and takes NaN to 0.
function Num.toInt(x: number): number
	if x ~= x then
		return 0
	elseif x >= 2147483647 then
		return 2147483647
	elseif x <= -2147483648 then
		return -2147483648
	end
	-- + 0 turns a -0 into 0: Java's ints have no negative zero.
	return (if x < 0 then math.ceil(x) else math.floor(x)) + 0
end

-- Java's Math.min of two floats or doubles: NaN if either is NaN, and -0 below 0. Luau's math.min keeps its first
-- argument when the second is NaN, and returns whichever zero comes first. Ints can use math.min.
function Num.min(a: number, b: number): number
	if a ~= a then
		return a
	elseif a == 0 and b == 0 and 1 / b < 0 then
		return b
	end
	return if a <= b then a else b
end

-- Java's Math.max of two floats or doubles: NaN if either is NaN, and 0 above -0.
function Num.max(a: number, b: number): number
	if a ~= a then
		return a
	elseif a == 0 and b == 0 and 1 / a < 0 then
		return b
	end
	return if a >= b then a else b
end

-- Java's Math.round of a double, whose result is a long: the nearest integer, halves up, saturated at the long range,
-- NaN to 0. The long comes back as the double nearest it, never -0; Long.fromDouble gives its halves.
function Num.roundLong(x: number): number
	if x ~= x then
		return 0
	end
	if x >= 2 ^ 63 then
		return 2 ^ 63
	elseif x <= -2 ^ 63 then
		return -2 ^ 63
	end
	local whole = math.floor(x)
	if x - whole >= 0.5 then
		whole += 1
	end
	return whole + 0
end

-- Float.floatToIntBits: a float's bits as a signed int, with every NaN as the one NaN Java uses, 0x7fc00000.
function Num.floatToIntBits(x: number): number
	if x ~= x then
		return 0x7fc00000
	end
	buffer.writef32(scratch, 0, x)
	return buffer.readi32(scratch, 0)
end

-- Float.floatToRawIntBits: a float's bits as a signed int, a NaN's payload kept. A signaling NaN reaches Luau as a
-- double already quieted, so its quiet bit comes back set.
function Num.floatToRawIntBits(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readi32(scratch, 0)
end

-- Float.intBitsToFloat: the float whose bits are the int's low 32. A NaN keeps its payload, quieted as a signaling
-- NaN is on its way to a double.
function Num.intBitsToFloat(bits: number): number
	buffer.writeu32(scratch, 0, bits % 4294967296)
	return buffer.readf32(scratch, 0)
end

-- The digits (no trailing zeros) and decimal exponent of decimal `digits` (d.ddd times 10^exponent) one unit up in its
-- last digit: "1299", 2 is "13", 2 and "999", 2 is "1", 3.
local function nextDecimal(digits: string, exponent: number): (string, number)
	local n = #digits
	local i = n
	while i >= 1 and string.byte(digits, i) == 57 do
		i -= 1
	end
	if i == 0 then
		return "1", exponent + 1
	end
	return string.sub(digits, 1, i - 1) .. string.char(string.byte(digits, i) + 1), exponent
end

-- Float.toString, as Java 19 and later write it: the shortest decimal that reads back as the same float (the closest
-- of those, and never fewer than two digits to choose from), plain from 10^-3 up to 10^7 and in Java's E notation
-- outside that, always with a digit after the point ("1.0", "1.0E10", "1.0E-4").
function Num.floatToString(x: number): string
	x = Num.f32(x)
	if x ~= x then
		return "NaN"
	elseif x == math.huge then
		return "Infinity"
	elseif x == -math.huge then
		return "-Infinity"
	elseif x == 0 then
		return if 1 / x < 0 then "-0.0" else "0.0"
	end
	local sign = if x < 0 then "-" else ""
	local magnitude = math.abs(x)
	-- The closest decimal with n significant digits, for the fewest n (from 2) that reads back as this float; at a
	-- power of two, where the floats below are twice as close, the one above it when the closest reads back as the
	-- float below (see doubleToString).
	local powerOfTwo = math.frexp(magnitude) == 0.5
	local digits, exponent
	for n = 2, 9 do
		local text = string.format(`%.{n - 1}e`, magnitude)
		local mantissa, e = string.match(text, "^(%d%.?%d*)e([-+]%d+)$")
		local closest = Num.f32(tonumber(text) :: number)
		if closest == magnitude then
			digits = string.gsub(mantissa :: string, "%.", "")
			exponent = tonumber(e) :: number
			break
		elseif powerOfTwo and closest < magnitude then
			local up, upExponent = nextDecimal(string.gsub(mantissa :: string, "%.", ""), tonumber(e) :: number)
			if Num.f32(tonumber(`{string.sub(up, 1, 1)}.{string.sub(up, 2)}0e{upExponent}`) :: number) == magnitude then
				digits, exponent = up, upExponent
				break
			end
		end
	end
	digits = string.gsub(digits, "0+$", "")
	if digits == "" then
		digits = "0"
	end
	if magnitude >= 1e-3 and magnitude < 1e7 then
		if exponent < 0 then
			return `{sign}0.{string.rep("0", -exponent - 1)}{digits}`
		end
		local whole = string.sub(digits, 1, exponent + 1)
		whole ..= string.rep("0", exponent + 1 - #whole)
		local fraction = string.sub(digits, exponent + 2)
		return `{sign}{whole}.{if fraction == "" then "0" else fraction}`
	end
	local rest = string.sub(digits, 2)
	return `{sign}{string.sub(digits, 1, 1)}.{if rest == "" then "0" else rest}E{exponent}`
end

-- Double.toString, as Java 19 and later write it: the shortest decimal that reads back as the same double (the
-- closest of those, and never fewer than two digits to choose from), plain from 10^-3 up to 10^7 and in Java's E
-- notation outside that, always with a digit after the point ("1.0", "1.0E10", "1.0E-4"). Java picks the notation
-- by the decimal, not the double. At a power of two the doubles below are twice as close as those above, so the
-- closest decimal of n digits can read back as the double below while the next one up reads back as this one: that
-- one is the closest Java can choose.
function Num.doubleToString(x: number): string
	if x ~= x then
		return "NaN"
	elseif x == math.huge then
		return "Infinity"
	elseif x == -math.huge then
		return "-Infinity"
	elseif x == 0 then
		return if 1 / x < 0 then "-0.0" else "0.0"
	end
	local sign = if x < 0 then "-" else ""
	local magnitude = math.abs(x)
	local powerOfTwo = math.frexp(magnitude) == 0.5
	local digits, exponent
	for n = 2, 17 do
		local text = string.format(`%.{n - 1}e`, magnitude)
		local mantissa, e = string.match(text, "^(%d%.?%d*)e([-+]%d+)$")
		local closest = tonumber(text) :: number
		if closest == magnitude then
			digits = string.gsub(mantissa :: string, "%.", "")
			exponent = tonumber(e) :: number
			break
		elseif powerOfTwo and closest < magnitude then
			local up, upExponent = nextDecimal(string.gsub(mantissa :: string, "%.", ""), tonumber(e) :: number)
			if tonumber(`{string.sub(up, 1, 1)}.{string.sub(up, 2)}0e{upExponent}`) == magnitude then
				digits, exponent = up, upExponent
				break
			end
		end
	end
	digits = string.gsub(digits, "0+$", "")
	if exponent >= -3 and exponent < 7 then
		if exponent < 0 then
			return `{sign}0.{string.rep("0", -exponent - 1)}{digits}`
		end
		local whole = string.sub(digits, 1, exponent + 1)
		whole ..= string.rep("0", exponent + 1 - #whole)
		local fraction = string.sub(digits, exponent + 2)
		return `{sign}{whole}.{if fraction == "" then "0" else fraction}`
	end
	local rest = string.sub(digits, 2)
	return `{sign}{string.sub(digits, 1, 1)}.{if rest == "" then "0" else rest}E{exponent}`
end

-- Float.parseFloat, or nil where Java throws NumberFormatException: leading and trailing whitespace trimmed, an
-- optional sign, then NaN, Infinity, or a decimal with an optional exponent and an optional f, F, d or D suffix.
-- Java rounds the decimal straight to a float, and this reads it as a double first, so the two can differ in the
-- last bit. Java's hexadecimal floats (0x1.8p1) are not read.
function Num.parseFloat(text: string): number?
	local s = string.match(text, "^[%z\1- ]*(.-)[%z\1- ]*$") :: string
	local sign, rest = string.match(s, "^([+-]?)(.*)$")
	local negative = sign == "-"
	if rest == "NaN" then
		return 0 / 0
	elseif rest == "Infinity" then
		return if negative then -math.huge else math.huge
	end
	local digits = string.gsub(rest :: string, "[fFdD]$", "", 1)
	local mantissa: string?, exponent: string? = string.match(digits, "^([%d%.]+)(.*)$")
	if mantissa == nil or exponent == nil then
		return nil
	elseif
		mantissa == "."
		or select(2, string.gsub(mantissa, "%.", "")) > 1
		or not (exponent == "" or string.match(exponent, "^[eE][+-]?%d+$"))
	then
		return nil
	end
	local value = Num.f32(tonumber(mantissa .. exponent) :: number)
	return if negative then -value else value
end

return table.freeze(Num)
