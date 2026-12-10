--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/Mat.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; val from 1; overloads dispatch on arguments.

-- A 3x3 column major matrix; useful for 2D transforms.
-- @author mzechner
--
-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does, and the spec holds Mat to Java's bits.
-- - val is a Luau array: Java's val[M00] is val[M00 + 1]. The index constants keep Java's values.
-- - Java overloads by an argument's class. Here one method takes each set of overloads and tells them apart as it
--   runs: numbers by type(), a float[] as a table without a metatable, a Mat by its metatable, an Affine2 as any
--   other class, and a vector (a Vec2 or a Vec3) by its x and y. setToRotation(degrees), setToRotation(axis, degrees) and
--   setToRotation(axis, cos, sin) are one method too.
-- - The private static mul(float[], float[]) is the local mulArrays.
-- - toString() writes floats as Java's Float.toString() does.
local Mathf = require("./Mathf")
local Num = require("../../java/Num")

local f32 = Num.f32
local sqrt = math.sqrt

local Mat = {}
Mat.__index = Mat

Mat.M00 = 0
Mat.M01 = 3
Mat.M02 = 6
Mat.M10 = 1
Mat.M11 = 4
Mat.M12 = 7
Mat.M20 = 2
Mat.M21 = 5
Mat.M22 = 8

-- The Luau indices of Java's.
local M00, M01, M02 = 1, 4, 7
local M10, M11, M12 = 2, 5, 8
local M20, M21, M22 = 3, 6, 9

type Fields = {
	val: { number },
	tmp: { number },
}
export type Mat = typeof(setmetatable({} :: Fields, Mat))

-- Java's a1 * b1 + a2 * b2 + a3 * b3 in floats.
local function dot3(a1: number, b1: number, a2: number, b2: number, a3: number, b3: number): number
	return f32(f32(f32(a1 * b1) + f32(a2 * b2)) + f32(a3 * b3))
end

-- Java's a * b - c * d in floats.
local function cross(a: number, b: number, c: number, d: number): number
	return f32(f32(a * b) - f32(c * d))
end

-- Mat.new(): the identity matrix. Mat.new(matrix): a copy of another matrix. Mat.new(values): the first 9 values of
-- a float[] (a Luau array) of at least 9, in column major order.
function Mat.new(a: any?): Mat
	local self = setmetatable({ val = table.create(9, 0), tmp = table.create(9, 0) }, Mat)
	if a == nil then
		self:idt()
	else
		self:set(a)
	end
	return self
end

-- Multiplies matrix a with matrix b in the following manner: mul(A, B) => A := AB.
local function mulArrays(mata: { number }, matb: { number })
	local v00 = dot3(mata[M00], matb[M00], mata[M01], matb[M10], mata[M02], matb[M20])
	local v01 = dot3(mata[M00], matb[M01], mata[M01], matb[M11], mata[M02], matb[M21])
	local v02 = dot3(mata[M00], matb[M02], mata[M01], matb[M12], mata[M02], matb[M22])

	local v10 = dot3(mata[M10], matb[M00], mata[M11], matb[M10], mata[M12], matb[M20])
	local v11 = dot3(mata[M10], matb[M01], mata[M11], matb[M11], mata[M12], matb[M21])
	local v12 = dot3(mata[M10], matb[M02], mata[M11], matb[M12], mata[M12], matb[M22])

	local v20 = dot3(mata[M20], matb[M00], mata[M21], matb[M10], mata[M22], matb[M20])
	local v21 = dot3(mata[M20], matb[M01], mata[M21], matb[M11], mata[M22], matb[M21])
	local v22 = dot3(mata[M20], matb[M02], mata[M21], matb[M12], mata[M22], matb[M22])

	mata[M00] = v00
	mata[M10] = v10
	mata[M20] = v20
	mata[M01] = v01
	mata[M11] = v11
	mata[M21] = v21
	mata[M02] = v02
	mata[M12] = v12
	mata[M22] = v22
end

-- Sets this matrix to an orthographic projection.
function Mat.setOrtho(self: Mat, x: number, y: number, width: number, height: number): Mat
	local right, top = f32(x + width), f32(y + height)

	local x_orth = f32(2 / f32(right - x))
	local y_orth = f32(2 / f32(top - y))

	local tx = f32(-f32(right + x) / f32(right - x))
	local ty = f32(-f32(top + y) / f32(top - y))

	local val = self.val
	val[M00] = x_orth
	val[M11] = y_orth

	val[M02] = tx
	val[M12] = ty
	val[M22] = 1

	return self
