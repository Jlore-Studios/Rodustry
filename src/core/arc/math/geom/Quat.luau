--!strict
-- Rodustry: derived from Arc extensions/g3d/src/arc/math/geom/Quat.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: floats rounded per step; overloads dispatch on arguments.

-- A simple quaternion class.
-- @author badlogicgames@gmail.com
-- @author vesuvio
-- @author xoppa
--
-- The translation:
-- - Java's overloads of a name are one method that tells them apart as it runs, the static len, len2 and dot by their
--   first argument, a number.
-- - toMatrix's float[] is a Luau array, from 1.
local Mat = require("../Mat")
local Mathf = require("../Mathf")
local Num = require("../../../java/Num")
local Vec3 = require("./Vec3")

local f32 = Num.f32
local sin, cos, acos, asin, sqrt, abs = math.sin, math.cos, math.acos, math.asin, math.sqrt, math.abs

local Quat = {}
Quat.__index = Quat

type Fields = {
	x: number,
	y: number,
	z: number,
	w: number,
}
export type Quat = typeof(setmetatable({} :: Fields, Quat))

-- Java's a1 * b1 + a2 * b2 + a3 * b3 + a4 * b4 in floats.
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

-- Quat.new(): the identity. Quat.new(x, y, z, w): the four components. Quat.new(quat): a copy.
-- Quat.new(axis, angle): the rotation around an axis, in degrees.
function Quat.new(a: any, b: number?, c: number?, d: number?): Quat
	local self = setmetatable({ x = 0, y = 0, z = 0, w = 1 } :: Fields, Quat)
	if a ~= nil then
		(self :: any):set(a, b, c, d) -- set comes later.
	end
	return self
end

local tmp1 = Quat.new(0, 0, 0, 0)
local tmp2 = Quat.new(0, 0, 0, 0)

-- q:len(): the euclidean length. Quat.len(x, y, z, w): the euclidean length of the components.
function Quat.len(a: any, y: number?, z: number?, w: number?): number
	return f32(sqrt(Quat.len2(a, y, z, w)))
end

-- q:len2() and Quat.len2(x, y, z, w): the length without the square root.
function Quat.len2(a: any, y: any, z: any, w: any): number
	if type(a) == "number" then
		return dot4(a, a, y, y, z, z, w, w)
	end
	return dot4(a.x, a.x, a.y, a.y, a.z, a.z, a.w, a.w)
end

-- Quat.dot(x1, y1, z1, w1, x2, y2, z2, w2), q:dot(quat) and q:dot(x, y, z, w): the dot product between the two
-- quaternions (commutative).
function Quat.dot(a: any, b: any, c: any, d: any, e: any, f: any, g: any, h: any): number
	if type(a) == "number" then
		return dot4(a, e, b, f, c, g, d, h)
	elseif type(b) == "number" then
		return dot4(a.x, b, a.y, c, a.z, d, a.w, e)
	end
	return dot4(a.x, b.x, a.y, b.y, a.z, b.z, a.w, b.w)
end

-- set(x, y, z, w): the components. set(quat): another quaternion's. set(axis, angle): from the given axis and the
-- angle around it, in degrees.
function Quat.set(self: Quat, a: any, b: any, c: any, d: any): Quat
	if type(a) == "number" then
		self.x = a
		self.y = b
		self.z = c
		self.w = d
		return self
	elseif b == nil then
		return self:set(a.x, a.y, a.z, a.w)
	end
	return (self :: any):setFromAxis(a.x, a.y, a.z, b)
end

-- A copy of this quaternion.
function Quat.cpy(self: Quat): Quat
	return Quat.new(self)
end

function Quat.toString(self: Quat): string
	return "["
		.. Num.floatToString(self.x)
		.. "|"
		.. Num.floatToString(self.y)
		.. "|"
		.. Num.floatToString(self.z)
		.. "|"
		.. Num.floatToString(self.w)
		.. "]"
end

Quat.__tostring = Quat.toString

