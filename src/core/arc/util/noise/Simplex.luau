--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/util/noise/Simplex.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: Java's tables from 1; dot's arity overloads as one function; perm is looked up by seed.

-- TODO this class a disaster:
-- - nobody knows what range functions return
-- - generally bizarre outputs
-- - bad parameter inputs, have to use 1/scale
-- - may need a replacement with a completely different class
-- - should use float instead of double, nobody needs this sort of precision
--
-- The translation: Java's tables are Luau arrays from 1 (Java's grad3[g][0] is grad3[g + 1][1]), and every index
-- below stays Java's. dot's overloads by arity are one function, dot(g, x, y, z?, w?).
-- rawTiled is made of sines and cosines, whose last digit each platform rounds its own way: about 3 of 1000 results end
-- otherwise than Java's. Nothing in the game calls it.
local Mathf = require("../../math/Mathf")
local Num = require("../../../java/Num")

local f32, int32, toInt, imod, imul = Num.f32, Num.int32, Num.toInt, Num.imod, Num.imul
local band, bxor, rshift = bit32.band, bit32.bxor, bit32.rshift
local sqrt = math.sqrt
local PI, PI2 = Mathf.PI, Mathf.PI2

local Simplex = {}

Simplex.grad3 = table.freeze({
	{ 1, 1, 0 },
	{ -1, 1, 0 },
	{ 1, -1, 0 },
	{ -1, -1, 0 },
	{ 1, 0, 1 },
	{ -1, 0, 1 },
	{ 1, 0, -1 },
	{ -1, 0, -1 },
	{ 0, 1, 1 },
	{ 0, -1, 1 },
	{ 0, 1, -1 },
	{ 0, -1, -1 },
})

Simplex.grad4 = table.freeze({
	{ 0, 1, 1, 1 },
	{ 0, 1, 1, -1 },
	{ 0, 1, -1, 1 },
	{ 0, 1, -1, -1 },
	{ 0, -1, 1, 1 },
	{ 0, -1, 1, -1 },
	{ 0, -1, -1, 1 },
	{ 0, -1, -1, -1 },
	{ 1, 0, 1, 1 },
	{ 1, 0, 1, -1 },
	{ 1, 0, -1, 1 },
	{ 1, 0, -1, -1 },
	{ -1, 0, 1, 1 },
	{ -1, 0, 1, -1 },
	{ -1, 0, -1, 1 },
	{ -1, 0, -1, -1 },
	{ 1, 1, 0, 1 },
	{ 1, 1, 0, -1 },
	{ 1, -1, 0, 1 },
	{ 1, -1, 0, -1 },
	{ -1, 1, 0, 1 },
	{ -1, 1, 0, -1 },
	{ -1, -1, 0, 1 },
	{ -1, -1, 0, -1 },
	{ 1, 1, 1, 0 },
	{ 1, 1, -1, 0 },
	{ 1, -1, 1, 0 },
	{ 1, -1, -1, 0 },
	{ -1, 1, 1, 0 },
	{ -1, 1, -1, 0 },
	{ -1, -1, 1, 0 },
	{ -1, -1, -1, 0 },
})
Simplex.simplex = table.freeze({
	{ 0, 1, 2, 3 },
	{ 0, 1, 3, 2 },
	{ 0, 0, 0, 0 },
	{ 0, 2, 3, 1 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 1, 2, 3, 0 },
	{ 0, 2, 1, 3 },
	{ 0, 0, 0, 0 },
	{ 0, 3, 1, 2 },
	{ 0, 3, 2, 1 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 1, 3, 2, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 1, 2, 0, 3 },
	{ 0, 0, 0, 0 },
	{ 1, 3, 0, 2 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 2, 3, 0, 1 },
	{ 2, 3, 1, 0 },
	{ 1, 0, 2, 3 },
	{ 1, 0, 3, 2 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 2, 0, 3, 1 },
	{ 0, 0, 0, 0 },
	{ 2, 1, 3, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 2, 0, 1, 3 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 3, 0, 1, 2 },
	{ 3, 0, 2, 1 },
	{ 0, 0, 0, 0 },
	{ 3, 1, 2, 0 },
	{ 2, 1, 0, 3 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 0, 0, 0, 0 },
	{ 3, 1, 0, 2 },
	{ 0, 0, 0, 0 },
	{ 3, 2, 0, 1 },
	{ 3, 2, 1, 0 },
})

