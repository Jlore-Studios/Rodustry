--!strict
-- Rodustry: original file (GPL-3.0).
-- The game's own name as its main menu shows it, drawn here from shapes: white block letters with a gray side below and a dark edge
-- around, between two yellow arrows. It is in the style of the name that stands there in upstream's game, but none of that image
-- (LICENSES.md) is in it. src/view/OwnName has it in the atlas, for a place that has the image.
local OwnName = require("../../src/view/OwnName")
local Pixmap = require("../../src/core/arc/graphics/Pixmap")

type Shape = { [number]: number }
type Piece = { rings: { Shape }, x: number, wide: number, face: number, side: number }

local wordmark = {}

-- How high a letter is, how far its side goes down below it, and how wide the edge is, in units of its own.
local HIGH, SIDE, EDGE = 82, 13, 6
local WIDE, GAP = 74, 8
local ARROW = 33

-- Colors as Pixmap has them, red first.
local WHITE, GRAY, DARK = 0xFFFFFF, 0x9A9A9A, 0x444444
local YELLOW, ORANGE = 0xFFD37F, 0xD4816B

-- The outlines of a letter and of the holes in it: x and y in turn, from its left top corner.
local LETTERS: { [string]: { Shape } } = {
	R = {
		{ 0, 0, 64, 0, 74, 10, 74, 42, 64, 52, 58, 52, 74, 82, 52, 82, 35, 52, 20, 52, 20, 82, 0, 82 },
		{ 20, 19, 54, 19, 54, 34, 20, 34 },
	},
	O = {
		{ 10, 0, 64, 0, 74, 10, 74, 72, 64, 82, 10, 82, 0, 72, 0, 10 },
		{ 20, 19, 54, 19, 54, 63, 20, 63 },
	},
	D = {
		{ 0, 0, 64, 0, 74, 10, 74, 72, 64, 82, 0, 82 },
		{ 20, 19, 54, 19, 54, 63, 20, 63 },
	},
	U = { { 0, 0, 20, 0, 20, 63, 54, 63, 54, 0, 74, 0, 74, 72, 64, 82, 10, 82, 0, 72 } },
	S = {
		{
			10,
			0,
			74,
			0,
			74,
			19,
			20,
			19,
			20,
			32,
			64,
			32,
			74,
			42,
			74,
			72,
			64,
			82,
			0,
			82,
			0,
			63,
			54,
			63,
			54,
			51,
			10,
			51,
			0,
			41,
			0,
			10,
		},
	},
	T = { { 0, 0, 74, 0, 74, 19, 47, 19, 47, 82, 27, 82, 27, 19, 0, 19 } },
	Y = { { 0, 0, 20, 0, 37, 24, 54, 0, 74, 0, 74, 8, 47, 46, 47, 82, 27, 82, 27, 46, 0, 8 } },
}
local LEFT: Shape = { 33, 12, 0, 28, 0, 50, 33, 66, 33, 47, 16, 39, 33, 31 }

local function mirrored(shape: Shape, wide: number): Shape
	local out = {}
	for i = 1, #shape, 2 do
		out[i], out[i + 1] = wide - shape[i], shape[i + 1]
	end
	return out
end

-- How far a point is outside of a letter: less than nothing inside.
local function outside(rings: { Shape }, x: number, y: number): number
	local nearest, inside = math.huge, false
	for _, ring in rings do
		local count = #ring
		local ax, ay = ring[count - 1], ring[count]
		for i = 1, count, 2 do
			local bx, by = ring[i], ring[i + 1]
			local dx, dy = bx - ax, by - ay
			local along = math.clamp(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
			local offX, offY = x - ax - along * dx, y - ay - along * dy
			nearest = math.min(nearest, offX * offX + offY * offY)
			if (ay > y) ~= (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax then
				inside = not inside
			end
			ax, ay = bx, by
		end
	end
	return if inside then -math.sqrt(nearest) else math.sqrt(nearest)
end

local function channel(color: number, shift: number): number
	return bit32.band(bit32.rshift(color, shift), 0xFF)
end

-- Lays a color over a pixel, as much of it as it covers.
local function over(pixels: buffer, at: number, color: number, cover: number)
	if cover <= 0 then
		return
	end
	local below = buffer.readu8(pixels, at + 3) / 255
	local alpha = cover + below * (1 - cover)
	for i = 0, 2 do
		local value = channel(color, 16 - 8 * i) * cover + buffer.readu8(pixels, at + i) * below * (1 - cover)
		buffer.writeu8(pixels, at + i, math.round(value / alpha))
	end
	buffer.writeu8(pixels, at + 3, math.round(alpha * 255))
end

local function pieces(): ({ Piece }, number)
	local out: { Piece } = {}
	local x = EDGE
	table.insert(out, { rings = { LEFT }, x = x, wide = ARROW, face = YELLOW, side = ORANGE })
	x += ARROW + GAP
	for letter in string.gmatch(string.upper(OwnName.NAME), ".") do
		table.insert(out, { rings = LETTERS[letter], x = x, wide = WIDE, face = WHITE, side = GRAY })
		x += WIDE + GAP
	end
	table.insert(out, { rings = { mirrored(LEFT, ARROW) }, x = x, wide = ARROW, face = YELLOW, side = ORANGE })
	return out, x + ARROW + EDGE
end

-- The image, that many pixels wide, and as high as OwnName says for its own width.
function wordmark.draw(width: number): Pixmap.Pixmap
	local all, units = pieces()
	local scale = width / units
	local height = math.ceil((HIGH + SIDE + 2 * EDGE) * scale)
	local pixels = buffer.create(width * height * 4)
	-- First all edges, then the sides and the faces: a letter's edge is behind its neighbor.
	for pass = 1, 2 do
		for _, piece in all do
			local first = math.max(0, math.floor((piece.x - EDGE) * scale) - 1)
			local last = math.min(width - 1, math.ceil((piece.x + piece.wide + EDGE) * scale) + 1)
			for row = 0, height - 1 do
				local y = (row + 0.5) / scale - EDGE
				for column = first, last do
					local x = (column + 0.5) / scale - piece.x
					local face = outside(piece.rings, x, y)
					local side = face
					if side > -1 then
						for down = 1, SIDE do
							side = math.min(side, outside(piece.rings, x, y - down))
						end
					end
					local at = (row * width + column) * 4
					if pass == 1 then
						over(pixels, at, DARK, math.clamp(0.5 - (side - EDGE) * scale, 0, 1))
					else
						over(pixels, at, piece.side, math.clamp(0.5 - side * scale, 0, 1))
						over(pixels, at, piece.face, math.clamp(0.5 - face * scale, 0, 1))
					end
				end
			end
		end
	end
	return Pixmap.newByteBuffer(pixels, width, height)
end

local made: Pixmap.Pixmap? = nil

-- The one that goes on the interface's page.
function wordmark.image(): Pixmap.Pixmap
	local image = made or wordmark.draw(OwnName.WIDTH)
	made = image
	return image
end

return wordmark
