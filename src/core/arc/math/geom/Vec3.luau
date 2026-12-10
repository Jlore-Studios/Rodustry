--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Vec3.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; overloads dispatch on arguments.

-- Encapsulates a 3D vector. Allows chaining operations by returning a reference to itself in all modification methods.
-- @author badlogicgames@gmail.com
--
-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does, and the spec holds Vec3 to Java's bits.
-- - Java overloads methods by an argument's class and by arity. Here one method takes each set of overloads and
--   tells them apart as it runs: numbers by type(), a float[] as a table without a metatable, a Vec3 by its
--   metatable, and a Vec2 as any other vector. The statics len(x, y, z), len2(x, y, z), dst(x1, y1, z1, x2, y2, z2),
--   dst2(...) and dot(...) share their names with instance methods: called with numbers, each is the static one.
-- - A float[] is a Luau array: Java's values[i] is values[i + 1], and an offset stays Java's.
-- - toString() writes floats as Java's Float.toString() does, and fromString() reads them as Float.parseFloat() does.
-- - interpolate takes an Interp, a function: Java's interpolator.apply(0, 1, alpha) is Interp.apply(interpolator, 0,
--   1, alpha).
-- - Its Vector default methods are copied in at the end.
local Interp = require("../Interp")
local Mat = require("../Mat")
local Mathf = require("../Mathf")
local Num = require("../../../java/Num")
local Vector = require("./Vector")

local f32 = Num.f32
local abs, sqrt = math.abs, math.sqrt

local Vec3 = {}
Vec3.__index = Vec3

type Fields = {
	-- the x-component of this vector
	x: number,
	-- the y-component of this vector
	y: number,
	-- the z-component of this vector
	z: number,
}
export type Vec3 = typeof(setmetatable({} :: Fields, Vec3))

-- Java's x * x + y * y + z * z in floats.
local function sum3(a: number, b: number, c: number): number
	return f32(f32(f32(a * a) + f32(b * b)) + f32(c * c))
end

-- Java's x1 * x2 + y1 * y2 + z1 * z2 in floats.
local function dot3(x1: number, y1: number, z1: number, x2: number, y2: number, z2: number): number
	return f32(f32(f32(x1 * x2) + f32(y1 * y2)) + f32(z1 * z2))
end

-- Vec3.new(): (0, 0, 0). Vec3.new(x, y, z): the given components. Vec3.new(vector): a copy of a Vec3.
-- Vec3.new(values): a float[] of at least 3. Vec3.new(vector, z): a Vec2 and a z-component.
function Vec3.new(a: any?, b: number?, c: number?): Vec3
	local self = setmetatable({ x = 0, y = 0, z = 0 } :: Fields, Vec3)
	if a ~= nil then
		(self :: any):set(a, b, c) -- set comes later.
	end
	return self
end

-- Rotates by; made once, as Java's static is.
local tmpMat = Mat.new()

-- len(): the euclidean length. len(x, y, z): the euclidean length of (x, y, z).
function Vec3.len(a: any, b: number?, c: number?): number
	if type(a) == "number" then
		return f32(sqrt(sum3(a, b :: number, c :: number)))
	end
	local self = a :: Vec3
	return f32(sqrt(sum3(self.x, self.y, self.z)))
end

-- len2(): the squared euclidean length. len2(x, y, z): the squared euclidean length of (x, y, z).
function Vec3.len2(a: any, b: number?, c: number?): number
	if type(a) == "number" then
		return sum3(a, b :: number, c :: number)
	end
	local self = a :: Vec3
	return sum3(self.x, self.y, self.z)
end

-- The differences (x2 - x1, y2 - y1, z2 - z1) the dst functions measure: Vec3.dst(x1, y1, z1, x2, y2, z2) is static,
-- and v:dst(vector) and v:dst(x, y, z) measure from v.
local function deltas(a: any, b: any, c: number?, d: number?, e: number?, f: number?): (number, number, number)
	if type(a) == "number" then
		return f32((d :: number) - a), f32((e :: number) - b), f32((f :: number) - (c :: number))
	end
	local self = a :: Vec3
	if type(b) == "number" then
		return f32(b - self.x), f32((c :: number) - self.y), f32((d :: number) - self.z)
	end
	return f32(b.x - self.x), f32(b.y - self.y), f32(b.z - self.z)
end

