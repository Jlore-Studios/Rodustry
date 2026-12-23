--!strict
-- Rodustry: original file (GPL-3.0).
-- Vectors of three numbers as GLSL has them, for the specs to say upstream's shaders again line by line, and compare what
-- a faster telling gives.
local glsl = {}

export type Vec = { number }

function glsl.each(a: any, b: any, f: (number, number) -> number): Vec
	local out = {}
	for i = 1, 3 do
		out[i] = f(if type(a) == "table" then a[i] else a, if type(b) == "table" then b[i] else b)
	end
	return out
end

function glsl.add(a: any, b: any): Vec
	return glsl.each(a, b, function(x, y)
		return x + y
	end)
end

function glsl.sub(a: any, b: any): Vec
	return glsl.each(a, b, function(x, y)
		return x - y
	end)
end

function glsl.mul(a: any, b: any): Vec
	return glsl.each(a, b, function(x, y)
		return x * y
	end)
end

function glsl.dot(a: Vec, b: Vec): number
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

function glsl.length(a: Vec): number
	return math.sqrt(glsl.dot(a, a))
end

function glsl.normalize(a: Vec): Vec
	return glsl.mul(a, 1 / glsl.length(a))
end

function glsl.reflect(i: Vec, n: Vec): Vec
	return glsl.sub(i, glsl.mul(n, 2 * glsl.dot(n, i)))
end

function glsl.mix(a: any, b: any, t: number): Vec
	return glsl.add(glsl.mul(a, 1 - t), glsl.mul(b, t))
end

-- A matrix (Mat3D.val's 16 numbers) by a point: x, y, z and w.
function glsl.point(m: { number }, p: Vec): { number }
	local out = {}
	for row = 1, 4 do
		out[row] = m[row] * p[1] + m[row + 4] * p[2] + m[row + 8] * p[3] + m[row + 12]
	end
	return out
end

return glsl
