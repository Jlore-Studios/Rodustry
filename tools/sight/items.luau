--!strict
-- Rodustry: original file (GPL-3.0).
-- A picture as the things that lie in it, the lowest first, and where two of them differ. The interface has a thousand things of a few pixels
-- on a screen of a million, so a picture is painted only where the two don't have the same things in the same order, within a pixel.
--
--   items.differ(shown, wanted, width, height)     the patches where they do, the largest first
--   items.paint(list, width, height)               all of one
local paint = require("./paint")

local items = {}

-- A right triangle, or two that make a parallelogram, from its corner at 0, 0: s goes to the end of its first side, t to that of its second. All
-- in the screen's pixels, y down. Its image's pixel and its color go evenly along both.
export type Item = {
	-- For who reads what differs.
	name: string,
	pixels: paint.Pixels?,
	x: number,
	y: number,
	sx: number,
	sy: number,
	tx: number,
	ty: number,
	-- Only its first triangle.
	half: boolean,
	-- The image's pixel at its corner, and how far it is along each side.
	u: number,
	v: number,
	us: number,
	vs: number,
	ut: number,
	vt: number,
	-- Whether the image goes on over its edges.
	repeats: boolean,
	-- 0 to 1, and how much more along each side, if it isn't one color.
	r: number,
	g: number,
	b: number,
	a: number,
	shades: { number }?,
	-- What its image's color goes toward, and how far: 0 to 1.
	mix: { number }?,
	adds: boolean,
	-- What it is cut to: left, top, right, bottom.
	clip: { number }?,
	-- Of a letter in a label of several (gui.luau): where its box begins, before it was put on a whole pixel.
	exact: number?,
}

export type Patch = {
	left: number,
	top: number,
	right: number,
	bottom: number,
	x: number,
	y: number,
	pixels: number,
	-- How many more are excused.
	edges: number,
	worst: number,
	shown: { string },
	wanted: { string },
}

-- What differs less, of 255, isn't told, nor what is a pixel off its place.
items.SEEN = 20
-- How far a shade may be from its average, of 255.
items.SHADE = 70
-- A patch has at least so many pixels that differ.
items.LEAST = 6
-- What is behind all of it. Black would hide a shadow that is missing.
items.BEHIND = { 120, 70, 150 }

local CELL = 32
-- How far a cell is painted over its edges, to look for what is a pixel off.
local OVER = 1
-- How far from the edge of what is turned a pixel is excused.
local EDGE = 1.6

local readu8, readf32, writef32 = buffer.readu8, buffer.readf32, buffer.writef32
local floor, ceil, min, max, abs, clamp = math.floor, math.ceil, math.min, math.max, math.abs, math.clamp
local sqrt = math.sqrt

-- The pixels that it may reach: left, top, right and bottom, whole ones.
local function reach(item: Item, width: number, height: number): (number, number, number, number)
	local x, y, sx, sy, tx, ty = item.x, item.y, item.sx, item.sy, item.tx, item.ty
	local left, right = x + min(0, sx) + min(0, tx), x + max(0, sx) + max(0, tx)
	local top, bottom = y + min(0, sy) + min(0, ty), y + max(0, sy) + max(0, ty)
	local clip = item.clip
	if clip ~= nil then
		left, top, right, bottom = max(left, clip[1]), max(top, clip[2]), min(right, clip[3]), min(bottom, clip[4])
	end
	return max(0, floor(left)), max(0, floor(top)), min(width, ceil(right)), min(height, ceil(bottom))
end