local grad3, grad4, simplex = Simplex.grad3, Simplex.grad4, Simplex.simplex

-- hash function: seed (any) + x (will be masked to fit in 0-255) -> 0-255
-- thanks to TEttinger on Discord for the negative coordinate discontinuity fix
function Simplex.perm(seed: number, x: number): number
	x = imul(band(x, 255), 0x45d9f3b)
	x = imul(bxor(rshift(x, 16), x), int32(0x45d9f3b + seed))
	x = bxor(rshift(x, 16), x)
	return band(x, 0xff)
end

-- What perm gives for a seed, for x from 0 to 511, from 1 here. The corners of a cell ask for it a dozen times, mostly for
-- one of a few seeds.
local tables: { [number]: { number } } = {}
local tableCount = 0
local MOST_TABLES = 64

local function permTable(seed: number): { number }
	local known = tables[seed]
	if known ~= nil then
		return known
	end
	if tableCount >= MOST_TABLES then
		table.clear(tables)
		tableCount = 0
	end
	local new = table.create(512, 0)
	for x = 0, 255 do
		local value = Simplex.perm(seed, x)
		new[x + 1], new[x + 257] = value, value
	end
	tables[seed] = new
	tableCount += 1
	return new
end

function Simplex.fastfloor(x: number): number
	return if x > 0 then toInt(x) else int32(toInt(x) - 1)
end

-- dot(g, x, y), dot(g, x, y, z) and dot(g, x, y, z, w).
function Simplex.dot(g: { number }, x: number, y: number, z: number?, w: number?): number
	if w then
		return g[1] * x + g[2] * y + g[3] * (z :: number) + g[4] * w
	elseif z then
		return g[1] * x + g[2] * y + g[3] * z
	end
	return g[1] * x + g[2] * y
end

local fastfloor, dot = Simplex.fastfloor, Simplex.dot

-- 2D Multi-octave Simplex noise.
--
-- For each octave, a higher frequency/lower amplitude function will be added to the original.
-- The higher the persistence [0-1], the more of each succeeding octave will be added.
function Simplex.noise2d(
	seed: number,
	octaves: number,
	persistence: number,
	scale: number,
	x: number,
	y: number
): number
	local total = 0
	local frequency = scale
	local amplitude = 1

	-- We have to keep track of the largest possible amplitude,
	-- because each octave adds more, and we need a value in [-1, 1].
	local maxAmplitude = 0

	local i = 0
	while i < octaves do
		total += (Simplex.raw2d(seed, x * frequency, y * frequency) + 1) / 2 * amplitude

		frequency *= 2
		maxAmplitude += amplitude
		amplitude *= persistence
		i += 1
	end

	return f32(total / maxAmplitude)
end

-- For a seed, what raw3d looks up: perm(x) + 1 for x from 0 to 511, and the gradient of perm(x), both from 1 here.
local cornersOf: { [number]: { number } } = {}
local gradientsOf: { [number]: { { number } } } = {}

local function cornerTables(seed: number): ({ number }, { { number } })
	local perm = permTable(seed)
	local corners = cornersOf[seed]
	if corners ~= nil then
		return corners, gradientsOf[seed]
	end
	if next(cornersOf) ~= nil and tableCount <= 1 then
		-- permTable has just begun anew.
		table.clear(cornersOf)
		table.clear(gradientsOf)
	end
	corners = table.create(512, 0)
	local gradients: { { number } } = table.create(512)
	for x, value in perm do
		corners[x], gradients[x] = value + 1, grad3[value % 12 + 1]
	end
	cornersOf[seed], gradientsOf[seed] = corners, gradients
	return corners, gradients
end

-- How far from 0 the cells' coordinates are whole numbers that no int wraps.
local FAR = 1e8