-- Sets the quaternion to the given euler angles in degrees: yaw around the y axis, pitch around the x axis, roll
-- around the z axis.
function Quat.setEulerAngles(self: Quat, yaw: number, pitch: number, roll: number): Quat
	return (self :: any):setEulerAnglesRad(
		f32(yaw * Mathf.degreesToRadians),
		f32(pitch * Mathf.degreesToRadians),
		f32(roll * Mathf.degreesToRadians)
	)
end

-- Sets the quaternion to the given euler angles in radians.
function Quat.setEulerAnglesRad(self: Quat, yaw: number, pitch: number, roll: number): Quat
	local hr = f32(roll * 0.5)
	local shr = f32(sin(hr))
	local chr = f32(cos(hr))
	local hp = f32(pitch * 0.5)
	local shp = f32(sin(hp))
	local chp = f32(cos(hp))
	local hy = f32(yaw * 0.5)
	local shy = f32(sin(hy))
	local chy = f32(cos(hy))
	local chy_shp = f32(chy * shp)
	local shy_chp = f32(shy * chp)
	local chy_chp = f32(chy * chp)
	local shy_shp = f32(shy * shp)

	self.x = f32(f32(chy_shp * chr) + f32(shy_chp * shr))
	self.y = f32(f32(shy_chp * chr) - f32(chy_shp * shr))
	self.z = f32(f32(chy_chp * shr) - f32(shy_shp * chr))
	self.w = f32(f32(chy_chp * chr) + f32(shy_shp * shr))
	return self
end

-- The pole of the gimbal lock, if any: 1 for north pole, -1 for south pole, 0 when no gimbal lock.
function Quat.getGimbalPole(self: Quat): number
	local t = f32(f32(self.y * self.x) + f32(self.z * self.w))
	return if t > f32(0.499) then 1 elseif t < f32(-0.499) then -1 else 0
end

-- The roll euler angle in radians, the rotation around the z axis (between -PI and +PI). Requires that this
-- quaternion is normalized.
function Quat.getRollRad(self: Quat): number
	local x, y, z, w = self.x, self.y, self.z, self.w
	local pole = self:getGimbalPole()
	return if pole == 0
		then Mathf.atan2(f32(1 - f32(2 * f32(f32(x * x) + f32(z * z)))), f32(2 * f32(f32(w * z) + f32(y * x))))
		else f32(f32(pole * 2) * Mathf.atan2(w, y))
end

-- The roll euler angle in degrees.
function Quat.getRoll(self: Quat): number
	return f32(self:getRollRad() * Mathf.radiansToDegrees)
end

-- The pitch euler angle in radians, the rotation around the x axis (between -(PI/2) and +(PI/2)). Requires that this
-- quaternion is normalized.
function Quat.getPitchRad(self: Quat): number
	local pole = self:getGimbalPole()
	return if pole == 0
		then f32(asin(Mathf.clamp(f32(2 * f32(f32(self.w * self.x) - f32(self.z * self.y))), -1, 1)))
		else f32(f32(pole * Mathf.PI) * 0.5)
end

-- The pitch euler angle in degrees.
function Quat.getPitch(self: Quat): number
	return f32(self:getPitchRad() * Mathf.radiansToDegrees)
end

-- The yaw euler angle in radians, the rotation around the y axis (between -PI and +PI). Requires that this quaternion
-- is normalized.
function Quat.getYawRad(self: Quat): number
	local x, y, z, w = self.x, self.y, self.z, self.w
	return if self:getGimbalPole() == 0
		then Mathf.atan2(f32(1 - f32(2 * f32(f32(y * y) + f32(x * x)))), f32(2 * f32(f32(y * w) + f32(x * z))))
		else 0
end

-- The yaw euler angle in degrees.
function Quat.getYaw(self: Quat): number
	return f32(self:getYawRad() * Mathf.radiansToDegrees)
end

-- Normalizes this quaternion to unit length.
function Quat.nor(self: Quat): Quat
	local len = self:len2()
	if len ~= 0 and not Mathf.equal(len, 1) then
		len = f32(sqrt(len))
		self.w = f32(self.w / len)
		self.x = f32(self.x / len)
		self.y = f32(self.y / len)
		self.z = f32(self.z / len)
	end
	return self
