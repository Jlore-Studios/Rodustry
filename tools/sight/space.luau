--!strict
-- Rodustry: derived from Mindustry core/assets/shaders at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-25. Changes: the planets' shaders as functions for one corner or pixel, and a program that draws triangles with them.
-- The planets as upstream's OpenGL shows them: the steps that PlanetRenderer leaves in a draw list (arc/graphics/Gl and Mesh), drawn by a
-- program with a color and a depth for each pixel, and upstream's shaders (core/assets/shaders) said again line by line.
--
--   local target = space.target(width, height)
--   space.draw(target, list)
--   space.triangle(target, a, b, c, paint)     one of clip coordinates, for what shows a mesh in another way (glass.luau)
--
-- The sky is black, and the glow (Bloom) is left out. A sprite shows a pattern in place of its image, by which its place, its size, its turn
-- and a mirrored one are told.
local glsl = require("../../tests/roblox/glsl")

local space = {}

export type Target = { width: number, height: number, color: buffer, depth: buffer }
-- Where a corner is (x, y, z and w), and what is told of it from there to its neighbors (varyings).
export type Corner = { number }
export type Paint = {
	-- By a pixel's varyings, its red, green, blue and alpha, from 0 to 1.
	shade: (varying: { number }) -> (number, number, number, number),
	varyings: number,
	culls: boolean,
	tests: boolean,
	writes: boolean,
	-- Blending: whether there is any, and whether it adds.
	blends: boolean,
	adds: boolean,
	lies: boolean?,
}

local readf32, writef32, readu8 = buffer.readf32, buffer.writef32, buffer.readu8
local clamp, floor, ceil, min, max = math.clamp, math.floor, math.ceil, math.min, math.max

function space.target(width: number, height: number): Target
	local target = {
		width = width,
		height = height,
		color = buffer.create(width * height * 12),
		depth = buffer.create(width * height * 4),
	}
	space.clearDepth(target)
	return target
end

function space.clearDepth(target: Target)
	for i = 0, target.width * target.height - 1 do
		writef32(target.depth, i * 4, 1)
	end
end

-- Puts a color on a pixel.
function space.put(
	target: Target,
	pixel: number,
	r: number,
	g: number,
	b: number,
	a: number,
	blends: boolean,
	adds: boolean
)
	local color, at = target.color, pixel * 12
	if blends then
		local under = if adds then 1 else 1 - a
		r = r * a + readf32(color, at) * under
		g = g * a + readf32(color, at + 4) * under
		b = b * a + readf32(color, at + 8) * under
	end
	writef32(color, at, clamp(r, 0, 1))
	writef32(color, at + 4, clamp(g, 0, 1))
	writef32(color, at + 8, clamp(b, 0, 1))
end

