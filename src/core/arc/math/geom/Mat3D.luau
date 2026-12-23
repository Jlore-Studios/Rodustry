--!strict
-- Rodustry: derived from Arc extensions/g3d/src/arc/math/geom/Mat3D.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: floats rounded per step; val from 1; overloads dispatch on arguments.

-- Encapsulates a column major 4 by 4 matrix. Like the Vec3 class it allows the chaining of methods by returning a
-- reference to itself: Mat3D.new():trn(position):mul(camera.combined).
-- @author badlogicgames@gmail.com
--
-- The translation:
-- - val is a Luau array: Java's val[M00] is val[M00 + 1]. The index constants keep Java's values, and offsets stay
--   Java's, from 0.
-- - Java's overloads of a name are one method that tells them apart as it runs: numbers by type(), a float[] as a
--   table without a metatable, a Vec3, a Quat, a Mat3D and a Mat by their metatables, and an Affine2 as any other
--   class. mul, inv, det, prj and rot are static methods of float[]s as well.
-- - The instance and the static det and inv, which write the same formulas twice, share theirs.
local Mat = require("../Mat")
local Mathf = require("../Mathf")
local Num = require("../../../java/Num")
local Quat = require("./Quat")
local Vec3 = require("./Vec3")

local f32 = Num.f32
local sqrt, abs = math.sqrt, math.abs

local Mat3D = {}
Mat3D.__index = Mat3D

-- XX: Typically the unrotated X component for scaling, also the cosine of the angle when rotated on the Y and/or Z
-- axis. On Vec3 multiplication this value is multiplied with the source X component and added to the target X
-- component.
Mat3D.M00 = 0
-- XY: Typically the negative sine of the angle when rotated on the Z axis.
Mat3D.M01 = 4
-- XZ: Typically the sine of the angle when rotated on the Y axis.
Mat3D.M02 = 8
-- XW: Typically the translation of the X component.
Mat3D.M03 = 12
-- YX: Typically the sine of the angle when rotated on the Z axis.
Mat3D.M10 = 1
-- YY: Typically the unrotated Y component for scaling, also the cosine of the angle when rotated on the X and/or Z axis.
Mat3D.M11 = 5
-- YZ: Typically the negative sine of the angle when rotated on the X axis.
Mat3D.M12 = 9
-- YW: Typically the translation of the Y component.
Mat3D.M13 = 13
-- ZX: Typically the negative sine of the angle when rotated on the Y axis.
Mat3D.M20 = 2
-- ZY: Typically the sine of the angle when rotated on the X axis.
Mat3D.M21 = 6
-- ZZ: Typically the unrotated Z component for scaling, also the cosine of the angle when rotated on the X and/or Y axis.
Mat3D.M22 = 10
-- ZW: Typically the translation of the Z component.
Mat3D.M23 = 14
-- WX, WY and WZ: Typically the value zero. On Vec3 multiplication these are ignored.
Mat3D.M30 = 3
Mat3D.M31 = 7
Mat3D.M32 = 11
-- WW: Typically the value one. On Vec3 multiplication this value is ignored.
Mat3D.M33 = 15

-- The Luau indices of Java's.
local M00, M01, M02, M03 = 1, 5, 9, 13
local M10, M11, M12, M13 = 2, 6, 10, 14
local M20, M21, M22, M23 = 3, 7, 11, 15
local M30, M31, M32, M33 = 4, 8, 12, 16

type Fields = {
	val: { number },
}
export type Mat3D = typeof(setmetatable({} :: Fields, Mat3D))

local tmp: { number } = table.create(16, 0)
local tmp2: { number } = table.create(16, 0)

-- Java's sums of products in floats.
local function dot3(a1: number, b1: number, a2: number, b2: number, a3: number, b3: number): number
	return f32(f32(f32(a1 * b1) + f32(a2 * b2)) + f32(a3 * b3))
end

local function dot4(
	a1: number,
	b1: number,
	a2: number,
	b2: number,
	a3: number,
	b3: number,
	a4: number,
	b4: number
): number
	return f32(f32(f32(f32(a1 * b1) + f32(a2 * b2)) + f32(a3 * b3)) + f32(a4 * b4))
end

local function mul3(a: number, b: number, c: number): number
	return f32(f32(a * b) * c)
end

local function mul4(a: number, b: number, c: number, d: number): number
	return f32(f32(f32(a * b) * c) * d)
end

local function sum6(a: number, b: number, c: number, d: number, e: number, f: number): number
	return f32(f32(f32(f32(f32(a + b) + c) + d) + e) + f)
end

-- Mat3D.new(): the identity matrix. Mat3D.new(matrix) and Mat3D.new(values): a copy of a Mat3D, and of the first 16
-- values of a float[]. Mat3D.new(quat): a rotation. Mat3D.new(position, rotation, scale): all three, the rotation
-- normalized.
function Mat3D.new(a: any, b: any, c: any): Mat3D
	local self = setmetatable({ val = table.create(16, 0) } :: Fields, Mat3D)
	if a == nil then
		self.val[M00] = 1
		self.val[M11] = 1
		self.val[M22] = 1
		self.val[M33] = 1
	else
		(self :: any):set(a, b, c) -- set comes later.
	end
	return self
end

