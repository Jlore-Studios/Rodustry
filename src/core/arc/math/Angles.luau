--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/math/Angles.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded; overloads by type get their own names.
--
-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does, and the spec holds Angles to Java's
--   bits.
-- - Java's Floatc2 and ParticleConsumer are Luau functions: cons(x, y) and cons(x, y, fin, fout). The two
--   randLenVectors overloads that take a ParticleConsumer, which Java tells from the others by type, are
--   randLenVectorsParticle. The other overloads by arity are optional arguments.
-- - The seeds are numbers, integers within 2^53 of zero (Rand.setSeed).
-- - Core is required on first use, in mouseAngle(): it requires what uses this module.
local Mathf = require("./Mathf")
local Num = require("../../java/Num")
local Rand = require("./Rand")
local Vec2 = require("./geom/Vec2")

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	return vector.create(x, 0, 0).x
end

local abs = math.abs
local radDeg = Mathf.radDeg

local Angles = {}

local rand = Rand.new()
local rv = Vec2.new()

function Angles.forwardDistance(angle1: number, angle2: number): number
	return abs(f32(angle1 - angle2))
end

function Angles.backwardDistance(angle1: number, angle2: number): number
	return f32(360 - abs(f32(angle1 - angle2)))
end

local function angleDist(a: number, b: number): number
	a = Mathf.mod(a, 360)
	b = Mathf.mod(b, 360)
	local ab = f32(a - b)
	local ba = f32(b - a)
	return Num.min(if ab < 0 then f32(ab + 360) else ab, if ba < 0 then f32(ba + 360) else ba)
end

Angles.angleDist = angleDist

function Angles.within(a: number, b: number, margin: number): boolean
	return angleDist(a, b) <= margin
end

function Angles.near(a: number, b: number, range: number): boolean
	return angleDist(a, b) < range
end

function Angles.clampRange(angle: number, dest: number, range: number): number
	local dst = angleDist(angle, dest)
	return if dst <= range then angle else Angles.moveToward(angle, dest, f32(dst - range))
end

function Angles.moveToward(angle: number, to: number, speed: number): number
	if abs(angleDist(angle, to)) < speed then
		return to
	end
	angle = Mathf.mod(angle, 360)
	to = Mathf.mod(to, 360)

	local forward = abs(f32(angle - to))
	if (angle > to) == (f32(360 - forward) > forward) then
		angle = f32(angle - speed)
	else
		angle = f32(angle + speed)
	end

	return angle
end

-- angle(x, y): the angle in degrees from the origin to (x, y). angle(x, y, x2, y2): from (x, y) to (x2, y2).
-- Each in [0, 360).
function Angles.angle(x: number, y: number, x2: number?, y2: number?): number
	if x2 == nil then
		return Angles.angle(0, 0, x, y)
	end
	local ang = f32(Mathf.atan2(f32(x2 - x), f32(y2 :: number - y)) * radDeg)
	if ang < 0 then
		ang = f32(ang + 360)
	end
	return ang
end

function Angles.angleRad(x: number, y: number, x2: number, y2: number): number
	return Mathf.atan2(f32(x2 - x), f32(y2 - y))
end

-- trnsx(angle, len): the x of a vector len long at angle degrees. trnsx(angle, x, y): the x of (x, y) rotated by
-- angle degrees.
function Angles.trnsx(angle: number, a: number, b: number?): number
	if b ~= nil then
		-- rv.set(a, b).rotate(angle).x, without the vector: weapons, engines and parts ask for thousands a frame.
		local radians = f32(angle * Mathf.degreesToRadians)
		return f32(f32(a * Mathf.cos(radians)) - f32(b * Mathf.sin(radians)))
	end
	return f32(a * Mathf.cosDeg(angle))
end

-- trnsy(angle, len): the y of a vector len long at angle degrees. trnsy(angle, x, y): the y of (x, y) rotated by
-- angle degrees.
function Angles.trnsy(angle: number, a: number, b: number?): number
	if b ~= nil then
		local radians = f32(angle * Mathf.degreesToRadians)
		return f32(f32(a * Mathf.sin(radians)) + f32(b * Mathf.cos(radians)))
	end
	return f32(a * Mathf.sinDeg(angle))
