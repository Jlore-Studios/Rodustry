--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/Affine2.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; overloads dispatch on arguments.

-- A specialized 3x3 matrix that can represent sequences of 2D translations, scales, flips, rotations, and shears.
-- <a href="http://en.wikipedia.org/wiki/Affine_transformation">Affine transformations</a> preserve straight lines,
-- and parallel lines remain parallel after the transformation. Operations on affine matrices are faster because the
-- last row can always be assumed (0, 0, 1).
-- @author vmilea
--
-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does, and the spec holds Affine2 to Java's
--   bits.
-- - Java overloads by an argument's class and by arity. Here one method takes each set of overloads and tells them
--   apart as it runs: numbers by type(), an Affine2 by its metatable, a Mat as any other class, and a Vec2 where Java
--   takes one. setToRotation(degrees) and setToRotation(cos, sin) are one method, told apart by arity.
-- - setToProduct writes each field as Java does, in turn, so l or r being this matrix gives Java's result.
-- - applyTo returns nothing, as Java's does.
-- - toString() writes floats as Java's Float.toString() does, its last row as Java's ("[0.0|0.0|0.1]").
local Mathf = require("./Mathf")
local Num = require("../../java/Num")

local f32 = Num.f32

local Affine2 = {}
Affine2.__index = Affine2

type Fields = {
	m00: number,
	m01: number,
	m02: number,
	m10: number,
	m11: number,
	m12: number,
}
export type Affine2 = typeof(setmetatable({} :: Fields, Affine2))

-- Java's a * b + c * d in floats.
local function sum2(a: number, b: number, c: number, d: number): number
	return f32(f32(a * b) + f32(c * d))
end

-- Java's a * b - c * d in floats.
local function diff2(a: number, b: number, c: number, d: number): number
	return f32(f32(a * b) - f32(c * d))
end

-- The x and y of the overloads that take two floats or a Vec2.
local function xy(a: any, b: number?): (number, number)
	if type(a) == "number" then
		return a, b :: number
	end
	return a.x, a.y
end

-- Affine2.new(): the identity matrix. Affine2.new(other): a copy of another affine matrix.
function Affine2.new(other: Affine2?): Affine2
	local self = setmetatable({ m00 = 1, m01 = 0, m02 = 0, m10 = 0, m11 = 1, m12 = 0 } :: Fields, Affine2)
	if other ~= nil then
		self:set(other)
	end
	return self
end

-- Sets this matrix to the identity matrix
function Affine2.idt(self: Affine2): Affine2
	self.m00 = 1
	self.m01 = 0
	self.m02 = 0
	self.m10 = 0
	self.m11 = 1
	self.m12 = 0
	return self
end

-- set(other): copies the values from the provided affine matrix to this matrix. set(matrix): copies a Mat's first
-- two rows, which should be affine (the last row (0, 0, 1)).
function Affine2.set(self: Affine2, other: any): Affine2
	if getmetatable(other) == Affine2 then
		self.m00 = other.m00
		self.m01 = other.m01
		self.m02 = other.m02
		self.m10 = other.m10
		self.m11 = other.m11
		self.m12 = other.m12
		return self
	end
	-- A Mat: Java's other[Mat.M00] is val[M00 + 1].
	local val = other.val
	self.m00 = val[1]
	self.m01 = val[4]
	self.m02 = val[7]
	self.m10 = val[2]
	self.m11 = val[5]
	self.m12 = val[8]
	return self
end

-- setToTranslation(x, y) and setToTranslation(trn): sets this matrix to a translation matrix.
function Affine2.setToTranslation(self: Affine2, a: any, b: number?): Affine2
	local x, y = xy(a, b)
	self.m00 = 1
	self.m01 = 0
	self.m02 = x
	self.m10 = 0
	self.m11 = 1
	self.m12 = y
	return self
end

