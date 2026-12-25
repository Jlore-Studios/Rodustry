--!strict
--!native
-- Rodustry: derived from Mindustry core/assets/shaders/light.frag at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a pixel for each cell of the world in place of the screen's.
-- The lights of a frame (LightRenderer), in a small picture that lies over the world: how dark each cell is, and in
-- which color. It does what upstream's light buffer and light.frag do, at a pixel to a cell of the world, not of the
-- screen, so nothing flickers as the camera moves. The lights are soft, so a picture that is stretched shows them well.
--
--   map:start(left, bottom, right, top)       the box to cover, in world units
--                                             (and beside: how far outside it to go on)
--   map:glow(...), map:line(...), map:quad(...)
--   map:write(r, g, b, a)                     the picture under an ambient color, each from 0 to 1, into map.pixels
--
-- The picture covers map.x, map.y (its bottom left) and map.columns by map.rows cells of map.cell units, and its first
-- row is the top one. A color is an ABGR int, as a draw list has it.
local LightMap = {}
LightMap.__index = LightMap

-- A cell is a tile, until that makes more cells than this. Then it is two, or four.
local CELL, MOST_CELLS = 8, 4096
-- The picture's sides are multiples of this many cells, so that zooming doesn't make another each frame.
local STEP = 16
-- Four floats to a cell: red, green, blue and alpha.
local STRIDE = 16

local readf32, writef32, writeu32 = buffer.readf32, buffer.writef32, buffer.writeu32

-- How bright a glow is by the square of the distance from its middle, of its radius's. It is within 0.04 of the alpha of
-- upstream's sprite, circle-shadow.
local FINE = 256
local GLOW = buffer.create((FINE + 1) * 4)
for i = 0, FINE - 1 do
	writef32(GLOW, i * 4, math.cos(math.pi / 2 * ((i + 0.5) / FINE) ^ 0.725) ^ 2)
end

export type LightMap = typeof(setmetatable(
	{} :: {
		cell: number,
		x: number,
		y: number,
		columns: number,
		rows: number,
		light: buffer,
		pixels: buffer,
	},
	LightMap
))

function LightMap.new(): LightMap
	return setmetatable({
		cell = CELL,
		x = 0,
		y = 0,
		columns = 0,
		rows = 0,
		light = buffer.create(0),
		pixels = buffer.create(0),
	}, LightMap)
end