-- dst(x1, y1, z1, x2, y2, z2): the euclidean distance between the two points. v:dst(vector) and v:dst(x, y, z): the
-- distance between this point and the given point.
function Vec3.dst(a: any, b: any, c: number?, d: number?, e: number?, f: number?): number
	local x, y, z = deltas(a, b, c, d, e, f)
	return f32(sqrt(sum3(x, y, z)))
end

-- dst2(x1, y1, z1, x2, y2, z2), v:dst2(point) and v:dst2(x, y, z): the squared distances.
function Vec3.dst2(a: any, b: any, c: number?, d: number?, e: number?, f: number?): number
	local x, y, z = deltas(a, b, c, d, e, f)
	return sum3(x, y, z)
end

-- dot(x1, y1, z1, x2, y2, z2): the dot product between the two vectors. v:dot(vector) and v:dot(x, y, z): between
-- this vector and the given one.
function Vec3.dot(a: any, b: any, c: number?, d: number?, e: number?, f: number?): number
	if type(a) == "number" then
		return dot3(a, b, c :: number, d :: number, e :: number, f :: number)
	end
	local self = a :: Vec3
	if type(b) == "number" then
		return dot3(self.x, self.y, self.z, b, c :: number, d :: number)
	end
	return dot3(self.x, self.y, self.z, b.x, b.y, b.z)
end

-- set(x, y, z): the given components. set(vector): a Vec3's. set(values) and set(values, offset): three values of a
-- float[]. set(vector, z): a Vec2's components and a z-component.
function Vec3.set(self: Vec3, a: any, b: number?, c: number?): Vec3
	if type(a) == "number" then
		self.x = a
		self.y = b :: number
		self.z = c :: number
	elseif getmetatable(a) == nil then
		local offset = b or 0
		local x, y, z = a[offset + 1], a[offset + 2], a[offset + 3]
		if offset < 0 or z == nil then
			-- Java reads values[offset] first, so that is the index it names if it is out of bounds.
			error(`Index {if offset < 0 then offset else math.max(offset, #a)} out of bounds for length {#a}`, 2)
		end
		self.x, self.y, self.z = x, y, z
	elseif b ~= nil then
		self.x, self.y, self.z = a.x, a.y, b
	else
		self.x, self.y, self.z = a.x, a.y, a.z
	end
	return self
end

function Vec3.div(self: Vec3, other: Vec3): Vec3
	self.x = f32(self.x / other.x)
	self.y = f32(self.y / other.y)
	self.z = f32(self.z / other.z)

	return self
end

-- Sets the components from the given spherical coordinate
-- @param azimuthalAngle The angle between x-axis in radians [0, 2pi]
-- @param polarAngle The angle between z-axis in radians [0, pi]
function Vec3.setFromSpherical(self: Vec3, azimuthalAngle: number, polarAngle: number): Vec3
	local cosPolar = Mathf.cos(polarAngle)
	local sinPolar = Mathf.sin(polarAngle)

	local cosAzim = Mathf.cos(azimuthalAngle)
	local sinAzim = Mathf.sin(azimuthalAngle)

	return self:set(f32(cosAzim * sinPolar), f32(sinAzim * sinPolar), cosPolar)
end

-- Sets this vector to a random direction, from Mathf.rand or the given Rand.
function Vec3.setToRandomDirection(self: Vec3, rand: any?): Vec3
	local r = rand or Mathf.rand
	local u = r:random(1)
	local v = r:random(1)

	local theta = f32(Mathf.PI2 * u) -- azimuthal angle
	local phi = f32(math.acos(f32(f32(2 * v) - 1))) -- polar angle

	return self:setFromSpherical(theta, phi)
end

-- cpy(): a copy of this vector. cpy(dest): sets dest to this vector, and returns it.
function Vec3.cpy(self: Vec3, dest: Vec3?): Vec3
	if dest ~= nil then
		return dest:set(self)
	end
	return Vec3.new(self)
end

-- The components the add and sub overloads take: a vector, a vector and a scale, x, y and z, or one value for all
-- three.
local function operand(a: any, b: number?, c: number?): (number, number, number)
	if type(a) == "number" then
		if c ~= nil then
			return a, b :: number, c
		end
		return a, a, a
	elseif b ~= nil then
		return f32(a.x * b), f32(a.y * b), f32(a.z * b)
	end
	return a.x, a.y, a.z
end