-- Paints an item into a picture whose first pixel is the screen's at fromX, fromY.
local function put(data: buffer, fromX: number, fromY: number, toX: number, toY: number, item: Item)
	local left, top, right, bottom = reach(item, toX, toY)
	left, top = max(left, fromX), max(top, fromY)
	if left >= right or top >= bottom then
		return
	end
	local area = item.sx * item.ty - item.sy * item.tx
	if abs(area) < 1e-9 then
		return
	end
	local wide = toX - fromX
	local clip = item.clip
	local pixels, half, shades, mix, adds = item.pixels, item.half, item.shades, item.mix, item.adds
	local texels, across, down = nil, 0, 0
	if pixels ~= nil then
		texels, across, down = pixels.data, pixels.width, pixels.height
	end
	local s1, s2 = item.ty / area, -item.tx / area
	local t1, t2 = -item.sy / area, item.sx / area
	for row = top, bottom - 1 do
		local dy = row + 0.5 - item.y
		if clip ~= nil and (row + 0.5 < clip[2] or row + 0.5 >= clip[4]) then
			continue
		end
		for column = left, right - 1 do
			local dx = column + 0.5 - item.x
			local s, t = dx * s1 + dy * s2, dx * t1 + dy * t2
			if s < 0 or t < 0 or s >= 1 or t >= 1 or (half and s + t > 1) then
				continue
			end
			if clip ~= nil and (column + 0.5 < clip[1] or column + 0.5 >= clip[3]) then
				continue
			end
			local r, g, b, a = item.r, item.g, item.b, item.a
			if shades ~= nil then
				r += shades[1] * s + shades[5] * t
				g += shades[2] * s + shades[6] * t
				b += shades[3] * s + shades[7] * t
				a += shades[4] * s + shades[8] * t
			end
			local red, green, blue = 255, 255, 255
			if texels ~= nil then
				local u = item.u + item.us * s + item.ut * t - 0.5
				local v = item.v + item.vs * s + item.vt * t - 0.5
				local u0, v0 = floor(u), floor(v)
				local partU, partV = u - u0, v - v0
				local u1, v1 = u0 + 1, v0 + 1
				if item.repeats then
					u0, u1, v0, v1 = u0 % across, u1 % across, v0 % down, v1 % down
				else
					u0, u1 = clamp(u0, 0, across - 1), clamp(u1, 0, across - 1)
					v0, v1 = clamp(v0, 0, down - 1), clamp(v1, 0, down - 1)
				end
				local i, j, k, l =
					(v0 * across + u0) * 4, (v0 * across + u1) * 4, (v1 * across + u0) * 4, (v1 * across + u1) * 4
				local p = (1 - partV) * (1 - partU) * readu8(texels, i + 3)
				local q = (1 - partV) * partU * readu8(texels, j + 3)
				local m = partV * (1 - partU) * readu8(texels, k + 3)
				local n = partV * partU * readu8(texels, l + 3)
				local much = p + q + m + n
				if much <= 0 then
					continue
				end
				red = (p * readu8(texels, i) + q * readu8(texels, j) + m * readu8(texels, k) + n * readu8(texels, l))
					/ much
				green = (
					p * readu8(texels, i + 1)
					+ q * readu8(texels, j + 1)
					+ m * readu8(texels, k + 1)
					+ n * readu8(texels, l + 1)
				) / much
				blue = (
					p * readu8(texels, i + 2)
					+ q * readu8(texels, j + 2)
					+ m * readu8(texels, k + 2)
					+ n * readu8(texels, l + 2)
				) / much
				a *= much / 255
			end
			if mix ~= nil then
				local far = mix[4]
				red += (mix[1] * 255 - red) * far
				green += (mix[2] * 255 - green) * far
				blue += (mix[3] * 255 - blue) * far
			end
			local at, rest = ((row - fromY) * wide + column - fromX) * 12, if adds then 1 else 1 - a
			writef32(data, at, min(255, readf32(data, at) * rest + red * r * a))
			writef32(data, at + 4, min(255, readf32(data, at + 4) * rest + green * g * a))
			writef32(data, at + 8, min(255, readf32(data, at + 8) * rest + blue * b * a))
		end
	end
end

local function empty(wide: number, high: number): buffer
	local data = buffer.create(wide * high * 12)
	for i = 0, wide * high - 1 do
		for n = 0, 2 do
			writef32(data, i * 12 + n * 4, items.BEHIND[n + 1])
		end
	end
	return data
end

function items.paint(list: { Item }, width: number, height: number): paint.Picture
	local data = empty(width, height)
	for _, item in list do
		put(data, 0, 0, width, height, item)
	end
	return { width = width, height = height, data = data }
end