end

-- Sets this matrix to the identity matrix
function Mat.idt(self: Mat): Mat
	local val = self.val
	val[M00] = 1
	val[M10] = 0
	val[M20] = 0
	val[M01] = 0
	val[M11] = 1
	val[M21] = 0
	val[M02] = 0
	val[M12] = 0
	val[M22] = 1
	return self
end

-- Postmultiplies this matrix with the provided matrix and stores the result in this matrix: A.mul(B) results in A := AB.
function Mat.mul(self: Mat, m: Mat): Mat
	mulArrays(self.val, m.val)
	return self
end

-- Premultiplies this matrix with the provided matrix and stores the result in this matrix: A.mulLeft(B) results in
-- A := BA.
function Mat.mulLeft(self: Mat, m: Mat): Mat
	local val = self.val
	local mv = m.val

	local v00 = dot3(mv[M00], val[M00], mv[M01], val[M10], mv[M02], val[M20])
	local v01 = dot3(mv[M00], val[M01], mv[M01], val[M11], mv[M02], val[M21])
	local v02 = dot3(mv[M00], val[M02], mv[M01], val[M12], mv[M02], val[M22])

	local v10 = dot3(mv[M10], val[M00], mv[M11], val[M10], mv[M12], val[M20])
	local v11 = dot3(mv[M10], val[M01], mv[M11], val[M11], mv[M12], val[M21])
	local v12 = dot3(mv[M10], val[M02], mv[M11], val[M12], mv[M12], val[M22])

	local v20 = dot3(mv[M20], val[M00], mv[M21], val[M10], mv[M22], val[M20])
	local v21 = dot3(mv[M20], val[M01], mv[M21], val[M11], mv[M22], val[M21])
	local v22 = dot3(mv[M20], val[M02], mv[M21], val[M12], mv[M22], val[M22])

	val[M00] = v00
	val[M10] = v10
	val[M20] = v20
	val[M01] = v01
	val[M11] = v11
	val[M21] = v21
	val[M02] = v02
	val[M12] = v12
	val[M22] = v22

	return self
end

-- Sets this matrix to a rotation matrix that will rotate any vector in counter-clockwise direction around the z-axis.
function Mat.setToRotationRad(self: Mat, radians: number): Mat
	local cos = f32(math.cos(radians))
	local sin = f32(math.sin(radians))
	local val = self.val

	val[M00] = cos
	val[M10] = sin
	val[M20] = 0

	val[M01] = -sin
	val[M11] = cos
	val[M21] = 0

	val[M02] = 0
	val[M12] = 0
	val[M22] = 1

	return self
end

-- setToRotation(degrees): a rotation by degrees around the z-axis, counter-clockwise. setToRotation(axis, degrees):
-- around the given axis, a Vec3. setToRotation(axis, cos, sin): by the angle whose cosine and sine are given.
function Mat.setToRotation(self: Mat, a: any, b: number?, c: number?): Mat
	if type(a) == "number" then
		return self:setToRotationRad(f32(Mathf.degreesToRadians * a))
	elseif c == nil then
		return self:setToRotation(a, Mathf.cosDeg(b :: number), Mathf.sinDeg(b :: number))
	end
	local axis, cos, sin = a, b :: number, c
	local val = self.val
	local oc = f32(1.0 - cos)
	local x, y, z = axis.x, axis.y, axis.z
	val[M00] = f32(f32(f32(oc * x) * x) + cos)
	val[M10] = f32(f32(f32(oc * x) * y) - f32(z * sin))
	val[M20] = f32(f32(f32(oc * z) * x) + f32(y * sin))
	val[M01] = f32(f32(f32(oc * x) * y) + f32(z * sin))
	val[M11] = f32(f32(f32(oc * y) * y) + cos)
	val[M21] = f32(f32(f32(oc * y) * z) - f32(x * sin))
	val[M02] = f32(f32(f32(oc * z) * x) - f32(y * sin))
	val[M12] = f32(f32(f32(oc * y) * z) + f32(x * sin))
	val[M22] = f32(f32(f32(oc * z) * z) + cos)
	return self
end