-- set(translation, rotation) and with a scale, by their components.
local function setTransform(
	self: Mat3D,
	translationX: number,
	translationY: number,
	translationZ: number,
	quaternionX: number,
	quaternionY: number,
	quaternionZ: number,
	quaternionW: number,
	scaleX: number?,
	scaleY: number?,
	scaleZ: number?
): Mat3D
	local val = self.val
	local xs, ys, zs = f32(quaternionX * 2), f32(quaternionY * 2), f32(quaternionZ * 2)
	local wx, wy, wz = f32(quaternionW * xs), f32(quaternionW * ys), f32(quaternionW * zs)
	local xx, xy, xz = f32(quaternionX * xs), f32(quaternionX * ys), f32(quaternionX * zs)
	local yy, yz, zz = f32(quaternionY * ys), f32(quaternionY * zs), f32(quaternionZ * zs)

	val[M00] = f32(1 - f32(yy + zz))
	val[M01] = f32(xy - wz)
	val[M02] = f32(xz + wy)
	val[M03] = translationX

	val[M10] = f32(xy + wz)
	val[M11] = f32(1 - f32(xx + zz))
	val[M12] = f32(yz - wx)
	val[M13] = translationY

	val[M20] = f32(xz - wy)
	val[M21] = f32(yz + wx)
	val[M22] = f32(1 - f32(xx + yy))
	val[M23] = translationZ

	if scaleX ~= nil then
		local sy, sz = scaleY :: number, scaleZ :: number
		for row = 0, 2 do
			val[M00 + row] = f32(scaleX * val[M00 + row])
			val[M01 + row] = f32(sy * val[M01 + row])
			val[M02 + row] = f32(sz * val[M02 + row])
		end
	end

	val[M30] = 0
	val[M31] = 0
	val[M32] = 0
	val[M33] = 1
	return self
end

-- By the arguments:
-- - set(matrix): a copy of a Mat3D. set(values): the first 16 values of a float[], in column major order.
-- - set(quat) and set(x, y, z, w): a rotation matrix representing the quaternion.
-- - set(position, orientation), set(position, orientation, scale), and both by their components, 7 or 10 numbers: a
--   translation, a rotation, which must be normalized, and a scale.
-- - set(xAxis, yAxis, zAxis, pos): the four columns of the matrix, the axes of the vector space it creates and the
--   translation.
-- - set(mat): a 3x3 Mat, with the third column set to (0,0,1,0).
-- - set(affine): an Affine2, mapped as
--       [  M00  M01   0   M02  ]
--       [  M10  M11   0   M12  ]
--       [   0    0    1    0   ]
--       [   0    0    0    1   ]
function Mat3D.set(
	self: Mat3D,
	a: any,
	b: any,
	c: any,
	d: any,
	e: any,
	f: any,
	g: any,
	h: any,
	i: any,
	j: any
): Mat3D
	if type(a) == "number" then
		if e == nil then
			return setTransform(self, 0, 0, 0, a, b, c, d)
		end
		return setTransform(self, a, b, c, d, e, f, g, h, i, j)
	end

	local val = self.val
	local class = getmetatable(a)
	if class == nil then
		table.move(a, 1, 16, 1, val)
	elseif class == Mat3D then
		table.move(a.val, 1, 16, 1, val)
	elseif class == Quat then
		return setTransform(self, 0, 0, 0, a.x, a.y, a.z, a.w)
	elseif class == Vec3 and c == nil then
		return setTransform(self, a.x, a.y, a.z, b.x, b.y, b.z, b.w)
	elseif class == Vec3 and d == nil then
		return setTransform(self, a.x, a.y, a.z, b.x, b.y, b.z, b.w, c.x, c.y, c.z)
	elseif class == Vec3 then
		val[M00] = a.x
		val[M01] = a.y
		val[M02] = a.z
		val[M10] = b.x
		val[M11] = b.y
		val[M12] = b.z
		val[M20] = c.x
		val[M21] = c.y
		val[M22] = c.z
		val[M03] = d.x
		val[M13] = d.y
		val[M23] = d.z
		val[M30] = 0
		val[M31] = 0
		val[M32] = 0
		val[M33] = 1
	elseif class == Mat then
		local from = a.val
		val[1] = from[1]
		val[2] = from[2]
		val[3] = from[3]
		val[4] = 0
		val[5] = from[4]
		val[6] = from[5]
		val[7] = from[6]
		val[8] = 0
		val[9] = 0
		val[10] = 0
		val[11] = 1
		val[12] = 0
		val[13] = from[7]
		val[14] = from[8]
		val[15] = 0
		val[16] = from[9]
	else
		val[M00] = a.m00
		val[M10] = a.m10
		val[M20] = 0
		val[M30] = 0
		val[M01] = a.m01
		val[M11] = a.m11
		val[M21] = 0
		val[M31] = 0
		val[M02] = 0
		val[M12] = 0
		val[M22] = 1
		val[M32] = 0
		val[M03] = a.m02
		val[M13] = a.m12
		val[M23] = 0
		val[M33] = 1
	end
	return self
end

-- A copy of this matrix.
function Mat3D.cpy(self: Mat3D): Mat3D
	return Mat3D.new(self)
end

-- trn(vector) and trn(x, y, z): adds a translational component to the matrix in the 4th column. The other columns are
-- untouched.
function Mat3D.trn(self: Mat3D, a: any, y: number?, z: number?): Mat3D
	if type(a) ~= "number" then
		return self:trn(a.x, a.y, a.z)
	end
	local val = self.val
	val[M03] = f32(val[M03] + a)
	val[M13] = f32(val[M13] + (y :: number))
	val[M23] = f32(val[M23] + (z :: number))
	return self
end

