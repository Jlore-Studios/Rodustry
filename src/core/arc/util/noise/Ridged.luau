--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/util/noise/Ridged.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: arity overloads as optional arguments; quality's switch folded.

-- Ridged perlin noise implementation.
--
-- The translation:
-- - Java's overloads by arity are optional arguments: noise2d(seed, x, y, frequency), noise2d(seed, x, y, octaves,
--   frequency) and noise2d(seed, x, y, octaves, persistence, frequency); noise3d(seed, x, y, z, frequency) and
--   noise3d(seed, x, y, z, octaves, frequency).
-- - quality is the constant 2, so Java's switch on it is its case 2 alone.
local Num = require("../../../java/Num")
local VectorTable = require("./VectorTable")

local f32, int32, toInt, imul = Num.f32, Num.int32, Num.toInt, Num.imul
local band, bxor, arshift = bit32.band, bit32.bxor, bit32.arshift
local abs, fmod = math.abs, math.fmod
local randomVectors = VectorTable.randomVectors

local Ridged = {}

Ridged.X_NOISE_GEN = 1619
Ridged.Y_NOISE_GEN = 31337
Ridged.Z_NOISE_GEN = 6971
Ridged.SEED_NOISE_GEN = 1013
Ridged.SHIFT_NOISE_GEN = 8
Ridged.quality = 2

local X_NOISE_GEN, Y_NOISE_GEN, Z_NOISE_GEN = Ridged.X_NOISE_GEN, Ridged.Y_NOISE_GEN, Ridged.Z_NOISE_GEN
local SEED_NOISE_GEN, SHIFT_NOISE_GEN = Ridged.SEED_NOISE_GEN, Ridged.SHIFT_NOISE_GEN

function Ridged.range(n: number): number
	if n >= 1073741824.0 then
		return (2.0 * fmod(n, 1073741824.0)) - 1073741824.0
	elseif n <= -1073741824.0 then
		return (2.0 * fmod(n, 1073741824.0)) + 1073741824.0
	else
		return n
	end
end

-- The low byte of Java's vectorIndex ^ (vectorIndex >> SHIFT_NOISE_GEN), times 3.
local function vectorIndexOf(vectorIndex: number): number
	return band(bxor(vectorIndex, arshift(vectorIndex, SHIFT_NOISE_GEN)), 0xff) * 3
end

function Ridged.gradientNoise3D(
	fx: number,
	fy: number,
	fz: number,
	ix: number,
	iy: number,
	iz: number,
	seed: number
): number
	local vectorIndex = vectorIndexOf(
		int32(
			int32(int32(imul(X_NOISE_GEN, ix) + imul(Y_NOISE_GEN, iy)) + imul(Z_NOISE_GEN, iz))
				+ imul(SEED_NOISE_GEN, seed)
		)
	)

	local xvGradient = randomVectors[vectorIndex + 1]
	local yvGradient = randomVectors[vectorIndex + 2]
	local zvGradient = randomVectors[vectorIndex + 3]

	-- Set up us another vector equal to the distance between the two
	-- vectors
	-- passed to this function.
	local xvPoint = (fx - ix)
	local yvPoint = (fy - iy)
	local zvPoint = (fz - iz)

	-- Now compute the dot product of the gradient vector with the distance
	-- vector. The resulting value is gradient noise. Apply a scaling value
	-- so that this noise value ranges from -1.0 to 1.0.
	return ((xvGradient * xvPoint) + (yvGradient * yvPoint) + (zvGradient * zvPoint)) * 2.12
end

function Ridged.gradientNoise(fx: number, fy: number, ix: number, iy: number, seed: number): number
	local vectorIndex =
		vectorIndexOf(int32(int32(imul(X_NOISE_GEN, ix) + imul(Y_NOISE_GEN, iy)) + imul(SEED_NOISE_GEN, seed)))

	local xvGradient = randomVectors[vectorIndex + 1]
	local yvGradient = randomVectors[vectorIndex + 2]

	-- Set up us another vector equal to the distance between the two
	-- vectors
	-- passed to this function.
	local xvPoint = (fx - ix)
	local yvPoint = (fy - iy)

	-- Now compute the dot product of the gradient vector with the distance
	-- vector. The resulting value is gradient noise. Apply a scaling value
	-- so that this noise value ranges from -1.0 to 1.0.
	return ((xvGradient * xvPoint) + (yvGradient * yvPoint)) * 2.12