-- setToTranslation(x, y) and setToTranslation(translation): sets this matrix to a translation matrix.
function Mat.setToTranslation(self: Mat, a: any, b: number?): Mat
	local x, y
	if type(a) == "number" then
		x, y = a, b :: number
	else
		x, y = a.x, a.y
	end
	local val = self.val

	val[M00] = 1
	val[M10] = 0
	val[M20] = 0

	val[M01] = 0
	val[M11] = 1
	val[M21] = 0

	val[M02] = x
	val[M12] = y
	val[M22] = 1

	return self
end

-- setToScaling(scaleX, scaleY) and setToScaling(scale): sets this matrix to a scaling matrix.
function Mat.setToScaling(self: Mat, a: any, b: number?): Mat
	local x, y
	if type(a) == "number" then
		x, y = a, b :: number
	else
		x, y = a.x, a.y
	end
	local val = self.val
	val[M00] = x
	val[M10] = 0
	val[M20] = 0
	val[M01] = 0
	val[M11] = y
	val[M21] = 0
	val[M02] = 0
	val[M12] = 0
	val[M22] = 1
	return self
end

function Mat.toString(self: Mat): string
	local val = self.val
	local s = Num.floatToString
	return `[{s(val[M00])}|{s(val[M01])}|{s(val[M02])}]\n`
		.. `[{s(val[M10])}|{s(val[M11])}|{s(val[M12])}]\n`
		.. `[{s(val[M20])}|{s(val[M21])}|{s(val[M22])}]`
end

Mat.__tostring = Mat.toString

-- @return The determinant of this matrix
function Mat.det(self: Mat): number
	local val = self.val
	local result = f32(f32(val[M00] * val[M11]) * val[M22])
	result = f32(result + f32(f32(val[M01] * val[M12]) * val[M20]))
	result = f32(result + f32(f32(val[M02] * val[M10]) * val[M21]))
	result = f32(result - f32(f32(val[M00] * val[M12]) * val[M21]))
	result = f32(result - f32(f32(val[M01] * val[M10]) * val[M22]))
	result = f32(result - f32(f32(val[M02] * val[M11]) * val[M20]))
	return result
end

-- Inverts this matrix given that the determinant is != 0.
function Mat.inv(self: Mat): Mat
	local det = self:det()
	if det == 0 then
		error("Can't invert a singular matrix", 2)
	end

	local inv_det = f32(1.0 / det)
	local tmp, val = self.tmp, self.val

	tmp[M00] = cross(val[M11], val[M22], val[M21], val[M12])
	tmp[M10] = cross(val[M20], val[M12], val[M10], val[M22])
	tmp[M20] = cross(val[M10], val[M21], val[M20], val[M11])
	tmp[M01] = cross(val[M21], val[M02], val[M01], val[M22])
	tmp[M11] = cross(val[M00], val[M22], val[M20], val[M02])
	tmp[M21] = cross(val[M20], val[M01], val[M00], val[M21])
	tmp[M02] = cross(val[M01], val[M12], val[M11], val[M02])
	tmp[M12] = cross(val[M10], val[M02], val[M00], val[M12])
	tmp[M22] = cross(val[M00], val[M11], val[M10], val[M01])

	val[M00] = f32(inv_det * tmp[M00])
	val[M10] = f32(inv_det * tmp[M10])
	val[M20] = f32(inv_det * tmp[M20])
	val[M01] = f32(inv_det * tmp[M01])
	val[M11] = f32(inv_det * tmp[M11])
	val[M21] = f32(inv_det * tmp[M21])
	val[M02] = f32(inv_det * tmp[M02])
	val[M12] = f32(inv_det * tmp[M12])
	val[M22] = f32(inv_det * tmp[M22])

	return self
end

-- set(mat): copies the values from the provided matrix to this matrix. set(affine): the values of an Affine2, with
-- the last row (0, 0, 1). set(values): the first 9 values of a float[] (a Luau array) of at least 9, in column major
-- order.
function Mat.set(self: Mat, a: any): Mat
	local val = self.val
	if getmetatable(a) == Mat then
		table.move(a.val, 1, 9, 1, val)
	elseif getmetatable(a) == nil then
		if #a < 9 then
			error(`arraycopy: last source index 9 out of bounds for float[{#a}]`, 2)
		end
		table.move(a, 1, 9, 1, val)
	else
		val[M00] = a.m00
		val[M10] = a.m10
		val[M20] = 0
		val[M01] = a.m01
		val[M11] = a.m11
		val[M21] = 0
		val[M02] = a.m02
		val[M12] = a.m12
		val[M22] = 1
	end
	return self
end