-- add(vector), add(vector, scale), add(x, y, z), add(values): adds to each component.
function Vec3.add(self: Vec3, a: any, b: number?, c: number?): Vec3
	local x, y, z = operand(a, b, c)
	return self:set(f32(self.x + x), f32(self.y + y), f32(self.z + z))
end

-- sub(vector), sub(vector, scale), sub(x, y, z), sub(value): subtracts from each component.
function Vec3.sub(self: Vec3, a: any, b: number?, c: number?): Vec3
	local x, y, z = operand(a, b, c)
	return self:set(f32(self.x - x), f32(self.y - y), f32(self.z - z))
end

-- scl(scalar), scl(other) with a Vec3, scl(vx, vy, vz): scales each component.
function Vec3.scl(self: Vec3, a: any, b: number?, c: number?): Vec3
	local x, y, z
	if type(a) == "number" then
		if c ~= nil then
			x, y, z = a, b :: number, c
		else
			x, y, z = a, a, a
		end
	else
		x, y, z = a.x, a.y, a.z
	end
	return self:set(f32(self.x * x), f32(self.y * y), f32(self.z * z))
end

-- mulAdd(vec, scalar) and mulAdd(vec, mulVec): adds vec, scaled by the scalar or by mulVec's components.
function Vec3.mulAdd(self: Vec3, vec: Vec3, a: any): Vec3
	local x, y, z
	if type(a) == "number" then
		x, y, z = a, a, a
	else
		x, y, z = a.x, a.y, a.z
	end
	self.x = f32(self.x + f32(vec.x * x))
	self.y = f32(self.y + f32(vec.y * y))
	self.z = f32(self.z + f32(vec.z * z))
	return self
end

-- @return Whether this and the other vector are equal
function Vec3.idt(self: Vec3, vector: Vec3): boolean
	return self.x == vector.x and self.y == vector.y and self.z == vector.z
end

function Vec3.within(self: Vec3, v: Vec3, dst: number): boolean
	return self:dst2(v) < f32(dst * dst)
end

function Vec3.nor(self: Vec3): Vec3
	local len2 = self:len2()
	if len2 == 0 or len2 == 1 then
		return self
	end
	return self:scl(f32(1 / f32(sqrt(len2))))
end

-- @return the angle to the other vector, in radians.
function Vec3.angleRad(self: Vec3, vector: Vec3): number
	local l = self:len()
	local l2 = vector:len()
	return f32(
		math.acos(
			Vec3.dot(
				f32(self.x / l),
				f32(self.y / l),
				f32(self.z / l),
				f32(vector.x / l2),
				f32(vector.y / l2),
				f32(vector.z / l2)
			)
		)
	)
end

-- @return the angle to the other vector, in degrees.
function Vec3.angle(self: Vec3, vector: Vec3): number
	return f32(self:angleRad(vector) * Mathf.radDeg)
end

-- crs(vector) and crs(x, y, z): sets this vector to the cross product between it and the other vector.
function Vec3.crs(self: Vec3, a: any, b: number?, c: number?): Vec3
	local x, y, z
	if type(a) == "number" then
		x, y, z = a, b :: number, c :: number
	else
		x, y, z = a.x, a.y, a.z
	end
	return self:set(
		f32(f32(self.y * z) - f32(self.z * y)),
		f32(f32(self.z * x) - f32(self.x * z)),
		f32(f32(self.x * y) - f32(self.y * x))
	)
end

-- Left-multiplies the vector by the given 4x3 column major matrix, a float[] (a Luau array). The matrix should be
-- composed by a 3x3 matrix representing rotation and scale plus a 1x3 matrix representing the translation.
function Vec3.mul4x3(self: Vec3, matrix: { number }): Vec3
	local x, y, z = self.x, self.y, self.z
	return self:set(
		f32(dot3(x, y, z, matrix[1], matrix[4], matrix[7]) + matrix[10]),
		f32(dot3(x, y, z, matrix[2], matrix[5], matrix[8]) + matrix[11]),
		f32(dot3(x, y, z, matrix[3], matrix[6], matrix[9]) + matrix[12])
	)
end

-- Left-multiplies the vector by the given matrix.
function Vec3.mul(self: Vec3, matrix: Mat.Mat): Vec3
	local l_mat = matrix.val
	local x, y, z = self.x, self.y, self.z
	return self:set(
		dot3(x, y, z, l_mat[1], l_mat[4], l_mat[7]),
		dot3(x, y, z, l_mat[2], l_mat[5], l_mat[8]),
		dot3(x, y, z, l_mat[3], l_mat[6], l_mat[9])
	)