-- The backing float array.
function Mat3D.getValues(self: Mat3D): { number }
	return self.val
end

-- A:mul(B): postmultiplies this matrix with the given matrix, A := AB. Mat3D.mul(mata, matb): the same for float[]s.
function Mat3D.mul(a: any, b: any): any
	local isMatrix = getmetatable(a) == Mat3D
	local mata: { number } = if isMatrix then a.val else a
	local matb: { number } = if isMatrix then b.val else b
	for row = 0, 3 do
		local a0, a1, a2, a3 = mata[M00 + row], mata[M01 + row], mata[M02 + row], mata[M03 + row]
		tmp[M00 + row] = dot4(a0, matb[M00], a1, matb[M10], a2, matb[M20], a3, matb[M30])
		tmp[M01 + row] = dot4(a0, matb[M01], a1, matb[M11], a2, matb[M21], a3, matb[M31])
		tmp[M02 + row] = dot4(a0, matb[M02], a1, matb[M12], a2, matb[M22], a3, matb[M32])
		tmp[M03 + row] = dot4(a0, matb[M03], a1, matb[M13], a2, matb[M23], a3, matb[M33])
	end
	table.move(tmp, 1, 16, 1, mata)
	return if isMatrix then a else nil
end

local tmpMat = Mat3D.new()

-- A:mulLeft(B): premultiplies this matrix with the given matrix, A := BA.
function Mat3D.mulLeft(self: Mat3D, matrix: Mat3D): Mat3D
	tmpMat:set(matrix)
	Mat3D.mul(tmpMat.val, self.val)
	return self:set(tmpMat)
end

-- Transposes the matrix.
function Mat3D.tra(self: Mat3D): Mat3D
	local val = self.val
	for row = 0, 3 do
		for column = 0, 3 do
			tmp[1 + row + column * 4] = val[1 + column + row * 4]
		end
	end
	return self:set(tmp)
end

-- Sets the matrix to an identity matrix.
function Mat3D.idt(self: Mat3D): Mat3D
	local val = self.val
	for i = 1, 16 do
		val[i] = 0
	end
	val[M00] = 1
	val[M11] = 1
	val[M22] = 1
	val[M33] = 1
	return self
end

-- m:det(): the determinant of this matrix. Mat3D.det(val): of a float[].
function Mat3D.det(a: any): number
	local val: { number } = if getmetatable(a) == Mat3D then a.val else a
	local m00, m10, m20, m30 = val[M00], val[M10], val[M20], val[M30]
	local m01, m11, m21, m31 = val[M01], val[M11], val[M21], val[M31]
	local m02, m12, m22, m32 = val[M02], val[M12], val[M22], val[M32]
	local m03, m13, m23, m33 = val[M03], val[M13], val[M23], val[M33]
	local d = sum6(
		mul4(m30, m21, m12, m03),
		-mul4(m20, m31, m12, m03),
		-mul4(m30, m11, m22, m03),
		mul4(m10, m31, m22, m03),
		mul4(m20, m11, m32, m03),
		-mul4(m10, m21, m32, m03)
	)
	d = sum6(
		d,
		-mul4(m30, m21, m02, m13),
		mul4(m20, m31, m02, m13),
		mul4(m30, m01, m22, m13),
		-mul4(m00, m31, m22, m13),
		-mul4(m20, m01, m32, m13)
	)
	d = sum6(
		d,
		mul4(m00, m21, m32, m13),
		mul4(m30, m11, m02, m23),
		-mul4(m10, m31, m02, m23),
		-mul4(m30, m01, m12, m23),
		mul4(m00, m31, m12, m23)
	)
	d = sum6(
		d,
		mul4(m10, m01, m32, m23),
		-mul4(m00, m11, m32, m23),
		-mul4(m20, m11, m02, m33),
		mul4(m10, m21, m02, m33),
		mul4(m20, m01, m12, m33)
	)
	return f32(f32(f32(d - mul4(m00, m21, m12, m33)) - mul4(m10, m01, m22, m33)) + mul4(m00, m11, m22, m33))
end

