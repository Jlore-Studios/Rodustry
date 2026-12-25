--!strict
-- Rodustry: original file (GPL-3.0).
-- Sheets of what upstream draws again and again, for what shows it as one sprite: Strides. What a cell has is drawn by upstream's own methods
-- into a draw list (draw), and those sprites are painted into an image, a cell for each of several looks (bake).
--
-- It takes some hundredths of a second, so whoever asks does it beside the frames (Threads.beside). The host gives the pixels of sprites and
-- makes the image. All sheets together have so many pixels at most (ALL).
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
-- What a sheet may take of each frame while it is made, in seconds.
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

export type Sheets = typeof(setmetatable({} :: { read: Read, make: Make, pixels: number, list: any }, Sheets))

function Sheets.new(read: Read, make: Make): Sheets
	return setmetatable({
		read = read,
		make = make,
		pixels = 0,
		-- What is drawn, to be looked at.
		list = DrawList.new(64),
	}, Sheets)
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

-- Puts a sprite under what a cell has already, whose middle is at middleX, middleY of the image. The cell goes `half` pixels to each side.
local function paint(
	into: buffer,
	wide: number,
	middleX: number,
	middleY: number,
	half: number,
	sharp: number,
	piece: Piece,
	pixels: Pixels
)
	local data, columns, rows = pixels.data, pixels.width, pixels.height
	-- In pixels of the image, whose y goes down.
	local ax, ay, dx, dy = piece.acrossX * sharp, -piece.acrossY * sharp, piece.downX * sharp, -piece.downY * sharp
	local size = ax * dy - ay * dx
	if abs(size) < 0.01 then
		return
	end
	local left, top = piece.x * sharp, -piece.y * sharp
	-- An upright one has a pixel of its own for each of the cell's. Of a turned one four places of each are asked.
	local fine = if (abs(ay) < 1e-3 and abs(dx) < 1e-3) or (abs(ax) < 1e-3 and abs(dy) < 1e-3) then 1 else 2
	local color, mix = piece.color, piece.mix
	local colorR, colorG = bit32.band(color, 0xff) / 255, bit32.extract(color, 8, 8) / 255
	local colorB, colorA = bit32.extract(color, 16, 8) / 255, min(1, bit32.rshift(color, 24) / 254) / 255
	local mixed = min(1, bit32.rshift(mix, 24) / 254)
	-- As upstream's shader: v_color * mix(c, v_mix_color, its alpha).
	local mixR, mixG = bit32.band(mix, 0xff) * mixed * colorR, bit32.extract(mix, 8, 8) * mixed * colorG
	local mixB, rest = bit32.extract(mix, 16, 8) * mixed * colorB, 1 - mixed
	local fromX, toX = left + min(0, ax) + min(0, dx), left + max(0, ax) + max(0, dx)
	local fromY, toY = top + min(0, ay) + min(0, dy), top + max(0, ay) + max(0, dy)
	for y = max(-half, floor(fromY)), min(half - 1, ceil(toY) - 1) do
		if y % 8 == 0 then
			-- A large one takes longer than a frame has for it.
			Threads.rest()
		end
		for x = max(-half, floor(fromX)), min(half - 1, ceil(toX) - 1) do
			local at = ((y + middleY) * wide + x + middleX) * 4
			local has = readu8(into, at + 3)
			if has == 255 then
				continue
			end
			local r, g, b, alpha = 0, 0, 0, 0
			for n = 0, fine * fine - 1 do
				local px, py = x + (n % fine + 0.5) / fine - left, y + (n // fine + 0.5) / fine - top
				local column, row = (px * dy - py * dx) / size * columns, (py * ax - px * ay) / size * rows
				if column < 0 or row < 0 or column >= columns or row >= rows then
					continue
				end
				local pixel = readu32(data, (floor(row) * columns + floor(column)) * 4)
				local part = bit32.rshift(pixel, 24) * colorA
				alpha += part
				r += bit32.band(pixel, 0xff) * part
				g += bit32.extract(pixel, 8, 8) * part
				b += bit32.extract(pixel, 16, 8) * part
			end
			if alpha <= 0 then
				continue
			end
			r = r / alpha * colorR * rest + mixR
			g = g / alpha * colorG * rest + mixG
			b = b / alpha * colorB * rest + mixB
			alpha /= fine * fine
			if has > 0 then
				-- What is over it hides a part of it.
				local over = has / 255
				local under = alpha * (1 - over)
				alpha = over + under
				local old, part = readu32(into, at), under / alpha
				r = bit32.band(old, 0xff) * (1 - part) + r * part
				g = bit32.extract(old, 8, 8) * (1 - part) + g * part
				b = bit32.extract(old, 16, 8) * (1 - part) + b * part
			end
			writeu32(
				into,
				at,
				bit32.bor(
					floor(r + 0.5),
					bit32.lshift(floor(g + 0.5), 8),
					bit32.lshift(floor(b + 0.5), 16),
					bit32.lshift(floor(alpha * 255 + 0.5), 24)
				)
			)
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
			local alpha = floor(bit32.rshift(pixel, 24) * bit32.band(pixel, 0xff) / 255 + 0.5)
			writeu32(pixels, at, bit32.bor(0xffffff, bit32.lshift(alpha, 24)))
		end
	end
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

-- Paints cells into an image. `ready` is told the sheet once it can be shown. What that needs is taken from ALL at once: how much that is, or nil
-- if there is no sheet of that, since a cell would go further than `furthest`, or it would be too large. `masks` are those that are masks
-- (unmask), by their numbers.
function Sheets.bake(
	self: Sheets,
	cells: { { Piece } },
	furthest: number,
	name: string,
	ready: (Sheet) -> (),
	masks: { [number]: boolean }?
): number?
	local reach = 0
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
	local side, across, rows, sharp = 0, nil :: number?, 0, SHARPEST
	while across == nil do
		if sharp < LEAST then
			return nil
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
	if reach > furthest or self.pixels + count > ALL then
		return nil
	end
	self.pixels += count

	local known: { [string]: Pixels }, wanted, list = {}, 0, {}
	local seen: { [string]: boolean } = {}
	for _, pieces in cells do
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
		for n, pieces in cells do
			local x, y = (n - 1) % columns * side, (n - 1) // columns * side
			for i = #pieces, 1, -1 do
				paint(
					pixels,
					wide,
					x + side / 2,
					y + side / 2,
					side / 2,
					sharp,
					pieces[i],
					known[keyOf(pieces[i].region)]
				)
			end
			if masks ~= nil and masks[n] then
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
			ready({ regions = regions, reach = side / 2 / sharp, radius = radius / sharp, pixels = count })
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
				Threads.beside(all, Sheets.SHARE)
			end
		end)
	end
	return count
end

-- Gives back what a sheet had of ALL.
function Sheets.free(self: Sheets, pixels: number)
	self.pixels -= pixels
end

return Sheets
