--!strict
--!native
-- Rodustry: derived from Mindustry core/src/mindustry/logic/LogicOp.java at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: plain-table constants, each with its function, and rand's draws seeded.

-- The operations of an op instruction. function2 takes both numbers, function1 (a unary operation) the first, and
-- objFunction2, which only equal and notEqual have, both objects. all is values(), by ordinal.
--
-- The translation: a Java `long` operand is Long's two halves. Math.pow, log, sin and the other library functions
-- are Luau's, which can be an ulp off HotSpot's, as Java allows its own. Math.round gives a long, saturating.
local Angles = require("../arc/math/Angles")
local Long = require("../java/Long")
local Mathf = require("../arc/math/Mathf")
local Num = require("../java/Num")
local Simplex = require("../arc/util/noise/Simplex")
local Structs = require("../arc/util/Structs")

local f32 = Num.f32

export type LogicOp = {
	name: string,
	ordinal: number,
	symbol: string,
	function2: ((number, number) -> number)?,
	function1: ((number) -> number)?,
	objFunction2: ((any, any) -> number)?,
	unary: boolean,
	func: boolean,
}

local count = 0
local all: { LogicOp } = {}
local LogicOp: { [string]: any } = {}

local function add(op: any)
	op.ordinal = count
	count += 1
	table.insert(all, table.freeze(op) :: any)
	LogicOp[op.name] = op
end

local function binary(
	name: string,
	symbol: string,
	fn: (number, number) -> number,
	objFn: ((any, any) -> number)?,
	func: boolean?
)
	add({ name = name, symbol = symbol, function2 = fn, objFunction2 = objFn, unary = false, func = func == true })
end

-- LogicOp(symbol, true, function): the name goes at the left of the arguments.
local function func(name: string, symbol: string, fn: (number, number) -> number)
	binary(name, symbol, fn, nil, true)
end

local function unary(name: string, symbol: string, fn: (number) -> number)
	add({ name = name, symbol = symbol, function1 = fn, unary = true, func = false })
end

local TWO_32 = 4294967296

-- An operation on two longs' bits, and bit32's own for operands that fit in its 32: most do.
local function bitwise(
	op: (number, number, number, number) -> (number, number),
	small: (...number) -> number
): (number, number) -> number
	return function(a: number, b: number): number
		if a >= 0 and a < TWO_32 and b >= 0 and b < TWO_32 then
			return small(math.floor(a), math.floor(b))
		end
		local ahi, alo = Long.fromDouble(a)
		local bhi, blo = Long.fromDouble(b)
		return Long.toNumber(op(ahi, alo, bhi, blo))
	end
end

-- An operation on the operands as longs.
local function long(op: (number, number, number, number) -> (number, number)): (number, number) -> number
	return function(a: number, b: number): number
		local ahi, alo = Long.fromDouble(a)
		local bhi, blo = Long.fromDouble(b)
		return Long.toNumber(op(ahi, alo, bhi, blo))
	end
end

-- A shift of a long, by its count's low 6 bits, as Java takes it.
local function shift(op: (number, number, number) -> (number, number)): (number, number) -> number
	return long(function(ahi: number, alo: number, _bhi: number, blo: number): (number, number)
		return op(ahi, alo, blo % 64)
	end)
end

-- Whether a shift of a by b has the double that multiplying or dividing by a power of two gives: a has 32 bits, and up
-- to 21 more stay exact.
local function plain(a: number, b: number): boolean
	return a >= 0 and a < TWO_32 and b >= 0 and b < 22
end

local function bit(value: boolean): number
	return if value then 1 else 0
end

local fmod = math.fmod

binary("add", "+", function(a, b)
	return a + b
end)
binary("sub", "-", function(a, b)
	return a - b
end)
binary("mul", "*", function(a, b)
	return a * b
end)
binary("div", "/", function(a, b)
	return a / b
end)
binary("idiv", "//", function(a, b)
	return math.floor(a / b)
end)
binary("mod", "%", function(a, b)
	return fmod(a, b)
end)
binary("emod", "%%", function(a, b)
	return fmod(fmod(a, b) + b, b)
end)
binary("pow", "^", function(a, b)
	return a ^ b
end)

