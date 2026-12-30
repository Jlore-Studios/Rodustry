--!strict
--!native
-- Rodustry: derived from Mindustry core/assets/shaders/light.frag at v160.8 (GPL-3.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a pixel for each cell of the world in place of the screen's.
-- The lights of a frame (LightRenderer), in a small picture that lies over the world: how dark each cell is, and in
-- which color. It does what upstream's light buffer and light.frag do, at a pixel to a cell of the world, not of the
-- screen, so nothing flickers as the camera moves. The lights are soft, so a picture that is stretched shows them well.
--
--   map:start(left, bottom, right, top)       the box to cover, in world units
--                                             (and beside: how far outside it to go on, and cell: how large the cells are, if
--                                             not by the box)
--   map:glow(...), map:line(...), map:quad(...)
--   map:write(r, g, b, a)                     the picture under an ambient color, each from 0 to 1, into map.pixels
--
-- The picture covers map.x, map.y (its bottom left) and map.columns by map.rows cells of map.cell units, and its first
-- row is the top one. A color is an ABGR int, as a draw list has it.
--
-- Most of a picture is just dark, so each row knows from where to where it is lit: the rest is copied, and nothing of it is emptied for the
-- next picture. map.reached counts the cells that lights went over, and map.lit those between the first and the last lit one of each row, which
-- is what a picture costs (Lights).
local LightMap = {}
LightMap.__index = LightMap

-- A cell is a tile, until that makes more cells than this. Then it is two, or four.
local CELL, MOST_CELLS = 8, 4096
-- The picture's sides are multiples of this many cells, so that zooming doesn't make another each frame.
local STEP = 16
local readf32, writef32, writeu32 = buffer.readf32, buffer.writef32, buffer.writeu32
local DARK = vector.create(0, 0, 0)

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
		-- Each cell's light, from 1: its color, red, green and blue in a vector, which is blended in one step where a buffer's three floats
		-- take a read and a write each, and its alpha. And what a picture without light has in the two.
		colors: { vector },
		alphas: { number },
		dark: { vector },
		clear: { number },
		-- The first and the last cell of each row, from row 1 and cell 0, that a light may have reached: none if the last is before the first.
		lows: { number },
		highs: { number },
		reached: number,
		lit: number,
		pixels: buffer,
		-- A row without light, and the color that is in it.
		row: buffer,
		rowColor: number,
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
		colors = {},
		alphas = {},
		dark = {},
		clear = {},
		lows = {},
		highs = {},
		reached = 0,
		lit = 0,
		pixels = buffer.create(0),
		row = buffer.create(0),
		rowColor = 0,
	}, LightMap)
end

-- The size of the cells for a box, if nothing else says it.
function LightMap.cellOf(width: number, height: number): number
	local cell = CELL
	while (width / cell) * (height / cell) > MOST_CELLS do
		cell *= 2
	end
	return cell
end

-- How many cells there are across a box that is so long, with so much of it beside.
function LightMap.across(length: number, beside: number, cell: number): number
	-- A cell more on each side, for the stretching, and one for where the box starts within a cell.
	return math.ceil(((length + beside * 2) / cell + 3) / STEP) * STEP
end