end

-- Conjugates the quaternion.
function Quat.conjugate(self: Quat): Quat
	self.x = -self.x
	self.y = -self.y
	self.z = -self.z
	return self
end

-- Transforms the given vector using this quaternion.
function Quat.transform(self: Quat, v: Vec3.Vec3): Vec3.Vec3
	tmp2:set(self)
	tmp2:conjugate();
	(tmp2 :: any):mulLeft(tmp1:set(v.x, v.y, v.z, 0)):mulLeft(self)

	v.x = tmp2.x
	v.y = tmp2.y
	v.z = tmp2.z
	return v
end

-- Java's a1 * b1 + a2 * b2 + a3 * b3 - a4 * b4 in floats.
local function part(
	a1: number,
	b1: number,
	a2: number,
	b2: number,
	a3: number,
	b3: number,
	a4: number,
	b4: number
): number
	return f32(f32(f32(f32(a1 * b1) + f32(a2 * b2)) + f32(a3 * b3)) - f32(a4 * b4))
end

-- The w of a product, Java's w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2.
local function partW(
	w1: number,
	w2: number,
	x1: number,
	x2: number,
	y1: number,
	y2: number,
	z1: number,
	z2: number
): number
	return f32(f32(f32(f32(w1 * w2) - f32(x1 * x2)) - f32(y1 * y2)) - f32(z1 * z2))
end

-- mul(quat) and mul(x, y, z, w): this = this * other. mul(scalar): each component times the scalar.
function Quat.mul(self: Quat, a: any, b: number?, c: number?, d: number?): Quat
	local tx, ty, tz, tw = self.x, self.y, self.z, self.w
	local x: number, y: number, z: number, w: number
	if type(a) ~= "number" then
		x, y, z, w = a.x, a.y, a.z, a.w
	elseif b == nil then
		self.x = f32(tx * a)
		self.y = f32(ty * a)
		self.z = f32(tz * a)
		self.w = f32(tw * a)
		return self
	else
		x, y, z, w = a, b, c :: number, d :: number
	end
	self.x = part(tw, x, tx, w, ty, z, tz, y)
	self.y = part(tw, y, ty, w, tz, x, tx, z)
	self.z = part(tw, z, tz, w, tx, y, ty, x)
	self.w = partW(tw, w, tx, x, ty, y, tz, z)
	return self
end

-- mulLeft(quat) and mulLeft(x, y, z, w): this = other * this.
function Quat.mulLeft(self: Quat, a: any, b: number?, c: number?, d: number?): Quat
	local tx, ty, tz, tw = self.x, self.y, self.z, self.w
	local x: number, y: number, z: number, w: number
	if type(a) ~= "number" then
		x, y, z, w = a.x, a.y, a.z, a.w
	else
		x, y, z, w = a, b :: number, c :: number, d :: number
	end
	self.x = part(w, tx, x, tw, y, tz, z, ty)
	self.y = part(w, ty, y, tw, z, tx, x, tz)
	self.z = part(w, tz, z, tw, x, ty, y, tx)
	self.w = partW(w, tw, x, tx, y, ty, z, tz)
	return self
end

-- add(quat) and add(qx, qy, qz, qw): adds the components to the ones of this quaternion.
function Quat.add(self: Quat, a: any, qy: number?, qz: number?, qw: number?): Quat
	if type(a) ~= "number" then
		return self:add(a.x, a.y, a.z, a.w)
	end
	self.x = f32(self.x + a)
	self.y = f32(self.y + (qy :: number))
	self.z = f32(self.z + (qz :: number))
	self.w = f32(self.w + (qw :: number))
	return self
end

