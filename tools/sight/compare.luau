--!strict
-- Rodustry: original file (GPL-3.0).
-- Where two pictures of one moment differ (Eye), and by what: patches, each with the things there in either.
--
--   compare.patches(kept, plain, view, nameOf)     the largest first
local paint = require("./paint")

local compare = {}

export type Patch = {
	-- In world units: its worst pixel, and its box.
	x: number,
	y: number,
	left: number,
	bottom: number,
	right: number,
	top: number,
	-- How many pixels, and how far off the worst one is, of 255.
	pixels: number,
	worst: number,
	kept: { string },
	plain: { string },
}

-- What differs less than this, of 255, isn't seen; nor what is a pixel off its place.
compare.SEEN = 30
-- A patch has at least so many pixels in one square of CELL.
compare.LEAST = 4
-- And of a whole patch, unless one is further off than this.
compare.FAINT, compare.STRONG = 24, 48
local CELL = 8

local readf32 = buffer.readf32

-- How far a pixel of one picture is from the nearest of the nine around its place in the other.
local function off(a: buffer, b: buffer, width: number, height: number, x: number, y: number): number
	local at = (y * width + x) * 12
	local r, g, bl = readf32(a, at), readf32(a, at + 4), readf32(a, at + 8)
	local best =
		math.max(math.abs(r - readf32(b, at)), math.abs(g - readf32(b, at + 4)), math.abs(bl - readf32(b, at + 8)))
	if best <= compare.SEEN then
		return best
	end
	for row = math.max(0, y - 1), math.min(height - 1, y + 1) do
		for column = math.max(0, x - 1), math.min(width - 1, x + 1) do
			local to = (row * width + column) * 12
			local far = math.max(
				math.abs(r - readf32(b, to)),
				math.abs(g - readf32(b, to + 4)),
				math.abs(bl - readf32(b, to + 8))
			)
			if far < best then
				best = far
			end
		end
	end
	return best
end

-- A place where the kept picture is from an image with fewer pixels than the screen has: its box in world units, and how large one of the
-- image's pixels is.
export type Soft = { left: number, bottom: number, right: number, top: number, pixel: number }

-- How far around each pixel the image's own pixels reach there, in the screen's, or nil if there is no such place.
local function softness(soft: { Soft }, view: paint.View): buffer?
	if #soft == 0 then
		return nil
	end
	local width, height, scale = view.width, view.height, view.scale
	local reach = buffer.create(width * height)
	for _, box in soft do
		local far = math.min(255, math.ceil(box.pixel * scale))
		local left, right = (box.left - view.x) * scale + width / 2, (box.right - view.x) * scale + width / 2
		local top, bottom = (view.y - box.top) * scale + height / 2, (view.y - box.bottom) * scale + height / 2
		for y = math.max(0, math.floor(top)), math.min(height, math.ceil(bottom)) - 1 do
			for x = math.max(0, math.floor(left)), math.min(width, math.ceil(right)) - 1 do
				buffer.writeu8(reach, y * width + x, math.max(far, buffer.readu8(reach, y * width + x)))
			end
		end
	end
	return reach
end

-- Whether a pixel is one of a soft edge: a mix of what the plain picture has so near to it, and as much of each around it in both.
local function mixed(a: buffer, b: buffer, width: number, height: number, x: number, y: number, far: number): boolean
	for channel = 0, 8, 4 do
		local least, most, here, there, count = math.huge, -math.huge, 0, 0, 0
		for row = math.max(0, y - far), math.min(height - 1, y + far) do
			for column = math.max(0, x - far), math.min(width - 1, x + far) do
				local at = (row * width + column) * 12 + channel
				local value = readf32(b, at)
				least, most, count = math.min(least, value), math.max(most, value), count + 1
				here += readf32(a, at)
				there += value
			end
		end
		local value = readf32(a, (y * width + x) * 12 + channel)
		if
			value < least - compare.SEEN
			or value > most + compare.SEEN
			or math.abs(here - there) / count > compare.SEEN
		then
			return false
		end
	end
	return true
end

-- What lies at a point, the highest first, with how much of it is seen.
function compare.at(
	things: { paint.Thing },
	x: number,
	y: number,
	nameOf: (uri: string, u: number, v: number) -> string,
	most: number
): { string }
	local out = {}
	for i = #things, 1, -1 do
		local thing = things[i]
		local inside, across, down = paint.within(thing, x, y)
		if not inside or thing.alpha <= 0.001 then
			continue
		end
		local name: string = thing.kind
		if thing.kind == "image" then
			name = if thing.tile ~= nil
				then nameOf(thing.uri, 0, 0)
				else nameOf(thing.uri, thing.u + across * thing.across, thing.v + down * thing.down)
		elseif thing.kind == "text" then
			name = thing.uri
		end
		local color = string.format("%02x%02x%02x", thing.r * 255 + 0.5, thing.g * 255 + 0.5, thing.b * 255 + 0.5)
		table.insert(
			out,
			string.format(
				"%s at %.2f, %.2f, %.2f by %.2f, turned %.1f, %s %.2f, high %.3f",
				name
					.. (if thing.across < 0 then " (mirrored)" else "")
					.. (if thing.down < 0 then " (upside down)" else ""),
				thing.x,
				thing.y,
				thing.width,
				thing.height,
				-math.deg(math.atan2(thing.alongY, thing.alongX)) % 360,
				color,
				thing.alpha,
				thing.high
			)
		)
		if #out == most then
			break
		end
	end
	return out