-- Whether two look alike: the same image or none, each corner within a pixel, and a color that is no other shade.
local function alike(a: Item, b: Item): boolean
	if
		a.pixels ~= b.pixels
		or a.half
		or b.half
		or a.shades ~= nil
		or b.shades ~= nil
		or a.mix ~= nil
		or b.mix ~= nil
		or a.adds ~= b.adds
		or a.repeats ~= b.repeats
		or abs(a.r - b.r) > 0.012
		or abs(a.g - b.g) > 0.012
		or abs(a.b - b.b) > 0.012
		or abs(a.a - b.a) > 0.012
	then
		return false
	end
	local x, y = a.x - b.x, a.y - b.y
	if
		abs(x) > 1
		or abs(y) > 1
		or abs(x + a.sx - b.sx) > 1
		or abs(y + a.sy - b.sy) > 1
		or abs(x + a.tx - b.tx) > 1
		or abs(y + a.ty - b.ty) > 1
	then
		return false
	end
	local one, two = a.clip, b.clip
	if one ~= nil or two ~= nil then
		-- What of each is left.
		local l1, t1, r1, b1 = reach(a, 1e5, 1e5)
		local l2, t2, r2, b2 = reach(b, 1e5, 1e5)
		if max(abs(l1 - l2), abs(t1 - t2), abs(r1 - r2), abs(b1 - b2)) > 1 then
			return false
		end
	end
	if a.pixels == nil then
		return true
	elseif a.repeats then
		return abs(a.us - b.us) < 1 and abs(a.vt - b.vt) < 1 and abs(a.u - b.u) < 0.5 and abs(a.v - b.v) < 0.5
	end
	return max(abs(a.u - b.u), abs(a.v - b.v), abs(a.us - b.us), abs(a.vs - b.vs), abs(a.ut - b.ut), abs(a.vt - b.vt))
		< 0.1
end

-- Whether nothing behind it is seen in a box.
local function covers(item: Item, left: number, top: number, right: number, bottom: number): boolean
	if item.a < 0.999 or item.pixels ~= nil or item.half or item.shades ~= nil or item.adds then
		return false
	elseif item.sy ~= 0 or item.tx ~= 0 then
		return false
	end
	local clip = item.clip
	if clip ~= nil and (clip[1] > left or clip[2] > top or clip[3] < right or clip[4] < bottom) then
		return false
	end
	return min(item.x, item.x + item.sx) <= left
		and max(item.x, item.x + item.sx) >= right
		and min(item.y, item.y + item.ty) <= top
		and max(item.y, item.y + item.ty) >= bottom
end

local function gather(list: { Item }, width: number, height: number, columns: number): { [number]: { number } }
	local cells: { [number]: { number } } = {}
	for i, item in list do
		local left, top, right, bottom = reach(item, width, height)
		if left >= right or top >= bottom then
			continue
		end
		for row = max(0, top - OVER) // CELL, min(height, bottom + OVER) // CELL do
			for column = max(0, left - OVER) // CELL, min(width, right + OVER) // CELL do
				local cell = row * columns + column
				local there = cells[cell]
				if there == nil then
					there = {}
					cells[cell] = there
				end
				if
					covers(
						item,
						max(0, column * CELL - OVER),
						max(0, row * CELL - OVER),
						min(width, column * CELL + CELL + OVER),
						min(height, row * CELL + CELL + OVER)
					)
				then
					table.clear(there)
				end
				table.insert(there, i)
			end
		end
	end
	return cells
end

-- How far a pixel of one picture is from the nearest of the nine around its place in the other.
local function off(a: buffer, b: buffer, wide: number, high: number, x: number, y: number): number
	local at = (y * wide + x) * 12
	local r, g, bl = readf32(a, at), readf32(a, at + 4), readf32(a, at + 8)
	local best = max(abs(r - readf32(b, at)), abs(g - readf32(b, at + 4)), abs(bl - readf32(b, at + 8)))
	if best <= items.SEEN then
		return best
	end
	for row = max(0, y - 1), min(high - 1, y + 1) do
		for column = max(0, x - 1), min(wide - 1, x + 1) do
			local to = (row * wide + column) * 12
			best = min(best, max(abs(r - readf32(b, to)), abs(g - readf32(b, to + 4)), abs(bl - readf32(b, to + 8))))
		end
	end
	return best
