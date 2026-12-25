--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Vec2.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; overloads dispatch on arguments.

-- Encapsulates a 2D vector. Allows chaining methods by returning a reference to itself.
-- @author badlogicgames@gmail.com
--
-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does, and the spec holds Vec2 to Java's bits.
-- - Java overloads methods by an argument's class: a Vec2, any Position, a Vec3, or numbers. Here one method takes
--   each set of overloads and tells them apart as it runs: numbers by type(), a Vec2 by its metatable, any other
--   object with getX as a Position (read through getX and getY, as Java's Position overloads read it), and one
--   without as a Vec3 (read by its fields). Overloads by arity are optional arguments.
-- - mul(Mat) reads the matrix's val as a Luau array: Java's val[0] is val[1].
-- - toString() writes floats as Java's Float.toString() does (Num.floatToString), and fromString() reads them as
--   Float.parseFloat() does (Num.parseFloat).
-- - Its Position and Vector default methods are copied in at the end.
local Mathf = require("../Mathf")
local Num = require("../../../java/Num")
local Position = require("./Position")
local Time = require("../../util/Time")
local Vector = require("./Vector")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local abs, sqrt = math.abs, math.sqrt

local Vec2 = {}
Vec2.__index = Vec2

type Fields = {
	-- the x-component of this vector
	x: number,
	-- the y-component of this vector
	y: number,
}

export type Vec2 = typeof(setmetatable({} :: Fields, Vec2))

-- Angles requires Vec2 as it loads, so Vec2 requires Angles when it first needs it.
local Angles: any

-- The coordinates of a Vec2, any other Position, or a Vec3: what Java's overloads by class each read.
local function coords(v: any): (number, number)
	if getmetatable(v) == Vec2 or v.getX == nil then
		return v.x, v.y
	end
	return v:getX(), v:getY()
end

-- Vec2.new(): (0, 0). Vec2.new(x, y): the given components. Vec2.new(v): a copy of another vector.
function Vec2.new(a: any, b: number?): Vec2
	local self = setmetatable({ x = 0, y = 0 } :: Fields, Vec2)
	if b ~= nil then
		self.x = a
		self.y = b
	elseif a ~= nil then
		self.x, self.y = coords(a)
	end
	return self
end

Vec2.X = Vec2.new(1, 0)
Vec2.Y = Vec2.new(0, 1)
Vec2.ZERO = Vec2.new(0, 0)

-- trns(angle, amount): (amount, 0) rotated by angle degrees. trns(angle, x, y): (x, y) rotated by angle degrees.
@native
function Vec2.trns(self: Vec2, angle: number, a: number, b: number?): Vec2
	-- set(a, b or 0), then rotate(angle).
	local y = b or 0
	local radians = f32(angle * Mathf.degreesToRadians)
	local cos, sin = Mathf.cos(radians), Mathf.sin(radians)
	self.x = f32(f32(a * cos) - f32(y * sin))
	self.y = f32(f32(a * sin) + f32(y * cos))
	return self
end

function Vec2.trnsExact(self: Vec2, angle: number, amount: number): Vec2
	return self:set(amount, 0):rotateRadExact(f32(angle * Mathf.degreesToRadians))
end

-- Casts this vector to an integer.
function Vec2.snap(self: Vec2): Vec2
	return self:set(Num.toInt(self.x), Num.toInt(self.y))
end

function Vec2.div(self: Vec2, other: Vec2): Vec2
	self.x = f32(self.x / other.x)
	self.y = f32(self.y / other.y)
	return self
end

function Vec2.cpy(self: Vec2): Vec2
	return Vec2.new(self)
end

@native
function Vec2.len(self: Vec2): number
	local x, y = self.x, self.y
	return f32(sqrt(f32(f32(x * x) + f32(y * y))))
end

@native
function Vec2.len2(self: Vec2): number
	local x, y = self.x, self.y
	return f32(f32(x * x) + f32(y * y))
end

-- set(v): the components of a Vec2, a Position or a Vec3. set(x, y): the given components.
@native
function Vec2.set(self: Vec2, a: any, b: number?): Vec2
	if b ~= nil then
		self.x = a
		self.y = b
	else
		self.x, self.y = coords(a)
	end
	return self
end

-- sub(v): subtracts a Vec2, a Position or a Vec3. sub(x, y): subtracts the given components.
function Vec2.sub(self: Vec2, a: any, b: number?): Vec2
	local x, y
	if b ~= nil then
		x, y = a, b
	else
		x, y = coords(a)
	end
	self.x = f32(self.x - x)
	self.y = f32(self.y - y)
	return self
end

function Vec2.nor(self: Vec2): Vec2
	local len = self:len()
	if len ~= 0 then
		self.x = f32(self.x / len)
		self.y = f32(self.y / len)
	end
	return self
end

-- add(v): adds a Vec2, a Position. add(vec, scl): adds a Vec2 scaled. add(x, y): adds the given components.
function Vec2.add(self: Vec2, a: any, b: number?): Vec2
	if b ~= nil then
		if type(a) == "number" then
			self.x = f32(self.x + a)
			self.y = f32(self.y + b)
		else
			self.x = f32(self.x + f32(a.x * b))
			self.y = f32(self.y + f32(a.y * b))
		end
		return self
	end
	local x, y = coords(a)
	self.x = f32(self.x + x)
	self.y = f32(self.y + y)
	return self
end

-- dot(v): the dot product with a Vec2. dot(ox, oy): with the vector (ox, oy).
function Vec2.dot(self: Vec2, a: any, b: number?): number
	local ox, oy
	if b ~= nil then
		ox, oy = a, b
	else
		ox, oy = a.x, a.y
	end
	return f32(f32(self.x * ox) + f32(self.y * oy))
end

-- scl(scalar): scales by a scalar. scl(x, y): by each component. scl(v): by a Vec2's components.
@native
function Vec2.scl(self: Vec2, a: any, b: number?): Vec2
	local sx, sy
	if b ~= nil then
		sx, sy = a, b
	elseif type(a) == "number" then
		sx, sy = a, a
	else
		sx, sy = a.x, a.y
	end
	self.x = f32(self.x * sx)
	self.y = f32(self.y * sy)
	return self
end

-- Inverts this vector.
function Vec2.inv(self: Vec2): Vec2
	return self:scl(-1)
end

-- mulAdd(vec, scalar): adds vec scaled by scalar. mulAdd(vec, mulVec): adds vec scaled by mulVec's components.
function Vec2.mulAdd(self: Vec2, vec: Vec2, b: any): Vec2
	local mx, my
	if type(b) == "number" then
		mx, my = b, b
	else
		mx, my = b.x, b.y
	end
	self.x = f32(self.x + f32(vec.x * mx))
	self.y = f32(self.y + f32(vec.y * my))
	return self
end

-- dst(v): the distance to a Vec2 or a Position. dst(x, y): to the point (x, y).
function Vec2.dst(self: Vec2, a: any, b: number?): number
	local x, y
	if b ~= nil then
		x, y = a, b
	else
		x, y = coords(a)
	end
	local x_d = f32(x - self.x)
	local y_d = f32(y - self.y)
	return f32(sqrt(f32(f32(x_d * x_d) + f32(y_d * y_d))))
end

-- dst2(v): the squared distance to a Vec2 or a Position. dst2(x, y): to the point (x, y).
function Vec2.dst2(self: Vec2, a: any, b: number?): number
	local x, y
	if b ~= nil then
		x, y = a, b
	else
		x, y = coords(a)
	end
	local xd = f32(x - self.x)
	local yd = f32(y - self.y)
	return f32(f32(xd * xd) + f32(yd * yd))
end

-- Clamps this vector's length to [min, max].
function Vec2.clampLength(self: Vec2, min: number, max: number): Vec2
	local len2 = self:len2()
	if len2 >= f32(max * max) then
		return self:limit(max)
	elseif len2 <= f32(min * min) then
		return self:setLength(min)
	end
	return self
end

-- Limits the length of this vector, based on the desired maximum length.
function Vec2.limit(self: Vec2, limit: number): Vec2
	return self:limit2(f32(limit * limit))
end

-- Limits the length of this vector, based on the desired maximum length squared.
function Vec2.limit2(self: Vec2, limit2: number): Vec2
	local len2 = self:len2()
	if len2 > limit2 then
		return self:scl(f32(sqrt(f32(limit2 / len2))))
	end
	return self
end

-- clamp(min, max): clamps this vector's length to [min, max]. clamp(minx, miny, maxx, maxy): clamps each component.
function Vec2.clamp(self: Vec2, a: number, b: number, c: number?, d: number?): Vec2
	if c ~= nil then
		self.x = Mathf.clamp(self.x, a, c)
		self.y = Mathf.clamp(self.y, b, d)
		return self
	end
	local min, max = a, b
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

-- Sets the length of this vector. Does nothing if this vector is zero.
function Vec2.setLength(self: Vec2, len: number): Vec2
	return self:setLength2(f32(len * len))
end

-- Sets the length of this vector, from the square of the desired length. Does nothing if this vector is zero.
@native
function Vec2.setLength2(self: Vec2, len2: number): Vec2
	local oldLen2 = self:len2()
	if oldLen2 == 0 or oldLen2 == len2 then
		return self
	end
	return self:scl(f32(sqrt(f32(len2 / oldLen2))))
end

-- Converts this Vec2 to a string in the format "(x,y)".
function Vec2.toString(self: Vec2): string
	return `({Num.floatToString(self.x)},{Num.floatToString(self.y)})`
end

Vec2.__tostring = Vec2.toString

-- The (x, y) a string in the format "(x,y)" holds, or nil if it holds none.
local function parse(v: string): (number?, number?)
	local s = string.find(v, ",", 2, true)
	if s ~= nil and string.sub(v, 1, 1) == "(" and string.sub(v, -1) == ")" then
		local x = Num.parseFloat(string.sub(v, 2, s - 1))
		local y = Num.parseFloat(string.sub(v, s + 1, -2))
		if x ~= nil and y ~= nil then
			return x, y
		end
	end
	return nil, nil
end

-- Sets this Vec2 to the value represented by the specified string according to the format of toString(). On a
-- malformed string, or none, sets this to zero.
function Vec2.tryFromString(self: Vec2, v: string?): Vec2
	local x, y
	if v ~= nil then
		x, y = parse(v)
	end
	if x ~= nil and y ~= nil then
		return self:set(x, y)
	end
	-- setZero(), which comes later.
	return self:set(0, 0)
end

-- Sets this Vec2 to the value represented by the specified string according to the format of toString(). Errors
-- on a malformed string.
function Vec2.fromString(self: Vec2, v: string): Vec2
	local x, y = parse(v)
	if x ~= nil and y ~= nil then
		return self:set(x, y)
	end
	error(`Malformed Vec2: {v}`, 2)
end

-- Left-multiplies this vector by the given 3x3 matrix, whose val is a Luau array.
function Vec2.mul(self: Vec2, mat: any): Vec2
	local val = mat.val
	local x = f32(f32(f32(self.x * val[1]) + f32(self.y * val[4])) + val[7])
	local y = f32(f32(f32(self.x * val[2]) + f32(self.y * val[5])) + val[8])
	self.x = x
	self.y = y
	return self
end

-- crs(v): the cross product of this vector and a Vec2. crs(x, y): with the vector (x, y).
function Vec2.crs(self: Vec2, a: any, b: number?): number
	local x, y
	if b ~= nil then
		x, y = a, b
	else
		x, y = a.x, a.y
	end
	return f32(f32(self.x * y) - f32(self.y * x))
end

-- angle(): the angle in degrees of this vector relative to the x-axis, in [0, 360). angle(reference): the angle in
-- degrees between this vector and reference, in (-180, 180].
function Vec2.angle(self: Vec2, reference: Vec2?): number
	if reference ~= nil then
		return f32(f32(math.atan2(self:crs(reference), self:dot(reference))) * Mathf.radiansToDegrees)
	end
	local angle = f32(Mathf.atan2(self.x, self.y) * Mathf.radiansToDegrees)
	if angle < 0 then
		angle = f32(angle + 360)
	end
	return angle
end

-- Sets this vector to a random direction, with the given length.
function Vec2.rnd(self: Vec2, length: number): Vec2
	self:setToRandomDirection():scl(length)
	return self
end

-- angleRad(): the angle in radians of this vector relative to the x-axis, in (-PI, PI]. angleRad(reference): the
-- angle in radians between this vector and reference.
function Vec2.angleRad(self: Vec2, reference: Vec2?): number
	if reference ~= nil then
		return f32(math.atan2(self:crs(reference), self:dot(reference)))
	end
	return f32(math.atan2(self.y, self.x))
end

-- Sets the angle of the vector in degrees relative to the x-axis, towards the positive y-axis.
function Vec2.setAngle(self: Vec2, degrees: number): Vec2
	return self:setAngleRad(f32(degrees * Mathf.degreesToRadians))
end

-- Sets the angle of the vector in radians relative to the x-axis, towards the positive y-axis.
function Vec2.setAngleRad(self: Vec2, radians: number): Vec2
	self:set(self:len(), 0)
	self:rotateRad(radians)
	return self
end

-- Rotates the vector toward an angle in degrees, by at most speed degrees.
function Vec2.rotateTo(self: Vec2, angle: number, speed: number): Vec2
	Angles = Angles or (require :: any)("../Angles")
	return self:setAngle(Angles.moveToward(self:angle(), angle, speed))
end

-- Rotates the Vec2 by the given angle, counter-clockwise assuming the y-axis points up.
function Vec2.rotate(self: Vec2, degrees: number): Vec2
	-- rotateRad of it, as Java's is.
	local radians = f32(degrees * Mathf.degreesToRadians)
	local cos, sin = Mathf.cos(radians), Mathf.sin(radians)
	local x, y = self.x, self.y
	self.x = f32(f32(x * cos) - f32(y * sin))
	self.y = f32(f32(x * sin) + f32(y * cos))
	return self
end

-- Rotates the Vec2 by the given angle around reference vector, counter-clockwise assuming the y-axis points up.
function Vec2.rotateAround(self: Vec2, reference: Vec2, degrees: number): Vec2
	return self:sub(reference):rotate(degrees):add(reference)
end

-- Rotates the Vec2 by the given angle in radians, counter-clockwise assuming the y-axis points up, with Mathf's
-- lookup-table sine.
function Vec2.rotateRad(self: Vec2, radians: number): Vec2
	local cos = Mathf.cos(radians)
	local sin = Mathf.sin(radians)
	local newX = f32(f32(self.x * cos) - f32(self.y * sin))
	local newY = f32(f32(self.x * sin) + f32(self.y * cos))
	self.x = newX
	self.y = newY
	return self
end

-- rotateRad() with the exact sine and cosine.
function Vec2.rotateRadExact(self: Vec2, radians: number): Vec2
	local cos = f32(math.cos(radians))
	local sin = f32(math.sin(radians))
	local newX = f32(f32(self.x * cos) - f32(self.y * sin))
	local newY = f32(f32(self.x * sin) + f32(self.y * cos))
	self.x = newX
	self.y = newY
	return self
end

-- Rotates the Vec2 by the given angle in radians around reference vector.
function Vec2.rotateAroundRad(self: Vec2, reference: Vec2, radians: number): Vec2
	return self:sub(reference):rotateRad(radians):add(reference)
end

-- Rotates the Vec2 by 90 degrees in the specified direction, where >= 0 is counter-clockwise and < 0 is clockwise.
function Vec2.rotate90(self: Vec2, dir: number): Vec2
	local x = self.x
	if dir >= 0 then
		self.x = -self.y
		self.y = x
	else
		self.x = self.y
		self.y = -x
	end
	return self
end

-- approach() with alpha multiplied by the delta.
function Vec2.approachDelta(self: Vec2, target: Vec2, alpha: number): Vec2
	return self:approach(target, f32(Time.delta * alpha))
end

-- Moves this vector toward target by at most alpha.
function Vec2.approach(self: Vec2, target: Vec2, alpha: number): Vec2
	local dx, dy = f32(self.x - target.x), f32(self.y - target.y)
	local alpha2 = f32(alpha * alpha)
	local len2 = Mathf.len2(dx, dy)

	if len2 > alpha2 then
		local scl = Mathf.sqrt(f32(alpha2 / len2))
		dx = f32(dx * scl)
		dy = f32(dy * scl)

		return self:sub(dx, dy)
	end
	return self:set(target)
end

-- Linearly interpolates toward target, alpha past 1 or below 0 included.
function Vec2.lerpPast(self: Vec2, target: Vec2, alpha: number): Vec2
	self.x = f32(self.x + f32(f32(target.x - self.x) * alpha))
	self.y = f32(self.y + f32(f32(target.y - self.y) * alpha))
	return self
end

-- The lerp of (x, y) toward (tx, ty) by alpha, in floats.
local function lerpTo(self: Vec2, tx: number, ty: number, alpha: number): Vec2
	local invAlpha = f32(1 - alpha)
	self.x = f32(f32(self.x * invAlpha) + f32(tx * alpha))
	self.y = f32(f32(self.y * invAlpha) + f32(ty * alpha))
	return self
end

-- lerpDelta(tx, ty, alpha): lerp() toward (tx, ty) with alpha multiplied by the delta. lerpDelta(target, alpha):
-- toward a Position.
function Vec2.lerpDelta(self: Vec2, a: any, b: number, c: number?): Vec2
	if c ~= nil then
		return lerpTo(self, a, b, Mathf.clamp(f32(c * Time.delta)))
	end
	local tx, ty = coords(a)
	return lerpTo(self, tx, ty, Mathf.clamp(f32(b * Time.delta)))
end

-- lerp(target, alpha): linearly interpolates toward a Vec2 or a Position. lerp(tx, ty, alpha): toward (tx, ty).
function Vec2.lerp(self: Vec2, a: any, b: number, c: number?): Vec2
	if c ~= nil then
		return lerpTo(self, a, b, c)
	end
	local tx, ty = coords(a)
	return lerpTo(self, tx, ty, b)
end

-- Interpolates toward target by alpha, through an Interp: a function, so Java's interpolation.apply(alpha) is
-- interpolation(alpha).
function Vec2.interpolate(self: Vec2, target: Vec2, alpha: number, interpolation: (number) -> number): Vec2
	return self:lerp(target, interpolation(alpha))
end

-- Sets this vector to a random unit vector, from Mathf.rand or the given Rand.
function Vec2.setToRandomDirection(self: Vec2, rand: any?): Vec2
	local theta = if rand ~= nil then rand:random(0, Mathf.PI2) else Mathf.random(0, Mathf.PI2)
	return self:set(Mathf.cos(theta), Mathf.sin(theta))
end

-- Java's hashCode: from the components' Float.floatToIntBits.
function Vec2.hashCode(self: Vec2): number
	local prime = 31
	local result = 1
	result = Num.int32(prime * result + Num.floatToIntBits(self.x))
	result = Num.int32(prime * result + Num.floatToIntBits(self.y))
	return result
end

-- Java's equals: another Vec2 whose components have the same Float.floatToIntBits.
function Vec2.equals(self: Vec2, obj: any): boolean
	if rawequal(self, obj) then
		return true
	elseif obj == nil or getmetatable(obj) ~= Vec2 then
		return false
	end
	if Num.floatToIntBits(self.x) ~= Num.floatToIntBits(obj.x) then
		return false
	end
	return Num.floatToIntBits(self.y) == Num.floatToIntBits(obj.y)
end

-- epsilonEquals(other, epsilon?): whether another Vec2 is within epsilon of this one on each axis.
-- epsilonEquals(x, y, epsilon?): whether (x, y) is. Epsilon defaults to Mathf.FLOAT_ROUNDING_ERROR.
@native
function Vec2.epsilonEquals(self: Vec2, a: any, b: number?, c: number?): boolean
	local x, y, epsilon
	if type(a) == "number" then
		x, y, epsilon = a, b :: number, c or Mathf.FLOAT_ROUNDING_ERROR
	else
		if a == nil then
			return false
		end
		x, y, epsilon = a.x, a.y, b or Mathf.FLOAT_ROUNDING_ERROR
	end
	if abs(f32(x - self.x)) > epsilon then
		return false
	end
	return not (abs(f32(y - self.y)) > epsilon)
end

@native
function Vec2.isNaN(self: Vec2): boolean
	return self.x ~= self.x or self.y ~= self.y
end

@native
function Vec2.isInfinite(self: Vec2): boolean
	return abs(self.x) == math.huge or abs(self.y) == math.huge
end

local UNIT_MARGIN = f32(0.000000001)

-- Whether this vector is a unit length vector, within margin.
function Vec2.isUnit(self: Vec2, margin: number?): boolean
	return abs(f32(self:len2() - 1)) < (margin or UNIT_MARGIN)
end

-- isZero(): whether this vector is exactly zero. isZero(margin): whether its squared length is below margin.
@native
function Vec2.isZero(self: Vec2, margin: number?): boolean
	if margin ~= nil then
		return self:len2() < margin
	end
	return self.x == 0 and self.y == 0
end

-- Whether this vector is on a line with another, within epsilon.
function Vec2.isOnLine(self: Vec2, other: Vec2, epsilon: number?): boolean
	return Mathf.zero(f32(f32(self.x * other.y) - f32(self.y * other.x)), epsilon)
end

-- Whether this vector is collinear with another, with the same direction.
function Vec2.isCollinear(self: Vec2, other: Vec2, epsilon: number?): boolean
	return self:isOnLine(other, epsilon) and self:dot(other) > 0
end

-- Whether this vector is collinear with another, with the opposite direction.
function Vec2.isCollinearOpposite(self: Vec2, other: Vec2, epsilon: number?): boolean
	return self:isOnLine(other, epsilon) and self:dot(other) < 0
end

-- Whether this vector is perpendicular to another, within epsilon.
function Vec2.isPerpendicular(self: Vec2, vector: Vec2, epsilon: number?): boolean
	return Mathf.zero(self:dot(vector), epsilon)
end

function Vec2.hasSameDirection(self: Vec2, vector: Vec2): boolean
	return self:dot(vector) > 0
end

function Vec2.hasOppositeDirection(self: Vec2, vector: Vec2): boolean
	return self:dot(vector) < 0
end

function Vec2.setZero(self: Vec2): Vec2
	self.x = 0
	self.y = 0
	return self
end

function Vec2.getX(self: Vec2): number
	return self.x
end

function Vec2.getY(self: Vec2): number
	return self.y
end

-- The Position defaults Vec2 doesn't define (its dst and dst2 take Positions too), and the Vector defaults.
Vec2.angleTo = Position.angleTo
Vec2.within = Position.within
Vec2.plus = Vector.plus
Vec2.minus = Vector.minus
Vec2.unaryMinus = Vector.unaryMinus
Vec2.times = Vector.times

return Vec2