function LightMap.start(self: LightMap, left: number, bottom: number, right: number, top: number, beside: number?)
	local width, height = right - left, top - bottom
	local more = (beside or 0) * 2
	local cell = CELL
	while (width / cell) * (height / cell) > MOST_CELLS do
		cell *= 2
	end
	-- What is beside the box doesn't make the cells larger: the light would change its look as the camera sets off.
	-- A cell more on each side, for the stretching, and one for where the box starts within a cell.
	local columns = math.ceil(((width + more) / cell + 3) / STEP) * STEP
	local rows = math.ceil(((height + more) / cell + 3) / STEP) * STEP
	self.cell = cell
	self.x = ((left + right - columns * cell) / 2 // cell) * cell
	self.y = ((bottom + top - rows * cell) / 2 // cell) * cell
	if columns ~= self.columns or rows ~= self.rows then
		self.columns, self.rows = columns, rows
		self.light = buffer.create(columns * rows * STRIDE)
		self.pixels = buffer.create(columns * rows * 4)
	else
		buffer.fill(self.light, 0, 0)
	end
end

-- The cells whose middles lie between two places along an axis: the first and the last.
local function span(low: number, high: number, start: number, cell: number, count: number): (number, number)
	return math.max(0, math.ceil((low - start) / cell - 0.5)),
		math.min(count - 1, math.floor((high - start) / cell - 0.5))
end

local function parts(color: number): (number, number, number, number)
	return bit32.band(color, 255) / 255,
		bit32.band(bit32.rshift(color, 8), 255) / 255,
		bit32.band(bit32.rshift(color, 16), 255) / 255,
		bit32.rshift(color, 24) / 254
end

-- A light on a cell: its color over the others', and the brighter alpha of the two.
local function add(light: buffer, at: number, r: number, g: number, b: number, a: number)
	local rest = 1 - a
	writef32(light, at, r * a + readf32(light, at) * rest)
	writef32(light, at + 4, g * a + readf32(light, at + 4) * rest)
	writef32(light, at + 8, b * a + readf32(light, at + 8) * rest)
	if a > readf32(light, at + 12) then
		writef32(light, at + 12, a)
	end
end

-- A round glow, as nearly all are. In a fight at night this is most of what light costs, so each row goes only as far as the circle
-- does there, and what doesn't change along it is worked out before it.
local function round(self: LightMap, x: number, y: number, radius: number, color: number)
	local r, g, b, a = parts(color)
	local cell, columns, light = self.cell, self.columns, self.light
	local low, high = span(y - radius, y + radius, self.y, cell, self.rows)
	local wide, fine = radius * radius, FINE / (radius * radius)
	local left = self.x + 0.5 * cell - x
	for row = low, high do
		local dy = self.y + (row + 0.5) * cell - y
		local up = dy * dy
		local reach = math.sqrt(math.max(wide - up, 0))
		local first, last = span(x - reach, x + reach, self.x, cell, columns)
		local at = (row * columns + first) * STRIDE
		for column = first, last do
			local dx = left + column * cell
			-- At the very edge it is GLOW's last, 0.
			local own = a * readf32(GLOW, (dx * dx + up) * fine // 1 * 4)
			local rest = 1 - own
			writef32(light, at, r * own + readf32(light, at) * rest)
			writef32(light, at + 4, g * own + readf32(light, at + 4) * rest)
			writef32(light, at + 8, b * own + readf32(light, at + 8) * rest)
			if own > readf32(light, at + 12) then
				writef32(light, at + 12, own)
			end
			at += STRIDE
		end
	end
end

-- A glow around x, y that fades to nothing at the edges of a box of width by height, turned by rotation degrees.
function LightMap.glow(
	self: LightMap,
	x: number,
	y: number,
	width: number,
	height: number,
	rotation: number,
	color: number
)
	local halfX, halfY = math.abs(width) / 2, math.abs(height) / 2
	if halfX == 0 or halfY == 0 or bit32.rshift(color, 24) == 0 then
		return
	elseif halfX == halfY then
		-- Turned, it is the same.
		round(self, x, y, halfX, color)
		return
	end
	local r, g, b, a = parts(color)
	local cos, sin, reachX, reachY = 1, 0, halfX, halfY
	if rotation ~= 0 then
		cos, sin = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
		reachX = math.sqrt((cos * halfX) ^ 2 + (sin * halfY) ^ 2)
		reachY = math.sqrt((sin * halfX) ^ 2 + (cos * halfY) ^ 2)
	end
	local cell, columns, light = self.cell, self.columns, self.light
	local first, last = span(x - reachX, x + reachX, self.x, cell, columns)
	local low, high = span(y - reachY, y + reachY, self.y, cell, self.rows)
	for row = low, high do
		local dy = self.y + (row + 0.5) * cell - y
		local at = (row * columns + first) * STRIDE
		for column = first, last do
			local dx = self.x + (column + 0.5) * cell - x
			local across, up = (dx * cos + dy * sin) / halfX, (dy * cos - dx * sin) / halfY
			local far = across * across + up * up
			if far < 1 then
				add(light, at, r, g, b, a * readf32(GLOW, far * FINE // 1 * 4))
			end
			at += STRIDE
		end
	end
end

-- A glow along a line, which fades to nothing at stroke from it.
function LightMap.line(self: LightMap, x: number, y: number, x2: number, y2: number, stroke: number, color: number)
	local r, g, b, a = parts(color)
	if stroke <= 0 or a == 0 then
		return
	end
	local alongX, alongY = x2 - x, y2 - y
	local long, wide = alongX * alongX + alongY * alongY, stroke * stroke
	local cell, columns, light = self.cell, self.columns, self.light
	local first, last = span(math.min(x, x2) - stroke, math.max(x, x2) + stroke, self.x, cell, columns)
	local low, high = span(math.min(y, y2) - stroke, math.max(y, y2) + stroke, self.y, cell, self.rows)
	for row = low, high do
		local dy = self.y + (row + 0.5) * cell - y
		local at = (row * columns + first) * STRIDE
		for column = first, last do
			local dx = self.x + (column + 0.5) * cell - x
			-- From the nearest place on the line.
			local t = if long == 0 then 0 else math.clamp((dx * alongX + dy * alongY) / long, 0, 1)
			local offX, offY = dx - alongX * t, dy - alongY * t
			local far = (offX * offX + offY * offY) / wide
			if far < 1 then
				add(light, at, r, g, b, a * readf32(GLOW, far * FINE // 1 * 4))
			end
			at += STRIDE
		end
	end
end

-- A shape of four corners that is evenly bright.
function LightMap.quad(
	self: LightMap,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	x3: number,
	y3: number,
	x4: number,
	y4: number,
	color: number
)
	local r, g, b, a = parts(color)
	if a == 0 then
		return
	end
	local cell, columns, light = self.cell, self.columns, self.light
	local first, last = span(math.min(x1, x2, x3, x4), math.max(x1, x2, x3, x4), self.x, cell, columns)
	local low, high = span(math.min(y1, y2, y3, y4), math.max(y1, y2, y3, y4), self.y, cell, self.rows)
	for row = low, high do
		local py = self.y + (row + 0.5) * cell
		for column = first, last do
			local px = self.x + (column + 0.5) * cell
			local s1 = (x2 - x1) * (py - y1) - (y2 - y1) * (px - x1)
			local s2 = (x3 - x2) * (py - y2) - (y3 - y2) * (px - x2)
			local s3 = (x4 - x3) * (py - y3) - (y4 - y3) * (px - x3)
			local s4 = (x1 - x4) * (py - y4) - (y1 - y4) * (px - x4)
			if (s1 >= 0 and s2 >= 0 and s3 >= 0 and s4 >= 0) or (s1 <= 0 and s2 <= 0 and s3 <= 0 and s4 <= 0) then
				add(light, (row * columns + column) * STRIDE, r, g, b, a)
			end
		end
	end
end

-- light.frag, for each cell: the ambient color where there is no light, and clearer and in the light's where there is.
function LightMap.write(self: LightMap, red: number, green: number, blue: number, alpha: number)
	local light, pixels, columns, rows = self.light, self.pixels, self.columns, self.rows
	local function byte(value: number): number
		return (math.clamp(value, 0, 1) * 255 + 0.5) // 1
	end
	local dark = byte(red) + byte(green) * 256 + byte(blue) * 65536 + byte(alpha) * 16777216
	local at = 0
	for row = 0, rows - 1 do
		local to = (rows - 1 - row) * columns * 4
		for _ = 1, columns do
			local a = readf32(light, at + 12)
			if a == 0 then
				writeu32(pixels, to, dark)
			else
				local rest = 1 - a
				local r = (red * rest + readf32(light, at) * a) * 255 + 0.5
				local g = (green * rest + readf32(light, at + 4) * a) * 255 + 0.5
				local b = (blue * rest + readf32(light, at + 8) * a) * 255 + 0.5
				local left = if alpha > a then (alpha - a) * 255 + 0.5 else 0
				writeu32(pixels, to, r // 1 + g // 1 * 256 + b // 1 * 65536 + left // 1 * 16777216)
			end
			at += STRIDE
			to += 4
		end
	end
end

return LightMap
