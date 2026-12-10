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

return table.freeze(Num)