end

-- Multiplies the vector by the transpose of the given matrix.
function Vec3.traMul(self: Vec3, matrix: Mat.Mat): Vec3
	local l_mat = matrix.val
	local x, y, z = self.x, self.y, self.z
	return self:set(
		dot3(x, y, z, l_mat[1], l_mat[2], l_mat[3]),
		dot3(x, y, z, l_mat[4], l_mat[5], l_mat[6]),
		dot3(x, y, z, l_mat[7], l_mat[8], l_mat[9])
	)
end

-- Rotates this vector by the given angle in degrees around the given axis.
function Vec3.rotate(self: Vec3, axis: Vec3, degrees: number): Vec3
	tmpMat:setToRotation(axis, degrees)
	return self:mul(tmpMat)
end

function Vec3.isUnit(self: Vec3, margin: number?): boolean
	return abs(f32(self:len2() - 1)) < (margin or f32(0.000000001))
end

function Vec3.isZero(self: Vec3, margin: number?): boolean
	if margin == nil then
		return self.x == 0 and self.y == 0 and self.z == 0
	end
	return self:len2() < margin
end

function Vec3.isOnLine(self: Vec3, other: Vec3, epsilon: number?): boolean
	return Vec3.len2(
		f32(f32(self.y * other.z) - f32(self.z * other.y)),
		f32(f32(self.z * other.x) - f32(self.x * other.z)),
		f32(f32(self.x * other.y) - f32(self.y * other.x))
	) <= (epsilon or Mathf.FLOAT_ROUNDING_ERROR)
end

function Vec3.isCollinear(self: Vec3, other: Vec3, epsilon: number?): boolean
	return self:isOnLine(other, epsilon) and self:hasSameDirection(other)
end

function Vec3.isCollinearOpposite(self: Vec3, other: Vec3, epsilon: number?): boolean
	return self:isOnLine(other, epsilon) and self:hasOppositeDirection(other)
end

function Vec3.isPerpendicular(self: Vec3, vector: Vec3, epsilon: number?): boolean
	return Mathf.zero(self:dot(vector), epsilon)
end

function Vec3.hasSameDirection(self: Vec3, vector: Vec3): boolean
	return self:dot(vector) > 0
end

function Vec3.hasOppositeDirection(self: Vec3, vector: Vec3): boolean
	return self:dot(vector) < 0
end

function Vec3.lerp(self: Vec3, target: Vec3, alpha: number): Vec3
	self.x = f32(self.x + f32(alpha * f32(target.x - self.x)))
	self.y = f32(self.y + f32(alpha * f32(target.y - self.y)))
	self.z = f32(self.z + f32(alpha * f32(target.z - self.z)))
	return self
end

function Vec3.interpolate(self: Vec3, target: Vec3, alpha: number, interpolator: (number) -> number): Vec3
	return self:lerp(target, Interp.apply(interpolator, 0, 1, alpha))
end

-- Spherically interpolates between this vector and the target vector by alpha which is in the range [0,1]. The
-- result is stored in this vector.
function Vec3.slerp(self: Vec3, target: Vec3, alpha: number): Vec3
	local dot = self:dot(target)
	-- If the inputs are too close for comfort, simply linearly interpolate.
	if dot > 0.9995 or dot < -0.9995 then
		return self:lerp(target, alpha)
	end

	-- theta0 = angle between input vectors
	local theta0 = f32(math.acos(dot))
	-- theta = angle between this vector and result
	local theta = f32(theta0 * alpha)

	local st = f32(math.sin(theta))
	local tx = f32(target.x - f32(self.x * dot))
	local ty = f32(target.y - f32(self.y * dot))
	local tz = f32(target.z - f32(self.z * dot))
	local l2 = sum3(tx, ty, tz)
	local dl = f32(st * (if l2 < f32(0.0001) then 1 else f32(1 / f32(sqrt(l2)))))

	return self:scl(f32(math.cos(theta))):add(f32(tx * dl), f32(ty * dl), f32(tz * dl)):nor()
end

-- Converts this Vec3 to a string in the format "(x,y,z)".
function Vec3.toString(self: Vec3): string
	return `({Num.floatToString(self.x)},{Num.floatToString(self.y)},{Num.floatToString(self.z)})`
end

Vec3.__tostring = Vec3.toString