-- raw3d, with its lookups at hand: a sector without a preset asks for some eight million.
local function octave3d(
	seed: number,
	corners: { number },
	gradients: { { number } },
	x: number,
	y: number,
	z: number
): number
	if not (x < FAR and x > -FAR and y < FAR and y > -FAR and z < FAR and z > -FAR) then
		return Simplex.raw3d(seed, x, y, z)
	end
	local s = (x + y + z) * (1.0 / 3.0)
	-- fastfloor: rounds down, and one below that where it is whole and not positive.
	local i, j, k = x + s, y + s, z + s
	i = if i > 0 then i // 1 else -(-i // 1) - 1
	j = if j > 0 then j // 1 else -(-j // 1) - 1
	k = if k > 0 then k // 1 else -(-k // 1) - 1

	local t = (i + j + k) * (1.0 / 6.0)
	local x0, y0, z0 = x - (i - t), y - (j - t), z - (k - t)

	local i1, j1, k1, i2, j2, k2
	if x0 >= y0 then
		if y0 >= z0 then
			i1, j1, k1, i2, j2, k2 = 1, 0, 0, 1, 1, 0
		elseif x0 >= z0 then
			i1, j1, k1, i2, j2, k2 = 1, 0, 0, 1, 0, 1
		else
			i1, j1, k1, i2, j2, k2 = 0, 0, 1, 1, 0, 1
		end
	elseif y0 < z0 then
		i1, j1, k1, i2, j2, k2 = 0, 0, 1, 0, 1, 1
	elseif x0 < z0 then
		i1, j1, k1, i2, j2, k2 = 0, 1, 0, 0, 1, 1
	else
		i1, j1, k1, i2, j2, k2 = 0, 1, 0, 1, 1, 0
	end

	-- From 1, for the tables.
	local ii, jj, kk = i % 256, j % 256, k % 256 + 1

	local n0, n1, n2, n3 = 0.0, 0.0, 0.0, 0.0
	local t0 = 0.6 - x0 * x0 - y0 * y0 - z0 * z0
	if t0 >= 0 then
		t0 *= t0
		local g = gradients[ii + corners[jj + corners[kk]]]
		n0 = t0 * t0 * (g[1] * x0 + g[2] * y0 + g[3] * z0)
	end

	local x1, y1, z1 = x0 - i1 + (1.0 / 6.0), y0 - j1 + (1.0 / 6.0), z0 - k1 + (1.0 / 6.0)
	local t1 = 0.6 - x1 * x1 - y1 * y1 - z1 * z1
	if t1 >= 0 then
		t1 *= t1
		local g = gradients[ii + i1 + corners[jj + j1 + corners[kk + k1]]]
		n1 = t1 * t1 * (g[1] * x1 + g[2] * y1 + g[3] * z1)
	end

	local x2, y2, z2 = x0 - i2 + 2.0 * (1.0 / 6.0), y0 - j2 + 2.0 * (1.0 / 6.0), z0 - k2 + 2.0 * (1.0 / 6.0)
	local t2 = 0.6 - x2 * x2 - y2 * y2 - z2 * z2
	if t2 >= 0 then
		t2 *= t2
		local g = gradients[ii + i2 + corners[jj + j2 + corners[kk + k2]]]
		n2 = t2 * t2 * (g[1] * x2 + g[2] * y2 + g[3] * z2)
	end

	local x3, y3, z3 = x0 - 1.0 + 3.0 * (1.0 / 6.0), y0 - 1.0 + 3.0 * (1.0 / 6.0), z0 - 1.0 + 3.0 * (1.0 / 6.0)
	local t3 = 0.6 - x3 * x3 - y3 * y3 - z3 * z3
	if t3 >= 0 then
		t3 *= t3
		local g = gradients[ii + 1 + corners[jj + 1 + corners[kk + 1]]]
		n3 = t3 * t3 * (g[1] * x3 + g[2] * y3 + g[3] * z3)
	end

	return 32.0 * (n0 + n1 + n2 + n3)
end

-- 3D Multi-octave Simplex noise.
--
-- For each octave, a higher frequency/lower amplitude function will be added to the original.
-- The higher the persistence [0-1], the more of each succeeding octave will be added.
function Simplex.noise3d(
	seed: number,
	octaves: number,
	persistence: number,
	scale: number,
	x: number,
	y: number,
	z: number
): number
	local total = 0
	local frequency = scale
	local amplitude = 1

	-- We have to keep track of the largest possible amplitude,
	-- because each octave adds more, and we need a value in [-1, 1].
	local maxAmplitude = 0

	local corners, gradients = cornerTables(seed)
	local i = 0
	while i < octaves do
		total += (octave3d(seed, corners, gradients, x * frequency, y * frequency, z * frequency) + 1) / 2 * amplitude

		frequency *= 2
		maxAmplitude += amplitude
		amplitude *= persistence
		i += 1
	end

	return f32(total / maxAmplitude)