end

function Ridged.lerp(n0: number, n1: number, a: number): number
	return ((1.0 - a) * n0) + (a * n1)
end

function Ridged.scurve3(a: number): number
	return (a * a * (3.0 - 2.0 * a))
end

function Ridged.scurve5(a: number): number
	local a3 = a * a * a
	local a4 = a3 * a
	local a5 = a4 * a
	return (6.0 * a5) - (15.0 * a4) + (10.0 * a3)
end

local range, gradientNoise = Ridged.range, Ridged.gradientNoise
local lerp, scurve5 = Ridged.lerp, Ridged.scurve5

-- Java's (int)n, less one unless n is positive.
local function corner(n: number): number
	return if n > 0.0 then toInt(n) else int32(toInt(n) - 1)
end

-- noise2d(seed, x, y, frequency), noise2d(seed, x, y, octaves, frequency) and
-- noise2d(seed, x, y, octaves, persistence, frequency).
function Ridged.noise2d(seed: number, x: number, y: number, a: number, b: number?, c: number?): number
	local octaves, persistence, frequency
	if c then
		octaves, persistence, frequency = a, b :: number, c
	elseif b then
		octaves, persistence, frequency = a, 0.5, b
	else
		octaves, persistence, frequency = 1, 0.5, a
	end

	local x1 = x * frequency
	local y1 = y * frequency

	local signal
	local value = 0.0
	local weight = 1.0

	local offset = 1.0
	local gain = 2.0
	local sweight = 1.0

	local curOctave = 0
	while curOctave < octaves do
		local nx = range(x1)
		local ny = range(y1)

		-- Get the coherent-noise value.
		-- Create a unit-length cube aligned along an integer boundary. This cube surrounds the input point.
		local x0 = corner(nx)
		local x11 = int32(x0 + 1)
		local y0 = corner(ny)
		local y11 = int32(y0 + 1)

		-- Map the difference between the coordinates of the input value and the
		-- coordinates of the cube's outer-lower-left vertex onto an S-curve.
		local xs = scurve5(nx - x0)
		local ys = scurve5(ny - y0)

		-- Now calculate the noise values at each vertex of the cube. To
		-- generate
		-- the coherent-noise value at the input point, interpolate these eight
		-- noise values using the S-curve value as the interpolant (trilinear
		-- interpolation.)
		local octaveSeed = band(int32(seed + curOctave), 0x7fffffff)
		local n0 = gradientNoise(nx, ny, x0, y0, octaveSeed)
		local n1 = gradientNoise(nx, ny, x11, y0, octaveSeed)
		local ix0 = lerp(n0, n1, xs)
		n0 = gradientNoise(nx, ny, x0, y11, octaveSeed)
		n1 = gradientNoise(nx, ny, x11, y11, octaveSeed)
		local ix1 = lerp(n0, n1, xs)
		local iy0 = lerp(ix0, ix1, ys)

		signal = iy0

		-- Make the ridges.
		signal = abs(signal)
		signal = offset - signal

		-- Square the signal to increase the sharpness of the ridges.
		signal *= signal

		-- The weighting from the previous octave is applied to the signal.
		-- Larger values have higher weights, producing sharp points along the ridges.
		signal *= weight

		-- Weight successive contributions by the previous signal.
		weight = signal * gain
		if weight > 1.0 then
			weight = 1.0
		end
		if weight < 0.0 then
			weight = 0.0
		end

		-- Add the signal to the output value.
		value += (signal * sweight)

		sweight *= persistence

		-- Go to the next octave.
		x1 *= 2
		y1 *= 2
		curOctave += 1
	end

	return f32((value * 1.25) - 1.0)
end