end

type Shown = { things: { paint.Thing }, picture: paint.Picture }

-- edge: where the map ends, left, bottom, right, top. The plain picture's tiles are a hundredth larger than a tile, so that no seam shows, and
-- the outermost reach over it: the pixel beside it isn't looked at.
-- soft: where the kept picture may have soft edges, and only there.
function compare.patches(
	kept: Shown,
	plain: Shown,
	view: paint.View,
	nameOf: (uri: string, u: number, v: number) -> string,
	most: number?,
	edge: { number }?,
	soft: { Soft }?
): { Patch }
	local width, height = view.width, view.height
	local a, b = kept.picture.data, plain.picture.data
	local across, down = math.ceil(width / CELL), math.ceil(height / CELL)
	local counts, worsts, places = {}, {}, {}
	for i = 1, across * down do
		counts[i], worsts[i], places[i] = 0, 0, 0
	end
	local beyond = 1 / view.scale + 0.05
	local reach = softness(soft or {}, view)
	for y = 0, height - 1 do
		local worldY = view.y - (y + 0.5 - height / 2) / view.scale
		if
			edge ~= nil
			and (worldY > edge[4] and worldY < edge[4] + beyond or worldY < edge[2] and worldY > edge[2] - beyond)
		then
			continue
		end
		for x = 0, width - 1 do
			local worldX = view.x + (x + 0.5 - width / 2) / view.scale
			if
				edge ~= nil
				and (worldX > edge[3] and worldX < edge[3] + beyond or worldX < edge[1] and worldX > edge[1] - beyond)
			then
				continue
			end
			local far = off(a, b, width, height, x, y)
			if far > compare.SEEN or far == far and off(b, a, width, height, x, y) > compare.SEEN then
				local near = if reach ~= nil then buffer.readu8(reach, y * width + x) else 0
				-- One more, and one for a line that is thinner than a pixel, which paint has only where a pixel's middle is on it.
				if near > 0 and mixed(a, b, width, height, x, y, near + 2) then
					continue
				end
				far = math.max(far, off(b, a, width, height, x, y))
				local cell = y // CELL * across + x // CELL + 1
				counts[cell] += 1
				if far > worsts[cell] then
					worsts[cell], places[cell] = far, y * width + x
				end
			end
		end
	end
	local patches: { Patch } = {}
	local left, top = view.x - width / view.scale / 2, view.y + height / view.scale / 2
	local done: { [number]: boolean } = {}
	for first = 1, across * down do
		if done[first] or counts[first] < compare.LEAST then
			continue
		end
		local queue, pixels, worst, place = { first }, 0, 0, 0
		done[first] = true
		local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
		local n = 1
		while n <= #queue do
			local cell = queue[n]
			n += 1
			local column, row = (cell - 1) % across, (cell - 1) // across
			minX, maxX = math.min(minX, column), math.max(maxX, column + 1)
			minY, maxY = math.min(minY, row), math.max(maxY, row + 1)
			pixels += counts[cell]
			if worsts[cell] > worst then
				worst, place = worsts[cell], places[cell]
			end
			for otherRow = math.max(0, row - 1), math.min(down - 1, row + 1) do
				for otherColumn = math.max(0, column - 1), math.min(across - 1, column + 1) do
					local other = otherRow * across + otherColumn + 1
					if not done[other] and counts[other] > 0 then
						done[other] = true
						table.insert(queue, other)
					end
				end
			end
		end
		if pixels < compare.FAINT and worst < compare.STRONG then
			-- A sheet's pixels lie by up to half of one beside the sprite's.
			continue
		end
		local x, y = left + (place % width + 0.5) / view.scale, top - (place // width + 0.5) / view.scale
		table.insert(patches, {
			x = x,
			y = y,
			left = left + minX * CELL / view.scale,
			right = left + maxX * CELL / view.scale,
			top = top - minY * CELL / view.scale,
			bottom = top - maxY * CELL / view.scale,
			pixels = pixels,
			worst = worst,
			kept = {},
			plain = {},
		})
	end
	table.sort(patches, function(one, other)
		return if one.pixels ~= other.pixels
			then one.pixels > other.pixels
			elseif one.y ~= other.y then one.y < other.y
			else one.x < other.x
	end)
	for i = 1, math.min(#patches, most or 12) do
		local patch = patches[i]
		patch.kept = compare.at(kept.things, patch.x, patch.y, nameOf, 5)
		patch.plain = compare.at(plain.things, patch.x, patch.y, nameOf, 5)
	end
	return patches
end

function compare.text(patches: { Patch }, most: number): string
	local lines = {}
	for i = 1, math.min(#patches, most) do
		local patch = patches[i]
		table.insert(
			lines,
			string.format(
				"  %d pixels, %d of 255 off, worst at %.1f, %.1f (tile %d, %d), in %.0f, %.0f to %.0f, %.0f",
				patch.pixels,
				patch.worst,
				patch.x,
				patch.y,
				(patch.x + 4) // 8,
				(patch.y + 4) // 8,
				patch.left,
				patch.bottom,
				patch.right,
				patch.top
			)
		)
		for _, line in patch.kept do
			table.insert(lines, `    kept   {line}`)
		end
		for _, line in patch.plain do
			table.insert(lines, `    plain  {line}`)
		end
	end
	if #patches > most then
		table.insert(lines, `  and {#patches - most} more`)
	end
	return table.concat(lines, "\n")
end

return compare
