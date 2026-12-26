--!strict
-- Rodustry: original file (GPL-3.0).
-- Sheets of what upstream draws again and again, for what shows it as one sprite: Strides. What a cell has is drawn by upstream's own methods
-- into a draw list (draw), and those sprites are painted into an image, a cell for each of several looks (bake).
--
-- It takes some hundredths of a second, so whoever asks does it beside the frames (Threads.beside), the sheet that saves the picture most
-- sprites first (worth). The host gives the pixels of sprites and makes the image. All sheets together have so many pixels at most (ALL), and
-- stay for the next world. Where there is no room for another, those go that nobody has seen for long.
local Core = require("../core/arc/Core") :: any
local DrawList = require("./DrawList") :: any
local Num = require("../core/java/Num")
local Threads = require("../core/arc/util/Threads") :: any

local floor, ceil, abs, min, max = math.floor, math.ceil, math.abs, math.min, math.max
local readu32, writeu32, readu8 = buffer.readu32, buffer.writeu32, buffer.readu8

local Sheets = {}
Sheets.__index = Sheets

-- Pixels to a unit: as many as upstream's sprites have, or fewer where the cells would be too large.
local SHARPEST, LEAST = 4, 2
-- An image has at most so many pixels to a side in Roblox.
local LARGEST = 1024
-- What all sheets have together, at most: 32 MB, as Roblox holds them.
local ALL = 8000000
-- And how many of these those may take that are painted before anyone has seen their type (Strides.prepare, Bodies.prepare).
local EARLY = 6000000
-- For how many pictures nobody has seen a sheet before it can go, and for how many what was counted in the last one holds.
local UNSEEN, LATELY = 1800, 30
-- How often a type is drawn after there was no room for its sheet, before that is asked for again.
local LATER = 20000
-- What a sheet may take of each frame while it is made, in seconds, where a host has no better measure (Breaks.PART).
Sheets.SHARE = 0.001

-- The pixels of a part of a sprite, four bytes each from its top left, and how many there are across and down.
export type Pixels = { data: buffer, width: number, height: number }
export type Region = { texture: any, u: number, v: number, u2: number, v2: number }
-- Tells `ready` the pixels of what a region shows, now or later, or nil if they can't be had.
export type Read = (region: Region, ready: (Pixels?) -> ()) -> ()
-- Makes an image of pixels, and tells `ready` what a texture's object is then, now or later, or never (Bursts.Make).
export type Make = (width: number, height: number, pixels: buffer, ready: (object: any) -> ()) -> ()

-- A sprite or a quad of a cell: what it is of, where its top left corner is, where its sides go from there, along its top and down, its color,
-- and the one it is mixed with. The middle of the cell is at 0, 0, and y goes up.
export type Piece = {
	region: Region,
	x: number,
	y: number,
	acrossX: number,
	acrossY: number,
	downX: number,
	downY: number,
	color: number,
	mix: number,
}
-- What a sheet is once it can be shown: the region of each cell, in their order, how far a cell goes to each side of its middle, how far from
-- there anything is that was painted, however a cell is turned, and how many pixels it has of ALL (free).
export type Sheet = { regions: { any }, reach: number, radius: number, pixels: number }

-- What lies over all else in the cells, and how far from the middle of each, by its number.
-- under: what lies under all else there, painted once too.
export type Top = { pieces: { Piece }, under: { Piece }, xs: { [number]: number }, ys: { [number]: number } }

-- What asks for a sheet has of it: the sheet once it is there, what it takes of ALL, how many sprites each unit saves with it, how many units
-- the last picture had and which one that was, and whether it was asked for.
export type Asked = {
	sheet: Sheet?,
	pixels: number,
	saves: number,
	last: number,
	picture: number,
	asked: boolean,
	drawn: number,
	-- Its place among those that are painted before they are seen, until they are, and the picture in which it was last said to be coming.
	early: number?,
	wanted: number,
}

export type Sheets = typeof(setmetatable(
	{} :: { read: Read, make: Make, pixels: number, list: any, kept: { Asked }, picture: number },
	Sheets
))