binary("equal", "==", function(a, b)
	return bit(math.abs(a - b) < 0.000001)
end, function(a, b)
	return bit(Structs.eq(a, b))
end)
binary("notEqual", "not", function(a, b)
	return if math.abs(a - b) < 0.000001 then 0 else 1
end, function(a, b)
	return bit(not Structs.eq(a, b))
end)
binary("land", "and", function(a, b)
	return bit(a ~= 0 and b ~= 0)
end)
binary("lessThan", "<", function(a, b)
	return bit(a < b)
end)
binary("lessThanEq", "<=", function(a, b)
	return bit(a <= b)
end)
binary("greaterThan", ">", function(a, b)
	return bit(a > b)
end)
binary("greaterThanEq", ">=", function(a, b)
	return bit(a >= b)
end)
--this lambda is not actually used
binary("strictEqual", "===", function(_a, _b)
	return 0
end)

local shl, shr, ushr = shift(Long.shl), shift(Long.shr), shift(Long.ushr)
binary("shl", "<<", function(a, b)
	-- + 0 turns a -0 into the 0 that a long has.
	return if plain(a, b) then math.floor(a) * 2 ^ math.floor(b) + 0 else shl(a, b)
end)
binary("shr", ">>", function(a, b)
	return if plain(a, b) then math.floor(math.floor(a) / 2 ^ math.floor(b)) + 0 else shr(a, b)
end)
binary("ushr", ">>>", function(a, b)
	return if plain(a, b) then math.floor(math.floor(a) / 2 ^ math.floor(b)) + 0 else ushr(a, b)
end)
binary("or", "or", bitwise(Long.bor, bit32.bor))
binary("and", "b-and", bitwise(Long.band, bit32.band))
binary("xor", "xor", bitwise(Long.bxor, bit32.bxor))
unary("not", "flip", function(a)
	local hi, lo = Long.fromDouble(a)
	return Long.toNumber(Long.bxor(hi, lo, 0xffffffff, 0xffffffff))
end)

func("max", "max", Num.max)
func("min", "min", Num.min)
func("angle", "angle", function(x, y)
	return Angles.angle(f32(x), f32(y))
end)
func("angleDiff", "anglediff", function(x, y)
	return Angles.angleDist(f32(x), f32(y))
end)
func("len", "len", function(x, y)
	return Mathf.dst(f32(x), f32(y))
end)
func("noise", "noise", function(x, y)
	return Simplex.raw2d(0, x, y)
end)
unary("abs", "abs", function(a)
	return math.abs(a)
end)
unary("sign", "sign", function(a)
	-- Math.signum: zeros and NaN stay as they are.
	return if a > 0 then 1 elseif a < 0 then -1 else a
end)
unary("log", "log", function(a)
	return math.log(a)
end)
binary("logn", "logn", function(x, y)
	return math.log(x) / math.log(y)
end)
unary("log10", "log10", function(a)
	return math.log10(a)
end)
unary("floor", "floor", function(a)
	return math.floor(a)
end)
unary("ceil", "ceil", function(a)
	return math.ceil(a)
end)
unary("round", "round", Num.roundLong)
unary("sqrt", "sqrt", function(a)
	return math.sqrt(a)
end)
unary("rand", "rand", function(d)
	return (require :: any)("./GlobalVars").rand:nextDouble() * d
end)

unary("sin", "sin", function(d)
	return math.sin(d * Mathf.doubleDegRad)
end)
unary("cos", "cos", function(d)
	return math.cos(d * Mathf.doubleDegRad)
end)
unary("tan", "tan", function(d)
	return math.tan(d * Mathf.doubleDegRad)
end)

unary("asin", "asin", function(d)
	return math.asin(d) * Mathf.doubleRadDeg
end)
unary("acos", "acos", function(d)
	return math.acos(d) * Mathf.doubleRadDeg
end)
unary("atan", "atan", function(d)
	return math.atan(d) * Mathf.doubleRadDeg
end)

LogicOp.all = table.freeze(all)

return table.freeze(LogicOp)