end

-- The angle from (cx, cy) in the world to the mouse, on screen.
function Angles.mouseAngle(cx: number, cy: number): number
	local core = (require :: any)("../Core")
	local avector = core.camera:project(cx, cy)
	return Angles.angle(avector.x, avector.y, core.input:mouseX(), core.input:mouseY())
end

-- circleVectors(points, length, pos): pos(x, y) for points evenly spaced on a circle. circleVectors(points, length,
-- offset, pos): turned by offset degrees.
function Angles.circleVectors(points: number, length: number, a: any, b: any?)
	local offset: number, pos: (number, number) -> ()
	if b ~= nil then
		offset, pos = a, b
	else
		offset, pos = 0, a
	end
	for i = 0, points - 1 do
		local f = f32(f32(i * 360) / points)
		if b ~= nil then
			f = f32(f + offset)
		end
		pos(Angles.trnsx(f, length), Angles.trnsy(f, length))
	end
end

-- cons(x, y) for amount vectors length long at random angles, the same for the same seed.
function Angles.randVectors(seed: number, amount: number, length: number, cons: (number, number) -> ())
	rand:setSeed(seed)
	for _ = 1, amount do
		rv:trns(rand:random(360), length)
		cons(rv.x, rv.y)
	end
end

-- cons(x, y) for amount vectors at random angles, the same for the same seed:
-- randLenVectors(seed, amount, length, cons): random lengths up to length.
-- randLenVectors(seed, amount, minLength, length, cons): minLength plus a random length up to length.
-- randLenVectors(seed, amount, length, angle, range, cons): angles within range of angle.
-- randLenVectors(seed, amount, length, angle, range, spread, cons): each point moved up to spread on each axis.
function Angles.randLenVectors(seed: number, amount: number, a: number, b: any, c: any?, d: any?, e: any?)
	rand:setSeed(seed)
	if c == nil then
		local length, cons = a, b :: (number, number) -> ()
		for _ = 1, amount do
			rv:trns(rand:random(360), rand:random(length))
			cons(rv.x, rv.y)
		end
	elseif d == nil then
		local minLength, length, cons = a, b :: number, c :: (number, number) -> ()
		for _ = 1, amount do
			rv:trns(rand:random(360), f32(minLength + rand:random(length)))
			cons(rv.x, rv.y)
		end
	elseif e == nil then
		local length, angle, range, cons = a, b :: number, c :: number, d :: (number, number) -> ()
		for _ = 1, amount do
			rv:trns(f32(angle + rand:range(range)), rand:random(length))
			cons(rv.x, rv.y)
		end
	else
		local length, angle, range, spread, cons = a, b :: number, c :: number, d :: number, e :: (number, number) -> ()
		for _ = 1, amount do
			rv:trns(f32(angle + rand:range(range)), rand:random(length))
			local x = f32(rv.x + rand:range(spread))
			cons(x, f32(rv.y + rand:range(spread)))
		end
	end
end

-- cons(x, y, fin, fout) for amount particles, the same for the same seed:
-- randLenVectorsParticle(seed, fin, amount, length, cons): at random angles, each out to length * fin at most.
-- randLenVectorsParticle(seed, fin, amount, length, angle, range, cons): at angles within range of angle.
function Angles.randLenVectorsParticle(
	seed: number,
	fin: number,
	amount: number,
	length: number,
	a: any,
	b: any?,
	c: any?
)
	rand:setSeed(seed)
	if b == nil then
		local cons = a :: (number, number, number, number) -> ()
		for _ = 1, amount do
			local l = rand:nextFloat()
			rv:trns(rand:random(360), f32(f32(length * l) * fin))
			cons(rv.x, rv.y, f32(fin * l), f32(f32(1 - fin) * l))
		end
	else
		local angle, range, cons = a :: number, b :: number, c :: (number, number, number, number) -> ()
		for _ = 1, amount do
			rv:trns(f32(angle + rand:range(range)), rand:random(f32(length * fin)))
			cons(rv.x, rv.y, f32(fin * rand:nextFloat()), 0)
		end
	end
end

return table.freeze(Angles)