-- setToScaling(scaleX, scaleY) and setToScaling(scale): sets this matrix to a scaling matrix.
function Affine2.setToScaling(self: Affine2, a: any, b: number?): Affine2
	local scaleX, scaleY = xy(a, b)
	self.m00 = scaleX
	self.m01 = 0
	self.m02 = 0
	self.m10 = 0
	self.m11 = scaleY
	self.m12 = 0
	return self
end

-- Sets this matrix to the rotation with the given cosine and sine.
local function setRotation(self: Affine2, cos: number, sin: number): Affine2
	self.m00 = cos
	self.m01 = -sin
	self.m02 = 0
	self.m10 = sin
	self.m11 = cos
	self.m12 = 0
	return self
end

-- setToRotation(degrees): sets this matrix to a rotation matrix that will rotate any vector in counter-clockwise
-- direction around the z-axis. setToRotation(cos, sin): the same, by the angle whose cosine and sine are given.
function Affine2.setToRotation(self: Affine2, a: number, b: number?): Affine2
	if b ~= nil then
		return setRotation(self, a, b)
	end
	local cos = Mathf.cosDeg(a)
	local sin = Mathf.sinDeg(a)
	return setRotation(self, cos, sin)
end

-- Sets this matrix to a rotation matrix that will rotate any vector in counter-clockwise direction around the z-axis.
function Affine2.setToRotationRad(self: Affine2, radians: number): Affine2
	local cos = Mathf.cos(radians)
	local sin = Mathf.sin(radians)
	return setRotation(self, cos, sin)
end

-- setToShearing(shearX, shearY) and setToShearing(shear): sets this matrix to a shearing matrix.
function Affine2.setToShearing(self: Affine2, a: any, b: number?): Affine2
	local shearX, shearY = xy(a, b)
	self.m00 = 1
	self.m01 = shearX
	self.m02 = 0
	self.m10 = shearY
	self.m11 = 1
	self.m12 = 0
	return self
end

-- Sets this matrix to a concatenation of translation, rotation (by sin and cos) and scale: the cosine and sine are
-- read only when the angle isn't 0.
local function setTrnRotScl(
	self: Affine2,
	x: number,
	y: number,
	angle: number,
	scaleX: number,
	scaleY: number,
	sinOf: (number) -> number,
	cosOf: (number) -> number
): Affine2
	self.m02 = x
	self.m12 = y
	if angle == 0 then
		self.m00 = scaleX
		self.m01 = 0
		self.m10 = 0
		self.m11 = scaleY
	else
		local sin = sinOf(angle)
		local cos = cosOf(angle)
		self.m00 = f32(cos * scaleX)
		self.m01 = f32(-sin * scaleY)
		self.m10 = f32(sin * scaleX)
		self.m11 = f32(cos * scaleY)
	end
	return self
end

-- The (x, y, angle, scaleX, scaleY) of the overloads that take five floats, or a Vec2, an angle and a Vec2.
local function trnRotScl(a: any, b: any, c: any, d: number?, e: number?): (number, number, number, number, number)
	if type(a) == "number" then
		return a, b, c, d :: number, e :: number
	end
	return a.x, a.y, b, c.x, c.y
end

-- setToTrnRotScl(x, y, degrees, scaleX, scaleY) and setToTrnRotScl(trn, degrees, scale): sets this matrix to a
-- concatenation of translation, rotation and scale. It is a more efficient form for:
-- idt().translate(x, y).rotate(degrees).scale(scaleX, scaleY)
function Affine2.setToTrnRotScl(self: Affine2, a: any, b: any, c: any, d: number?, e: number?): Affine2
	local x, y, degrees, scaleX, scaleY = trnRotScl(a, b, c, d, e)
	return setTrnRotScl(self, x, y, degrees, scaleX, scaleY, Mathf.sinDeg, Mathf.cosDeg)
end

local function sinRad(radians: number): number
	return Mathf.sin(radians)
end

local function cosRad(radians: number): number
	return Mathf.cos(radians)
end

