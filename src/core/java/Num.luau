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
	return if q < 0 then math.ceil(q) else math.floor(q)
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

return table.freeze(Num)
