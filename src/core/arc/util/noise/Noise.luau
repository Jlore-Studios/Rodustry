--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/noise/Noise.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: arity overloads as optional arguments; Java's tables from 1, made at the first use.

-- Perlin noise implementation.
--
-- The translation:
-- - Java's overloads by arity are optional arguments: rawNoise(x, y?, z?), snoise(x, y, scale, mag, exp?) and
--   noise(x, y, scale, mag, xp?). snoise and noise with the last argument return Java's double, without it a float.
-- - Java's arrays are Luau arrays from 1: Java's p[i] is p[i + 1], and every index below stays Java's.
-- - The generator Java seeds its tables from is java.util.Random (src/core/java/JavaRandom.luau).
-- - Java's Math.pow is Luau's ^. Java allows Math.pow an ulp of error, and HotSpot's x86 intrinsic uses it where C's
--   pow is exact, so snoise with exp can differ from Java's by an ulp.
-- - Java's class makes its tables when somebody first uses it. A module loads with those that require it, so here the first noise does: they
--   take a tenth of a second, and a client that joins a game may never ask for any.
local JavaRandom = require("../../../java/JavaRandom")
local Num = require("../../../java/Num")

local f32, int32, toInt, imod = Num.f32, Num.int32, Num.toInt, Num.imod
local band = bit32.band
local abs, sqrt, floor = math.abs, math.sqrt, math.floor

local Noise = {}

local seed = 100
-- Whether the tables are made.
local made = false

local P = 8
local B = bit32.lshift(1, P)
local M = B - 1
local NP = 8
local N = bit32.lshift(1, NP)
local p: { number } = table.create(B + B + 2, 0)
local g2: { { number } } = {}
local g1: { number } = table.create(B + B + 2, 0)
local points: { { number } } = {}
for i = 1, B + B + 2 do
	g2[i] = { 0, 0 }
end
for i = 1, 32 do
	points[i] = { 0, 0, 0 }
end

local function lerp(t: number, a: number, b: number): number
	return a + t * (b - a)
end

local function s_curve(t: number): number
	return t * t * (3 - t - t)
end

local function G(i: number): { number }
	return points[imod(i, 32) + 1]
end

local function normalize2(v: { number })
	local s = sqrt(v[1] * v[1] + v[2] * v[2])
	v[1] = v[1] / s
	v[2] = v[2] / s
end

local function init()
	made = true
	local u, v, w, U, V, W, Hi, Lo
	local r = JavaRandom.fromInt(seed)
	local i = 0
	while i < B do
		p[i + 1] = i
		g1[i + 1] = 2 * r:nextDouble() - 1

		repeat
			u = 2 * r:nextDouble() - 1
			v = 2 * r:nextDouble() - 1
		until not (
				u * u + v * v > 1
				or abs(u) > 2.5 * abs(v)
				or abs(v) > 2.5 * abs(u)
				or abs(abs(u) - abs(v)) < 0.4
			)
		g2[i + 1][1] = u
		g2[i + 1][2] = v
		normalize2(g2[i + 1])

		repeat
			u = 2 * r:nextDouble() - 1
			v = 2 * r:nextDouble() - 1
			w = 2 * r:nextDouble() - 1
			U = abs(u)
			V = abs(v)
			W = abs(w)
			Lo = math.min(U, math.min(V, W))
			Hi = math.max(U, math.max(V, W))
		until not (
				u * u + v * v + w * w > 1
				or Hi > 4 * Lo
				or math.min(abs(U - V), math.min(abs(U - W), abs(V - W))) < 0.2
			)
		i += 1
	end

	i -= 1
	while i > 0 do
		local k = p[i + 1]
		local _, lo = r:nextLong()
		local j = band(lo, M)
		p[i + 1] = p[j + 1]
		p[j + 1] = k
		i -= 1
	end
	for n = 0, B + 1 do
		p[B + n + 1] = p[n + 1]
		g1[B + n + 1] = g1[n + 1]
		for m = 1, 2 do
			g2[B + n + 1][m] = g2[n + 1][m]
		end
	end

	local third = sqrt(1 / 3)
	points[4][1], points[4][2], points[4][3] = third, third, third
	local r2 = sqrt(1 / 2)
	local s = sqrt(2 + r2 + r2)

	for a = 0, 2 do
		for b = 0, 2 do
			points[a + 1][b + 1] = (if a == b then 1 + r2 + r2 else r2) / s
		end
	end
	for a = 0, 1 do
		for b = 0, 1 do
			for c = 0, 1 do
				local n = a + b * 2 + c * 4
				if n > 0 then
					for m = 0, 3 do
						local point, from = points[4 * n + m + 1], points[m + 1]
						point[1] = (if a == 0 then 1 else -1) * from[1]
						point[2] = (if b == 0 then 1 else -1) * from[2]
						point[3] = (if c == 0 then 1 else -1) * from[3]
					end
				end
			end
		end
	end
end

local function rawNoise1(x: number): number
	if not made then
		init()
	end
	local t = x + N
	local bx0 = band(toInt(t), M)
	local bx1 = band(bx0 + 1, M)
	local rx0 = t - toInt(t)
	local rx1 = rx0 - 1

	local sx = s_curve(rx0)
	local u = rx0 * g1[p[bx0 + 1] + 1]
	local v = rx1 * g1[p[bx1 + 1] + 1]

	return lerp(sx, u, v)
