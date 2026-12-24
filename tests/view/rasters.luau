--!strict
-- Rodustry: original file (GPL-3.0).
-- What a draw list of discs and plain shapes looks like, for the spec of what is drawn once and kept (Bursts): asked of points, as a GPU
-- does with its triangles, 4 by 4 to a pixel. It shares nothing with what makes the sheets.
local Core: any = require("../../src/core/arc/Core")

local rasters = {}

local FINE = 4

-- r, g, b (each times how much of the pixel is covered) and that, by pixel, from the top left.
export type Raster = { width: number, height: number, [number]: number }

local function inTriangle(
	x: number,
	y: number,
	ax: number,
	ay: number,
	bx: number,
	by: number,
	cx: number,
	cy: number
): boolean
	local one = (bx - ax) * (y - ay) - (by - ay) * (x - ax)
	local two = (cx - bx) * (y - by) - (cy - by) * (x - bx)
	local three = (ax - cx) * (y - cy) - (ay - cy) * (x - cx)
	return (one >= 0 and two >= 0 and three >= 0) or (one <= 0 and two <= 0 and three <= 0)
end

-- The list's box from left, top (y up), so many pixels wide and high, sharp of them to a unit.
function rasters.of(list: any, left: number, top: number, width: number, height: number, sharp: number): Raster
	local wide, high = width * FINE, height * FINE
	local fine = sharp * FINE
	local samples: { number } = table.create(wide * high * 4, 0)
	local circle = Core.atlas:find("circle").texture
	for i = 0, list.count - 1 do
		local color = list:color(i)
		local corners: { number } = {}
		local x, y, radius = 0, 0, 0
		if list:kind(i) == list.QUAD then
			for n = 0, 3 do
				local cx, cy, own = list:corner(i, n)
				color = own
				table.insert(corners, cx)
				table.insert(corners, cy)
			end
		else
			local atX, atY, w, h, rotation = list:rect(i)
			if list:source(i) == circle then
				x, y, radius = atX, atY, math.abs(w) / 2
			else
				local cos, sin = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
				for _, side in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
					local dx, dy = side[1] * w / 2, side[2] * h / 2
					table.insert(corners, atX + cos * dx - sin * dy)
					table.insert(corners, atY + sin * dx + cos * dy)
				end
			end
		end
		local r, g, b, a = list.components(color)
		a /= 255
		local lowX, lowY, highX, highY = x - radius, y - radius, x + radius, y + radius
		if #corners > 0 then
			lowX, highX =
				math.min(corners[1], corners[3], corners[5], corners[7]),
				math.max(corners[1], corners[3], corners[5], corners[7])
			lowY, highY =
				math.min(corners[2], corners[4], corners[6], corners[8]),
				math.max(corners[2], corners[4], corners[6], corners[8])
		end
		for atY = math.max(0, math.floor((top - highY) * fine)), math.min(high - 1, math.ceil((top - lowY) * fine)) do
			for atX = math.max(0, math.floor((lowX - left) * fine)), math.min(wide - 1, math.ceil((highX - left) * fine)) do
				local px, py = left + (atX + 0.5) / fine, top - (atY + 0.5) / fine
				local inside
				if #corners == 0 then
					inside = (px - x) ^ 2 + (py - y) ^ 2 <= radius * radius
				else
					local c = corners
					inside = inTriangle(px, py, c[1], c[2], c[3], c[4], c[5], c[6])
						or inTriangle(px, py, c[5], c[6], c[7], c[8], c[1], c[2])
				end
				if inside then
					local at = (atY * wide + atX) * 4
					samples[at + 1] = samples[at + 1] * (1 - a) + r * a
					samples[at + 2] = samples[at + 2] * (1 - a) + g * a
					samples[at + 3] = samples[at + 3] * (1 - a) + b * a
					samples[at + 4] = samples[at + 4] * (1 - a) + a
				end
			end
		end
	end
	local out: any = table.create(width * height * 4, 0)
	for y = 0, high - 1 do
		for x = 0, wide - 1 do
			local from, to = (y * wide + x) * 4, (y // FINE * width + x // FINE) * 4
			for n = 1, 4 do
				out[to + n] += samples[from + n] / (FINE * FINE)
			end
		end
	end
	out.width, out.height = width, height
	return out
end

-- A part of an image's pixels (four bytes each, not multiplied) as the same.
function rasters.cut(pixels: buffer, stride: number, left: number, top: number, width: number, height: number): Raster
	local out: any = table.create(width * height * 4, 0)
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			local from, to = ((top + y) * stride + left + x) * 4, (y * width + x) * 4
			local alpha = buffer.readu8(pixels, from + 3) / 255
			for n = 1, 3 do
				out[to + n] = buffer.readu8(pixels, from + n - 1) * alpha
			end
			out[to + 4] = alpha
		end
	end
	out.width, out.height = width, height
	return out
end

return rasters
