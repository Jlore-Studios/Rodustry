--!strict
-- Rodustry: derived from Mindustry core/assets/shaders/atmosphere.frag at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a function for one pixel, which the client's picture is held to.
-- An atmosphere's picture against upstream's atmosphere.frag, said again here line by line for each pixel.
local assert = require("../assert")
local Air = require("../../roblox/client/render/Air")
local Camera3D: any = require("../../src/core/arc/graphics/g3d/Camera3D")
local Core: any = require("../../src/core/arc/Core")
local Eye = require("../../roblox/client/render/Eye")
local glsl = require("./glsl")
local keep = require("../keep")
local Vec3: any = require("../../src/core/arc/math/geom/Vec3")

local add, sub, mul, dot, length = glsl.add, glsl.sub, glsl.mul, glsl.dot, glsl.length

local function eyeAt(x: number, y: number, z: number, at: { number }?): Eye.Eye
	local cam = Camera3D.new()
	cam.fov, cam.far = 60, 150
	cam:resize(1280, 720)
	cam.position:set(x, y, z)
	cam.up:set(0, 1, 0)
	local to = at or { 0, 0, 0 }
	cam:lookAt(Vec3.new(to[1], to[2], to[3]))
	cam:update()
	return Eye.of(cam.combined.val)
end

local MAX = 10000

local function rayIntersection(p: glsl.Vec, dir: glsl.Vec, radius: number): (number, number)
	local b = dot(p, dir)
	local c = dot(p, p) - radius * radius
	local d = b * b - c
	if d < 0 then
		return MAX, -MAX
	end
	d = math.sqrt(d)
	return -b - d, -b + d
end

local function fragment(dir: glsl.Vec, u: any): glsl.Vec
	local inner, outer = u.u_innerRadius, u.u_outerRadius
	local function density(p: glsl.Vec): number
		return math.exp(-(length(p) - inner) * (4 / (outer - inner)))
	end
	local function optic(p: glsl.Vec, q: glsl.Vec): number
		local step = mul(sub(q, p), 1 / 3)
		local v = add(p, mul(step, 0.5))
		local sum = 0
		for _ = 1, 3 do
			sum += density(v)
			v = add(v, step)
		end
		return sum * length(step) * (1 / (outer - inner))
	end
	local o, l = u.u_rcampos, u.u_light
	local ex, ey = rayIntersection(o, dir, outer)
	local fx = rayIntersection(o, dir, inner)
	ey = math.min(ey, fx)

	local len = (ey - ex) / 3
	local step = mul(dir, len)
	local p = add(o, mul(dir, ex))
	local v = add(p, mul(dir, len * 0.5))
	local sum: glsl.Vec = { 0, 0, 0 }
	local thick = add(mul(u.u_color, 0.1), 0.0025)
	for _ = 1, 3 do
		local _, far = rayIntersection(v, l, outer)
		local w = add(v, mul(l, far))
		local n = (optic(p, v) + optic(v, w)) * (math.pi * 4)
		local faded = mul(thick, -n)
		sum = add(sum, mul({ math.exp(faded[1]), math.exp(faded[2]), math.exp(faded[3]) }, density(v)))
		v = add(v, step)
	end
	sum = mul(sum, len * (1 / (outer - inner)))
	local c = dot(dir, mul(l, -1))
	local cc = c * c
	local g = -0.85
	local gg = g * g
	local b = 1 + gg - 2 * g * c
	b *= math.sqrt(b)
	b *= 2 + gg
	local mie = 1.5 * ((1 - gg) * (1 + cc)) / b
	local rayleigh = 0.75 * (1 + cc)
	return mul(mul(sum, add(mul(u.u_color, 0.1 * rayleigh), 0.0025 * mie)), 14.3)
end