-- setToTrnRotRadScl(x, y, radians, scaleX, scaleY) and setToTrnRotRadScl(trn, radians, scale): as setToTrnRotScl,
-- in radians.
function Affine2.setToTrnRotRadScl(self: Affine2, a: any, b: any, c: any, d: number?, e: number?): Affine2
	local x, y, radians, scaleX, scaleY = trnRotScl(a, b, c, d, e)
	return setTrnRotScl(self, x, y, radians, scaleX, scaleY, sinRad, cosRad)
end

-- setToTrnScl(x, y, scaleX, scaleY) and setToTrnScl(trn, scale): sets this matrix to a concatenation of translation
-- and scale. It is a more efficient form for: idt().translate(x, y).scale(scaleX, scaleY)
function Affine2.setToTrnScl(self: Affine2, a: any, b: any, c: number?, d: number?): Affine2
	local x, y, scaleX, scaleY
	if type(a) == "number" then
		x, y, scaleX, scaleY = a, b, c :: number, d :: number
	else
		x, y, scaleX, scaleY = a.x, a.y, b.x, b.y
	end
	self.m00 = scaleX
	self.m01 = 0
	self.m02 = x
	self.m10 = 0
	self.m11 = scaleY
	self.m12 = y
	return self
end

-- Sets this matrix to the product of two matrices.
-- @param l Left matrix.
-- @param r Right matrix.
function Affine2.setToProduct(self: Affine2, l: Affine2, r: Affine2): Affine2
	self.m00 = sum2(l.m00, r.m00, l.m01, r.m10)
	self.m01 = sum2(l.m00, r.m01, l.m01, r.m11)
	self.m02 = f32(sum2(l.m00, r.m02, l.m01, r.m12) + l.m02)
	self.m10 = sum2(l.m10, r.m00, l.m11, r.m10)
	self.m11 = sum2(l.m10, r.m01, l.m11, r.m11)
	self.m12 = f32(sum2(l.m10, r.m02, l.m11, r.m12) + l.m12)
	return self
end

-- Inverts this matrix given that the determinant is != 0.
function Affine2.inv(self: Affine2): Affine2
	local det = self:det()
	if det == 0 then
		error("Can't invert a singular affine matrix", 2)
	end

	local invDet = f32(1.0 / det)

	local tmp00 = self.m11
	local tmp01 = -self.m01
	local tmp02 = diff2(self.m01, self.m12, self.m11, self.m02)
	local tmp10 = -self.m10
	local tmp11 = self.m00
	local tmp12 = diff2(self.m10, self.m02, self.m00, self.m12)

	self.m00 = f32(invDet * tmp00)
	self.m01 = f32(invDet * tmp01)
	self.m02 = f32(invDet * tmp02)
	self.m10 = f32(invDet * tmp10)
	self.m11 = f32(invDet * tmp11)
	self.m12 = f32(invDet * tmp12)
	return self
end

-- Postmultiplies this matrix with the provided matrix and stores the result in this matrix.
function Affine2.mul(self: Affine2, other: Affine2): Affine2
	local tmp00 = sum2(self.m00, other.m00, self.m01, other.m10)
	local tmp01 = sum2(self.m00, other.m01, self.m01, other.m11)
	local tmp02 = f32(sum2(self.m00, other.m02, self.m01, other.m12) + self.m02)
	local tmp10 = sum2(self.m10, other.m00, self.m11, other.m10)
	local tmp11 = sum2(self.m10, other.m01, self.m11, other.m11)
	local tmp12 = f32(sum2(self.m10, other.m02, self.m11, other.m12) + self.m12)

	self.m00 = tmp00
	self.m01 = tmp01
	self.m02 = tmp02
	self.m10 = tmp10
	self.m11 = tmp11
	self.m12 = tmp12
	return self
end

