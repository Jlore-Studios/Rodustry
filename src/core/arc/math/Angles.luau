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
-- - What randLenVectors draws for a seed is kept (floatsOf, roundsOf). Java's rand is one for all, so a call inside another's cons
--   would change what the outer one draws next. None of upstream's calls does that, and here the outer one goes on undisturbed.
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

-- What the random vectors of an effect are made of, by its seed: an effect asks for the same ones in each frame, and only how far
-- they reach changes. They come of the seed alone, so they can't be out of date. Those of the last KEPT seeds and of up to as many
-- before them are kept.
local KEPT = 512

type Drawn = { [number]: { number } }

-- rand.nextFloat() after rand.setSeed(seed), as many times as were asked.
local floats: Drawn, floatsBefore: Drawn, floatCount = {}, {}, 0
-- For vectors that go anywhere, three numbers for each: the cosine and the sine of rand.random(360f), and the float after it.
local rounds: Drawn, roundsBefore: Drawn, roundCount = {}, {}, 0

local function floatsOf(seed: number, count: number): { number }
	local drawn = floats[seed]
	if drawn ~= nil and #drawn >= count then
		return drawn
	end
	if drawn == nil then
		drawn = floatsBefore[seed]
		if floatCount >= KEPT then
			floats, floatsBefore, floatCount = {}, floats, 0
		end
		floatCount += 1
	end
	if drawn == nil or #drawn < count then
		drawn = table.create(count)
		rand:setSeed(seed)
		for i = 1, count do
			drawn[i] = rand:nextFloat()
		end
	end
	floats[seed] = drawn
	return drawn
end

local function roundsOf(seed: number, amount: number): { number }
	local drawn = rounds[seed]
	if drawn ~= nil and #drawn >= amount * 3 then
		return drawn
	end
	if drawn == nil then
		drawn = roundsBefore[seed]
		if roundCount >= KEPT then
			rounds, roundsBefore, roundCount = {}, rounds, 0
		end
		roundCount += 1
	end
	if drawn == nil or #drawn < amount * 3 then
		drawn = table.create(amount * 3)
		rand:setSeed(seed)
		for i = 1, amount * 3, 3 do
			local radians = f32(rand:random(360) * Mathf.degreesToRadians)
			drawn[i], drawn[i + 1] = Mathf.cos(radians), Mathf.sin(radians)
			drawn[i + 2] = rand:nextFloat()
		end
	end
	rounds[seed] = drawn
	return drawn
end

-- rand.range(amount), of the float it draws.
local function ranged(float: number, amount: number): number
	return f32(f32(float * amount) * 2 - amount)
end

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
	if d == nil then
		-- rv.trns(rand.random(360f), minLength + rand.random(length))
		local minLength, length, cons = 0, a, b :: (number, number) -> ()
		if c ~= nil then
			minLength, length, cons = a, b :: number, c :: (number, number) -> ()
		end
		local drawn = roundsOf(seed, amount)
		for i = 1, amount * 3, 3 do
			local cos, sin, len = drawn[i], drawn[i + 1], f32(drawn[i + 2] * length)
			if c ~= nil then
				len = f32(minLength + len)
			end
			cons(f32(len * cos) - 0 * sin, f32(len * sin) + 0 * cos)
		end
	elseif e == nil then
		local length, angle, range, cons = a, b :: number, c :: number, d :: (number, number) -> ()
		local drawn = floatsOf(seed, amount * 2)
		for i = 1, amount * 2, 2 do
			rv:trns(f32(angle + ranged(drawn[i], range)), f32(drawn[i + 1] * length))
			cons(rv.x, rv.y)
		end
	else
		local length, angle, range, spread, cons = a, b :: number, c :: number, d :: number, e :: (number, number) -> ()
		local drawn = floatsOf(seed, amount * 4)
		for i = 1, amount * 4, 4 do
			rv:trns(f32(angle + ranged(drawn[i], range)), f32(drawn[i + 1] * length))
			cons(f32(rv.x + ranged(drawn[i + 2], spread)), f32(rv.y + ranged(drawn[i + 3], spread)))
		end
	end
end

function Angles.randLenVectorsParticle(
	seed: number,
	fin: number,
	amount: number,
	length: number,
	a: any,
	b: any?,
	c: any?
)
	local drawn = floatsOf(seed, amount * (if b == nil then 2 else 3))
	if b == nil then
		local cons = a :: (number, number, number, number) -> ()
		for i = 1, amount * 2, 2 do
			local l = drawn[i]
			rv:trns(f32(drawn[i + 1] * 360), f32(f32(length * l) * fin))
			cons(rv.x, rv.y, f32(fin * l), f32(f32(1 - fin) * l))
		end
	else
		local angle, range, cons = a :: number, b :: number, c :: (number, number, number, number) -> ()
		for i = 1, amount * 3, 3 do
			rv:trns(f32(angle + ranged(drawn[i], range)), f32(drawn[i + 1] * f32(length * fin)))
			cons(rv.x, rv.y, f32(fin * drawn[i + 2]), 0)
		end
	end
end

return table.freeze(Angles)