-- Fills a Mat3D's values with this rotation.
function Quat.toMatrix(self: Quat, matrix: { number })
	local x, y, z, w = self.x, self.y, self.z, self.w
	local xx = f32(x * x)
	local xy = f32(x * y)
	local xz = f32(x * z)
	local xw = f32(x * w)
	local yy = f32(y * y)
	local yz = f32(y * z)
	local yw = f32(y * w)
	local zz = f32(z * z)
	local zw = f32(z * w)
	-- Set matrix from quaternion, its columns one after another
	matrix[1] = f32(1 - f32(2 * f32(yy + zz)))
	matrix[5] = f32(2 * f32(xy - zw))
	matrix[9] = f32(2 * f32(xz + yw))
	matrix[13] = 0
	matrix[2] = f32(2 * f32(xy + zw))
	matrix[6] = f32(1 - f32(2 * f32(xx + zz)))
	matrix[10] = f32(2 * f32(yz - xw))
	matrix[14] = 0
	matrix[3] = f32(2 * f32(xz - yw))
	matrix[7] = f32(2 * f32(yz + xw))
	matrix[11] = f32(1 - f32(2 * f32(xx + yy)))
	matrix[15] = 0
	matrix[4] = 0
	matrix[8] = 0
	matrix[12] = 0
	matrix[16] = 1
end

-- Sets the quaternion to an identity quaternion.
function Quat.idt(self: Quat): Quat
	return self:set(0, 0, 0, 1)
end