function Sheets.new(read: Read, make: Make): Sheets
	return setmetatable({
		read = read,
		make = make,
		pixels = 0,
		-- What is drawn, to be looked at.
		list = DrawList.new(64),
		-- All that have a part of the pixels, and which picture this is.
		kept = {},
		picture = 0,
	}, Sheets)
end

-- What a sheet is worth now: how many sprites fewer the last picture would have had with it. What nobody has seen yet comes after all of
-- those, in its order.
function Sheets.worth(self: Sheets, asked: Asked): number
	if asked.last > 0 and self.picture - asked.picture <= LATELY then
		return asked.last * asked.saves
	end
	return -(asked.early or 0)
end

-- Gives back what a sheet had of ALL.
function Sheets.free(self: Sheets, asked: Asked)
	self.pixels -= asked.pixels
	asked.pixels = 0
	local at = table.find(self.kept, asked)
	if at ~= nil then
		table.remove(self.kept, at)
	end
end

-- Lets those go that were not seen for longest, until there is room for so many pixels. Whether there is.
local function room(self: Sheets, count: number, most: number): boolean
	while self.pixels + count > most do
		local oldest, seen = nil :: number?, self.picture - UNSEEN
		for i, asked in self.kept do
			local picture = max(asked.picture, asked.wanted)
			if asked.sheet ~= nil and picture < seen then
				oldest, seen = i, picture
			end
		end
		if oldest == nil then
			return false
		end
		local asked = self.kept[oldest]
		asked.sheet, asked.asked, asked.drawn = nil, false, 0
		self:free(asked)
	end
	return true
end

-- What a list has, the first the furthest below, or nil if a cell can't have it: something without a sprite, or a quad that is no rectangle.
local function piecesOf(list: any): { Piece }?
	local pieces: { Piece } = {}
	for i = 0, list.count - 1 do
		local kind = list:kind(i)
		if (kind ~= list.SPRITE and kind ~= list.QUAD) or list:source(i) == nil then
			return nil
		end
		-- Bottom left, top left, top right, bottom right.
		local x0, y0 = list:corner(i, 0)
		local x1, y1, color, u, v = list:corner(i, 1)
		local x2, y2 = list:corner(i, 2)
		local x3, y3, _, u2, v2 = list:corner(i, 3)
		if abs(x0 + x2 - x1 - x3) > 0.01 or abs(y0 + y2 - y1 - y3) > 0.01 or (x0 + y0 + x2 + y2) * 0 ~= 0 then
			return nil
		end
		table.insert(pieces, {
			region = { texture = list:source(i), u = u, v = v, u2 = u2, v2 = v2 },
			x = x1,
			y = y1,
			acrossX = x2 - x1,
			acrossY = y2 - y1,
			downX = x0 - x1,
			downY = y0 - y1,
			color = color,
			mix = list:mixColor(i),
		})
	end
	return pieces
end

-- What `draw` draws around 0, 0, for a cell, or nil if none can have it.
function Sheets.draw(self: Sheets, draw: () -> ()): { Piece }?
	local list, before = self.list, Core.batch
	list:begin()
	Core.batch = list
	local ok, fault = pcall(draw :: any)
	Core.batch = before
	list:finish()
	if not ok then
		error(fault, 0)
	end
	return piecesOf(list)
end

-- A pixel whose alpha is 1 or more, and one that hides what is under it.
local SEEN, FULL = 0x1000000, 0xff000000
local HALF = vector.create(0.5, 0.5, 0.5)