return keep({ Core }, {
	["each pixel is what the shader gives"] = function()
		local bright, dark = 0, 0
		for n, scene in
			{
				{ from = { 3, 2, -3 }, color = { 0.3, 0.5, 1 }, light = { 1, 1, -1 } },
				{ from = { -4, 0.5, 1 }, color = { 0.9, 0.4, 0.1 }, light = { 1, 0.2, 0 } },
				-- Behind it, the light shines through.
				{ from = { 0, 0, 5 }, color = { 0.5, 0.5, 0.5 }, light = { 0.1, 0, -1 } },
			}
		do
			local eye = eyeAt(scene.from[1], scene.from[2], scene.from[3])
			local uniforms = {
				u_innerRadius = 1.02,
				u_outerRadius = 1.3,
				u_color = scene.color,
				u_light = glsl.normalize(scene.light),
				u_rcampos = scene.from,
			}
			local box = Air.box(eye, 0, 0, 0, 1.3) :: Air.Box
			local size = 24
			local pixels = buffer.create(size * size * 4)
			-- In parts, as it is drawn.
			Air.write(pixels, size, 0, 7, box, eye, uniforms)
			Air.write(pixels, size, 7, size - 7, box, eye, uniforms)
			for y = 0, size - 1 do
				for x = 0, size - 1 do
					local across = box.left + (box.right - box.left) * (x + 0.5) / size
					local down = box.top + (box.bottom - box.top) * (y + 0.5) / size
					local px, py, pz = Eye.point(eye, across, down, 1)
					local dir = glsl.normalize({ px - eye.x, py - eye.y, pz - eye.z })
					local want = fragment(dir, uniforms)
					local at = (y * size + x) * 4
					local alpha = buffer.readu8(pixels, at + 3) / 255
					local most = math.clamp(math.max(want[1], want[2], want[3]), 0, 1)
					assert.near(alpha, most, 0.003, `{n}: {x}, {y}`)
					for i = 1, 3 do
						-- What it adds to a black screen. Past white, upstream's other colors go on to it.
						if math.max(want[1], want[2], want[3]) <= 1 then
							local got = buffer.readu8(pixels, at + i - 1) / 255 * alpha
							assert.near(got, math.max(want[i], 0), 0.005, `{n}: {x}, {y}, {i}`)
						end
					end
					if most > 0.3 then
						bright += 1
					elseif most < 0.01 then
						dark += 1
					end
				end
			end
		end
		assert.truthy(bright > 100 and dark > 100, `{bright} bright, {dark} dark`)
	end,

	["the box is just around the ball"] = function()
		for _, scene in { { 3, 2, -3, 0, 0, 0 }, { 0, 4, 1, 1, 0.5, 0.3 }, { 6, 0, 0, 0, 1, -1.5 } } do
			local eye = eyeAt(scene[1], scene[2], scene[3], { scene[4], scene[5], scene[6] })
			local cx, cy, cz, radius = 0.2, -0.1, 0.4, 0.9
			local box = Air.box(eye, cx, cy, cz, radius) :: Air.Box
			local left, right, bottom, top = math.huge, -math.huge, math.huge, -math.huge
			for i = 0, 199 do
				for j = 0, 199 do
					local a, b = i / 200 * 2 * math.pi, math.acos(1 - 2 * (j + 0.5) / 200)
					local dx = cx + radius * math.sin(b) * math.cos(a) - eye.x
					local dy = cy + radius * math.cos(b) - eye.y
					local dz = cz + radius * math.sin(b) * math.sin(a) - eye.z
					local at = { dx, dy, dz }
					local w = dot(at, eye.forward)
					local x, y = dot(at, eye.right) / w / eye.halfWidth, dot(at, eye.up) / w / eye.halfHeight
					left, right = math.min(left, x), math.max(right, x)
					bottom, top = math.min(bottom, y), math.max(top, y)
				end
			end
			for name, value in { left = left, right = right, bottom = bottom, top = top } do
				assert.near((box :: any)[name], value, 2e-3, name)
			end
		end
	end,

	["a ball that isn't on the screen has no box, and one the camera is in has all of it"] = function()
		local eye = eyeAt(0, 0, 5)
		assert.equal(Air.box(eye, 0, 0, 9, 1), nil)
		assert.equal(Air.box(eye, 30, 0, 0, 1), nil)
		assert.equal(Air.box(eye, 0, 0, 4.9, 1), { left = -1, bottom = -1, right = 1, top = 1 })
	end,
})