-- Sets this Vec3 to the value represented by the specified string according to the format of toString().
function Vec3.fromString(self: Vec3, v: string): Vec3
	local s0 = string.find(v, ",", 2, true)
	local s1 = if s0 ~= nil then string.find(v, ",", s0 + 1, true) else nil
	if s0 ~= nil and s1 ~= nil and string.sub(v, 1, 1) == "(" and string.sub(v, -1) == ")" then
		local x = Num.parseFloat(string.sub(v, 2, s0 - 1))
		local y = Num.parseFloat(string.sub(v, s0 + 1, s1 - 1))
		local z = Num.parseFloat(string.sub(v, s1 + 1, -2))
		if x ~= nil and y ~= nil and z ~= nil then
			return self:set(x, y, z)
		end
	end
	error(`Malformed Vec3: {v}`, 2)
end

function Vec3.limit(self: Vec3, limit: number): Vec3
	return self:limit2(f32(limit * limit))
end

function Vec3.limit2(self: Vec3, limit2: number): Vec3
	local len2 = self:len2()
	if len2 > limit2 then
		self:scl(f32(sqrt(f32(limit2 / len2))))
	end
	return self
end

function Vec3.setLength(self: Vec3, len: number): Vec3
	return self:setLength2(f32(len * len))
end

function Vec3.setLength2(self: Vec3, len2: number): Vec3
	local oldLen2 = self:len2()
	return if oldLen2 == 0 or oldLen2 == len2 then self else self:scl(f32(sqrt(f32(len2 / oldLen2))))
end

function Vec3.clamp(self: Vec3, min: number, max: number): Vec3
	local len2 = self:len2()
	if len2 == 0 then
		return self
	end
	local max2 = f32(max * max)
	if len2 > max2 then
		return self:scl(f32(sqrt(f32(max2 / len2))))
	end
	local min2 = f32(min * min)
	if len2 < min2 then
		return self:scl(f32(sqrt(f32(min2 / len2))))
	end
	return self
end

-- Java's hashCode: from the components' Float.floatToIntBits.
function Vec3.hashCode(self: Vec3): number
	local prime = 31
	local result = 1
	result = Num.int32(prime * result + Num.floatToIntBits(self.x))
	result = Num.int32(prime * result + Num.floatToIntBits(self.y))
	result = Num.int32(prime * result + Num.floatToIntBits(self.z))
	return result
end

-- Java's equals: another Vec3 whose components have the same Float.floatToIntBits.
function Vec3.equals(self: Vec3, obj: any): boolean
	if rawequal(self, obj) then
		return true
	elseif obj == nil or getmetatable(obj) ~= Vec3 then
		return false
	end
	return Num.floatToIntBits(self.x) == Num.floatToIntBits(obj.x)
		and Num.floatToIntBits(self.y) == Num.floatToIntBits(obj.y)
		and Num.floatToIntBits(self.z) == Num.floatToIntBits(obj.z)
end

-- epsilonEquals(other, epsilon?): whether another Vec3 is within epsilon of this one on each axis.
-- epsilonEquals(x, y, z, epsilon?): whether (x, y, z) is. Epsilon defaults to Mathf.FLOAT_ROUNDING_ERROR.
function Vec3.epsilonEquals(self: Vec3, a: any, b: number?, c: number?, d: number?): boolean
	local x, y, z, epsilon
	if type(a) == "number" then
		x, y, z, epsilon = a, b :: number, c :: number, d or Mathf.FLOAT_ROUNDING_ERROR
	else
		if a == nil then
			return false
		end
		x, y, z, epsilon = a.x, a.y, a.z, b or Mathf.FLOAT_ROUNDING_ERROR
	end
	if abs(f32(x - self.x)) > epsilon then
		return false
	end
	if abs(f32(y - self.y)) > epsilon then
		return false
	end
	return not (abs(f32(z - self.z)) > epsilon)
end

function Vec3.setZero(self: Vec3): Vec3
	self.x = 0
	self.y = 0
	self.z = 0
	return self
end

-- Java's statics, made here once the methods new() calls are in place.
Vec3.X = Vec3.new(1, 0, 0)
Vec3.Y = Vec3.new(0, 1, 0)
Vec3.Z = Vec3.new(0, 0, 1)
Vec3.Zero = Vec3.new(0, 0, 0)

-- The Vector defaults.
Vec3.plus = Vector.plus
Vec3.minus = Vector.minus
Vec3.unaryMinus = Vector.unaryMinus
Vec3.times = Vector.times

return Vec3
