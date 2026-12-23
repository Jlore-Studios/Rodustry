--!strict
-- Rodustry: original file (GPL-3.0).
-- Java's boxed numbers, for the few places that tell an Integer, a Long, a Float and a Double apart: what
-- TypeIO.writeObject writes, and a block's config, which is handled by its class.
--
-- Luau has one number type, so a plain number is read as the Java type upstream most often boxes, as Obj reads it: an
-- integer in int range is an Integer, any other integer within 2^53 is a Long, and anything else (-0 among them) is a
-- Float. A number that isn't exactly a float can only be a Double. A JavaNumber says its type instead: a Long, a Float
-- or a Double that reads back from a save stays one, so it is written back the same. An Integer is never boxed.
--
-- instanceOf, kind and toDouble take either form, so code that is given a Java Number needn't care which it has.
local Long = require("./Long")
local Num = require("./Num")

local JavaNumber = {}
JavaNumber.__index = JavaNumber

export type Kind = "Integer" | "Long" | "Float" | "Double"

type Fields = {
	kindField: Kind,
	-- A Float's or a Double's value.
	value: number,
	-- A Long's halves.
	hi: number,
	lo: number,
}

export type JavaNumber = typeof(setmetatable({} :: Fields, JavaNumber))

local scratch = buffer.create(8)

-- new Long(hi, lo).
function JavaNumber.long(hi: number, lo: number): JavaNumber
	return table.freeze(setmetatable({ kindField = "Long" :: Kind, value = 0, hi = hi, lo = lo }, JavaNumber)) :: any
end

-- A Float of the nearest float to x.
function JavaNumber.float(x: number): JavaNumber
	return table.freeze(
			setmetatable({ kindField = "Float" :: Kind, value = Num.f32(x), hi = 0, lo = 0 }, JavaNumber)
		) :: any
end

function JavaNumber.double(x: number): JavaNumber
	return table.freeze(setmetatable({ kindField = "Double" :: Kind, value = x, hi = 0, lo = 0 }, JavaNumber)) :: any
end

local function boxed(x: any): boolean
	return type(x) == "table" and getmetatable(x) == JavaNumber
end

-- x instanceof Number.
function JavaNumber.instanceOf(x: any): boolean
	return type(x) == "number" or boxed(x)
end

-- The simple name of a number's class, or nil if x isn't one.
function JavaNumber.kind(x: any): Kind?
	if boxed(x) then
		return x.kindField
	elseif type(x) ~= "number" then
		return nil
	elseif x == math.floor(x) and math.abs(x) < 2 ^ 53 and (x ~= 0 or 1 / x > 0) then
		return if x >= -2147483648 and x <= 2147483647 then "Integer" else "Long"
	end
	return if x ~= x or Num.f32(x) == x then "Float" else "Double"
end

-- Number.doubleValue(), of either form. A long past 2^53 rounds, as Java's cast does.
function JavaNumber.toDouble(x: any): number
	if type(x) == "number" then
		return x
	end
	return if x.kindField == "Long" then Long.toNumber(x.hi, x.lo) else x.value
end

-- Number.longValue() of a Long, of either form, as hi, lo.
function JavaNumber.toLong(x: any): (number, number)
	if type(x) == "number" then
		return Long.fromNumber(x)
	end
	return x.hi, x.lo
end

-- The 64 bits of a double, NaNs as Java's one NaN (Double.doubleToLongBits).
local function doubleBits(x: number): (number, number)
	if x ~= x then
		return 0x7ff80000, 0
	end
	buffer.writef64(scratch, 0, x)
	return buffer.readu32(scratch, 4), buffer.readu32(scratch, 0)
end

-- Whether b is a number of the same class and value: a Long never equals an Integer. b may be a plain number.
function JavaNumber.equals(self: JavaNumber, b: any): boolean
	if JavaNumber.kind(b) ~= self.kindField then
		return false
	end
	if self.kindField == "Long" then
		local hi, lo = JavaNumber.toLong(b)
		return self.hi == hi and self.lo == lo
	end
	local ahi, alo = doubleBits(self.value)
	local bhi, blo = doubleBits(JavaNumber.toDouble(b))
	return ahi == bhi and alo == blo
end

function JavaNumber.hashCode(self: JavaNumber): number
	if self.kindField == "Float" then
		return Num.floatToIntBits(self.value)
	end
	local hi, lo = self.hi, self.lo
	if self.kindField == "Double" then
		hi, lo = doubleBits(self.value)
	end
	return Num.int32(bit32.bxor(hi, lo))
end

function JavaNumber.toString(self: JavaNumber): string
	if self.kindField == "Long" then
		return Long.toDecimal(self.hi, self.lo)
	elseif self.kindField == "Float" then
		return Num.floatToString(self.value)
	end
	return Num.doubleToString(self.value)
end

JavaNumber.__tostring = JavaNumber.toString

return JavaNumber
