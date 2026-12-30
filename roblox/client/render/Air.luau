--!strict
--!native
-- Rodustry: derived from Mindustry core/assets/shaders/atmosphere.frag at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a picture for a part of the screen, made a few pixels at a time, in place of a shader.
-- A planet's atmosphere as a picture: atmosphere.frag's light, scattered on its way through the air to the camera, for
-- each pixel of a square of the screen around the planet.
-- The constants and the steps are the shader's.
--
--   Air.box(eye, x, y, z, radius)                  the box of the screen that a ball is in, from -1 to 1 each way, or nil
--   Air.write(pixels, size, first, rows, box, eye, uniforms)    some rows of the picture, size pixels a side, from the top
--
-- Upstream adds the light to what is there. An image can only lie over it, so its alpha is as strong as the strongest
-- of its three colors, and its color is what is then left of them.
local Eye = require("./Eye")

local Air = {}

export type Box = { left: number, bottom: number, right: number, top: number }

local MAX = 10000
local PEAK, FLARE, INTENSITY, G_M = 0.1, 0.0025, 14.3, -0.85
local OUT, IN = 3, 3

local exp, floor, max, min, sqrt = math.exp, math.floor, math.max, math.min, math.sqrt
local writeu32 = buffer.writeu32

function Air.box(eye: Eye.Eye, x: number, y: number, z: number, radius: number): Box?
	local dx, dy, dz = x - eye.x, y - eye.y, z - eye.z
	local function along(axis: { number }): number
		return dx * axis[1] + dy * axis[2] + dz * axis[3]
	end
	local deep = along(eye.forward)
	if deep <= radius then
		-- The camera is in it, or beside it.
		return if deep > -radius then { left = -1, bottom = -1, right = 1, top = 1 } else nil
	end
	-- The two lines through the camera that touch a circle of the radius, seen from above and from the side.
	local function edges(side: number, half: number): (number, number)
		local root = sqrt(side * side + deep * deep - radius * radius) * radius
		local square = deep * deep - radius * radius
		return (side * deep - root) / square / half, (side * deep + root) / square / half
	end
	local left, right = edges(along(eye.right), eye.halfWidth)
	local bottom, top = edges(along(eye.up), eye.halfHeight)
	if left >= 1 or right <= -1 or bottom >= 1 or top <= -1 then
		return nil
	end
	return { left = left, bottom = bottom, right = right, top = top }
end

local function intersect(b: number, square: number, radius: number): (number, number)
	local d = b * b - (square - radius * radius)
	if d < 0 then
		return MAX, -MAX
	end
	d = sqrt(d)
	return -b - d, -b + d
end

-- cell: how many pixels on a side get the color of their middle, in place of one of their own. The rows are a multiple of it then.
function Air.write(
	pixels: buffer,
	size: number,
	first: number,
	rows: number,
	box: Box,
	eye: Eye.Eye,
	uniforms: any,
	cell: number?
)
	local side = cell or 1
	local inner, outer = uniforms.u_innerRadius, uniforms.u_outerRadius
	local color, light, from = uniforms.u_color, uniforms.u_light, uniforms.u_rcampos
	local lx, ly, lz = light[1], light[2], light[3]
	-- The camera, from the planet's middle.
	local ox, oy, oz = from[1], from[2], from[3]
	local cr, cg, cb = PEAK * color[1], PEAK * color[2], PEAK * color[3]
	local thick = 1 / (outer - inner)
	local right, up, forward = eye.right, eye.up, eye.forward
	local square = ox * ox + oy * oy + oz * oz

	local function density(x: number, y: number, z: number): number
		return exp(-(sqrt(x * x + y * y + z * z) - inner) * (4 * thick))
	end
	-- What is in the way from p to q.
	local function optic(px: number, py: number, pz: number, qx: number, qy: number, qz: number): number
		local sx, sy, sz = (qx - px) / OUT, (qy - py) / OUT, (qz - pz) / OUT
		local x, y, z = px + sx * 0.5, py + sy * 0.5, pz + sz * 0.5
		local sum = 0
		for _ = 1, OUT do
			sum += density(x, y, z)
			x, y, z = x + sx, y + sy, z + sz
		end
		return sum * sqrt(sx * sx + sy * sy + sz * sz) * thick
	end

	for row = first, first + rows - 1, side do
		local sy = (box.top + (box.bottom - box.top) * (row + side / 2) / size) * eye.halfHeight
		for column = 0, size - 1, side do
			local sx = (box.left + (box.right - box.left) * (column + side / 2) / size) * eye.halfWidth
			local dx = forward[1] + right[1] * sx + up[1] * sy
			local dy = forward[2] + right[2] * sx + up[2] * sy
			local dz = forward[3] + right[3] * sx + up[3] * sy
			local length = sqrt(dx * dx + dy * dy + dz * dz)
			dx, dy, dz = dx / length, dy / length, dz / length

			local b = dx * ox + dy * oy + dz * oz
			local near, far = intersect(b, square, outer)
			local packed = 0
			if near < far then
				-- The planet ends the way through its air.
				far = min(far, (intersect(b, square, inner)))
				local len = (far - near) / IN
				local px, py, pz = ox + dx * near, oy + dy * near, oz + dz * near
				local x, y, z = px + dx * len * 0.5, py + dy * len * 0.5, pz + dz * len * 0.5
				local r, g, bl = 0, 0, 0
				for _ = 1, IN do
					local _, out = intersect(x * lx + y * ly + z * lz, x * x + y * y + z * z, outer)
					local n = (optic(px, py, pz, x, y, z) + optic(x, y, z, x + lx * out, y + ly * out, z + lz * out))
						* (math.pi * 4)
					local here = density(x, y, z)
					r += here * exp(-n * (cr + FLARE))
					g += here * exp(-n * (cg + FLARE))
					bl += here * exp(-n * (cb + FLARE))
					x, y, z = x + dx * len, y + dy * len, z + dz * len
				end
				local c = -(dx * lx + dy * ly + dz * lz)
				local cc = c * c
				local rayleigh = 0.75 * (1 + cc)
				local gg = G_M * G_M
				local under = 1 + gg - 2 * G_M * c
				local mie = FLARE * 1.5 * ((1 - gg) * (1 + cc)) / (under * sqrt(under) * (2 + gg))
				local all = len * thick * INTENSITY
				r = max(0, r * all * (cr * rayleigh + mie))
				g = max(0, g * all * (cg * rayleigh + mie))
				bl = max(0, bl * all * (cb * rayleigh + mie))
				local strongest = max(r, g, bl)
				if strongest > 0 then
					packed = bit32.bor(
						floor(min(r / strongest, 1) * 255 + 0.5),
						bit32.lshift(floor(min(g / strongest, 1) * 255 + 0.5), 8),
						bit32.lshift(floor(min(bl / strongest, 1) * 255 + 0.5), 16),
						bit32.lshift(floor(min(strongest, 1) * 255 + 0.5), 24)
					)
				end
			end
			for y = row, row + side - 1 do
				for x = column, column + side - 1 do
					writeu32(pixels, (y * size + x) * 4, packed)
				end
			end
		end
	end
end

return Air
