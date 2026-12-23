--!strict
-- Rodustry: original file (GPL-3.0).
-- Java's number semantics (src/core/java/Num.luau), against values Java gives.

local fs = require("@lune/fs")
local assert = require("../../assert")
local calls = require("../../calls")
local json = require("../../../tools/json")
local Long = require("../../../src/core/java/Long")
local Num = require("../../../src/core/java/Num")
local Rand = require("../../../src/core/arc/math/Rand")

local vectors = json.decode(fs.readFile("data/upstream/vectors/num.json"))
local shortest = json.decode(fs.readFile("data/upstream/vectors/doubletostring.json"))

-- The double whose bits are the 16 hex digits hex.
local function double(hex: string): number
	local hi, lo = Long.fromHex(hex)
	local b = buffer.create(8)
	buffer.writeu32(b, 0, lo)
	buffer.writeu32(b, 4, hi)
	return buffer.readf64(b, 0)
end

return {
	["f32 rounds to the nearest 32-bit float, as Java's (float) cast does"] = function()
		assert.equal(Num.f32(0.1), 0.10000000149011612)
		assert.equal(Num.f32(1 / 3), 0.3333333432674408)
		assert.equal(Num.f32(16777217), 16777216, "2^24 + 1 is not a float")
		assert.equal(Num.f32(1000.01), 1000.010009765625)
		assert.equal(Num.f32(240), 240, "small integers are exact")
		assert.equal(Num.f32(3.4028235e38), 3.4028234663852886e38, "Float.MAX_VALUE's literal")
		assert.equal(Num.f32(3.4028235677973366e38), math.huge, "halfway past MAX_VALUE rounds to infinity, to even")
	end,

	["f32 gives the bits a buffer's 32-bit float has, for any double"] = function()
		local float, a, b = buffer.create(4), buffer.create(8), buffer.create(8)
		local wrong = {}
		local function check(x: number)
			buffer.writef32(float, 0, x)
			buffer.writef64(a, 0, buffer.readf32(float, 0))
			buffer.writef64(b, 0, Num.f32(x))
			if buffer.tostring(a) ~= buffer.tostring(b) then
				table.insert(wrong, tostring(x))
			end
		end
		-- the zeros, the infinities, NaN, the floats' ends and what lies halfway past them, and the least double
		local ends = { 0, math.huge, 0 / 0, 2 ^ -149, 2 ^ -150, 2 ^ -126, 2 ^ 128, 2 ^ 128 - 2 ^ 103, 2 ^ -1074 }
		for _, x in ends do
			check(x)
			check(-x)
		end
		local rand = Rand.new(32)
		local bits = buffer.create(8)
		for i = 1, 20000 do
			-- any bits at all
			buffer.writei32(bits, 0, rand:nextInt())
			buffer.writei32(bits, 4, rand:nextInt())
			check(buffer.readf64(bits, 0))
			-- a double in the floats' range, halfway between two of them or one bit past
			buffer.writeu32(bits, 0, rand:nextInt(8) * 2 ^ 29 + i % 2)
			buffer.writeu32(bits, 4, (rand:nextInt(280) + 873) * 2 ^ 20 + rand:nextInt(2 ^ 20) + (i // 2 % 2) * 2 ^ 31)
			check(buffer.readf64(bits, 0))
		end
		assert.none(wrong, "doubles that round otherwise")
	end,

	["idiv truncates toward zero like Java's int division"] = function()
		assert.equal(Num.idiv(7, 2), 3)
		assert.equal(Num.idiv(-7, 2), -3, "Luau's // gives -4")
		assert.equal(Num.idiv(7, -2), -3)
		assert.equal(Num.idiv(-7, -2), 3)
		assert.equal(1 / Num.idiv(-1, 2), math.huge, "-1 / 2 is 0, not -0")
		assert.equal(1 / Num.idiv(0, -5), math.huge, "0 / -5 is 0, not -0")
		assert.errors(function()
			Num.idiv(1, 0)
		end, "/ by zero")
	end,

	["imod takes the dividend's sign like Java's %"] = function()
		assert.equal(Num.imod(7, 3), 1)
		assert.equal(Num.imod(-7, 3), -1, "Luau's % gives 2")
		assert.equal(Num.imod(7, -3), 1)
		assert.equal(Num.imod(-7, -3), -1)
	end,

	["int16 and int8 wrap like Java's (short) and (byte) casts"] = function()
		assert.equal(Num.int16(32767), 32767)
		assert.equal(Num.int16(32768), -32768, "Short.MAX_VALUE + 1")
		assert.equal(Num.int16(-32769), 32767, "Short.MIN_VALUE - 1")
		assert.equal(Num.int16(65535), -1)
		assert.equal(Num.int16(-65536 * 3 + 7), 7)
		assert.equal(Num.int8(127), 127)
		assert.equal(Num.int8(128), -128, "Byte.MAX_VALUE + 1")
		assert.equal(Num.int8(-129), 127, "Byte.MIN_VALUE - 1")
		assert.equal(Num.int8(255), -1)
		assert.equal(Num.int8(-128 * -128), 0, "(byte)(-128 * -128)")
	end,

	["int32 wraps like Java's int"] = function()
		assert.equal(Num.int32(2147483647), 2147483647)
		assert.equal(Num.int32(2147483648), -2147483648, "Integer.MAX_VALUE + 1")
		assert.equal(Num.int32(-2147483649), 2147483647, "Integer.MIN_VALUE - 1")
		assert.equal(Num.int32(4294967296 + 5), 5)
		assert.equal(Num.int32(-1), -1)
	end,

	["imul wraps like Java's int * int, exactly past 2^53"] = function()
		-- Values from JDK 21.
		assert.equal(Num.imul(2147483647, 2147483647), 1)
		assert.equal(Num.imul(123456789, 987654321), -67153019)
		assert.equal(Num.imul(-123456789, 987654321), 67153019)
		assert.equal(Num.imul(-2147483648, -1), -2147483648)
		assert.equal(Num.imul(46341, 46341), -2147479015)
		assert.equal(Num.imul(-3, -2147483648), -2147483648)
		assert.equal(Num.imul(65537, 65537), 131073)
		assert.equal(Num.imul(-7, 6), -42)
		assert.equal(1 / Num.imul(0, -5), math.huge, "ints have no -0")
	end,

	["toInt is Java's (int) cast: truncates, saturates, and takes NaN to 0"] = function()
		assert.equal(Num.toInt(2.9), 2)
		assert.equal(Num.toInt(-2.9), -2)
		assert.equal(1 / Num.toInt(-0.5), math.huge, "-0.5 casts to 0, not -0")
		assert.equal(1 / Num.toInt(-0), math.huge, "-0 casts to 0")
		assert.equal(Num.toInt(1e10), 2147483647)
		assert.equal(Num.toInt(-1e10), -2147483648)
		assert.equal(Num.toInt(math.huge), 2147483647)
		assert.equal(Num.toInt(-math.huge), -2147483648)
		assert.equal(Num.toInt(0 / 0), 0)
	end,

	["min and max are Java's Math.min and Math.max on floats: NaN wins, and -0 is below 0"] = function()
		local nan = 0 / 0
		assert.truthy(Num.min(1, nan) ~= Num.min(1, nan), "Math.min(1, NaN) is NaN; math.min gives 1")
		assert.truthy(Num.max(nan, 1) ~= Num.max(nan, 1))
		assert.equal(1 / Num.min(0, -0), -math.huge)
		assert.equal(1 / Num.min(-0, 0), -math.huge)
		assert.equal(1 / Num.max(-0, 0), math.huge, "math.max(-0, 0) gives -0")
		assert.equal(1 / Num.max(0, -0), math.huge)
		assert.equal(Num.min(2, 3), 2)
		assert.equal(Num.max(2, 3), 3)
	end,

	["floatToString and floatToIntBits write floats as Java's Float does"] = function()
		local failures = {}
		for _, entry in vectors.floats do
			local x = calls.float(entry[1])
			local text, bits = Num.floatToString(x), Num.floatToIntBits(x)
			if text ~= entry[2] or bits ~= entry[3] then
				table.insert(failures, `{calls.show(x)}: {text} and {bits}, Java {entry[2]} and {entry[3]}`)
			end
		end
		assert.none(failures, "floats Java writes differently")
	end,

	["intBitsToFloat and floatToRawIntBits are Float's: every bit kept, -0, subnormals and NaN payloads too"] = function()
		assert.equal(Num.intBitsToFloat(0x3f800000), 1)
		assert.equal(Num.intBitsToFloat(-1082130432), -1, "0xbf800000 as a signed int")
		assert.equal(Num.intBitsToFloat(0xbf800000), -1, "or unsigned")
		assert.equal(Num.intBitsToFloat(1), 2 ^ -149, "the smallest subnormal")
		assert.equal(Num.intBitsToFloat(0x7f800000), math.huge)
		local negativeZero = Num.intBitsToFloat(0x80000000)
		assert.truthy(negativeZero == 0 and 1 / negativeZero < 0, "-0")
		local nan = Num.intBitsToFloat(0x7fc12345)
		assert.truthy(nan ~= nan)
		assert.equal(Num.floatToRawIntBits(nan), 0x7fc12345, "the payload, where floatToIntBits makes it 0x7fc00000")
		assert.equal(Num.floatToIntBits(nan), 0x7fc00000)
		assert.equal(Num.floatToRawIntBits(-0), -2147483648)
		assert.equal(Num.floatToRawIntBits(-1), -1082130432)
		for _, bits in { 0, 1, 0x007fffff, 0x00800000, 0x3eaaaaab, 0x7f7fffff, -1, -2147483647, 0x7f800000 } do
			assert.equal(Num.floatToRawIntBits(Num.intBitsToFloat(bits)), Num.int32(bits), `{bits} round-trips`)
		end
	end,

	["doubleToString writes doubles as Java's Double does"] = function()
		local failures = {}
		for _, entry in shortest.doubles do
			local x = double(entry[1])
			local text = Num.doubleToString(x)
			if text ~= entry[2] then
				table.insert(failures, `{entry[1]}: {text}, Java {entry[2]}`)
			end
		end
		assert.none(failures, "doubles Java writes differently")
		assert.equal(Num.doubleToString(1e23), "1.0E23", "the shortest digits, not %.17g's 9.9999999999999992E22")
		assert.equal(Num.doubleToString(2 ^ -1074), "4.9E-324")
	end,

	["floatToString writes every power of two and its neighbours as Java's Float does"] = function()
		local failures = {}
		for _, entry in shortest.floats do
			local x = calls.float(entry[1])
			local text = Num.floatToString(x)
			if text ~= entry[2] then
				table.insert(failures, `{calls.show(x)}: {text}, Java {entry[2]}`)
			end
		end
		assert.none(failures, "floats Java writes differently")
		assert.equal(Num.floatToString(0.1), "0.1", "a double is rounded to a float first")
	end,

	["parseFloat reads what Float.parseFloat reads, and nothing else"] = function()
		assert.equal(Num.parseFloat(" 1.5 "), 1.5, "trims whitespace")
		assert.equal(Num.parseFloat("-2.5e3"), -2500)
		assert.equal(Num.parseFloat("+3D"), 3, "a sign and a suffix")
		assert.equal(Num.parseFloat(".5"), 0.5)
		assert.equal(Num.parseFloat("5."), 5)
		assert.equal(Num.parseFloat("0.1"), Num.f32(0.1), "rounded to a float")
		assert.equal(Num.parseFloat("-Infinity"), -math.huge)
		local nan = Num.parseFloat("NaN") :: number
		assert.truthy(nan ~= nan)
		for _, bad in { ".", "1e", "x", "0x10", "1.2.3", "", "inf", "nan" } do
			assert.equal(Num.parseFloat(bad), nil, `"{bad}" is not a Java float`)
		end
	end,
}