-- What is left of a shape before the camera: its corners, and those where its sides cross the nearest plane.
local function before(corners: { Corner }, varyings: number, closed: boolean): { Corner }
	local out = {}
	for i = 1, if closed then #corners else #corners - 1 do
		local a, b = corners[i], corners[i % #corners + 1]
		local nearA, nearB = a[3] + a[4], b[3] + b[4]
		if nearA > 0 then
			table.insert(out, a)
		end
		if (nearA > 0) ~= (nearB > 0) then
			local t = nearA / (nearA - nearB)
			local new = {}
			for n = 1, 4 + varyings do
				new[n] = a[n] + (b[n] - a[n]) * t
			end
			table.insert(out, new)
		end
	end
	if not closed and corners[#corners][3] + corners[#corners][4] > 0 then
		table.insert(out, corners[#corners])
	end
	return out
end

local varying = table.create(16, 0)

local function pixel(target: Target, at: number, z: number, paint: Paint)
	if paint.tests and z > readf32(target.depth, at * 4) then
		return
	end
	local r, g, b, a = paint.shade(varying)
	if paint.lies then
		a = max(r, g, b)
		if a > 0 then
			space.put(target, at, r / a, g / a, b / a, a, true, false)
		end
		return
	end
	space.put(target, at, r, g, b, a, paint.blends, paint.adds)
	if paint.tests and paint.writes then
		writef32(target.depth, at * 4, z)
	end
end

function space.triangle(target: Target, a: Corner, b: Corner, c: Corner, paint: Paint)
	local corners = before({ a, b, c }, paint.varyings, true)
	local width, height = target.width, target.height
	for i = 2, #corners - 1 do
		local p, q, s = corners[1], corners[i], corners[i + 1]
		local wp, wq, ws = 1 / p[4], 1 / q[4], 1 / s[4]
		local x1, y1 = (p[1] * wp + 1) / 2 * width, (1 - p[2] * wp) / 2 * height
		local x2, y2 = (q[1] * wq + 1) / 2 * width, (1 - q[2] * wq) / 2 * height
		local x3, y3 = (s[1] * ws + 1) / 2 * width, (1 - s[2] * ws) / 2 * height
		-- Twice its size, above 0 if it goes counterclockwise on the screen: y is down here.
		local area = (x3 - x1) * (y2 - y1) - (x2 - x1) * (y3 - y1)
		if area == 0 or area ~= area or (paint.culls and area < 0) then
			continue
		end
		local z1, z2, z3 = p[3] * wp, q[3] * wq, s[3] * ws
		-- A pixel is of the one triangle that its middle is in: a side that two share goes to the one below or right of it.
		for row = max(0, ceil(min(y1, y2, y3) - 0.5)), min(height, ceil(max(y1, y2, y3) - 0.5)) - 1 do
			local y = row + 0.5
			local from, to = math.huge, -math.huge
			for n = 1, 3 do
				local ax, ay, bx, by
				if n == 1 then
					ax, ay, bx, by = x1, y1, x2, y2
				elseif n == 2 then
					ax, ay, bx, by = x2, y2, x3, y3
				else
					ax, ay, bx, by = x3, y3, x1, y1
				end
				if (ay <= y) ~= (by <= y) then
					if ay > by then
						ax, ay, bx, by = bx, by, ax, ay
					end
					local x = ax + (bx - ax) * ((y - ay) / (by - ay))
					from, to = min(from, x), max(to, x)
				end
			end
			for column = max(0, ceil(from - 0.5)), min(width, ceil(to - 0.5)) - 1 do
				local x = column + 0.5
				local two = ((x3 - x1) * (y - y1) - (x - x1) * (y3 - y1)) / area
				local three = ((x - x1) * (y2 - y1) - (x2 - x1) * (y - y1)) / area
				local one = 1 - two - three
				local whole = one * wp + two * wq + three * ws
				for n = 1, paint.varyings do
					varying[n] = (one * wp * p[n + 4] + two * wq * q[n + 4] + three * ws * s[n + 4]) / whole
				end
				pixel(target, row * width + column, one * z1 + two * z2 + three * z3, paint)
			end
		end
	end
end

-- A line, a pixel wide.
function space.line(target: Target, a: Corner, b: Corner, paint: Paint)
	local ends = before({ a, b }, paint.varyings, false)
	if #ends < 2 then
		return
	end
	local p, q = ends[1], ends[2]
	local width, height = target.width, target.height
	local wp, wq = 1 / p[4], 1 / q[4]
	local x1, y1 = (p[1] * wp + 1) / 2 * width, (1 - p[2] * wp) / 2 * height
	local x2, y2 = (q[1] * wq + 1) / 2 * width, (1 - q[2] * wq) / 2 * height
	local dx, dy = x2 - x1, y2 - y1
	local steep = math.abs(dy) > math.abs(dx)
	local start, stop = if steep then y1 else x1, if steep then y2 else x2
	if start == stop then
		return
	end
	local low, high = min(start, stop), max(start, stop)
	for n = max(0, ceil(low - 0.5)), min(if steep then height else width, ceil(high - 0.5)) - 1 do
		local t = (n + 0.5 - start) / (stop - start)
		local column = if steep then floor(x1 + dx * t) else n
		local row = if steep then n else floor(y1 + dy * t)
		if column >= 0 and row >= 0 and column < width and row < height then
			local whole = (1 - t) * wp + t * wq
			for k = 1, paint.varyings do
				varying[k] = ((1 - t) * wp * p[k + 4] + t * wq * q[k + 4]) / whole
			end
			pixel(target, row * width + column, (1 - t) * p[3] * wp + t * q[3] * wq, paint)
		end
	end
end

-- What a sprite shows of its image, from 0 to 1 across and down.
function space.pattern(across: number, down: number): (number, number, number)
	return 0.25 + across * 0.75, 0.25 + down * 0.75, if across + down < 0.6 then 1 else 0.3
end

local function mixed(v: { number }): (number, number, number, number)
	return clamp(v[1], 0, 1), clamp(v[2], 0, 1), clamp(v[3], 0, 1), clamp(v[4], 0, 1)
end

-- atmosphere.frag, for a direction from the camera.
local PI, MAX = 3.14159265359, 10000
local PEAK, FLARE, INTENSITY, G_M = 0.1, 0.0025, 14.3, -0.85
local OUT, IN = 3, 3

local function rayIntersection(p: glsl.Vec, dir: glsl.Vec, radius: number): (number, number)
	local b = glsl.dot(p, dir)
	local d = b * b - (glsl.dot(p, p) - radius * radius)
	if d < 0 then
		return MAX, -MAX
	end
	d = math.sqrt(d)
	return -b - d, -b + d
end

local function atmosphere(u: any, dir: glsl.Vec): (number, number, number)
	local inner, outer, l, eye = u.u_innerRadius, u.u_outerRadius, u.u_light, u.u_rcampos
	local function density(p: glsl.Vec): number
		return math.exp(-(glsl.length(p) - inner) * (4 / (outer - inner)))
	end
	local function optic(p: glsl.Vec, q: glsl.Vec): number
		local step = glsl.mul(glsl.sub(q, p), 1 / OUT)
		local v, sum = glsl.add(p, glsl.mul(step, 0.5)), 0
		for _ = 1, OUT do
			sum += density(v)
			v = glsl.add(v, step)
		end
		return sum * glsl.length(step) * (1 / (outer - inner))
	end
	local near, far = rayIntersection(eye, dir, outer)
	far = min(far, (rayIntersection(eye, dir, inner)))
	local len = (far - near) / IN
	local step = glsl.mul(dir, len)
	local p = glsl.add(eye, glsl.mul(dir, near))
	local v = glsl.add(p, glsl.mul(dir, len * 0.5))
	local color = glsl.mul(u.u_color, PEAK)
	local sum: glsl.Vec = { 0, 0, 0 }
	for _ = 1, IN do
		local _, out = rayIntersection(v, l, outer)
		local n = (optic(p, v) + optic(v, glsl.add(v, glsl.mul(l, out)))) * (PI * 4)
		local here = density(v)
		for k = 1, 3 do
			sum[k] += here * math.exp(-n * (color[k] + FLARE))
		end
		v = glsl.add(v, step)
	end
	sum = glsl.mul(sum, len * (1 / (outer - inner)))
	local c = -glsl.dot(dir, l)
	local cc, gg = c * c, G_M * G_M
	local under = 1 + gg - 2 * G_M * c
	local mie = FLARE * 1.5 * ((1 - gg) * (1 + cc)) / (under * math.sqrt(under) * (2 + gg))
	local all = glsl.mul(sum, glsl.add(glsl.mul(color, 0.75 * (1 + cc)), mie))
	return clamp(all[1] * INTENSITY, 0, 1), clamp(all[2] * INTENSITY, 0, 1), clamp(all[3] * INTENSITY, 0, 1)
end

type Program = {
	varyings: number,
	-- From where a vertex begins, its clip coordinates and its varyings.
	vertex: (at: number) -> Corner,
	shade: (v: { number }) -> (number, number, number, number),
}

-- The shader of a step, or nil for the sky's.
local function program(step: any): Program?
	local data, uniforms, name = step.vertices, step.shader.uniforms, step.shader.name
	local places: { [string]: number } = {}
	local offset = 0
	for _, attribute in step.mesh.attributes do
		places[attribute.alias] = offset
		offset += attribute.size
	end
	local function vec(at: number): glsl.Vec
		return { readf32(data, at), readf32(data, at + 4), readf32(data, at + 8) }
	end
	local function color(at: number): (number, number, number, number)
		return readu8(data, at) / 255,
			readu8(data, at + 1) / 255,
			readu8(data, at + 2) / 255,
			readu8(data, at + 3) / 255
	end
	local proj, trans = uniforms.u_proj, uniforms.u_trans
	local function placed(p: glsl.Vec): (glsl.Vec, Corner)
		local world = if trans ~= nil then glsl.point(trans, p) else p
		return world, glsl.point(proj, world)
	end
	local colorAt, normalAt, glowAt = places.a_color, places.a_normal, places.a_emissive
	if name == "planet" then
		local light, ambient = uniforms.u_lightdir, uniforms.u_ambientColor
		return {
			varyings = 4,
			vertex = function(at)
				local world, out = placed(vec(at))
				local normal = vec(at + normalAt)
				local r, g, b, a = color(at + colorAt)
				local lightReflect = glsl.normalize(glsl.reflect(normal, light))
				local vertexEye = glsl.normalize(glsl.sub(uniforms.u_campos, world))
				local factor, specular = glsl.dot(vertexEye, lightReflect), 0
				if factor > 0 then
					specular = factor ^ 40 * (1 - a)
				end
				local lit = 0.01 + clamp((glsl.dot(normal, light) + 1) / 2, 0, 1)
				local norc = glsl.mul(glsl.add(ambient, specular), lit)
				-- What OpenGL gives for one that a mesh lacks.
				local er, eg, eb, ea = 0, 0, 0, 1
				if glowAt ~= nil then
					er, eg, eb, ea = color(at + glowAt)
				end
				local emissive = ea * uniforms.u_emissive * min(max(0, (1 - norc[1]) * 1.2) ^ 3, 1.1)
				local shown = glsl.mul(glsl.mix({ r, g, b }, { er, eg, eb }, emissive), glsl.mix(norc, 1, emissive))
				out[5], out[6], out[7], out[8] = shown[1], shown[2], shown[3], 1
				return out
			end,
			shade = mixed,
		}
	elseif name == "clouds" then
		return {
			varyings = 4,
			vertex = function(at)
				local _, out = placed(vec(at))
				local lit = 0.01 + clamp((glsl.dot(vec(at + normalAt), uniforms.u_lightdir) + 1) / 2, 0, 1)
				local norc = glsl.mul(uniforms.u_ambientColor, lit)
				local r, g, b, a = color(at + colorAt)
				out[5], out[6], out[7], out[8] = r * norc[1], g * norc[2], b * norc[3], a * uniforms.u_alpha
				return out
			end,
			shade = mixed,
		}
	elseif name == "atmosphere" then
		local campos = uniforms.u_campos
		proj, trans = uniforms.u_projection, uniforms.u_model
		return {
			varyings = 3,
			vertex = function(at)
				local world, out = placed(vec(at))
				out[5], out[6], out[7] = world[1] - campos[1], world[2] - campos[2], world[3] - campos[3]
				return out
			end,
			shade = function(v)
				local r, g, b = atmosphere(uniforms, glsl.normalize({ v[1], v[2], v[3] }))
				return r, g, b, 1
			end,
		}
	elseif name == "planetgrid" then
		local mouse = uniforms.u_mouse
		return {
			varyings = 7,
			vertex = function(at)
				local p = vec(at)
				local _, out = placed(p)
				out[5], out[6], out[7], out[8] = color(at + colorAt)
				out[9], out[10], out[11] = p[1], p[2], p[3]
				return out
			end,
			shade = function(v)
				local left = 1 - glsl.length(glsl.sub(mouse, { v[5], v[6], v[7] }))
				return clamp(v[1] * left, 0, 1),
					clamp(v[2] * left, 0, 1),
					clamp(v[3] * left, 0, 1),
					clamp(v[4] * left, 0, 1)
			end,
		}
	elseif name == "unlit" or name == "unlitwhite" or name == "mesh" or name == "vertexbatch" then
		return {
			varyings = 4,
			vertex = function(at)
				local _, out = placed(vec(at))
				out[5], out[6], out[7], out[8] = 1, 1, 1, 1
				if name ~= "unlitwhite" and colorAt ~= nil then
					out[5], out[6], out[7], out[8] = color(at + colorAt)
				end
				return out
			end,
			shade = mixed,
		}
	elseif name == "cubemap" then
		return nil
	end
	error(`tools/sight/space has no shader {name}`)
end

-- OpenGL's, in src/core/arc/graphics/Gl.
local LINES, LINE_LOOP, LINE_STRIP, TRIANGLES, STRIP, FAN = 1, 2, 3, 4, 5, 6
local DEPTH_BUFFER, DEPTH_TEST, CULL_FACE, BLEND = 0x100, 0x0B71, 0x0B44, 0x0BE2
local ONE = 1

local function mesh(target: Target, step: any, paint: Paint)
	local of = program(step)
	if of == nil then
		return
	end
	local size, indices, offset, count = step.mesh.vertexSize, step.indices, step.offset, step.count
	local made: { [number]: Corner } = {}
	local function corner(n: number): Corner
		local i = if indices ~= nil then buffer.readu16(indices, (offset + n) * 2) else offset + n
		local had = made[i]
		if had == nil then
			had = of.vertex(i * size)
			made[i] = had
		end
		return had
	end
	paint.varyings, paint.shade = of.varyings, of.shade
	local kind = step.primitive
	-- Sprites (PlaneBatch3D): color and the place in the image. Each shows the pattern from its own corners.
	if kind == TRIANGLES and step.shader.name == "vertexbatch" and size > 16 then
		paint.varyings = 6
		paint.shade = function(v)
			local r, g, b = space.pattern(clamp(v[5], 0, 1), clamp(v[6], 0, 1))
			return r * v[1], g * v[2], b * v[3], v[4]
		end
		for n = 0, count - 6, 6 do
			local least, most = { math.huge, math.huge }, { -math.huge, -math.huge }
			for k = 0, 5 do
				for m = 1, 2 do
					local value = readf32(step.vertices, (offset + n + k) * size + 12 + m * 4)
					least[m], most[m] = min(least[m], value), max(most[m], value)
				end
			end
			local six = {}
			for k = 0, 5 do
				local one = table.clone(corner(n + k))
				for m = 1, 2 do
					local value = readf32(step.vertices, (offset + n + k) * size + 12 + m * 4)
					one[8 + m] = (value - least[m]) / (most[m] - least[m])
				end
				six[k + 1] = one
			end
			space.triangle(target, six[1], six[2], six[3], paint)
			space.triangle(target, six[4], six[5], six[6], paint)
		end
		return
	end
	if kind == TRIANGLES then
		for n = 0, count - 3, 3 do
			space.triangle(target, corner(n), corner(n + 1), corner(n + 2), paint)
		end
	elseif kind == STRIP then
		for n = 0, count - 3 do
			local odd = n % 2
			space.triangle(target, corner(n + odd), corner(n + 1 - odd), corner(n + 2), paint)
		end
	elseif kind == FAN then
		for n = 1, count - 2 do
			space.triangle(target, corner(0), corner(n), corner(n + 1), paint)
		end
	elseif kind == LINES or kind == LINE_LOOP or kind == LINE_STRIP then
		for n = 0, if kind == LINE_LOOP then count - 1 else count - 2, if kind == LINES then 2 else 1 do
			space.line(target, corner(n), corner((n + 1) % count), paint)
		end
	else
		error(`tools/sight/space can't draw {kind}`)
	end
end

-- lies: an atmosphere lies over what is there as an image can (roblox/client/render/Air), where upstream's adds to it.
function space.draw(target: Target, list: any, allowed: { lies: boolean }?)
	local paint: Paint = {
		shade = mixed,
		varyings = 4,
		culls = false,
		tests = false,
		writes = true,
		blends = true,
		adds = false,
	}
	for i = 0, list.count - 1 do
		if list:kind(i) ~= list.CALL then
			error("a sprite among the planets")
		end
		local step = list:source(i)
		if step.name == "mesh" then
			paint.lies = allowed ~= nil and allowed.lies and step.shader.name == "atmosphere"
			mesh(target, step, paint)
		elseif step.name == "gl" then
			local call, on = step.call, step.call == "enable"
			if call == "clear" and bit32.btest(step.mask, DEPTH_BUFFER) then
				space.clearDepth(target)
			elseif call == "depthMask" then
				paint.writes = step.flag
			elseif call == "blend" then
				paint.adds = step.blending.dst == ONE
			elseif on or call == "disable" then
				if step.cap == DEPTH_TEST then
					paint.tests = on
				elseif step.cap == CULL_FACE then
					paint.culls = on
				elseif step.cap == BLEND then
					paint.blends = on
				end
			end
		end
	end
end

return space