-- m:inv(): inverts this matrix, erroring if it is singular (not invertible). Mat3D.inv(val): inverts a float[], and
-- returns false in case the inverse could not be calculated, true otherwise.
function Mat3D.inv(a: any): any
	local isMatrix = getmetatable(a) == Mat3D
	local val: { number } = if isMatrix then a.val else a
	local l_det = Mat3D.det(val)
	if l_det == 0 then
		if isMatrix then
			error("non-invertible matrix", 2)
		end
		return false
	end
	local inv_det = f32(1 / l_det)
	local m00, m10, m20, m30 = val[M00], val[M10], val[M20], val[M30]
	local m01, m11, m21, m31 = val[M01], val[M11], val[M21], val[M31]
	local m02, m12, m22, m32 = val[M02], val[M12], val[M22], val[M32]
	local m03, m13, m23, m33 = val[M03], val[M13], val[M23], val[M33]
	tmp[M00] = sum6(
		mul3(m12, m23, m31),
		-mul3(m13, m22, m31),
		mul3(m13, m21, m32),
		-mul3(m11, m23, m32),
		-mul3(m12, m21, m33),
		mul3(m11, m22, m33)
	)
	tmp[M01] = sum6(
		mul3(m03, m22, m31),
		-mul3(m02, m23, m31),
		-mul3(m03, m21, m32),
		mul3(m01, m23, m32),
		mul3(m02, m21, m33),
		-mul3(m01, m22, m33)
	)
	tmp[M02] = sum6(
		mul3(m02, m13, m31),
		-mul3(m03, m12, m31),
		mul3(m03, m11, m32),
		-mul3(m01, m13, m32),
		-mul3(m02, m11, m33),
		mul3(m01, m12, m33)
	)
	tmp[M03] = sum6(
		mul3(m03, m12, m21),
		-mul3(m02, m13, m21),
		-mul3(m03, m11, m22),
		mul3(m01, m13, m22),
		mul3(m02, m11, m23),
		-mul3(m01, m12, m23)
	)
	tmp[M10] = sum6(
		mul3(m13, m22, m30),
		-mul3(m12, m23, m30),
		-mul3(m13, m20, m32),
		mul3(m10, m23, m32),
		mul3(m12, m20, m33),
		-mul3(m10, m22, m33)
	)
	tmp[M11] = sum6(
		mul3(m02, m23, m30),
		-mul3(m03, m22, m30),
		mul3(m03, m20, m32),
		-mul3(m00, m23, m32),
		-mul3(m02, m20, m33),
		mul3(m00, m22, m33)
	)
	tmp[M12] = sum6(
		mul3(m03, m12, m30),
		-mul3(m02, m13, m30),
		-mul3(m03, m10, m32),
		mul3(m00, m13, m32),
		mul3(m02, m10, m33),
		-mul3(m00, m12, m33)
	)
	tmp[M13] = sum6(
		mul3(m02, m13, m20),
		-mul3(m03, m12, m20),
		mul3(m03, m10, m22),
		-mul3(m00, m13, m22),
		-mul3(m02, m10, m23),
		mul3(m00, m12, m23)
	)
	tmp[M20] = sum6(
		mul3(m11, m23, m30),
		-mul3(m13, m21, m30),
		mul3(m13, m20, m31),
		-mul3(m10, m23, m31),
		-mul3(m11, m20, m33),
		mul3(m10, m21, m33)
	)
	tmp[M21] = sum6(
		mul3(m03, m21, m30),
		-mul3(m01, m23, m30),
		-mul3(m03, m20, m31),
		mul3(m00, m23, m31),
		mul3(m01, m20, m33),
		-mul3(m00, m21, m33)
	)
	tmp[M22] = sum6(
		mul3(m01, m13, m30),
		-mul3(m03, m11, m30),
		mul3(m03, m10, m31),
		-mul3(m00, m13, m31),
		-mul3(m01, m10, m33),
		mul3(m00, m11, m33)
	)
	tmp[M23] = sum6(
		mul3(m03, m11, m20),
		-mul3(m01, m13, m20),
		-mul3(m03, m10, m21),
		mul3(m00, m13, m21),
		mul3(m01, m10, m23),
		-mul3(m00, m11, m23)
	)
	tmp[M30] = sum6(
		mul3(m12, m21, m30),
		-mul3(m11, m22, m30),
		-mul3(m12, m20, m31),
		mul3(m10, m22, m31),
		mul3(m11, m20, m32),
		-mul3(m10, m21, m32)
	)
	tmp[M31] = sum6(
		mul3(m01, m22, m30),
		-mul3(m02, m21, m30),
		mul3(m02, m20, m31),
		-mul3(m00, m22, m31),
		-mul3(m01, m20, m32),
		mul3(m00, m21, m32)
	)
	tmp[M32] = sum6(
		mul3(m02, m11, m30),
		-mul3(m01, m12, m30),
		-mul3(m02, m10, m31),
		mul3(m00, m12, m31),
		mul3(m01, m10, m32),
		-mul3(m00, m11, m32)
	)
	tmp[M33] = sum6(
		mul3(m01, m12, m20),
		-mul3(m02, m11, m20),
		mul3(m02, m10, m21),
		-mul3(m00, m12, m21),
		-mul3(m01, m10, m22),
		mul3(m00, m11, m22)
	)
	for i = 1, 16 do
		val[i] = f32(tmp[i] * inv_det)
	end
	return if isMatrix then a else true
end

-- The determinant of the 3x3 upper left matrix.
function Mat3D.det3x3(self: Mat3D): number
	local val = self.val
	return sum6(
		mul3(val[M00], val[M11], val[M22]),
		mul3(val[M01], val[M12], val[M20]),
		mul3(val[M02], val[M10], val[M21]),
		-mul3(val[M00], val[M12], val[M21]),
		-mul3(val[M01], val[M10], val[M22]),
		-mul3(val[M02], val[M11], val[M20])
	)
end

-- setToProjection(near, far, fovy, aspectRatio): a projection matrix with a near- and far plane, a field of view in
-- degrees and an aspect ratio, "width over height". Note that the field of view specified is the angle in degrees for
-- the height, the field of view for the width will be calculated according to the aspect ratio.
--
-- setToProjection(left, right, bottom, top, near, far): one with left, bottom, right and top specifying the points on
-- the near plane that are mapped to the lower left and upper right corners of the viewport. This allows to create
-- projection matrix with off-center vanishing point.
function Mat3D.setToProjection(self: Mat3D, a: number, b: number, c: number, d: number, e: number?, f: number?): Mat3D
	self:idt()
	local val = self.val
	local near: number, far: number
	if e == nil then
		local fovy, aspectRatio = c, d
		near, far = a, b
		local l_fd = f32(1 / math.tan(fovy * (math.pi / 180) / 2))
		val[M00] = f32(l_fd / aspectRatio)
		val[M11] = l_fd
	else
		local left, right, bottom, top = a, b, c, d
		near, far = e, f :: number
		val[M00] = f32(f32(2 * near) / f32(right - left))
		val[M11] = f32(f32(2 * near) / f32(top - bottom))
		val[M02] = f32(f32(right + left) / f32(right - left))
		val[M12] = f32(f32(top + bottom) / f32(top - bottom))
	end
	val[M22] = f32(f32(far + near) / f32(near - far))
	val[M32] = -1
	val[M23] = f32(f32(f32(2 * far) * near) / f32(near - far))
	val[M33] = 0

	return self