-- Premultiplies this matrix with the provided matrix and stores the result in this matrix.
function Affine2.preMul(self: Affine2, other: Affine2): Affine2
	local tmp00 = sum2(other.m00, self.m00, other.m01, self.m10)
	local tmp01 = sum2(other.m00, self.m01, other.m01, self.m11)
	local tmp02 = f32(sum2(other.m00, self.m02, other.m01, self.m12) + other.m02)
	local tmp10 = sum2(other.m10, self.m00, other.m11, self.m10)
	local tmp11 = sum2(other.m10, self.m01, other.m11, self.m11)
	local tmp12 = f32(sum2(other.m10, self.m02, other.m11, self.m12) + other.m12)

	self.m00 = tmp00
	self.m01 = tmp01
	self.m02 = tmp02
	self.m10 = tmp10
	self.m11 = tmp11
	self.m12 = tmp12
	return self
end

-- translate(x, y) and translate(trn): postmultiplies this matrix by a translation matrix.
function Affine2.translate(self: Affine2, a: any, b: number?): Affine2
	local x, y = xy(a, b)
	self.m02 = f32(self.m02 + sum2(self.m00, x, self.m01, y))
	self.m12 = f32(self.m12 + sum2(self.m10, x, self.m11, y))
	return self
end

-- preTranslate(x, y) and preTranslate(trn): premultiplies this matrix by a translation matrix.
function Affine2.preTranslate(self: Affine2, a: any, b: number?): Affine2
	local x, y = xy(a, b)
	self.m02 = f32(self.m02 + x)
	self.m12 = f32(self.m12 + y)
	return self
end

-- scale(scaleX, scaleY) and scale(scale): postmultiplies this matrix with a scale matrix.
function Affine2.scale(self: Affine2, a: any, b: number?): Affine2
	local scaleX, scaleY = xy(a, b)
	self.m00 = f32(self.m00 * scaleX)
	self.m01 = f32(self.m01 * scaleY)
	self.m10 = f32(self.m10 * scaleX)
	self.m11 = f32(self.m11 * scaleY)
	return self
end

-- preScale(scaleX, scaleY) and preScale(scale): premultiplies this matrix with a scale matrix.
function Affine2.preScale(self: Affine2, a: any, b: number?): Affine2
	local scaleX, scaleY = xy(a, b)
	self.m00 = f32(self.m00 * scaleX)
	self.m01 = f32(self.m01 * scaleX)
	self.m02 = f32(self.m02 * scaleX)
	self.m10 = f32(self.m10 * scaleY)
	self.m11 = f32(self.m11 * scaleY)
	self.m12 = f32(self.m12 * scaleY)
	return self
end

-- Postmultiplies this matrix with the rotation whose cosine and sine are given.
local function rotateBy(self: Affine2, cos: number, sin: number): Affine2
	local tmp00 = sum2(self.m00, cos, self.m01, sin)
	local tmp01 = sum2(self.m00, -sin, self.m01, cos)
	local tmp10 = sum2(self.m10, cos, self.m11, sin)
	local tmp11 = sum2(self.m10, -sin, self.m11, cos)

	self.m00 = tmp00
	self.m01 = tmp01
	self.m10 = tmp10
	self.m11 = tmp11
	return self
end

-- Postmultiplies this matrix with a (counter-clockwise) rotation matrix, by degrees.
function Affine2.rotate(self: Affine2, degrees: number): Affine2
	if degrees == 0 then
		return self
	end
	local cos = Mathf.cosDeg(degrees)
	local sin = Mathf.sinDeg(degrees)
	return rotateBy(self, cos, sin)
end

-- Postmultiplies this matrix with a (counter-clockwise) rotation matrix, by radians.
function Affine2.rotateRad(self: Affine2, radians: number): Affine2
	if radians == 0 then
		return self
	end
	local cos = Mathf.cos(radians)
	local sin = Mathf.sin(radians)
	return rotateBy(self, cos, sin)
end

-- Premultiplies this matrix with the rotation whose cosine and sine are given.
local function preRotateBy(self: Affine2, cos: number, sin: number): Affine2
	local tmp00 = diff2(cos, self.m00, sin, self.m10)
	local tmp01 = diff2(cos, self.m01, sin, self.m11)
	local tmp02 = diff2(cos, self.m02, sin, self.m12)
	local tmp10 = sum2(sin, self.m00, cos, self.m10)
	local tmp11 = sum2(sin, self.m01, cos, self.m11)
	local tmp12 = sum2(sin, self.m02, cos, self.m12)

	self.m00 = tmp00
	self.m01 = tmp01
	self.m02 = tmp02
	self.m10 = tmp10
	self.m11 = tmp11
	self.m12 = tmp12
	return self