end

-- 4D Multi-octave Simplex noise.
--
-- For each octave, a higher frequency/lower amplitude function will be added to the original.
-- The higher the persistence [0-1], the more of each succeeding octave will be added.
function Simplex.noise4d(
	octaves: number,
	persistence: number,
	scale: number,
	x: number,
	y: number,
	z: number,
	w: number
): number
	local total = 0
	local frequency = scale
	local amplitude = 1

	-- We have to keep track of the largest possible amplitude,
	-- because each octave adds more, and we need a value in [-1, 1].
	local maxAmplitude = 0

	local i = 0
	while i < octaves do
		total += Simplex.raw4d(x * frequency, y * frequency, z * frequency, w * frequency) * amplitude

		frequency *= 2
		maxAmplitude += amplitude
		amplitude *= persistence
		i += 1
	end

	return f32(total / maxAmplitude)
end

-- 2D raw Simplex noise
function Simplex.raw2d(seed: number, x: number, y: number): number
	-- Noise contributions from the three corners
	local n0, n1, n2

	-- Skew the input space to determine which simplex cell we're in
	local F2 = 0.5 * (sqrt(3.0) - 1.0)
	-- Hairy factor for 2D
	local s = (x + y) * F2
	local i = fastfloor(x + s)
	local j = fastfloor(y + s)

	local G2 = (3.0 - sqrt(3.0)) / 6.0
	local t = int32(i + j) * G2
	-- Unskew the cell origin back to (x,y) space
	local X0 = i - t
	local Y0 = j - t
	-- The x,y distances from the cell origin
	local x0 = x - X0
	local y0 = y - Y0

	-- For the 2D case, the simplex shape is an equilateral triangle.
	-- Determine which simplex we are in.
	local i1, j1 -- Offsets for second (middle) corner of simplex in (i,j) coords
	if x0 > y0 then
		i1 = 1
		j1 = 0
	-- lower triangle, XY order: (0,0)->(1,0)->(1,1)
	else
		i1 = 0
		j1 = 1
	end -- upper triangle, YX order: (0,0)->(0,1)->(1,1)

	-- A step of (1,0) in (i,j) means a step of (1-c,-c) in (x,y), and
	-- a step of (0,1) in (i,j) means a step of (-c,1-c) in (x,y), where
	-- c = (3-sqrt(3))/6
	local x1 = x0 - i1 + G2 -- Offsets for middle corner in (x,y) unskewed coords
	local y1 = y0 - j1 + G2
	local x2 = x0 - 1.0 + 2.0 * G2 -- Offsets for last corner in (x,y) unskewed coords
	local y2 = y0 - 1.0 + 2.0 * G2

	-- Work out the hashed gradient indices of the three simplex corners
	local ii = band(i, 255)
	local jj = band(j, 255)
	local perm = permTable(seed)
	local gi0 = perm[ii + perm[jj + 1] + 1] % 12
	local gi1 = perm[ii + i1 + perm[jj + j1 + 1] + 1] % 12
	local gi2 = perm[ii + 1 + perm[jj + 1 + 1] + 1] % 12

	-- Calculate the contribution from the three corners
	local t0 = 0.5 - x0 * x0 - y0 * y0
	if t0 < 0 then
		n0 = 0.0
	else
		t0 *= t0
		n0 = t0 * t0 * dot(grad3[gi0 + 1], x0, y0) -- (x,y) of grad3 used for 2D gradient
	end

	local t1 = 0.5 - x1 * x1 - y1 * y1
	if t1 < 0 then
		n1 = 0.0
	else
		t1 *= t1
		n1 = t1 * t1 * dot(grad3[gi1 + 1], x1, y1)
	end

	local t2 = 0.5 - x2 * x2 - y2 * y2
	if t2 < 0 then
		n2 = 0.0
	else
		t2 *= t2
		n2 = t2 * t2 * dot(grad3[gi2 + 1], x2, y2)
	end

	-- Add contributions from each corner to get the final noise value.
	-- The result is scaled to return values in the interval [-1,1].
	return 70.0 * (n0 + n1 + n2)
end