end

-- Sets this matrix to an orthographic projection matrix with the origin at (x,y) extending by width and height, having
-- a near and far plane, 0 and 1 when left out.
function Mat3D.setToOrtho2D(
	self: Mat3D,
	x: number,
	y: number,
	width: number,
	height: number,
	near: number?,
	far: number?
): Mat3D
	(self :: any):setToOrtho(x, f32(x + width), y, f32(y + height), near or 0, far or 1)
	return self
end

-- Sets the matrix to an orthographic projection like glOrtho
-- (http://www.opengl.org/sdk/docs/man/xhtml/glOrtho.xml) following the OpenGL equivalent, by its clipping planes.
function Mat3D.setToOrtho(
	self: Mat3D,
	left: number,
	right: number,
	bottom: number,
	top: number,
	near: number,
	far: number
): Mat3D
	self:idt()
	local val = self.val
	val[M00] = f32(2 / f32(right - left))
	val[M11] = f32(2 / f32(top - bottom))
	val[M22] = f32(-2 / f32(far - near))
	val[M03] = f32(-f32(right + left) / f32(right - left))
	val[M13] = f32(-f32(top + bottom) / f32(top - bottom))
	val[M23] = f32(-f32(far + near) / f32(far - near))

	return self
end

-- setTranslation(vector) and setTranslation(x, y, z): sets the 4th column to the translation vector.
function Mat3D.setTranslation(self: Mat3D, a: any, y: number?, z: number?): Mat3D
	if type(a) ~= "number" then
		return self:setTranslation(a.x, a.y, a.z)
	end
	local val = self.val
	val[M03] = a
	val[M13] = y :: number
	val[M23] = z :: number
	return self
end

-- setToTranslation(vector) and setToTranslation(x, y, z): sets this matrix to a translation matrix.
function Mat3D.setToTranslation(self: Mat3D, a: any, y: number?, z: number?): Mat3D
	self:idt()
	return self:setTranslation(a, y, z)
end

-- setToTranslationAndScaling(translation, scaling), and both by their components.
function Mat3D.setToTranslationAndScaling(
	self: Mat3D,
	a: any,
	b: any,
	translationZ: number?,
	scalingX: number?,
	scalingY: number?,
	scalingZ: number?
): Mat3D
	if type(a) ~= "number" then
		return self:setToTranslationAndScaling(a.x, a.y, a.z, b.x, b.y, b.z)
	end
	self:setToTranslation(a, b, translationZ)
	local val = self.val
	val[M00] = scalingX :: number
	val[M11] = scalingY :: number
	val[M22] = scalingZ :: number
	return self
end

local quat = Quat.new()
local quat2 = Quat.new()

-- By the arguments:
-- - setToRotation(axis, degrees) and setToRotation(axisX, axisY, axisZ, degrees): a rotation around the given axis.
-- - setToRotation(v1, v2) and setToRotation(x1, y1, z1, x2, y2, z2): the rotation from a base vector to a target.
function Mat3D.setToRotation(self: Mat3D, a: any, b: any, c: number?, d: number?, e: number?, f: number?): Mat3D
	if e ~= nil then
		return self:set(quat:setFromCross(a, b, c, d, e, f))
	elseif type(a) == "number" then
		if d == 0 then
			return self:idt()
		end
		return self:set(quat:setFromAxis(a, b, c, d))
	elseif type(b) == "number" then
		if b == 0 then
			return self:idt()
		end
		return self:set(quat:set(a, b))
	end
	return self:set(quat:setFromCross(a, b))
end

-- setToRotationRad(axis, radians) and setToRotationRad(axisX, axisY, axisZ, radians): a rotation around the given axis.
function Mat3D.setToRotationRad(self: Mat3D, a: any, b: number, c: number?, d: number?): Mat3D
	local radians = if type(a) == "number" then d else b
	if radians == 0 then
		return self:idt()
	end
	return self:set(quat:setFromAxisRad(a, b, c, d))
end

-- Sets this matrix to a rotation matrix from the given euler angles, in degrees.
function Mat3D.setFromEulerAngles(self: Mat3D, yaw: number, pitch: number, roll: number): Mat3D
	quat:setEulerAngles(yaw, pitch, roll)
	return self:set(quat)
end

-- Sets this matrix to a rotation matrix from the given euler angles, in radians.
function Mat3D.setFromEulerAnglesRad(self: Mat3D, yaw: number, pitch: number, roll: number): Mat3D
	quat:setEulerAnglesRad(yaw, pitch, roll)
	return self:set(quat)
end

-- setToScaling(vector) and setToScaling(x, y, z): sets this matrix to a scaling matrix.
function Mat3D.setToScaling(self: Mat3D, a: any, y: number?, z: number?): Mat3D
	if type(a) ~= "number" then
		return self:setToScaling(a.x, a.y, a.z)
	end
	self:idt()
	local val = self.val
	val[M00] = a
	val[M11] = y :: number
	val[M22] = z :: number
	return self
end

local l_vez = Vec3.new()
local l_vex = Vec3.new()
local l_vey = Vec3.new()
local tmpVec = Vec3.new()

-- setToLookAt(direction, up): a look at matrix with a direction and an up vector. Multiply with a translation matrix
-- to get a camera model view matrix. setToLookAt(position, target, up): one with the given position.
function Mat3D.setToLookAt(self: Mat3D, a: Vec3.Vec3, b: Vec3.Vec3, c: Vec3.Vec3?): Mat3D
	if c ~= nil then
		tmpVec:set(b):sub(a)
		self:setToLookAt(tmpVec, c)
		self:mul(tmpMat:setToTranslation(-a.x, -a.y, -a.z))
		return self
	end
	l_vez:set(a):nor()
	l_vex:set(a):nor()
	l_vex:crs(b):nor()
	l_vey:set(l_vex):crs(l_vez):nor()
	self:idt()
	local val = self.val
	val[M00] = l_vex.x
	val[M01] = l_vex.y
	val[M02] = l_vex.z
	val[M10] = l_vey.x
	val[M11] = l_vey.y
	val[M12] = l_vey.z
	val[M20] = -l_vez.x
	val[M21] = -l_vez.y
	val[M22] = -l_vez.z

	return self
end

local right = Vec3.new()
local tmpForward = Vec3.new()
local tmpUp = Vec3.new()

function Mat3D.setToWorld(self: Mat3D, position: Vec3.Vec3, forward: Vec3.Vec3, up: Vec3.Vec3): Mat3D
	tmpForward:set(forward):nor()
	right:set(tmpForward):crs(up):nor()
	tmpUp:set(right):crs(tmpForward):nor()

	self:set(right, tmpUp, tmpForward:scl(-1), position)
	return self
end

function Mat3D.toString(self: Mat3D): string
	local lines = ""
	for row = 0, 3 do
		local parts = {}
		for column = 0, 3 do
			parts[column + 1] = Num.floatToString(self.val[1 + row + column * 4])
		end
		lines ..= "[" .. table.concat(parts, "|") .. "]\n"
	end
	return lines
end

Mat3D.__tostring = Mat3D.toString

-- Linearly interpolates between this matrix and the given matrix mixing by alpha, in the range [0,1].
function Mat3D.lerp(self: Mat3D, matrix: Mat3D, alpha: number): Mat3D
	local val = self.val
	for i = 1, 16 do
		val[i] = f32(f32(val[i] * f32(1 - alpha)) + f32(matrix.val[i] * alpha))
	end
	return self
end

-- avg(other, w): averages the given transform with this one, w the weight of this one and (1 - w) of the other.
-- avg(t) and avg(t, w): averages an array of transforms, by the given weights, whose sum must be 1, or by equal ones.
-- Translations and scales are lerped while rotations are slerped. Doesn't change what t and w hold.
function Mat3D.avg(self: Mat3D, a: any, b: any): Mat3D
	if getmetatable(a) == Mat3D then
		local w = b :: number
		local s: any = self
		s:getScale(tmpVec)
		a:getScale(tmpForward)

		s:getRotation(quat)
		a:getRotation(quat2)

		s:getTranslation(tmpUp)
		a:getTranslation(right)

		self:setToScaling(tmpVec:scl(w):add(tmpForward:scl(f32(1 - w))))
		s:rotate(quat:slerp(quat2, f32(1 - w)))
		self:setTranslation(tmpUp:scl(w):add(right:scl(f32(1 - w))))

		return self
	end

	local t: { any }, weights: { number }? = a, b
	local each = f32(1 / #t)
	local first = if weights then weights[1] else each

	tmpVec:set(t[1]:getScale(tmpUp):scl(first))
	quat:set(t[1]:getRotation(quat2):exp(first))
	tmpForward:set(t[1]:getTranslation(tmpUp):scl(first))

	for i = 2, #t do
		local w = if weights then weights[i] else each
		tmpVec:add(t[i]:getScale(tmpUp):scl(w))
		quat:mul(t[i]:getRotation(quat2):exp(w))
		tmpForward:add(t[i]:getTranslation(tmpUp):scl(w))
	end
	quat:nor()

	self:setToScaling(tmpVec);
	(self :: any):rotate(quat)
	self:setTranslation(tmpForward)

	return self
end

-- setAsAffine(affine) and setAsAffine(mat): assumes that this matrix is a 2D affine transformation, as an Affine2 is
-- and another Mat3D may be, copying only the relevant components: M00, M01, M10, M11, M03 and M13, an Affine2's m02 and
-- m12.
function Mat3D.setAsAffine(self: Mat3D, a: any): Mat3D
	local val = self.val
	if getmetatable(a) == Mat3D then
		local from = a.val
		val[M00] = from[M00]
		val[M10] = from[M10]
		val[M01] = from[M01]
		val[M11] = from[M11]
		val[M03] = from[M03]
		val[M13] = from[M13]
		return self
	end
	val[M00] = a.m00
	val[M10] = a.m10
	val[M01] = a.m01
	val[M11] = a.m11
	val[M03] = a.m02
	val[M13] = a.m12
	return self
end

-- scl(scale), of a Vec3 or a number, and scl(x, y, z): multiplies the diagonal.
function Mat3D.scl(self: Mat3D, a: any, b: number?, c: number?): Mat3D
	local x, y, z = a, b, c
	if type(a) ~= "number" then
		x, y, z = a.x, a.y, a.z
	elseif b == nil then
		y, z = a, a
	end
	local val = self.val
	val[M00] = f32(val[M00] * x)
	val[M11] = f32(val[M11] * (y :: number))
	val[M22] = f32(val[M22] * (z :: number))
	return self
end

-- Fills position with the translation of this matrix.
function Mat3D.getTranslation(self: Mat3D, position: Vec3.Vec3): Vec3.Vec3
	local val = self.val
	position.x = val[M03]
	position.y = val[M13]
	position.z = val[M23]
	return position
end

-- Fills the quaternion with the rotation of this matrix. normalizeAxes, false when left out, is necessary when the
-- matrix might also include scaling.
function Mat3D.getRotation(self: Mat3D, rotation: Quat.Quat, normalizeAxes: boolean?): Quat.Quat
	return rotation:setFromMatrix(normalizeAxes == true, self)
end

-- The squared scale factor on the X axis.
function Mat3D.getScaleXSquared(self: Mat3D): number
	local val = self.val
	return dot3(val[M00], val[M00], val[M01], val[M01], val[M02], val[M02])
end

-- The squared scale factor on the Y axis.
function Mat3D.getScaleYSquared(self: Mat3D): number
	local val = self.val
	return dot3(val[M10], val[M10], val[M11], val[M11], val[M12], val[M12])
end

-- The squared scale factor on the Z axis.
function Mat3D.getScaleZSquared(self: Mat3D): number
	local val = self.val
	return dot3(val[M20], val[M20], val[M21], val[M21], val[M22], val[M22])
end

-- The scale factor on the X axis (non-negative).
function Mat3D.getScaleX(self: Mat3D): number
	local val = self.val
	return if Mathf.zero(val[M01]) and Mathf.zero(val[M02]) then abs(val[M00]) else f32(sqrt(self:getScaleXSquared()))
end

-- The scale factor on the Y axis (non-negative).
function Mat3D.getScaleY(self: Mat3D): number
	local val = self.val
	return if Mathf.zero(val[M10]) and Mathf.zero(val[M12]) then abs(val[M11]) else f32(sqrt(self:getScaleYSquared()))
end

-- The scale factor on the Z axis (non-negative).
function Mat3D.getScaleZ(self: Mat3D): number
	local val = self.val
	return if Mathf.zero(val[M20]) and Mathf.zero(val[M21]) then abs(val[M22]) else f32(sqrt(self:getScaleZSquared()))
end

-- Fills scale with the (non-negative) scale components on each axis.
function Mat3D.getScale(self: Mat3D, scale: Vec3.Vec3): Vec3.Vec3
	return scale:set(self:getScaleX(), self:getScaleY(), self:getScaleZ())
end

-- Removes the translational part and transposes the matrix.
function Mat3D.toNormalMatrix(self: Mat3D): Mat3D
	local val = self.val
	val[M03] = 0
	val[M13] = 0
	val[M23] = 0
	return self:inv():tra()
end

-- Multiplies the vector, the first three values of a float[], with the given matrix, a Mat3D's float[].
function Mat3D.mulVec(mat: { number }, vec: { number })
	local x, y, z = vec[1], vec[2], vec[3]
	vec[1] = f32(dot3(x, mat[M00], y, mat[M01], z, mat[M02]) + mat[M03])
	vec[2] = f32(dot3(x, mat[M10], y, mat[M11], z, mat[M12]) + mat[M13])
	vec[3] = f32(dot3(x, mat[M20], y, mat[M21], z, mat[M22]) + mat[M23])
end

-- (x, y, z) by the matrix, divided by w.
local function project(mat: { number }, x: number, y: number, z: number): (number, number, number)
	local inv_w = f32(1 / f32(dot3(x, mat[M30], y, mat[M31], z, mat[M32]) + mat[M33]))
	return f32(f32(dot3(x, mat[M00], y, mat[M01], z, mat[M02]) + mat[M03]) * inv_w),
		f32(f32(dot3(x, mat[M10], y, mat[M11], z, mat[M12]) + mat[M13]) * inv_w),
		f32(f32(dot3(x, mat[M20], y, mat[M21], z, mat[M22]) + mat[M23]) * inv_w)
end

-- By the arguments, each multiplying by the matrix and dividing by w:
-- - prj(mat, vec): the first three values of a float[], by a Mat3D's float[].
-- - prj(mat, vecs, offset, numVecs, stride): numVecs vectors in a float[], the first at offset, from 0, and each
--   stride floats after the last.
-- - prj(v, matrix): a Vec3 by a Mat3D, assuming the fourth (w) component of the vector is 1. This is mostly used to
--   project/unproject vectors via a perspective projection matrix. Returns the Vec3.
function Mat3D.prj(a: any, b: any, offset: number?, numVecs: number?, stride: number?): any
	if getmetatable(a) == Vec3 then
		return a:set(project(b.val, a.x, a.y, a.z))
	end
	local at = 1 + (offset or 0)
	for _ = 1, numVecs or 1 do
		b[at], b[at + 1], b[at + 2] = project(a, b[at], b[at + 1], b[at + 2])
		at += stride or 3
	end
	return nil
end

-- rot(mat, vec): multiplies the first three values of a float[] with the top most 3x3 sub-matrix of a Mat3D's float[].
-- rot(v, matrix): multiplies a Vec3 by the first three columns of a Mat3D, essentially only applying rotation and
-- scaling. Returns the Vec3.
function Mat3D.rot(a: any, b: any): any
	local isVector = getmetatable(a) == Vec3
	local mat: { number } = if isVector then b.val else a
	local x: number, y: number, z: number
	if isVector then
		x, y, z = a.x, a.y, a.z
	else
		x, y, z = b[1], b[2], b[3]
	end
	local rx = dot3(x, mat[M00], y, mat[M01], z, mat[M02])
	local ry = dot3(x, mat[M10], y, mat[M11], z, mat[M12])
	local rz = dot3(x, mat[M20], y, mat[M21], z, mat[M22])
	if isVector then
		return a:set(rx, ry, rz)
	end
	b[1], b[2], b[3] = rx, ry, rz
	return nil
end

-- translate(translation) and translate(x, y, z): postmultiplies this matrix by a translation matrix.
-- Postmultiplication is also used by OpenGL ES' glTranslate/glRotate/glScale.
function Mat3D.translate(self: Mat3D, a: any, y: number?, z: number?): Mat3D
	if type(a) ~= "number" then
		return self:translate(a.x, a.y, a.z)
	end
	for i = 1, 16 do
		tmp2[i] = 0
	end
	tmp2[M00] = 1
	tmp2[M03] = a
	tmp2[M11] = 1
	tmp2[M13] = y :: number
	tmp2[M22] = 1
	tmp2[M23] = z :: number
	tmp2[M33] = 1

	Mat3D.mul(self.val, tmp2)
	return self
end

-- Postmultiplies this matrix with a (counter-clockwise) rotation matrix, by the arguments:
-- - rotate(axis, degrees) and rotate(axisX, axisY, axisZ, degrees): around an axis.
-- - rotate(rotation): a Quat's.
-- - rotate(v1, v2): the rotation from a base vector to a target.
function Mat3D.rotate(self: Mat3D, a: any, b: any, c: number?, d: number?): Mat3D
	if type(a) == "number" then
		if d == 0 then
			return self
		end
		return self:rotate(quat:setFromAxis(a, b, c, d))
	elseif type(b) == "number" then
		if b == 0 then
			return self
		end
		return self:rotate(quat:set(a, b))
	elseif b ~= nil then
		return self:rotate(quat:setFromCross(a, b))
	end
	a:toMatrix(tmp2)
	Mat3D.mul(self.val, tmp2)
	return self
end

-- rotateRad(axis, radians) and rotateRad(axisX, axisY, axisZ, radians): rotate, in radians.
function Mat3D.rotateRad(self: Mat3D, a: any, b: number, c: number?, d: number?): Mat3D
	local radians = if type(a) == "number" then d else b
	if radians == 0 then
		return self
	end
	return self:rotate(quat:setFromAxisRad(a, b, c, d))
end

-- scale(vec) and scale(scaleX, scaleY, scaleZ): postmultiplies this matrix with a scale matrix.
function Mat3D.scale(self: Mat3D, a: any, scaleY: number?, scaleZ: number?): Mat3D
	if type(a) ~= "number" then
		return self:scale(a.x, a.y, a.z)
	end
	for i = 1, 16 do
		tmp2[i] = 0
	end
	tmp2[M00] = a
	tmp2[M11] = scaleY :: number
	tmp2[M22] = scaleZ :: number
	tmp2[M33] = 1

	Mat3D.mul(self.val, tmp2)
	return self
end

-- Copies the 4x3 upper-left sub-matrix into a float array, a column major matrix.
function Mat3D.extract4x3Matrix(self: Mat3D, dst: { number })
	local val = self.val
	for column = 0, 3 do
		for row = 1, 3 do
			dst[column * 3 + row] = val[column * 4 + row]
		end
	end
end

-- Whether this matrix has any rotation or scaling.
function Mat3D.hasRotationOrScaling(self: Mat3D): boolean
	local val = self.val
	return not (
		Mathf.equal(val[M00], 1)
		and Mathf.equal(val[M11], 1)
		and Mathf.equal(val[M22], 1)
		and Mathf.zero(val[M01])
		and Mathf.zero(val[M02])
		and Mathf.zero(val[M10])
		and Mathf.zero(val[M12])
		and Mathf.zero(val[M20])
		and Mathf.zero(val[M21])
	)
end

-- Multiplies the vector by the transpose of the first three columns of the matrix. Note: only works for translation
-- and rotation, does not work for scaling. For those, use rot(v, matrix) with inv().
function Mat3D.unrotate(v: Vec3.Vec3, matrix: Mat3D): Vec3.Vec3
	local lmat = matrix.val
	return v:set(
		dot3(v.x, lmat[M00], v.y, lmat[M10], v.z, lmat[M20]),
		dot3(v.x, lmat[M01], v.y, lmat[M11], v.z, lmat[M21]),
		dot3(v.x, lmat[M02], v.y, lmat[M12], v.z, lmat[M22])
	)
end

-- Translates the vector in the direction opposite to the translation of the matrix and then multiplies it by the
-- transpose of the first three columns of the matrix. Note: only works for translation and rotation, does not work for
-- scaling. Upstream takes the x translation off every component, and so does this.
function Mat3D.untransform(v: Vec3.Vec3, matrix: Mat3D): Vec3.Vec3
	local lmat = matrix.val
	v.x = f32(v.x - lmat[M03])
	v.y = f32(v.y - lmat[M03])
	v.z = f32(v.z - lmat[M03])
	return Mat3D.unrotate(v, matrix)
end

return Mat3D