function LightMap.start(
	self: LightMap,
	left: number,
	bottom: number,
	right: number,
	top: number,
	beside: number?,
	size: number?
)
	local width, height = right - left, top - bottom
	-- What is beside the box doesn't make the cells larger: the light would change its look as the camera sets off.
	local cell = size or LightMap.cellOf(width, height)
	local columns = LightMap.across(width, beside or 0, cell)
	local rows = LightMap.across(height, beside or 0, cell)
	self.cell = cell
	self.x = ((left + right - columns * cell) / 2 // cell) * cell
	self.y = ((bottom + top - rows * cell) / 2 // cell) * cell
	local lows, highs = self.lows, self.highs
	if columns ~= self.columns or rows ~= self.rows then
		self.columns, self.rows = columns, rows
		local cells = columns * rows
		self.dark, self.clear = table.create(columns, DARK), table.create(columns, 0)
		self.colors, self.alphas = table.create(cells, DARK), table.create(cells, 0)
		self.pixels = buffer.create(cells * 4)
		self.row, self.rowColor = buffer.create(columns * 4), 0
		self.lows, self.highs = table.create(rows, columns), table.create(rows, -1)
	else
		local dark, clear, colors, alphas = self.dark, self.clear, self.colors, self.alphas
		for row = 1, rows do
			local low, high = lows[row], highs[row]
			if high >= low then
				local at = (row - 1) * columns + low + 1
				table.move(dark, 1, high - low + 1, at, colors)
				table.move(clear, 1, high - low + 1, at, alphas)
				lows[row], highs[row] = columns, -1
			end
		end
	end
	self.reached, self.lit = 0, 0
end

-- A light goes over the cells of a row from first to last.
local function reach(self: LightMap, row: number, first: number, last: number)
	if last < first then
		return
	end
	local lows, highs = self.lows, self.highs
	if first < lows[row + 1] then
		lows[row + 1] = first
	end
	if last > highs[row + 1] then
		highs[row + 1] = last
	end
	self.reached += last - first + 1
end

-- The cells whose middles lie between two places along an axis: the first and the last.
local function span(low: number, high: number, start: number, cell: number, count: number): (number, number)
	return math.max(0, math.ceil((low - start) / cell - 0.5)),
		math.min(count - 1, math.floor((high - start) / cell - 0.5))
end

-- A color's red, green and blue, and its alpha.
local function parts(color: number): (vector, number)
	return vector.create(
		bit32.band(color, 255) / 255,
		bit32.band(bit32.rshift(color, 8), 255) / 255,
		bit32.band(bit32.rshift(color, 16), 255) / 255
	),
		bit32.rshift(color, 24) / 254
end

-- What glow, line and quad do to a cell: a light's color goes over the others', and the brighter alpha of the two stays.

-- A round glow, as nearly all are. In a fight at night this is most of what light costs, so each row goes only as far as the circle
-- does there, and what doesn't change along it is worked out before it.
local function round(self: LightMap, x: number, y: number, radius: number, color: number)
	local own, a = parts(color)
	local cell, columns, colors, alphas = self.cell, self.columns, self.colors, self.alphas
	local low, high = span(y - radius, y + radius, self.y, cell, self.rows)
	local wide, fine = radius * radius, FINE / (radius * radius)
	local left = self.x + 0.5 * cell - x
	local lows, highs, reached = self.lows, self.highs, self.reached
	for row = low, high do
		local dy = self.y + (row + 0.5) * cell - y
		local up = dy * dy
		local wideHere = math.sqrt(math.max(wide - up, 0))
		local first, last = span(x - wideHere, x + wideHere, self.x, cell, columns)
		if last < first then
			continue
		end
		if first < lows[row + 1] then
			lows[row + 1] = first
		end
		if last > highs[row + 1] then
			highs[row + 1] = last
		end
		reached += last - first + 1
		local at = row * columns + first + 1
		for column = first, last do
			local dx = left + column * cell
			-- At the very edge it is GLOW's last, 0.
			local bright = a * readf32(GLOW, (dx * dx + up) * fine // 1 * 4)
			local before = alphas[at]
			if before == 0 then
				colors[at], alphas[at] = own * bright, bright
			else
				colors[at] = own * bright + colors[at] * (1 - bright)
				if bright > before then
					alphas[at] = bright
				end
			end
			at += 1
		end
	end
	self.reached = reached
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
	local own, a = parts(color)
	local cos, sin, reachX, reachY = 1, 0, halfX, halfY
	if rotation ~= 0 then
		cos, sin = math.cos(math.rad(rotation)), math.sin(math.rad(rotation))
		reachX = math.sqrt((cos * halfX) ^ 2 + (sin * halfY) ^ 2)
		reachY = math.sqrt((sin * halfX) ^ 2 + (cos * halfY) ^ 2)
	end
	local cell, columns, colors, alphas = self.cell, self.columns, self.colors, self.alphas
	local first, last = span(x - reachX, x + reachX, self.x, cell, columns)
	local low, high = span(y - reachY, y + reachY, self.y, cell, self.rows)
	for row = low, high do
		local dy = self.y + (row + 0.5) * cell - y
		local at = row * columns + first + 1
		reach(self, row, first, last)
		for column = first, last do
			local dx = self.x + (column + 0.5) * cell - x
			local across, up = (dx * cos + dy * sin) / halfX, (dy * cos - dx * sin) / halfY
			local far = across * across + up * up
			if far < 1 then
				local bright = a * readf32(GLOW, far * FINE // 1 * 4)
				colors[at] = own * bright + colors[at] * (1 - bright)
				if bright > alphas[at] then
					alphas[at] = bright
				end
			end
			at += 1
		end
	end
end

-- A glow along a line, which fades to nothing at stroke from it.
function LightMap.line(self: LightMap, x: number, y: number, x2: number, y2: number, stroke: number, color: number)
	local own, a = parts(color)
	if stroke <= 0 or a == 0 then
		return
	end
	local alongX, alongY = x2 - x, y2 - y
	local long, wide = alongX * alongX + alongY * alongY, stroke * stroke
	local cell, columns, colors, alphas = self.cell, self.columns, self.colors, self.alphas
	local first, last = span(math.min(x, x2) - stroke, math.max(x, x2) + stroke, self.x, cell, columns)
	local low, high = span(math.min(y, y2) - stroke, math.max(y, y2) + stroke, self.y, cell, self.rows)
	for row = low, high do
		local dy = self.y + (row + 0.5) * cell - y
		local at = row * columns + first + 1
		reach(self, row, first, last)
		for column = first, last do
			local dx = self.x + (column + 0.5) * cell - x
			-- From the nearest place on the line.
			local t = if long == 0 then 0 else math.clamp((dx * alongX + dy * alongY) / long, 0, 1)
			local offX, offY = dx - alongX * t, dy - alongY * t
			local far = (offX * offX + offY * offY) / wide
			if far < 1 then
				local bright = a * readf32(GLOW, far * FINE // 1 * 4)
				colors[at] = own * bright + colors[at] * (1 - bright)
				if bright > alphas[at] then
					alphas[at] = bright
				end
			end
			at += 1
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
	local own, a = parts(color)
	if a == 0 then
		return
	end
	local cell, columns, colors, alphas = self.cell, self.columns, self.colors, self.alphas
	local first, last = span(math.min(x1, x2, x3, x4), math.max(x1, x2, x3, x4), self.x, cell, columns)
	local low, high = span(math.min(y1, y2, y3, y4), math.max(y1, y2, y3, y4), self.y, cell, self.rows)
	for row = low, high do
		local py = self.y + (row + 0.5) * cell
		reach(self, row, first, last)
		for column = first, last do
			local px = self.x + (column + 0.5) * cell
			local s1 = (x2 - x1) * (py - y1) - (y2 - y1) * (px - x1)
			local s2 = (x3 - x2) * (py - y2) - (y3 - y2) * (px - x2)
			local s3 = (x4 - x3) * (py - y3) - (y4 - y3) * (px - x3)
			local s4 = (x1 - x4) * (py - y4) - (y1 - y4) * (px - x4)
			if (s1 >= 0 and s2 >= 0 and s3 >= 0 and s4 >= 0) or (s1 <= 0 and s2 <= 0 and s3 <= 0 and s4 <= 0) then
				local at = row * columns + column + 1
				colors[at] = own * a + colors[at] * (1 - a)
				if a > alphas[at] then
					alphas[at] = a
				end
			end
		end
	end
end

-- light.frag, for each cell: the ambient color where there is no light, and clearer and in the light's where there is.
function LightMap.write(self: LightMap, red: number, green: number, blue: number, alpha: number)
	local colors, alphas = self.colors, self.alphas
	local pixels, columns, rows = self.pixels, self.columns, self.rows
	local function byte(value: number): number
		return (math.clamp(value, 0, 1) * 255 + 0.5) // 1
	end
	local dark = byte(red) + byte(green) * 256 + byte(blue) * 65536 + byte(alpha) * 16777216
	-- As a byte, and half of one more, to round.
	local ambient, half = vector.create(red, green, blue) * 255, vector.create(0.5, 0.5, 0.5)
	local bare, wide = self.row, columns * 4
	if dark ~= self.rowColor then
		self.rowColor = dark
		for column = 0, columns - 1 do
			writeu32(bare, column * 4, dark)
		end
	end
	local lows, highs, all = self.lows, self.highs, 0
	for row = 0, rows - 1 do
		local start = (rows - 1 - row) * wide
		local low, high = lows[row + 1], highs[row + 1]
		if high < low then
			buffer.copy(pixels, start, bare, 0, wide)
			continue
		end
		if low > 0 then
			buffer.copy(pixels, start, bare, 0, low * 4)
		end
		if high < columns - 1 then
			buffer.copy(pixels, start + (high + 1) * 4, bare, 0, (columns - 1 - high) * 4)
		end
		all += high - low + 1
		local at, to = row * columns + low + 1, start + low * 4
		for _ = low, high do
			local a = alphas[at]
			if a == 0 then
				writeu32(pixels, to, dark)
			else
				local lit = ambient * (1 - a) + colors[at] * (a * 255) + half
				local left = if alpha > a then (alpha - a) * 255 + 0.5 else 0
				writeu32(pixels, to, lit.x // 1 + lit.y // 1 * 256 + lit.z // 1 * 65536 + left // 1 * 16777216)
			end
			at += 1
			to += 4
		end
	end
	self.lit = all
end

return LightMap