-- trn(vector) with a Vec2 or a Vec3, and trn(x, y): adds a translational component to the matrix in the 3rd column.
-- The other columns are untouched.
function Mat.trn(self: Mat, a: any, b: number?): Mat
	local x, y
	if type(a) == "number" then
		x, y = a, b :: number
	else
		x, y = a.x, a.y
	end
	local val = self.val
	val[M02] = f32(val[M02] + x)
	val[M12] = f32(val[M12] + y)
	return self
end

-- translate(x, y) and translate(translation): postmultiplies this matrix by a translation matrix.
function Mat.translate(self: Mat, a: any, b: number?): Mat
	local x, y
	if type(a) == "number" then
		x, y = a, b :: number
	else
		x, y = a.x, a.y
	end
	local tmp = self.tmp
	tmp[M00] = 1
	tmp[M10] = 0
	tmp[M20] = 0

	tmp[M01] = 0
	tmp[M11] = 1
	tmp[M21] = 0

	tmp[M02] = x
	tmp[M12] = y
	tmp[M22] = 1
	mulArrays(self.val, tmp)
	return self
end

-- Postmultiplies this matrix with a (counter-clockwise) rotation matrix, by degrees.
function Mat.rotate(self: Mat, degrees: number): Mat
	return self:rotateRad(f32(Mathf.degreesToRadians * degrees))
end

-- Postmultiplies this matrix with a (counter-clockwise) rotation matrix, by radians.
function Mat.rotateRad(self: Mat, radians: number): Mat
	if radians == 0 then
		return self
	end
	local cos = f32(math.cos(radians))
	local sin = f32(math.sin(radians))
	local tmp = self.tmp

	tmp[M00] = cos
	tmp[M10] = sin
	tmp[M20] = 0

	tmp[M01] = -sin
	tmp[M11] = cos
	tmp[M21] = 0

	tmp[M02] = 0
	tmp[M12] = 0
	tmp[M22] = 1
	mulArrays(self.val, tmp)
	return self
end

-- scale(scaleX, scaleY) and scale(scale): postmultiplies this matrix with a scale matrix.
function Mat.scale(self: Mat, a: any, b: number?): Mat
	local x, y
	if type(a) == "number" then
		x, y = a, b :: number
	else
		x, y = a.x, a.y
	end
	local tmp = self.tmp
	tmp[M00] = x
	tmp[M10] = 0
	tmp[M20] = 0
	tmp[M01] = 0
	tmp[M11] = y
	tmp[M21] = 0
	tmp[M02] = 0
	tmp[M12] = 0
	tmp[M22] = 1
	mulArrays(self.val, tmp)
	return self
end

-- Get the values in this matrix: the Luau array itself, in column major order.
function Mat.getValues(self: Mat): { number }
	return self.val
end

function Mat.getTranslation(self: Mat, position: any): any
	position.x = self.val[M02]
	position.y = self.val[M12]
	return position
end

function Mat.getScale(self: Mat, scale: any): any
	local val = self.val
	scale.x = f32(sqrt(f32(f32(val[M00] * val[M00]) + f32(val[M01] * val[M01]))))
	scale.y = f32(sqrt(f32(f32(val[M10] * val[M10]) + f32(val[M11] * val[M11]))))
	return scale
end

function Mat.getRotation(self: Mat): number
	return f32(Mathf.radiansToDegrees * f32(math.atan2(self.val[M10], self.val[M00])))
end

function Mat.getRotationRad(self: Mat): number
	return f32(math.atan2(self.val[M10], self.val[M00]))
end

-- scl(scale) and scl(vector) with a Vec2 or a Vec3: scale the matrix in the both the x and y components by the
-- scalar value, or by the vector's x and y.
function Mat.scl(self: Mat, a: any): Mat
	local x, y
	if type(a) == "number" then
		x, y = a, a
	else
		x, y = a.x, a.y
	end
	local val = self.val
	val[M00] = f32(val[M00] * x)
	val[M11] = f32(val[M11] * y)
	return self
end

-- Transposes the current matrix.
function Mat.transpose(self: Mat): Mat
	-- Where MXY you do not have to change MXX
	local val = self.val
	local v01 = val[M10]
	local v02 = val[M20]
	local v10 = val[M01]
	local v12 = val[M21]
	local v20 = val[M02]
	local v21 = val[M12]
	val[M01] = v01
	val[M02] = v02
	val[M10] = v10
	val[M12] = v12
	val[M20] = v20
	val[M21] = v21
	return self
end

return Mat