-- gradientNoise3D, given the sum of the products that its index is made of, which is an int once it is wrapped, and the
-- distances from the vertex.
local function vertex(hash: number, dx: number, dy: number, dz: number): number
	local index = band(bxor(hash, hash // 256), 0xff) * 3
	return ((randomVectors[index + 1] * dx) + (randomVectors[index + 2] * dy) + (randomVectors[index + 3] * dz)) * 2.12
end

-- noise3d(seed, x, y, z, frequency) and noise3d(seed, x, y, z, octaves, frequency).
function Ridged.noise3d(seed: number, x: number, y: number, z: number, a: number, b: number?): number
	local octaves, frequency
	if b then
		octaves, frequency = a, b
	else
		octaves, frequency = 1, a
	end

	local x1 = x * frequency
	local y1 = y * frequency
	local z1 = z * frequency

	local signal
	local value = 0.0
	local weight = 1.0

	local offset = 1.0
	local gain = 2.0
	local scaling = 0.5
	local sweight = 1.0

	local curOctave = 0
	while curOctave < octaves do
		local nx, ny, nz
		nx = range(x1)
		ny = range(y1)
		nz = range(z1)

		-- Get the coherent-noise value.
		-- Create a unit-length cube aligned along an integer boundary. This cube surrounds the input point.
		local x0 = corner(nx)
		local x11 = int32(x0 + 1)
		local y0 = corner(ny)
		local y11 = int32(y0 + 1)
		local z0 = corner(nz)
		local z11 = int32(z0 + 1)

		-- Map the difference between the coordinates of the input value and the
		-- coordinates of the cube's outer-lower-left vertex onto an S-curve.
		local xs = scurve5(nx - x0)
		local ys = scurve5(ny - y0)
		local zs = scurve5(nz - z0)

		-- Now calculate the noise values at each vertex of the cube. To
		-- generate
		-- the coherent-noise value at the input point, interpolate these eight
		-- noise values using the S-curve value as the interpolant (trilinear
		-- interpolation.)
		-- gradientNoise3D of each, with the products that they share worked out once.
		local octaveSeed = band(int32(seed + curOctave), 0x7fffffff)
		local ofSeed = imul(SEED_NOISE_GEN, octaveSeed)
		local hx0, hx1 = imul(X_NOISE_GEN, x0), imul(X_NOISE_GEN, x11)
		local hy0, hy1 = imul(Y_NOISE_GEN, y0), imul(Y_NOISE_GEN, y11)
		local hz0, hz1 = imul(Z_NOISE_GEN, z0) + ofSeed, imul(Z_NOISE_GEN, z11) + ofSeed
		local dx0, dx1, dy0, dy1, dz0, dz1 = nx - x0, nx - x11, ny - y0, ny - y11, nz - z0, nz - z11
		local n0 = vertex(hx0 + hy0 + hz0, dx0, dy0, dz0)
		local n1 = vertex(hx1 + hy0 + hz0, dx1, dy0, dz0)
		local ix0 = lerp(n0, n1, xs)
		n0 = vertex(hx0 + hy1 + hz0, dx0, dy1, dz0)
		n1 = vertex(hx1 + hy1 + hz0, dx1, dy1, dz0)
		local ix1 = lerp(n0, n1, xs)
		local iy0 = lerp(ix0, ix1, ys)
		n0 = vertex(hx0 + hy0 + hz1, dx0, dy0, dz1)
		n1 = vertex(hx1 + hy0 + hz1, dx1, dy0, dz1)
		ix0 = lerp(n0, n1, xs)
		n0 = vertex(hx0 + hy1 + hz1, dx0, dy1, dz1)
		n1 = vertex(hx1 + hy1 + hz1, dx1, dy1, dz1)
		ix1 = lerp(n0, n1, xs)
		local iy1 = lerp(ix0, ix1, ys)

		signal = lerp(iy0, iy1, zs)

		-- Make the ridges.
		signal = abs(signal)
		signal = offset - signal

		-- Square the signal to increase the sharpness of the ridges.
		signal *= signal

		-- The weighting from the previous octave is applied to the signal.
		-- Larger values have higher weights, producing sharp points along the ridges.
		signal *= weight

		-- Weight successive contributions by the previous signal.
		weight = signal * gain
		if weight > 1.0 then
			weight = 1.0
		end
		if weight < 0.0 then
			weight = 0.0
		end

		-- Add the signal to the output value.
		value += (signal * sweight)

		sweight *= scaling

		-- Go to the next octave.
		x1 *= 2
		y1 *= 2
		z1 *= 2
		curOctave += 1
	end

	return f32((value * 1.25) - 1.0)
end

return Ridged