end

-- Whether a pixel lies on the edge of something that is turned, which Roblox shows a pixel larger or smaller. Or, if it's shades that are asked
-- for, in a quad of several colors, which is shown as their average. Both are known (docs/lanes/sight.md).
local function excused(list: { Item }, within: { number }, x: number, y: number, shaded: boolean): boolean
	for _, i in within do
		local item = list[i]
		if if shaded then item.shades == nil else abs(item.sy) < 0.01 or abs(item.sx) < 0.01 then
			continue
		end
		local area = item.sx * item.ty - item.sy * item.tx
		local dx, dy = x + 0.5 - item.x, y + 0.5 - item.y
		local s, t = (dx * item.ty - dy * item.tx) / area, (dy * item.sx - dx * item.sy) / area
		-- How far inside each side, in pixels.
		local long, high = sqrt(item.sx * item.sx + item.sy * item.sy), sqrt(item.tx * item.tx + item.ty * item.ty)
		local inside = min(s * long, t * high, (1 - s) * long, (1 - t) * high)
		if item.half then
			inside = min(inside, (1 - s - t) * long * high / sqrt(long * long + high * high))
		end
		if inside > -EDGE and (shaded or inside < EDGE) then
			return true
		end
	end
	return false
end

-- What lies at a pixel, the highest first.
function items.at(list: { Item }, x: number, y: number, most: number): { string }
	local out = {}
	for i = #list, 1, -1 do
		local item = list[i]
		local area = item.sx * item.ty - item.sy * item.tx
		local dx, dy = x + 0.5 - item.x, y + 0.5 - item.y
		local s, t = (dx * item.ty - dy * item.tx) / area, (dy * item.sx - dx * item.sy) / area
		local clip = item.clip
		if
			s < -0.01
			or t < -0.01
			or s > 1.01
			or t > 1.01
			or (item.half and s + t > 1.01)
			or (clip ~= nil and (x < clip[1] - 1 or x > clip[3] or y < clip[2] - 1 or y > clip[4]))
		then
			continue
		end
		table.insert(
			out,
			string.format(
				"%s at %.1f, %.1f, %.1f by %.1f%s, %02x%02x%02x %.2f%s%s",
				item.name,
				item.x,
				item.y,
				math.sqrt(item.sx ^ 2 + item.sy ^ 2),
				math.sqrt(item.tx ^ 2 + item.ty ^ 2),
				if item.sy ~= 0 then string.format(", turned %.1f", math.deg(math.atan2(item.sy, item.sx))) else "",
				clamp(item.r * 255 + 0.5, 0, 255),
				clamp(item.g * 255 + 0.5, 0, 255),
				clamp(item.b * 255 + 0.5, 0, 255),
				item.a,
				if item.shades ~= nil then " (shaded)" else "",
				if clip ~= nil
					then string.format(", cut to %.0f, %.0f, %.0f, %.0f", clip[1], clip[2], clip[3], clip[4])
					else ""
			)
		)
		if #out == most then
			break
		end
	end
	return out
end

