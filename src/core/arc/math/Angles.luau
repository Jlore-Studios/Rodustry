--!strict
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
-- - What randLenVectors draws for a seed is kept (drawnOf). Java's rand is one for all, so a call inside another's cons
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

local abs, fmod = math.abs, math.fmod
local radDeg = Mathf.radDeg

local Angles = {}

local rand = Rand.new()
local rv = Vec2.new()

-- What the random vectors of an effect are made of, by its seed: an effect asks for the same ones in each frame, and only how far
-- they reach changes. They come of the seed alone, so they can't be out of date. Those of the last KEPT seeds and of up to as many
-- before them are kept.
local KEPT = 512

type Drawn = {
	seeds: { [number]: { number } },
	before: { [number]: { number } },
	count: number,
	-- How many numbers there are for a vector, and what draws the next vector's into `into` after `at`.
	size: number,
	draw: (into: { number }, at: number) -> (),
}

local function drawing(size: number, draw: (into: { number }, at: number) -> ()): Drawn
	return { seeds = {}, before = {}, count = 0, size = size, draw = draw }
end

-- The cosine and the sine of rand.random(360f), as Vec2.trns has them.
local function direction(into: { number }, at: number)
	local radians = f32(rand:random(360) * Mathf.degreesToRadians)
	into[at + 1], into[at + 2] = Mathf.cos(radians), Mathf.sin(radians)
end

-- A direction and then a float, or the float first, and so many floats.
local directionFloat = drawing(3, function(into: { number }, at: number)
	direction(into, at)
	into[at + 3] = rand:nextFloat()
end)
local floatDirection = drawing(3, function(into: { number }, at: number)
	local float = rand:nextFloat()
	direction(into, at)
	into[at + 3] = float
end)
local function nextFloats(size: number): Drawn
	return drawing(size, function(into: { number }, at: number)
		for i = 1, size do
			into[at + i] = rand:nextFloat()
		end
	end)
end
local twoFloats, threeFloats, fourFloats = nextFloats(2), nextFloats(3), nextFloats(4)

-- What is drawn for so many vectors, or more, after rand.setSeed(seed).
local function drawnOf(self: Drawn, seed: number, amount: number): { number }
	local drawn, count = self.seeds[seed], amount * self.size
	if drawn ~= nil and #drawn >= count then
		return drawn
	end
	if drawn == nil then
		drawn = self.before[seed]
		if self.count >= KEPT then
			self.seeds, self.before, self.count = {}, self.seeds, 0
		end
		self.count += 1
	end
	if drawn == nil or #drawn < count then
		drawn = table.create(count)
		rand:setSeed(seed)
		for at = 0, count - 1, self.size do
			self.draw(drawn, at)
		end
	end
	self.seeds[seed] = drawn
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

@native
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

@native
function Angles.moveToward(angle: number, to: number, speed: number): number
	local goal = to
	-- Mathf.mod(angle, 360) and Mathf.mod(to, 360), which angleDist asks for too: a unit turns two or three times a tick
	angle = fmod(f32(fmod(angle, 360) + 360), 360)
	to = fmod(f32(fmod(to, 360) + 360), 360)

	-- angleDist
	local ab, ba = f32(angle - to), f32(to - angle)
	local forward = abs(ab)
	if ab < 0 then
		ab = f32(ab + 360)
	end
	if ba < 0 then
		ba = f32(ba + 360)
	end
	if (if ab <= ba then ab else ba) < speed then
		return goal
	end

	if (angle > to) == (f32(360 - forward) > forward) then
		angle = f32(angle - speed)
	else
		angle = f32(angle + speed)
	end

	return angle
end

-- angle(x, y): the angle in degrees from the origin to (x, y). angle(x, y, x2, y2): from (x, y) to (x2, y2).
-- Each in [0, 360).
@native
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
	amount = math.max(amount // 1, 0)
	if d == nil then
		-- rv.trns(rand.random(360f), minLength + rand.random(length))
		local minLength, length, cons = 0, a, b :: (number, number) -> ()
		if c ~= nil then
			minLength, length, cons = a, b :: number, c :: (number, number) -> ()
		end
		local drawn = drawnOf(directionFloat, seed, amount)
		for i = 1, amount * 3, 3 do
			local cos, sin, len = drawn[i], drawn[i + 1], f32(drawn[i + 2] * length)
			if c ~= nil then
				len = f32(minLength + len)
			end
			cons(f32(len * cos) - 0 * sin, f32(len * sin) + 0 * cos)
		end
	elseif e == nil then
		local length, angle, range, cons = a, b :: number, c :: number, d :: (number, number) -> ()
		local drawn = drawnOf(twoFloats, seed, amount)
		for i = 1, amount * 2, 2 do
			rv:trns(f32(angle + ranged(drawn[i], range)), f32(drawn[i + 1] * length))
			cons(rv.x, rv.y)
		end
	else
		local length, angle, range, spread, cons = a, b :: number, c :: number, d :: number, e :: (number, number) -> ()
		local drawn = drawnOf(fourFloats, seed, amount)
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
	amount = math.max(amount // 1, 0)
	if b == nil then
		local cons = a :: (number, number, number, number) -> ()
		local drawn = drawnOf(floatDirection, seed, amount)
		for i = 1, amount * 3, 3 do
			local cos, sin, l = drawn[i], drawn[i + 1], drawn[i + 2]
			local len = f32(f32(length * l) * fin)
			cons(f32(len * cos) - 0 * sin, f32(len * sin) + 0 * cos, f32(fin * l), f32(f32(1 - fin) * l))
		end
	else
		local angle, range, cons = a :: number, b :: number, c :: (number, number, number, number) -> ()
		local drawn = drawnOf(threeFloats, seed, amount)
		for i = 1, amount * 3, 3 do
			rv:trns(f32(angle + ranged(drawn[i], range)), f32(drawn[i + 1] * f32(length * fin)))
			cons(rv.x, rv.y, f32(fin * drawn[i + 2]), 0)
		end
	end
end

return table.freeze(Angles)