-- 3D raw Simplex noise
function Simplex.raw3d(seed: number, x: number, y: number, z: number): number
	local n0, n1, n2, n3 -- Noise contributions from the four corners

	-- Skew the input space to determine which simplex cell we're in
	local F3 = 1.0 / 3.0
	local s = (x + y + z) * F3 -- Very nice and simple skew factor for 3D
	local i = fastfloor(x + s)
	local j = fastfloor(y + s)
	local k = fastfloor(z + s)

	local G3 = 1.0 / 6.0 -- Very nice and simple unskew factor, too
	local t = int32(int32(i + j) + k) * G3
	local X0 = i - t -- Unskew the cell origin back to (x,y,z) space
	local Y0 = j - t
	local Z0 = k - t
	local x0 = x - X0 -- The x,y,z distances from the cell origin
	local y0 = y - Y0
	local z0 = z - Z0

	-- For the 3D case, the simplex shape is a slightly irregular tetrahedron.
	-- Determine which simplex we are in.
	local i1, j1, k1 -- Offsets for second corner of simplex in (i,j,k) coords
	local i2, j2, k2 -- Offsets for third corner of simplex in (i,j,k) coords

	if x0 >= y0 then
		if y0 >= z0 then
			i1, j1, k1, i2, j2, k2 = 1, 0, 0, 1, 1, 0 -- X Y Z order
		elseif x0 >= z0 then
			i1, j1, k1, i2, j2, k2 = 1, 0, 0, 1, 0, 1 -- X Z Y order
		else
			i1, j1, k1, i2, j2, k2 = 0, 0, 1, 1, 0, 1 -- Z X Y order
		end
	else -- x0<y0
		if y0 < z0 then
			i1, j1, k1, i2, j2, k2 = 0, 0, 1, 0, 1, 1 -- Z Y X order
		elseif x0 < z0 then
			i1, j1, k1, i2, j2, k2 = 0, 1, 0, 0, 1, 1 -- Y Z X order
		else
			i1, j1, k1, i2, j2, k2 = 0, 1, 0, 1, 1, 0 -- Y X Z order
		end
	end

	-- A step of (1,0,0) in (i,j,k) means a step of (1-c,-c,-c) in (x,y,z),
	-- a step of (0,1,0) in (i,j,k) means a step of (-c,1-c,-c) in (x,y,z), and
	-- a step of (0,0,1) in (i,j,k) means a step of (-c,-c,1-c) in (x,y,z), where
	-- c = 1/6.
	local x1 = x0 - i1 + G3 -- Offsets for second corner in (x,y,z) coords
	local y1 = y0 - j1 + G3
	local z1 = z0 - k1 + G3
	local x2 = x0 - i2 + 2.0 * G3 -- Offsets for third corner in (x,y,z) coords
	local y2 = y0 - j2 + 2.0 * G3
	local z2 = z0 - k2 + 2.0 * G3
	local x3 = x0 - 1.0 + 3.0 * G3 -- Offsets for last corner in (x,y,z) coords
	local y3 = y0 - 1.0 + 3.0 * G3
	local z3 = z0 - 1.0 + 3.0 * G3

	-- Work out the hashed gradient indices of the four simplex corners, of each when it counts
	local ii = band(i, 255)
	local jj = band(j, 255)
	local kk = band(k, 255)
	local perm = permTable(seed)

	-- Calculate the contribution from the four corners
	local t0 = 0.6 - x0 * x0 - y0 * y0 - z0 * z0
	if t0 < 0 then
		n0 = 0.0
	else
		t0 *= t0
		local g = grad3[perm[ii + perm[jj + perm[kk + 1] + 1] + 1] % 12 + 1]
		n0 = t0 * t0 * (g[1] * x0 + g[2] * y0 + g[3] * z0)
	end

	local t1 = 0.6 - x1 * x1 - y1 * y1 - z1 * z1
	if t1 < 0 then
		n1 = 0.0
	else
		t1 *= t1
		local g = grad3[perm[ii + i1 + perm[jj + j1 + perm[kk + k1 + 1] + 1] + 1] % 12 + 1]
		n1 = t1 * t1 * (g[1] * x1 + g[2] * y1 + g[3] * z1)
	end

	local t2 = 0.6 - x2 * x2 - y2 * y2 - z2 * z2
	if t2 < 0 then
		n2 = 0.0
	else
		t2 *= t2
		local g = grad3[perm[ii + i2 + perm[jj + j2 + perm[kk + k2 + 1] + 1] + 1] % 12 + 1]
		n2 = t2 * t2 * (g[1] * x2 + g[2] * y2 + g[3] * z2)
	end

	local t3 = 0.6 - x3 * x3 - y3 * y3 - z3 * z3
	if t3 < 0 then
		n3 = 0.0
	else
		t3 *= t3
		local g = grad3[perm[ii + 1 + perm[jj + 1 + perm[kk + 1 + 1] + 1] + 1] % 12 + 1]
		n3 = t3 * t3 * (g[1] * x3 + g[2] * y3 + g[3] * z3)
	end

	-- Add contributions from each corner to get the final noise value.
	-- The result is scaled to stay just inside [-1,1]
	return 32.0 * (n0 + n1 + n2 + n3)