-- Whether this quaternion is an identity quaternion, to a tolerance (Mathf.zero's own when left out).
function Quat.isIdentity(self: Quat, tolerance: number?): boolean
	return Mathf.zero(self.x, tolerance)
		and Mathf.zero(self.y, tolerance)
		and Mathf.zero(self.z, tolerance)
		and Mathf.equal(self.w, 1, tolerance)
end

-- setFromAxis(axis, degrees) and setFromAxis(x, y, z, degrees): from the given axis and the angle around it.
function Quat.setFromAxis(self: Quat, a: any, b: number, c: number?, d: number?): Quat
	if type(a) ~= "number" then
		return self:setFromAxis(a.x, a.y, a.z, b)
	end
	return (self :: any):setFromAxisRad(a, b, c, f32((d :: number) * Mathf.degreesToRadians))
end

-- setFromAxisRad(axis, radians) and setFromAxisRad(x, y, z, radians): from the given axis and the angle around it.
function Quat.setFromAxisRad(self: Quat, a: any, b: number, c: number?, e: number?): Quat
	if type(a) ~= "number" then
		return self:setFromAxisRad(a.x, a.y, a.z, b)
	end
	local x: number, y, z, radians = a, b, c :: number, e :: number
	local d = Vec3.len(x, y, z)
	if d == 0 then
		return self:idt()
	end
	d = f32(1 / d)
	local PI2 = Mathf.PI2
	local l_ang = if radians < 0 then f32(PI2 - math.fmod(-radians, PI2)) else math.fmod(radians, PI2)
	local l_sin = f32(sin(f32(l_ang / 2)))
	local l_cos = f32(cos(f32(l_ang / 2)))
	return self:set(f32(f32(d * x) * l_sin), f32(f32(d * y) * l_sin), f32(f32(d * z) * l_sin), l_cos):nor()
end

-- setFromMatrix(normalizeAxes, matrix) and setFromMatrix(matrix): from the given matrix, a Mat3D or a Mat, optionally
-- removing any scaling. Without normalizeAxes the matrix must not contain scaling.
function Quat.setFromMatrix(self: Quat, a: any, b: any): Quat
	local normalizeAxes, matrix = a, b
	if type(a) ~= "boolean" then
		normalizeAxes, matrix = false, a
	end
	local val = matrix.val
	-- Where each column after the first starts.
	local second = if getmetatable(matrix) == Mat then 3 else 4
	local third = second * 2
	return (self :: any):setFromAxes(
		normalizeAxes,
		val[1],
		val[second + 1],
		val[third + 1],
		val[2],
		val[second + 2],
		val[third + 2],
		val[3],
		val[second + 3],
		val[third + 3]
	)
end

-- setFromAxes(xx, xy, xz, yx, yy, yz, zx, zy, zz): from the given x-, y- and z-axis, which have to be orthonormal.
-- setFromAxes(normalizeAxes, xx, ...): whether to normalize the axes first, necessary when they contain scaling.
--
-- Taken from Bones framework for JPCT, see http://www.aptalkarga.com/bones/ which in turn took it from Graphics Gem code at
-- ftp://ftp.cis.upenn.edu/pub/graphics/shoemake/quatut.ps.Z.
function Quat.setFromAxes(self: Quat, normalizeAxes: any, ...: number): Quat
	if type(normalizeAxes) == "number" then
		return self:setFromAxes(false, normalizeAxes, ...)
	end
	local xx, xy, xz, yx, yy, yz, zx, zy, zz = ...
	if normalizeAxes then
		local lx = f32(1 / Vec3.len(xx, xy, xz))
		local ly = f32(1 / Vec3.len(yx, yy, yz))
		local lz = f32(1 / Vec3.len(zx, zy, zz))
		xx = f32(xx * lx)
		xy = f32(xy * lx)
		xz = f32(xz * lx)
		yx = f32(yx * ly)
		yy = f32(yy * ly)
		yz = f32(yz * ly)
		zx = f32(zx * lz)
		zy = f32(zy * lz)
		zz = f32(zz * lz)
	end
	-- the trace is the sum of the diagonal elements; see
	-- http://mathworld.wolfram.com/MatrixTrace.html
	local t = f32(f32(xx + yy) + zz)

	-- we protect the division by s by ensuring that s>=1
	if t >= 0 then -- |w| >= .5
		local s = f32(sqrt(f32(t + 1))) -- |s|>=1 ...
		self.w = f32(0.5 * s)
		s = f32(0.5 / s) -- so this division isn't bad
		self.x = f32(f32(zy - yz) * s)
		self.y = f32(f32(xz - zx) * s)
		self.z = f32(f32(yx - xy) * s)
	elseif xx > yy and xx > zz then
		-- Java adds these three up as doubles.
		local s = f32(sqrt(1 + xx - yy - zz)) -- |s|>=1
		self.x = f32(s * 0.5) -- |x| >= .5
		s = f32(0.5 / s)
		self.y = f32(f32(yx + xy) * s)
		self.z = f32(f32(xz + zx) * s)
		self.w = f32(f32(zy - yz) * s)
	elseif yy > zz then
		local s = f32(sqrt(1 + yy - xx - zz)) -- |s|>=1
		self.y = f32(s * 0.5) -- |y| >= .5
		s = f32(0.5 / s)
		self.x = f32(f32(yx + xy) * s)
		self.z = f32(f32(zy + yz) * s)
		self.w = f32(f32(xz - zx) * s)
	else
		local s = f32(sqrt(1 + zz - xx - yy)) -- |s|>=1
		self.z = f32(s * 0.5) -- |z| >= .5
		s = f32(0.5 / s)
		self.x = f32(f32(xz + zx) * s)
		self.y = f32(f32(zy + yz) * s)
		self.w = f32(f32(yx - xy) * s)
	end

	return self
end

-- setFromCross(v1, v2) and setFromCross(x1, y1, z1, x2, y2, z2): the rotation between a base and a target vector, both
-- of which should be normalized.
function Quat.setFromCross(self: Quat, a: any, b: any, c: number?, d: number?, e: number?, f: number?): Quat
	if type(a) ~= "number" then
		return self:setFromCross(a.x, a.y, a.z, b.x, b.y, b.z)
	end
	local x1: number, y1: number, z1, x2, y2, z2 = a, b, c :: number, d :: number, e :: number, f :: number
	local dot = Mathf.clamp(Vec3.dot(x1, y1, z1, x2, y2, z2), -1, 1)
	local angle = f32(acos(dot))
	return self:setFromAxisRad(
		f32(f32(y1 * z2) - f32(z1 * y2)),
		f32(f32(z1 * x2) - f32(x1 * z2)),
		f32(f32(x1 * y2) - f32(y1 * x2)),
		angle
	)
end

-- slerp(end, alpha): spherical linear interpolation between this quaternion and the other, alpha in the range [0,1].
-- Taken from Bones framework for JPCT, see http://www.aptalkarga.com/bones/
--
-- slerp(q) and slerp(q, w): interpolates an array of quaternions, by the given weights, whose sum is 1, or by equal
-- ones: (q_1^w_1)*(q_2^w_2)* ... *(q_n^w_n). Doesn't change the elements of q or w.
function Quat.slerp(self: Quat, a: any, b: any): Quat
	if getmetatable(a) ~= Quat then
		-- Calculate exponents and multiply everything from left to right
		local q: { Quat }, weights: { number }? = a, b
		local each = f32(1 / #q);
		(self:set(q[1]) :: any):exp(if weights then weights[1] else each)
		for i = 2, #q do
			self:mul((tmp1:set(q[i]) :: any):exp(if weights then weights[i] else each))
		end
		self:nor()
		return self
	end

	local alpha = b :: number
	local d = self:dot(a)
	local absDot = if d < 0 then -d else d

	-- Set the first and second scale for the interpolation
	local scale0 = f32(1 - alpha)
	local scale1 = alpha

	-- Check if the angle between the 2 quaternions was big enough to
	-- warrant such calculations
	if f32(1 - absDot) > 0.1 then -- Get the angle between the 2 quaternions,
		-- and then store the sin() of that angle
		local angle = f32(acos(absDot))
		local invSinTheta = f32(1 / f32(sin(angle)))

		-- Calculate the scale for q1 and q2, according to the angle and
		-- it's sine value
		scale0 = f32(f32(sin(f32(f32(1 - alpha) * angle))) * invSinTheta)
		scale1 = f32(f32(sin(f32(alpha * angle))) * invSinTheta)
	end

	if d < 0 then
		scale1 = -scale1
	end

	-- Calculate the x, y, z and w values for the quaternion by using a
	-- special form of Linear interpolation for quaternions.
	self.x = f32(f32(scale0 * self.x) + f32(scale1 * a.x))
	self.y = f32(f32(scale0 * self.y) + f32(scale1 * a.y))
	self.z = f32(f32(scale0 * self.z) + f32(scale1 * a.z))
	self.w = f32(f32(scale0 * self.w) + f32(scale1 * a.w))

	-- Return the interpolated quaternion
	return self
end

-- Calculates (this quaternion)^alpha where alpha is a real number and stores the result in this quaternion. See
-- http://en.wikipedia.org/wiki/Quaternion#Exponential.2C_logarithm.2C_and_power
function Quat.exp(self: Quat, alpha: number): Quat
	-- Calculate |q|^alpha
	local norm = self:len()
	local normExp = f32(norm ^ alpha)

	-- Calculate theta
	local theta = f32(acos(f32(self.w / norm)))

	-- Calculate coefficient of basis elements
	local coeff
	if abs(theta) < 0.001 then
		-- If theta is small enough, use the limit of sin(alpha*theta) / sin(theta) instead of actual value
		coeff = f32(f32(normExp * alpha) / norm)
	else
		coeff = f32(normExp * sin(f32(alpha * theta)) / (norm * sin(theta)))
	end

	-- Write results
	self.w = f32(normExp * cos(f32(alpha * theta)))
	self.x = f32(self.x * coeff)
	self.y = f32(self.y * coeff)
	self.z = f32(self.z * coeff)

	-- Fix any possible discrepancies
	self:nor()

	return self
end

function Quat.hashCode(self: Quat): number
	local prime = 31
	local result = 1
	result = Num.int32(prime * result + Num.floatToRawIntBits(self.w))
	result = Num.int32(prime * result + Num.floatToRawIntBits(self.x))
	result = Num.int32(prime * result + Num.floatToRawIntBits(self.y))
	result = Num.int32(prime * result + Num.floatToRawIntBits(self.z))
	return result
end

function Quat.equals(self: Quat, obj: any): boolean
	if rawequal(self, obj) then
		return true
	end
	if type(obj) ~= "table" or getmetatable(obj) ~= Quat then
		return false
	end
	return Num.floatToRawIntBits(self.w) == Num.floatToRawIntBits(obj.w)
		and Num.floatToRawIntBits(self.x) == Num.floatToRawIntBits(obj.x)
		and Num.floatToRawIntBits(self.y) == Num.floatToRawIntBits(obj.y)
		and Num.floatToRawIntBits(self.z) == Num.floatToRawIntBits(obj.z)
end

-- The axis angle representation of the rotation in degrees: fills the vector with the axis and returns the angle
-- around it. This will normalize this quaternion if needed. The received axis is a unit vector. However, if this is an
-- identity quaternion (no rotation), then the length of the axis may be zero.
function Quat.getAxisAngle(self: Quat, axis: Vec3.Vec3): number
	return f32((self :: any):getAxisAngleRad(axis) * Mathf.radiansToDegrees)
end

-- getAxisAngle in radians.
function Quat.getAxisAngleRad(self: Quat, axis: Vec3.Vec3): number
	if self.w > 1 then
		self:nor() -- if w>1 acos and sqrt will produce errors, this cant happen if quaternion is normalised
	end
	local angle = f32(2 * acos(self.w))
	-- assuming quaternion normalised then w is less than 1, so term always positive. A double, as Java's is.
	local s = sqrt(f32(1 - f32(self.w * self.w)))
	if s < Mathf.FLOAT_ROUNDING_ERROR then -- test to avoid divide by zero, s is always positive due to sqrt
		-- if s close to zero then direction of axis not important
		axis.x = self.x -- if it is important that axis is normalised then replace with x=1; y=z=0;
		axis.y = self.y
		axis.z = self.z
	else
		axis.x = f32(self.x / s) -- normalise axis
		axis.y = f32(self.y / s)
		axis.z = f32(self.z / s)
	end

	return angle
end

-- The angle in radians of the rotation this quaternion represents. Does not normalize the quaternion.
function Quat.getAngleRad(self: Quat): number
	return f32(2 * acos(if self.w > 1 then f32(self.w / self:len()) else self.w))
end

-- The angle in degrees of the rotation this quaternion represents.
function Quat.getAngle(self: Quat): number
	return f32(self:getAngleRad() * Mathf.radiansToDegrees)
end

-- getSwingTwist(axisX, axisY, axisZ, swing, twist) and getSwingTwist(axis, swing, twist): fills twist with the
-- rotation around the normalized axis, and swing with the rotation of the axis itself, around one perpendicular to it.
-- The two reconstruct the original quaternion: this = swing * twist.
function Quat.getSwingTwist(self: Quat, a: any, b: any, c: any, e: Quat?, f: Quat?)
	if type(a) ~= "number" then
		self:getSwingTwist(a.x, a.y, a.z, b, c)
		return
	end
	local swing, twist = e :: Quat, f :: Quat
	local d = Vec3.dot(self.x, self.y, self.z, a, b, c)
	twist:set(f32(a * d), f32(b * d), f32(c * d), self.w):nor()
	if d < 0 then
		twist:mul(-1)
	end
	swing:set(twist):conjugate():mulLeft(self)
end

-- getAngleAroundRad(axisX, axisY, axisZ) and getAngleAroundRad(axis): the angle in radians of the rotation around the
-- specified axis, which must be normalized.
function Quat.getAngleAroundRad(self: Quat, a: any, b: number?, c: number?): number
	if type(a) ~= "number" then
		return self:getAngleAroundRad(a.x, a.y, a.z)
	end
	local axisY, axisZ = b :: number, c :: number
	local d = Vec3.dot(self.x, self.y, self.z, a, axisY, axisZ)
	local l2 = Quat.len2(f32(a * d), f32(axisY * d), f32(axisZ * d), self.w)
	return if Mathf.zero(l2)
		then 0
		else f32(2 * acos(Mathf.clamp(f32((if d < 0 then -self.w else self.w) / sqrt(l2)), -1, 1)))
end

-- getAngleAroundRad in degrees.
function Quat.getAngleAround(self: Quat, a: any, b: number?, c: number?): number
	return f32(self:getAngleAroundRad(a, b, c) * Mathf.radiansToDegrees)
end

return Quat