function items.differ(shown: { Item }, wanted: { Item }, width: number, height: number): { Patch }
	local columns = width // CELL + 1
	local first, second = gather(shown, width, height, columns), gather(wanted, width, height, columns)
	local known: { [number]: boolean } = {}
	local function same(i: number, j: number): boolean
		local key = i * 65536 + j
		local is = known[key]
		if is == nil then
			is = alike(shown[i], wanted[j])
			known[key] = is
		end
		return is
	end
	local counts: { [number]: number }, worsts: { [number]: number }, places: { [number]: { number } } = {}, {}, {}
	local edges: { [number]: number } = {}
	local painted = 0
	local NONE: { number } = {}
	for cell = 0, columns * (height // CELL + 1) - 1 do
		local a, b = first[cell] or NONE, second[cell] or NONE
		local equal = #a == #b
		if equal then
			for n = 1, #a do
				if not same(a[n], b[n]) then
					equal = false
					break
				end
			end
		end
		if equal then
			continue
		end
		painted += 1
		local column, row = cell % columns, cell // columns
		local left, top = max(0, column * CELL - OVER), max(0, row * CELL - OVER)
		local right, bottom = min(width, column * CELL + CELL + OVER), min(height, row * CELL + CELL + OVER)
		local wide, high = right - left, bottom - top
		if wide <= 0 or high <= 0 then
			continue
		end
		local one, two = empty(wide, high), empty(wide, high)
		for _, i in a do
			put(one, left, top, right, bottom, shown[i])
		end
		for _, j in b do
			put(two, left, top, right, bottom, wanted[j])
		end
		local count, worst = 0, 0
		for y = row * CELL - top, min(high, row * CELL + CELL - top) - 1 do
			for x = column * CELL - left, min(wide, column * CELL + CELL - left) - 1 do
				local far = max(off(one, two, wide, high, x, y), off(two, one, wide, high, x, y))
				if
					far > items.SEEN
					and (
												-- One that is missing altogether is a fault, however thin it is.
(excused(wanted, b, left + x, top + y, false) and excused(shown, a, left + x, top + y, false))
						or (far <= items.SHADE and excused(wanted, b, left + x, top + y, true))
					)
				then
					edges[cell] = (edges[cell] or 0) + 1
				elseif far > items.SEEN then
					count += 1
					if far > worst then
						worst, places[cell] = far, { left + x, top + y }
					end
				end
			end
		end
		if count > 0 then
			counts[cell], worsts[cell] = count, worst
		end
	end
	local patches: { Patch } = {}
	for start = 0, columns * (height // CELL + 1) - 1 do
		if counts[start] == nil then
			continue
		end
		local queue, n = { start }, 1
		local patch: Patch = {
			left = 1e5,
			top = 1e5,
			right = 0,
			bottom = 0,
			x = 0,
			y = 0,
			pixels = 0,
			edges = 0,
			worst = 0,
			shown = {},
			wanted = {},
		}
		local function take(cell: number)
			local column, row = cell % columns, cell // columns
			patch.left, patch.right = min(patch.left, column * CELL), max(patch.right, column * CELL + CELL)
			patch.top, patch.bottom = min(patch.top, row * CELL), max(patch.bottom, row * CELL + CELL)
			patch.pixels += counts[cell]
			patch.edges += edges[cell] or 0
			if worsts[cell] > patch.worst then
				patch.worst, patch.x, patch.y = worsts[cell], places[cell][1], places[cell][2]
			end
			counts[cell] = nil :: any
		end
		take(start)
		while n <= #queue do
			local cell = queue[n]
			n += 1
			for dy = -1, 1 do
				for dx = -1, 1 do
					local other = cell + dy * columns + dx
					if counts[other] ~= nil and abs(other % columns - cell % columns) <= 1 then
						take(other)
						table.insert(queue, other)
					end
				end
			end
		end
		if patch.pixels >= items.LEAST then
			table.insert(patches, patch)
		end
	end
	table.sort(patches, function(a, b)
		return if a.pixels ~= b.pixels then a.pixels > b.pixels elseif a.y ~= b.y then a.y < b.y else a.x < b.x
	end)
	for i = 1, min(#patches, 12) do
		local patch = patches[i]
		patch.shown = items.at(shown, patch.x, patch.y, 5)
		patch.wanted = items.at(wanted, patch.x, patch.y, 5)
	end
	return patches
end

function items.text(patches: { Patch }, most: number): string
	local lines = {}
	for i = 1, min(#patches, most) do
		local patch = patches[i]
		table.insert(
			lines,
			string.format(
				"  %d pixels, %d of 255 off, worst at %d, %d, in %d, %d to %d, %d",
				patch.pixels,
				patch.worst,
				patch.x,
				patch.y,
				patch.left,
				patch.top,
				patch.right,
				patch.bottom
			)
		)
		for _, line in patch.shown do
			table.insert(lines, `    shown   {line}`)
		end
		for _, line in patch.wanted do
			table.insert(lines, `    wanted  {line}`)
		end
	end
	if #patches > most then
		table.insert(lines, `  and {#patches - most} more`)
	end
	return table.concat(lines, "\n")
end

return items