end

-- 1 if Java's simplex[c][index] is at least at, else 0.
local function atLeast(c: number, index: number, at: number): number
	return if simplex[c + 1][index + 1] >= at then 1 else 0
end

-- 4D raw Simplex noise
function Simplex.raw4d(x: number, y: number, z: number, w: number): number
	-- The skewing and unskewing factors are hairy again for the 4D case
	local F4 = (sqrt(5.0) - 1.0) / 4.0
	local G4 = (5.0 - sqrt(5.0)) / 20.0
	local n0, n1, n2, n3, n4 -- Noise contributions from the five corners

	-- Skew the (x,y,z,w) space to determine which cell of 24 simplices we're in
	local s = (x + y + z + w) * F4 -- Factor for 4D skewing
	local i = fastfloor(x + s)
	local j = fastfloor(y + s)
	local k = fastfloor(z + s)
	local l = fastfloor(w + s)
	local t = int32(int32(int32(i + j) + k) + l) * G4 -- Factor for 4D unskewing
	local X0 = i - t -- Unskew the cell origin back to (x,y,z,w) space
	local Y0 = j - t
	local Z0 = k - t
	local W0 = l - t

	local x0 = x - X0 -- The x,y,z,w distances from the cell origin
	local y0 = y - Y0
	local z0 = z - Z0
	local w0 = w - W0

	-- For the 4D case, the simplex is a 4D shape I won't even try to describe.
	-- To find out which of the 24 possible simplices we're in, we need to
	-- determine the magnitude ordering of x0, y0, z0 and w0.
	-- The method below is a good way of finding the ordering of x,y,z,w and
	-- then find the correct traversal order for the simplex we're in.
	-- First, six pair-wise comparisons are performed between each possible pair
	-- of the four coordinates, and the results are used to add up binary bits
	-- for an integer index.
	local c1 = if x0 > y0 then 32 else 0
	local c2 = if x0 > z0 then 16 else 0
	local c3 = if y0 > z0 then 8 else 0
	local c4 = if x0 > w0 then 4 else 0
	local c5 = if y0 > w0 then 2 else 0
	local c6 = if z0 > w0 then 1 else 0
	local c = c1 + c2 + c3 + c4 + c5 + c6

	-- simplex[c] is a 4-vector with the numbers 0, 1, 2 and 3 in some order.
	-- Many values of c will never occur, since e.g. x>y>z>w makes x<z, y<w and x<w
	-- impossible. Only the 24 indices which have non-zero entries make any sense.
	-- We use a thresholding to set the coordinates in turn from the largest magnitude.
	-- The number 3 in the "simplex" array is at the position of the largest coordinate.
	local i1 = atLeast(c, 0, 3) -- The integer offsets for the second simplex corner
	local j1 = atLeast(c, 1, 3)
	local k1 = atLeast(c, 2, 3)
	local l1 = atLeast(c, 3, 3)
	-- The number 2 in the "simplex" array is at the second largest coordinate.
	local i2 = atLeast(c, 0, 2) -- The integer offsets for the third simplex corner
	local j2 = atLeast(c, 1, 2)
	local k2 = atLeast(c, 2, 2)
	local l2 = atLeast(c, 3, 2)
	-- The number 1 in the "simplex" array is at the second smallest coordinate.
	local i3 = atLeast(c, 0, 1) -- The integer offsets for the fourth simplex corner
	local j3 = atLeast(c, 1, 1)
	local k3 = atLeast(c, 2, 1)
	local l3 = atLeast(c, 3, 1)
	-- The fifth corner has all coordinate offsets = 1, so no need to look that up.

	local x1 = x0 - i1 + G4 -- Offsets for second corner in (x,y,z,w) coords
	local y1 = y0 - j1 + G4
	local z1 = z0 - k1 + G4
	local w1 = w0 - l1 + G4
	local x2 = x0 - i2 + 2.0 * G4 -- Offsets for third corner in (x,y,z,w) coords
	local y2 = y0 - j2 + 2.0 * G4
	local z2 = z0 - k2 + 2.0 * G4
	local w2 = w0 - l2 + 2.0 * G4
	local x3 = x0 - i3 + 3.0 * G4 -- Offsets for fourth corner in (x,y,z,w) coords
	local y3 = y0 - j3 + 3.0 * G4
	local z3 = z0 - k3 + 3.0 * G4
	local w3 = w0 - l3 + 3.0 * G4
	local x4 = x0 - 1.0 + 4.0 * G4 -- Offsets for last corner in (x,y,z,w) coords
	local y4 = y0 - 1.0 + 4.0 * G4
	local z4 = z0 - 1.0 + 4.0 * G4
	local w4 = w0 - 1.0 + 4.0 * G4

	-- Work out the hashed gradient indices of the five simplex corners
	local ii = band(i, 255)
	local jj = band(j, 255)
	local kk = band(k, 255)
	local ll = band(l, 255)
	local gi0 = imod(ii + (jj + (kk + ll)), 32)
	local gi1 = imod(ii + i1 + (jj + j1 + (kk + k1 + (ll + l1))), 32)
	local gi2 = imod(ii + i2 + (jj + j2 + (kk + k2 + (ll + l2))), 32)
	local gi3 = imod(ii + i3 + (jj + j3 + (kk + k3 + (ll + l3))), 32)
	local gi4 = imod(ii + 1 + (jj + 1 + (kk + 1 + (ll + 1))), 32)

	-- Calculate the contribution from the five corners
	local t0 = 0.6 - x0 * x0 - y0 * y0 - z0 * z0 - w0 * w0
	if t0 < 0 then
		n0 = 0.0
	else
		t0 *= t0
		n0 = t0 * t0 * dot(grad4[gi0 + 1], x0, y0, z0, w0)
	end

	local t1 = 0.6 - x1 * x1 - y1 * y1 - z1 * z1 - w1 * w1
	if t1 < 0 then
		n1 = 0.0
	else
		t1 *= t1
		n1 = t1 * t1 * dot(grad4[gi1 + 1], x1, y1, z1, w1)
	end

	local t2 = 0.6 - x2 * x2 - y2 * y2 - z2 * z2 - w2 * w2
	if t2 < 0 then
		n2 = 0.0
	else
		t2 *= t2
		n2 = t2 * t2 * dot(grad4[gi2 + 1], x2, y2, z2, w2)
	end

	local t3 = 0.6 - x3 * x3 - y3 * y3 - z3 * z3 - w3 * w3
	if t3 < 0 then
		n3 = 0.0
	else
		t3 *= t3
		n3 = t3 * t3 * dot(grad4[gi3 + 1], x3, y3, z3, w3)
	end

	local t4 = 0.6 - x4 * x4 - y4 * y4 - z4 * z4 - w4 * w4
	if t4 < 0 then
		n4 = 0.0
	else
		t4 *= t4
		n4 = t4 * t4 * dot(grad4[gi4 + 1], x4, y4, z4, w4)
	end

	-- Sum up and scale the result to cover the range [-1,1]
	return 27.0 * (n0 + n1 + n2 + n3 + n4)
end

function Simplex.rawTiled(x: number, y: number, x1: number, y1: number, w: number, h: number, scl: number): number
	x /= scl
	y /= scl
	w /= scl
	h /= scl

	local x2, y2 = x1 + w, y1 + h

	local s, t = x / w, y / h
	local dx, dy = x2 - x1, y2 - y1

	local nx = x1 + math.cos(s * 2 * PI) * dx / PI2
	local ny = y1 + math.cos(t * 2 * PI) * dy / PI2
	local nz = x1 + math.sin(s * 2 * PI) * dx / PI2
	local nw = y1 + math.sin(t * 2 * PI) * dy / PI2

	return Simplex.raw4d(nx, ny, nz, nw)
end

return Simplex