end

-- Premultiplies this matrix with a (counter-clockwise) rotation matrix, by degrees.
function Affine2.preRotate(self: Affine2, degrees: number): Affine2
	if degrees == 0 then
		return self
	end
	local cos = Mathf.cosDeg(degrees)
	local sin = Mathf.sinDeg(degrees)
	return preRotateBy(self, cos, sin)
end

-- Premultiplies this matrix with a (counter-clockwise) rotation matrix, by radians.
function Affine2.preRotateRad(self: Affine2, radians: number): Affine2
	if radians == 0 then
		return self
	end
	local cos = Mathf.cos(radians)
	local sin = Mathf.sin(radians)
	return preRotateBy(self, cos, sin)
end

-- shear(shearX, shearY) and shear(shear): postmultiplies this matrix by a shear matrix.
function Affine2.shear(self: Affine2, a: any, b: number?): Affine2
	local shearX, shearY = xy(a, b)
	local tmp0 = f32(self.m00 + f32(shearY * self.m01))
	local tmp1 = f32(self.m01 + f32(shearX * self.m00))
	self.m00 = tmp0
	self.m01 = tmp1

	tmp0 = f32(self.m10 + f32(shearY * self.m11))
	tmp1 = f32(self.m11 + f32(shearX * self.m10))
	self.m10 = tmp0
	self.m11 = tmp1
	return self
end

-- preShear(shearX, shearY) and preShear(shear): premultiplies this matrix by a shear matrix.
function Affine2.preShear(self: Affine2, a: any, b: number?): Affine2
	local shearX, shearY = xy(a, b)
	local tmp00 = f32(self.m00 + f32(shearX * self.m10))
	local tmp01 = f32(self.m01 + f32(shearX * self.m11))
	local tmp02 = f32(self.m02 + f32(shearX * self.m12))
	local tmp10 = f32(self.m10 + f32(shearY * self.m00))
	local tmp11 = f32(self.m11 + f32(shearY * self.m01))
	local tmp12 = f32(self.m12 + f32(shearY * self.m02))

	self.m00 = tmp00
	self.m01 = tmp01
	self.m02 = tmp02
	self.m10 = tmp10
	self.m11 = tmp11
	self.m12 = tmp12
	return self
end

-- Calculates the determinant of the matrix.
function Affine2.det(self: Affine2): number
	return diff2(self.m00, self.m11, self.m01, self.m10)
end

-- Get the x-y translation component of the matrix.
-- @param position Output vector.
function Affine2.getTranslation(self: Affine2, position: any): any
	position.x = self.m02
	position.y = self.m12
	return position
end

-- Check if the this is a plain translation matrix.
function Affine2.isTranslation(self: Affine2): boolean
	return self.m00 == 1 and self.m11 == 1 and self.m01 == 0 and self.m10 == 0
end

-- Check if this is an indentity matrix.
function Affine2.isIdt(self: Affine2): boolean
	return self.m00 == 1 and self.m02 == 0 and self.m12 == 0 and self.m11 == 1 and self.m01 == 0 and self.m10 == 0
end

-- Applies the affine transformation on a vector.
function Affine2.applyTo(self: Affine2, point: any)
	local x = point.x
	local y = point.y
	point.x = f32(sum2(self.m00, x, self.m01, y) + self.m02)
	point.y = f32(sum2(self.m10, x, self.m11, y) + self.m12)
end

function Affine2.toString(self: Affine2): string
	local s = Num.floatToString
	return `[{s(self.m00)}|{s(self.m01)}|{s(self.m02)}]\n[{s(self.m10)}|{s(self.m11)}|{s(self.m12)}]\n[0.0|0.0|0.1]`
end

Affine2.__tostring = Affine2.toString

return Affine2