-- Of a sprite whose pixels are asked for in four places each: its colors by how clear they are, and their alphas, from 1.
type Decoded = { colors: { vector }, alphas: { number } }
local function decoded(pixels: Pixels): Decoded
	local data, count = pixels.data, pixels.width * pixels.height
	local colors, alphas = table.create(count, vector.zero), table.create(count, 0)
	for i = 1, count do
		local pixel = readu32(data, i * 4 - 4)
		if pixel >= SEEN then
			local alpha = pixel // SEEN
			colors[i] = vector.create(pixel % 256, pixel // 256 % 256, pixel // 65536 % 256) * alpha
			alphas[i] = alpha
		end
	end
	return { colors = colors, alphas = alphas }
end

-- The first and the last column of each row of a cell that may have something, from 1, by the row's number.
type Spans = { low: { number }, high: { number } }

-- Puts a sprite under what a cell has already, whose middle is at middleX, middleY of the image. The cell goes `half` pixels to each side.
-- A sheet has a million pixels, so what most of them need comes first: nothing where something hides them or the sprite is clear, and the
-- sprite's own pixel where there is nothing yet. `turned` keeps what decoded made, and `spans` where it was. empty: nothing was painted into the cell yet.
local function paint(
	into: buffer,
	wide: number,
	middleX: number,
	middleY: number,
	half: number,
	sharp: number,
	piece: Piece,
	pixels: Pixels,
	turned: { [Pixels]: Decoded },
	empty: boolean,
	spans: Spans?
)
	local data, columns, rows = pixels.data, pixels.width, pixels.height
	-- In pixels of the image, whose y goes down.
	local ax, ay, dx, dy = piece.acrossX * sharp, -piece.acrossY * sharp, piece.downX * sharp, -piece.downY * sharp
	local size = ax * dy - ay * dx
	if abs(size) < 0.01 then
		return
	end
	local left, top = piece.x * sharp, -piece.y * sharp
	local color, mix = piece.color, piece.mix
	local tint = vector.create(color % 256, color // 256 % 256, color // 65536 % 256) / 255
	-- Of an alpha from 0 to 255.
	local colorA = min(1, color // SEEN / 254) / 255
	-- As upstream's shader: v_color * mix(c, v_mix_color, its alpha).
	local much = min(1, mix // SEEN / 254)
	local mixed = vector.create(mix % 256, mix // 256 % 256, mix // 65536 % 256) * tint * much
	tint *= 1 - much
	-- Whether it is one color all over, as a shadow or a mask is, and what that is as a pixel without its alpha.
	local flat = tint == vector.zero
	local solid = (mixed.x + 0.5) // 1 + (mixed.y + 0.5) // 1 * 256 + (mixed.z + 0.5) // 1 * 65536
	local plain = tint == vector.one and colorA == 1 / 255

	local fromX, toX = left + min(0, ax) + min(0, dx), left + max(0, ax) + max(0, dx)
	local fromY, toY = top + min(0, ay) + min(0, dy), top + max(0, ay) + max(0, dy)
	local x1, x2 = max(-half, floor(fromX)), min(half - 1, ceil(toX) - 1)
	local y1, y2 = max(-half, floor(fromY)), min(half - 1, ceil(toY) - 1)

	-- An upright one has a pixel of its own for each of the cell's, and where that is goes by the column and by the row alone. Of a turned one
	-- four places of each are asked.
	local along = abs(ay) < 1e-3 and abs(dx) < 1e-3
	local upright = along or (abs(ax) < 1e-3 and abs(dy) < 1e-3)
	local places: { number } = {}
	local colors: { vector }, alphas: { number } = {}, {}
	if upright then
		local first, last = nil :: number?, x1 - 1
		for x = x1, x2 do
			local px = x + 0.5 - left
			local place = if along then px * dy / size * columns else -px * ay / size * rows
			if place >= 0 and place < (if along then columns else rows) then
				first, last = first or x, x
				places[x - (first :: number) + 1] = place // 1 * (if along then 4 else columns * 4)
			end
		end
		x1, x2 = first or x1, last
	else
		local known = turned[pixels]
		if known == nil then
			known = decoded(pixels)
			turned[pixels] = known
		end
		colors, alphas = known.colors, known.alphas
	end

	-- The row of the sprite that the last row of the cell had.
	local before = -1
	for y = y1, y2 do
		if y % 8 == 0 then
			-- A large one takes longer than a frame has for it.
			Threads.rest()
		end
		local at = ((y + middleY) * wide + x1 + middleX) * 4
		if upright then
			local py = y + 0.5 - top
			local place = if along then py * ax / size * rows else -py * dx / size * columns
			if place < 0 or place >= (if along then rows else columns) then
				continue
			end
			local from = place // 1 * (if along then columns * 4 else 4)
			if empty and from == before and spans == nil then
				-- A shadow is a small sprite drawn large, so some rows have the same.
				buffer.copy(into, at, into, at - wide * 4, (x2 - x1 + 1) * 4)
				continue
			end
			before = from
			if spans ~= nil then
				local row = y + half + 1
				spans.low[row], spans.high[row] =
					min(spans.low[row], x1 + half + 1), max(spans.high[row], x2 + half + 1)
			end
			for i = 1, x2 - x1 + 1 do
				local old = readu32(into, at)
				if old < FULL then
					local pixel = readu32(data, from + places[i])
					if pixel >= SEEN then
						if old ~= 0 then
							-- What is over it hides a part of it.
							local over = old // SEEN / 255
							local under = pixel // SEEN * colorA * (1 - over)
							local alpha = over + under
							local part = under / alpha
							local own = if flat
								then mixed
								else vector.create(pixel % 256, pixel // 256 % 256, pixel // 65536 % 256) * tint + mixed
							local all = vector.create(old % 256, old // 256 % 256, old // 65536 % 256) * (1 - part)
								+ own * part
								+ HALF
							writeu32(
								into,
								at,
								all.x // 1 + all.y // 1 * 256 + all.z // 1 * 65536 + (alpha * 255 + 0.5) // 1 * SEEN
							)
						elseif plain then
							writeu32(into, at, pixel)
						else
							local own = solid
							if not flat then
								local all = vector.create(pixel % 256, pixel // 256 % 256, pixel // 65536 % 256) * tint
									+ mixed
									+ HALF
								own = all.x // 1 + all.y // 1 * 256 + all.z // 1 * 65536
							end
							writeu32(into, at, own + (pixel // SEEN * colorA * 255 + 0.5) // 1 * SEEN)
						end
					end
				end
				at += 4
			end
			continue
		end

		-- Where the row is within the sprite: a leg lies askew in a box that is mostly clear. A pixel's places are within half a one of its middle.
		local first, last = x1, x2
		local middle = y + 0.5 - top
		for side = 1, 2 do
			-- As the places below: how far it is across the sprite or down it goes by step for each pixel.
			local step = (if side == 1 then dy else -ay) / size
			local start = (if side == 1 then -middle * dx else middle * ax) / size
			local slack = (abs(dy) + abs(dx) + abs(ay) + abs(ax)) / abs(size) / 2
			if abs(step) > 1e-9 then
				local one, other = (-slack - start) / step + left - 0.5, (1 + slack - start) / step + left - 0.5
				first, last = max(first, floor(min(one, other))), min(last, ceil(max(one, other)))
			elseif start < -slack or start > 1 + slack then
				last = first - 1
			end
		end
		at += (first - x1) * 4
		if spans ~= nil and first <= last then
			local row = y + half + 1
			spans.low[row], spans.high[row] =
				min(spans.low[row], first + half + 1), max(spans.high[row], last + half + 1)
		end
		-- The column and the row of the sprite for the first of a pixel's four places, how far on the next pixel's are, and the other places'.
		local px, py = 0.25 - left, y + 0.25 - top
		local column, row = (px * dy - py * dx) / size * columns, (py * ax - px * ay) / size * rows
		local columnStep, rowStep = dy / size * columns, -ay / size * rows
		local columnDown, rowDown = -dx / size * columns / 2, ax / size * rows / 2
		for x = first, last do
			local old = readu32(into, at)
			if old < FULL then
				local sum, alpha = vector.zero, 0
				local c, d = column + x * columnStep, row + x * rowStep
				if c >= 0 and d >= 0 and c < columns and d < rows then
					local i = d // 1 * columns + c // 1 + 1
					sum, alpha = colors[i], alphas[i]
				end
				c += columnStep / 2
				d += rowStep / 2
				if c >= 0 and d >= 0 and c < columns and d < rows then
					local i = d // 1 * columns + c // 1 + 1
					sum += colors[i]
					alpha += alphas[i]
				end
				c += columnDown
				d += rowDown
				if c >= 0 and d >= 0 and c < columns and d < rows then
					local i = d // 1 * columns + c // 1 + 1
					sum += colors[i]
					alpha += alphas[i]
				end
				c -= columnStep / 2
				d -= rowStep / 2
				if c >= 0 and d >= 0 and c < columns and d < rows then
					local i = d // 1 * columns + c // 1 + 1
					sum += colors[i]
					alpha += alphas[i]
				end
				if alpha > 0 then
					local own = sum / alpha * tint + mixed
					alpha *= colorA / 4
					if old ~= 0 then
						local over = old // SEEN / 255
						local under = alpha * (1 - over)
						alpha = over + under
						local part = under / alpha
						own = vector.create(old % 256, old // 256 % 256, old // 65536 % 256) * (1 - part) + own * part
					end
					own += HALF
					writeu32(
						into,
						at,
						own.x // 1 + own.y // 1 * 256 + own.z // 1 * 65536 + (alpha * 255 + 0.5) // 1 * SEEN
					)
				end
			end
			at += 4
		end
	end
end

-- Makes a cell a mask: it is white, and as clear as it was dark. So what was painted black takes away from what is white under it.
local function unmask(pixels: buffer, wide: number, x: number, y: number, side: number)
	for row = y, y + side - 1 do
		if row % 8 == 0 then
			Threads.rest()
		end
		for at = (row * wide + x) * 4, (row * wide + x + side - 1) * 4, 4 do
			local pixel = readu32(pixels, at)
			writeu32(pixels, at, 0xffffff + (pixel // SEEN * (pixel % 256) / 255 + 0.5) // 1 * SEEN)
		end
	end
end

-- Copies a cell of its own to where another one's top left pixel is, so many pixels to the right and down of its place there.
local function copy(
	into: buffer,
	wide: number,
	x: number,
	y: number,
	from: buffer,
	side: number,
	dx: number,
	dy: number
)
	local count = (side - abs(dx)) * 4
	for row = max(0, dy), side - 1 + min(0, dy) do
		buffer.copy(into, ((y + row) * wide + x + max(0, dx)) * 4, from, ((row - dy) * side + max(0, -dx)) * 4, count)
	end
end

-- The same, but under what is there, which is within spans.
local function slip(
	into: buffer,
	wide: number,
	x: number,
	y: number,
	from: buffer,
	side: number,
	dx: number,
	dy: number,
	spans: Spans
)
	local left, right = max(0, dx), side - 1 + min(0, dx)
	for row = max(0, dy), side - 1 + min(0, dy) do
		local to, own = ((y + row) * wide + x) * 4, ((row - dy) * side - dx) * 4
		local low, high = max(spans.low[row + 1] - 1, left), min(spans.high[row + 1] - 1, right)
		if low > high then
			buffer.copy(into, to + left * 4, from, own + left * 4, (right - left + 1) * 4)
			continue
		end
		if low > left then
			buffer.copy(into, to + left * 4, from, own + left * 4, (low - left) * 4)
		end
		if high < right then
			buffer.copy(into, to + (high + 1) * 4, from, own + (high + 1) * 4, (right - high) * 4)
		end
		for at = low * 4, high * 4, 4 do
			local old = readu32(into, to + at)
			if old < FULL then
				local pixel = readu32(from, own + at)
				if old == 0 then
					writeu32(into, to + at, pixel)
				elseif pixel >= SEEN then
					local over = old // SEEN / 255
					local under = pixel // SEEN / 255 * (1 - over)
					local alpha = over + under
					local part = under / alpha
					local all = vector.create(old % 256, old // 256 % 256, old // 65536 % 256) * (1 - part)
						+ vector.create(pixel % 256, pixel // 256 % 256, pixel // 65536 % 256) * part
						+ HALF
					writeu32(
						into,
						to + at,
						all.x // 1 + all.y // 1 * 256 + all.z // 1 * 65536 + (alpha * 255 + 0.5) // 1 * SEEN
					)
				end
			end
		end
	end
end

-- How far from the middle of a cell anything can be at most that is within spans.
local function reached(spans: Spans, side: number): number
	local half, far = side / 2, 0
	for row = 1, side do
		local low, high = spans.low[row], spans.high[row]
		if low <= high then
			far = max(far, max(half - low + 1, high - half) ^ 2 + max(half - row + 1, row - half) ^ 2)
		end
	end
	return math.sqrt(far)
end

-- How far from the middle of a cell whose top left pixel is at x, y anything is that isn't clear, in pixels.
local function radiusOf(pixels: buffer, wide: number, x: number, y: number, side: number): number
	local half, far = side / 2, 0
	for row = 0, side - 1 do
		local down = max(half - row, row + 1 - half)
		local at = ((y + row) * wide + x) * 4 + 3
		-- From each side to the first that has something, or to where nothing is further out than what was found.
		local least = floor(half - math.sqrt(max(0, far - down * down)))
		for column = 0, min(least, side) - 1 do
			if readu8(pixels, at + column * 4) > 0 then
				far = max(far, (half - column) ^ 2 + down * down)
				break
			end
		end
		least = floor(half - math.sqrt(max(0, far - down * down)))
		for column = side - 1, side - min(least, side), -1 do
			if readu8(pixels, at + column * 4) > 0 then
				far = max(far, (column + 1 - half) ^ 2 + down * down)
				break
			end
		end
	end
	return math.sqrt(far)
end

-- A name for the pixels of a region.
local function keyOf(region: Region): string
	return `{region.texture.name}\0{region.u}\0{region.v}\0{region.u2}\0{region.v2}`
end

-- How many cells of so many pixels to a side go in a row for the smallest image of so many, and in how many rows. Nil if none can have them.
local function layout(side: number, cells: number): (number?, number)
	local most, across, rows = LARGEST // side, nil :: number?, 0
	for n = min(most, cells), 1, -1 do
		local high = ceil(cells / n)
		if high <= most and (across == nil or n * high < across * rows) then
			across, rows = n, high
		end
	end
	return across, rows
end

-- Paints cells into an image, and gives `asked` the sheet once it can be shown. What that needs is taken from ALL at once. There is no sheet if
-- a cell would go further than `furthest`, or it would be too large. `masks` are those that are masks (unmask), by their numbers.
-- sharpest: how many pixels a unit has at most, if that is less than SHARPEST. top: what lies over all else in every cell that has a place for it.
function Sheets.bake(
	self: Sheets,
	cells: { { Piece } },
	furthest: number,
	name: string,
	asked: Asked,
	masks: { [number]: boolean }?,
	sharpest: number?,
	top: Top?
)
	local reach = 0
	if top ~= nil then
		local far = 0
		local all = table.clone(top.pieces)
		table.move(top.under, 1, #top.under, #all + 1, all)
		for _, piece in all do
			for _, x in { 0, piece.acrossX, piece.downX, piece.acrossX + piece.downX } do
				far = max(far, abs(piece.x + x))
			end
			for _, y in { 0, piece.acrossY, piece.downY, piece.acrossY + piece.downY } do
				far = max(far, abs(piece.y + y))
			end
		end
		for n, x in top.xs do
			reach = max(reach, far + max(abs(x), abs(top.ys[n])))
		end
	end
	for _, pieces in cells do
		for _, piece in pieces do
			for _, x in
				{ piece.x, piece.x + piece.acrossX, piece.x + piece.downX, piece.x + piece.acrossX + piece.downX }
			do
				reach = max(reach, abs(x))
			end
			for _, y in
				{ piece.y, piece.y + piece.acrossY, piece.y + piece.downY, piece.y + piece.acrossY + piece.downY }
			do
				reach = max(reach, abs(y))
			end
		end
	end
	local side, across, rows, sharp = 0, nil :: number?, 0, sharpest or SHARPEST
	while across == nil do
		if sharp < LEAST then
			return
		end
		-- A clear pixel around it, for its edge to be mixed with.
		side = ceil(reach * sharp + 1) * 2
		across, rows = layout(side, #cells)
		if across == nil then
			sharp -= 1
		end
	end
	local columns = across :: number
	local wide, high = side * columns, side * rows
	local count = wide * high
	if reach > furthest then
		return
	elseif not room(self, count, if asked.early ~= nil then EARLY else ALL) then
		-- One that was to be early can still come once it is seen, and any once others have gone.
		asked.asked, asked.drawn = false, if asked.early ~= nil then 0 else -LATER
		return
	end
	self.pixels += count
	asked.pixels = count
	table.insert(self.kept, asked)

	local known: { [string]: Pixels }, wanted, list = {}, 0, {}
	local seen: { [string]: boolean } = {}
	for n = 1, #cells + 2 do
		local pieces: { Piece } = {}
		if n <= #cells then
			pieces = cells[n]
		elseif top ~= nil then
			pieces = if n == #cells + 1 then top.pieces else top.under
		end
		for _, piece in pieces do
			local key = keyOf(piece.region)
			if not seen[key] then
				seen[key] = true
				wanted += 1
				table.insert(list, { key = key, region = piece.region })
			end
		end
	end
	local function all()
		local pixels = buffer.create(count * 4)
		local texture = { name = name, width = wide, height = high, object = nil :: any }
		local regions, radius = {}, 0
		local turned: { [Pixels]: Decoded } = {}
		-- Those are painted once, and copied to the nearest pixel.
		local function once(pieces: { Piece }): (buffer, Spans)
			local one, spans =
				buffer.create(side * side * 4), { low = table.create(side, side + 1), high = table.create(side, 0) }
			for i = #pieces, 1, -1 do
				local own = known[keyOf(pieces[i].region)]
				paint(one, side, side / 2, side / 2, side / 2, sharp, pieces[i], own, turned, i == #pieces, spans)
			end
			return one, spans
		end
		local over: buffer?, under: buffer?, overSpans: Spans?, underFar = nil, nil, nil, 0
		if top ~= nil then
			local spans
			over, overSpans = once(top.pieces)
			under, spans = once(top.under)
			underFar = reached(spans, side)
		end
		for n, pieces in cells do
			local x, y = (n - 1) % columns * side, (n - 1) // columns * side
			local spans: Spans?, dx, dy = nil, 0, 0
			if top ~= nil and top.xs[n] ~= nil and overSpans ~= nil then
				dx, dy = floor(top.xs[n] * sharp + 0.5), floor(-top.ys[n] * sharp + 0.5)
				copy(pixels, wide, x, y, over :: buffer, side, dx, dy)
				local own = { low = table.create(side, side + 1), high = table.create(side, 0) }
				for row = max(1, 1 + dy), min(side, side + dy) do
					local first, last = overSpans.low[row - dy], overSpans.high[row - dy]
					if first <= last then
						own.low[row], own.high[row] = max(1, first + dx), min(side, last + dx)
					end
				end
				spans = own
			end
			for i = #pieces, 1, -1 do
				paint(
					pixels,
					wide,
					x + side / 2,
					y + side / 2,
					side / 2,
					sharp,
					pieces[i],
					known[keyOf(pieces[i].region)],
					turned,
					i == #pieces and spans == nil,
					spans
				)
			end
			if spans ~= nil then
				radius = max(radius, reached(spans, side), underFar + abs(dx) + abs(dy))
				slip(pixels, wide, x, y, under :: buffer, side, dx, dy, spans)
			elseif masks ~= nil and masks[n] then
				unmask(pixels, wide, x, y, side)
			else
				radius = max(radius, radiusOf(pixels, wide, x, y, side))
			end
			regions[n] = {
				texture = texture,
				u = Num.f32(x / wide),
				v = Num.f32(y / high),
				u2 = Num.f32((x + side) / wide),
				v2 = Num.f32((y + side) / high),
			}
		end
		self.make(wide, high, pixels, function(object: any)
			texture.object = object
			if asked.pixels > 0 then
				asked.sheet = { regions = regions, reach = side / 2 / sharp, radius = radius / sharp, pixels = count }
			end
		end)
	end
	for _, one in list do
		self.read(one.region, function(pixels: Pixels?)
			if pixels == nil then
				-- There is none, for good.
				return
			end
			known[one.key] = pixels
			wanted -= 1
			if wanted == 0 then
				Threads.beside(all, Sheets.SHARE, function(): number
					return self:worth(asked)
				end)
			end
		end)
	end
end

return Sheets