end

local function rawNoise2(x: number, y: number): number
	if not made then
		init()
	end
	local t = x + N
	local bx0 = band(toInt(t), M)
	local bx1 = band(bx0 + 1, M)
	local rx0 = t - toInt(t)
	local rx1 = rx0 - 1

	t = y + N
	local by0 = band(toInt(t), M)
	local by1 = band(by0 + 1, M)
	local ry0 = t - toInt(t)
	local ry1 = ry0 - 1

	local i = p[bx0 + 1]
	local j = p[bx1 + 1]

	local b00 = p[i + by0 + 1]
	local b10 = p[j + by0 + 1]
	local b01 = p[i + by1 + 1]
	local b11 = p[j + by1 + 1]

	local sx = s_curve(rx0)
	local sy = s_curve(ry0)

	local q = g2[b00 + 1]
	local u = rx0 * q[1] + ry0 * q[2]
	q = g2[b10 + 1]
	local v = rx1 * q[1] + ry0 * q[2]
	local a = lerp(sx, u, v)

	q = g2[b01 + 1]
	u = rx0 * q[1] + ry1 * q[2]
	q = g2[b11 + 1]
	v = rx1 * q[1] + ry1 * q[2]
	local b = lerp(sx, u, v)

	return lerp(sy, a, b)
end

-- Java's (int)(Math.floor(c) % B), moved into [0, B).
local function cell(c: number): number
	local b = toInt(math.fmod(floor(c), B))
	if b < 0 then
		b += B
	end
	return b
end

local function rawNoise3(x: number, y: number, z: number): number
	if not made then
		init()
	end
	local bx = cell(x)
	local rx0 = x - floor(x)
	local rx1 = rx0 - 1

	local by = cell(y)
	local ry0 = y - floor(y)
	local ry1 = ry0 - 1

	local bz = cell(z)
	local rz = z - floor(z)

	local b0 = p[bx + 1]

	bx += 1

	local b1 = p[bx + 1]

	local b00 = p[b0 + by + 1]
	local b10 = p[b1 + by + 1]

	by += 1

	local b01 = p[b0 + by + 1]
	local b11 = p[b1 + by + 1]

	local sx = s_curve(rx0)
	local sy = s_curve(ry0)
	local sz = s_curve(rz)

	local q = G(b00 + bz)
	local u = rx0 * q[1] + ry0 * q[2] + rz * q[3]
	q = G(b10 + bz)
	local v = rx1 * q[1] + ry0 * q[2] + rz * q[3]
	local a = lerp(sx, u, v)
	q = G(b01 + bz)
	u = rx0 * q[1] + ry1 * q[2] + rz * q[3]
	q = G(b11 + bz)
	v = rx1 * q[1] + ry1 * q[2] + rz * q[3]
	local b = lerp(sx, u, v)
	local c = lerp(sy, a, b)
	bz += 1
	rz -= 1
	q = G(b00 + bz)
	u = rx0 * q[1] + ry0 * q[2] + rz * q[3]
	q = G(b10 + bz)
	v = rx1 * q[1] + ry0 * q[2] + rz * q[3]
	a = lerp(sx, u, v)
	q = G(b01 + bz)
	u = rx0 * q[1] + ry1 * q[2] + rz * q[3]
	q = G(b11 + bz)
	v = rx1 * q[1] + ry1 * q[2] + rz * q[3]
	b = lerp(sx, u, v)
	local d = lerp(sy, a, b)

	return lerp(sz, c, d)
end

-- rawNoise(x), rawNoise(x, y) and rawNoise(x, y, z): Perlin noise in one, two or three dimensions, as a double.
function Noise.rawNoise(x: number, y: number?, z: number?): number
	if z then
		return rawNoise3(x, y :: number, z)
	elseif y then
		return rawNoise2(x, y)
	end
	return rawNoise1(x)
end

-- snoise(x, y, scale, mag) is a float; snoise(x, y, scale, mag, exp) is a double, raised to exp.
function Noise.snoise(x: number, y: number, scale: number, mag: number, exp: number?): number
	local noise = rawNoise2(f32(x / scale), f32(y / scale)) * mag
	if exp then
		return noise ^ exp
	end
	return f32(noise)
end

function Noise.snoise3(x: number, y: number, z: number, scale: number, mag: number): number
	return f32(rawNoise3(f32(x / scale), f32(y / scale), f32(z / scale)) * mag)
end

function Noise.nnoise(x: number, y: number, scale: number, mag: number): number
	return f32(f32(Noise.snoise(x, y, scale, mag) + mag) / 2.0)
end

function Noise.noise(x: number, y: number, scale: number, mag: number, xp: number?): number
	return f32(Noise.snoise(x, y, scale, mag, xp) / 2.0)
end

function Noise.fnoise(x: number, y: number, scale: number, mag: number): number
	return f32(rawNoise2(f32(x / scale), f32(y / scale)) * mag)
end

function Noise.setSeed(s: number)
	seed = int32(s)
	init()
end

return Noise
