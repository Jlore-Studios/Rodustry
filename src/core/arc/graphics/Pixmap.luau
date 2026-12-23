--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/Pixmap.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: a buffer of pixels, never native memory; images are read by PixmapIO's PngReader.

-- A Pixmap represents an image in memory. It has a width and height expressed in pixels, with each pixel being stored
-- in RGBA8888 format. Coordinates of pixels are specified with respect to the top left corner of the image, with the
-- x-axis pointing to the right and the y-axis pointing downwards.
-- The draw method will scale and stretch the source image to a target image. There either nearest neighbour or bilinear
-- filtering can be used.
-- @author badlogicgames@gmail.com
--
-- The translation:
--   - pixels is a buffer of 4 bytes a pixel, r first, as Java's ByteBuffer is. Upstream's is native memory where its
--     natives are loaded, as in the game: dispose() frees it, and a pixmap so disposed is isDisposed(). Here dispose()
--     drops the pixels, so a read after it errors.
--   - Upstream reads an image with stb_image, and with its own PngReader where it has no natives. Here it is always
--     PngReader, which reads PNGs with 8 bits a channel, or with a palette of 4 or 8, and errors on the rest: other
--     PNGs, JPEGs and bitmaps.
--   - new(width, height), new(encoded, offset?, length?) with an image file's bytes in a buffer, new(path) and new(file)
--     are one new. Pixmap(ByteBuffer, width, height) is newByteBuffer: the buffer is the pixels, and dispose() leaves it.
--   - A color is an int (signed, as Java's) or a Color, which fill, outline and set tell apart.
--   - Every draw(...) is one method, by how many arguments there are and their classes. Its comment lists them.
--   - in(x, y) is inInt, a keyword's rename, and the static empty(color) is emptyInt.
--   - getGLFormat and its kin, and the enum Format, are for the renderer's Gl.
local Core = require("../Core")
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")

local band, bor, lshift, rshift, byteswap = bit32.band, bit32.bor, bit32.lshift, bit32.rshift, bit32.byteswap
local readu8, readu32, writeu32 = buffer.readu8, buffer.readu32, buffer.writeu32
local f32, idiv, int32, toInt = Num.f32, Num.idiv, Num.int32, Num.toInt

local Pixmap = {}
Pixmap.__index = Pixmap

type Fields = {
	-- Size of the pixmap. Do not modify unless you know what you are doing.
	width: number,
	height: number,
	-- Internal data, arranged as RGBA with 1 byte per component.
	pixels: buffer,
	-- 0 once disposed, 1 where dispose() frees the pixels, and -1 where they are someone else's buffer.
	handle: number,
}
export type Pixmap = typeof(setmetatable({} :: Fields, Pixmap))

-- An int, or a Color's.
local function rgba(color: any): number
	return if type(color) == "number" then color else color:rgba()
end

-- ByteBuffer.getInt and putInt, which are big-endian.
local function getInt(pixels: buffer, at: number): number
	local value = byteswap(readu32(pixels, at))
	return if value >= 0x80000000 then value - 0x100000000 else value
end

local function putInt(pixels: buffer, at: number, color: number)
	writeu32(pixels, at, byteswap(color))
end

-- Java's load(byte[], offset, len, file).
local function load(self: any, encoded: buffer, offset: number, length: number, file: string?)
	-- PixmapIO makes pixmaps, so it is required once one is read.
	local PngReader = (require :: any)("./PixmapIO").PngReader
	local ByteArrayInputStream = (require :: any)("../../java/ByteArrayInputStream")
	local reader = PngReader.new()
	local ok, result = pcall(function()
		return reader:read(ByteArrayInputStream.new(encoded, offset, length))
	end)
	if not ok then
		local where = if file == nil then "" else ` ({file})`
		local Throwable = (require :: any)("../../java/Throwable")
		error(Throwable.new("arc.util.ArcRuntimeException", `Failed to load PNG data{where}`, Throwable.of(result)), 0)
	end
	self.pixels = result
	self.width = reader.width
	self.height = reader.height
end

-- new(width, height): a clear one. new(encoded, offset?, length?): an encoded image's, a buffer. new(path): the file
-- there, an internal one where there is Core.files. new(file): an Fi's.
function Pixmap.new(from: any, a: number?, b: number?): Pixmap
	local self = setmetatable({ width = 0, height = 0, pixels = nil :: any, handle = 1 } :: Fields, Pixmap)
	if type(from) == "number" then
		local width, height = from :: number, a :: number
		if width * height < 0 then
			error(`IllegalArgumentException: capacity < 0: ({width * height * 4} < 0)`, 0)
		end
		self.width = width
		self.height = height
		self.pixels = buffer.create(width * height * 4)
	elseif type(from) == "buffer" then
		load(self, from, a or 0, b or buffer.len(from), nil)
	else
		local file = from
		if type(from) == "string" then
			local files = (Core :: any).files
			file = if files == nil then (require :: any)("../files/Fi").get(from) else files:internal(from)
		end
		local bytes = file:readBytes()
		load(self, bytes, 0, buffer.len(bytes), file:toString())
	end
	return self
end

-- Pixmap(ByteBuffer, width, height): the buffer's pixels, which are not copied.
function Pixmap.newByteBuffer(pixels: buffer, width: number, height: number): Pixmap
	return setmetatable({ width = width, height = height, pixels = pixels, handle = -1 } :: Fields, Pixmap)
end

-- Whether x is a Pixmap.
function Pixmap.instanceOf(x: any): boolean
	return getmetatable(x) == Pixmap
end

-- Returns a newly allocated copy with the same pixels.
function Pixmap.copy(self: Pixmap): Pixmap
	local out = Pixmap.new(self.width, self.height)
	buffer.copy(out.pixels, 0, self.pixels)
	return out
end

-- Iterates through every position in this Pixmap.
function Pixmap.each(self: Pixmap, cons: (x: number, y: number) -> ())
	for y = 0, self.height - 1 do
		for x = 0, self.width - 1 do
			cons(x, y)
		end
	end
end

function Pixmap.replace(self: Pixmap, func: (color: number) -> number)
	for y = 0, self.height - 1 do
		for x = 0, self.width - 1 do
			self:setRaw(x, y, func(self:getRaw(x, y)))
		end
	end
end

-- Fills the complete bitmap with the specified color.
function Pixmap.fill(self: Pixmap, color: any)
	local value = byteswap(rgba(color))
	local pixels = self.pixels
	for i = 0, self.width * self.height * 4 - 4, 4 do
		writeu32(pixels, i, value)
	end
end

-- Java's in(x, y): returns whether this point is in the pixmap.
function Pixmap.inInt(self: Pixmap, x: number, y: number): boolean
	return x >= 0 and y >= 0 and x < self.width and y < self.height
end

function Pixmap.crop(self: Pixmap, x: number, y: number, width: number, height: number): Pixmap
	if self:isDisposed() then
		error("IllegalStateException: input is disposed.", 2)
	end
	local pixmap = Pixmap.new(width, height)
	pixmap:draw(self, 0, 0, x, y, width, height)
	return pixmap
end

-- Returns a newly allocated pixmap, flipped vertically.
function Pixmap.flipY(self: Pixmap): Pixmap
	local copy = Pixmap.new(self.width, self.height)
	local line = self.width * 4
	for y = 0, self.height - 1 do
		buffer.copy(copy.pixels, (self.height - 1 - y) * line, self.pixels, y * line, line)
	end
	return copy
end

-- Returns a newly allocated pixmap, flipped horizontally.
function Pixmap.flipX(self: Pixmap): Pixmap
	local copy = Pixmap.new(self.width, self.height)
	for y = 0, self.height - 1 do
		for x = 0, self.width - 1 do
			copy:setRaw(self.width - 1 - x, y, self:getRaw(x, y))
		end
	end
	return copy
end

-- Returns a newly allocated pixmap with the specified outline.
function Pixmap.outline(self: Pixmap, color: any, radius: number): Pixmap
	local value = rgba(color)
	local pixmap = self:copy()

	-- Whether a pixel within the radius isn't empty.
	local function near(x: number, y: number): boolean
		for dx = -radius, radius do
			for dy = -radius, radius do
				if dx * dx + dy * dy <= radius * radius and not Pixmap.emptyInt(self:get(x + dx, y + dy)) then
					return true
				end
			end
		end
		return false
	end

	-- TODO this messes with antialiasing?
	for y = 0, self.height - 1 do
		for x = 0, self.width - 1 do
			if self:getA(x, y) == 0 and near(x, y) then
				pixmap:setRaw(x, y, value)
			end
		end
	end
	return pixmap
end

-- Draws a line between the given coordinates using the provided RGBA color.
function Pixmap.drawLine(self: Pixmap, x1: number, y1: number, x2: number, y2: number, color: number)
	local x, dx, sx = x1, math.abs(x2 - x1), if x1 < x2 then 1 else -1
	local y, dy, sy = y1, math.abs(y2 - y1), if y1 < y2 then 1 else -1
	local err = dx - dy

	while true do
		self:set(x, y, color)
		if x == x2 and y == y2 then
			return
		end

		local e2 = 2 * err
		if e2 > -dy then
			err -= dy
			x += sx
		end

		if e2 < dx then
			err += dx
			y += sy
		end
	end
end

-- Fills x1 to x2 of the row y, both included, in either order.
local function hline(self: Pixmap, x1: number, x2: number, y: number, color: number)
	if y < 0 or y >= self.height then
		return
	end
	if x1 > x2 then
		x1, x2 = x2, x1
	end
	for x = math.max(x1, 0), math.min(x2, self.width - 1) do
		self:setRaw(x, y, color)
	end
end

local function vline(self: Pixmap, y1: number, y2: number, x: number, color: number)
	if x < 0 or x >= self.width then
		return
	end
	if y1 > y2 then
		y1, y2 = y2, y1
	end
	for y = math.max(y1, 0), math.min(y2, self.height - 1) do
		self:setRaw(x, y, color)
	end
end

-- Draws a rectangle outline starting at x, y extending by width to the right and by height downwards (y-axis points
-- downwards) using the provided color.
function Pixmap.drawRect(self: Pixmap, x: number, y: number, width: number, height: number, color: number)
	hline(self, x, x + width - 1, y, color)
	hline(self, x, x + width - 1, y + height - 1, color)
	vline(self, y, y + height - 1, x, color)
	vline(self, y, y + height - 1, x + width - 1, color)
end

local function circlePoints(self: Pixmap, cx: number, cy: number, x: number, y: number, col: number)
	if x == 0 then
		self:set(cx, cy + y, col)
		self:set(cx, cy - y, col)
		self:set(cx + y, cy, col)
		self:set(cx - y, cy, col)
	elseif x == y then
		self:set(cx + x, cy + y, col)
		self:set(cx - x, cy + y, col)
		self:set(cx + x, cy - y, col)
		self:set(cx - x, cy - y, col)
	elseif x < y then
		self:set(cx + x, cy + y, col)
		self:set(cx - x, cy + y, col)
		self:set(cx + x, cy - y, col)
		self:set(cx - x, cy - y, col)
		self:set(cx + y, cy + x, col)
		self:set(cx - y, cy + x, col)
		self:set(cx + y, cy - x, col)
		self:set(cx - y, cy - x, col)
	end
end

function Pixmap.drawCircle(self: Pixmap, x: number, y: number, radius: number, col: number)
	local px, py = 0, radius
	local p = idiv(5 - radius * 4, 4)

	circlePoints(self, x, y, px, py, col)
	while px < py do
		px += 1
		if p < 0 then
			p += 2 * px + 1
		else
			py -= 1
			p += 2 * (px - py) + 1
		end
		circlePoints(self, x, y, px, py, col)
	end
end

-- Java's copyMem: a buffer that is too short errors, and so does a length below zero, as of an image drawn beside this
-- one.
local function copyMem(src: buffer, srcOffset: number, dst: buffer, dstOffset: number, len: number)
	if len < 0 then
		error(`IndexOutOfBoundsException: a copy of {len} bytes`, 0)
	end
	buffer.copy(dst, dstOffset, src, srcOffset, len)
end

-- The draw that all others are.
local function drawArea(
	self: Pixmap,
	pixmap: Pixmap,
	srcx: number,
	srcy: number,
	srcWidth: number,
	srcHeight: number,
	dstx: number,
	dsty: number,
	dstWidth: number,
	dstHeight: number,
	filtering: boolean,
	blending: boolean
)
	local width, height, owidth, oheight = self.width, self.height, pixmap.width, pixmap.height

	-- don't bother drawing invalid regions
	if srcWidth == 0 or srcHeight == 0 or dstWidth == 0 or dstHeight == 0 then
		return
	end

	local pixels, spixels = self.pixels, pixmap.pixels
	local blend = Pixmap.blend

	if srcWidth == dstWidth and srcHeight == dstHeight then
		-- same-size blit, no filtering
		if not blending and pixels ~= spixels then
			local startY = math.max(dsty, 0)
			local endY = math.min(math.min(dsty + math.min(dstHeight, oheight), height), dsty - srcy + oheight)
			local startX = math.max(dstx, 0)
			local endX = math.min(math.min(dstx + math.min(dstWidth, owidth), width), dstx - srcx + owidth)
			local offsetY = dsty - srcy
			local scanX = math.max(math.max(srcx, -dstx), 0)
			local scanWidth = (endX - startX) * 4

			for y = startY, endY - 1 do
				copyMem(spixels, ((y - offsetY) * owidth + scanX) * 4, pixels, (y * width + startX) * 4, scanWidth)
			end
			return
		end

		-- blending, or drawing a pixmap onto itself, which is not a good idea, but it's better than crashing
		for i = 0, srcHeight - 1 do
			local sy, dy = srcy + i, dsty + i
			if sy < 0 or dy < 0 then
				continue
			end
			if sy >= oheight or dy >= height then
				break
			end
			for j = 0, srcWidth - 1 do
				local sx, dx = srcx + j, dstx + j
				if sx < 0 or dx < 0 then
					continue
				end
				if sx >= owidth or dx >= width then
					break
				end
				local color = getInt(spixels, (sx + sy * owidth) * 4)
				local at = (dx + dy * width) * 4
				putInt(pixels, at, if blending then blend(color, getInt(pixels, at)) else color)
			end
		end
	elseif filtering then
		-- blit with bilinear filtering
		local xRatio = f32((srcWidth - 1) / dstWidth)
		local yRatio = f32((srcHeight - 1) / dstHeight)
		local rX, rY = math.max(Mathf.round(xRatio), 1), math.max(Mathf.round(yRatio), 1)
		local spitch = 4 * owidth

		for i = 0, dstHeight - 1 do
			local sy = toInt(f32(i * yRatio)) + srcy
			local dy = i + dsty
			local ydiff = f32(f32(f32(yRatio * i) + srcy) - sy)
			if sy < 0 or dy < 0 then
				continue
			end
			if sy >= oheight or dy >= height then
				break
			end

			for j = 0, dstWidth - 1 do
				local sx = toInt(f32(j * xRatio)) + srcx
				local dx = j + dstx
				local xdiff = f32(f32(f32(xRatio * j) + srcx) - sx)
				if sx < 0 or dx < 0 then
					continue
				end
				if sx >= owidth or dx >= width then
					break
				end

				-- Where each of the four pixels starts, its r, g, b and a in that order.
				local c1 = (sx + sy * owidth) * 4
				local right, below = sx + rX < srcWidth, sy + rY < srcHeight
				local c2 = if right then c1 + 4 * rX else c1
				local c3 = if below then c1 + spitch * rY else c1
				local c4 = if right and below then c1 + 4 * rX + spitch * rY else c1

				local xrest, yrest = f32(1 - xdiff), f32(1 - ydiff)
				local ta = f32(xrest * yrest)
				local tb = f32(xdiff * yrest)
				local tc = f32(xrest * ydiff)
				local td = f32(xdiff * ydiff)

				local srccol = 0
				for channel = 0, 3 do
					local sum = f32(readu8(spixels, c1 + channel) * ta)
					sum = f32(sum + f32(readu8(spixels, c2 + channel) * tb))
					sum = f32(sum + f32(readu8(spixels, c3 + channel) * tc))
					sum = f32(sum + f32(readu8(spixels, c4 + channel) * td))
					srccol = srccol * 256 + band(toInt(sum), 0xff)
				end

				local at = (dx + dy * width) * 4
				putInt(pixels, at, if blending then blend(srccol, getInt(pixels, at)) else srccol)
			end
		end
	else
		-- blit with nearest neighbor filtering
		local xratio = idiv(int32(lshift(srcWidth, 16)), dstWidth) + 1
		local yratio = idiv(int32(lshift(srcHeight, 16)), dstHeight) + 1

		for i = 0, dstHeight - 1 do
			-- >> 16
			local sy = int32(i * yratio) // 65536 + srcy
			local dy = i + dsty
			if sy < 0 or dy < 0 then
				continue
			end
			if sy >= oheight or dy >= height then
				break
			end

			for j = 0, dstWidth - 1 do
				local sx = int32(j * xratio) // 65536 + srcx
				local dx = j + dstx
				if sx < 0 or dx < 0 then
					continue
				end
				if sx >= owidth or dx >= width then
					break
				end

				local color = getInt(spixels, (sx + sy * owidth) * 4)
				local at = (dx + dy * width) * 4
				putInt(pixels, at, if blending then blend(color, getInt(pixels, at)) else color)
			end
		end
	end
end

-- Draws an area from another Pixmap, or a PixmapRegion, to this Pixmap:
--   draw(source), draw(source, blending): all of it, at 0, 0.
--   draw(source, x, y), draw(source, x, y, blending): all of it, with its top left corner there.
--   draw(source, x, y, width, height), draw(source, x, y, width, height, filtering): all of it, scaled to that size.
--   draw(source, x, y, srcx, srcy, srcWidth, srcHeight): that area of it, with its top left corner at x, y.
--   draw(source, srcx, srcy, srcWidth, srcHeight, dstx, dsty, dstWidth, dstHeight, filtering?, blending?): that area of
--     it, automatically scaled and stretched to the specified target rectangle.
function Pixmap.draw(
	self: Pixmap,
	source: any,
	a: any?,
	b: number?,
	c: any?,
	d: number?,
	e: any?,
	f: number?,
	g: number?,
	h: number?,
	filtering: boolean?,
	blending: boolean?
)
	local pixmap, ox, oy = source, 0, 0
	local width: number, height: number = source.width, source.height
	if source.pixmap ~= nil then
		pixmap, ox, oy = source.pixmap, source.x, source.y
	end
	if b == nil then
		drawArea(self, pixmap, ox, oy, width, height, 0, 0, width, height, false, a == true)
	elseif d == nil then
		drawArea(self, pixmap, ox, oy, width, height, a :: any, b, width, height, false, c == true)
	elseif f == nil then
		drawArea(self, pixmap, ox, oy, width, height, a :: any, b, c :: any, d, e == true, false)
	elseif g == nil then
		drawArea(self, pixmap, ox + c :: any, oy + d, e :: any, f, a :: any, b, e :: any, f, false, false)
	else
		drawArea(
			self,
			pixmap,
			ox + a :: any,
			oy + b,
			c :: any,
			d,
			e :: any,
			f,
			g,
			h :: number,
			filtering == true,
			blending == true
		)
	end
end

-- Fills a rectangle starting at x, y extending by width to the right and by height downwards (y-axis points downwards)
-- using the current color.
function Pixmap.fillRect(self: Pixmap, x: number, y: number, width: number, height: number, color: number)
	local x2, y2 = x + width - 1, y + height - 1

	if x >= self.width or y >= self.height or x2 < 0 or y2 < 0 then
		return
	end
	x, y = math.max(x, 0), math.max(y, 0)
	x2, y2 = math.min(x2, self.width - 1), math.min(y2, self.height - 1)

	if y > y2 + 1 then
		-- A height below 0. Java counts y up until it is past y2, through every int there is, and so fills the rows below
		-- and the rows above.
		for row = 0, y2 do
			hline(self, x, x2, row, color)
		end
		y2 = self.height - 1
	end
	for row = y, y2 do
		hline(self, x, x2, row, color)
	end
end

-- Fills a circle with the center at x,y and a radius using the current color.
function Pixmap.fillCircle(self: Pixmap, x: number, y: number, radius: number, color: number)
	local f = 1 - radius
	local ddFx, ddFy = 1, -2 * radius
	local px, py = 0, radius

	hline(self, x, x, y + radius, color)
	hline(self, x, x, y - radius, color)
	hline(self, x - radius, x + radius, y, color)

	while px < py do
		if f >= 0 then
			py -= 1
			ddFy += 2
			f += ddFy
		end
		px += 1
		ddFx += 2
		f += ddFx
		hline(self, x - px, x + px, y + py, color)
		hline(self, x - px, x + px, y - py, color)
		hline(self, x - py, x + py, y + px, color)
		hline(self, x - py, x + py, y - px, color)
	end
end

-- Returns the pixel color in RGBA8888 format, or 0 if out of bounds.
function Pixmap.get(self: Pixmap, x: number, y: number): number
	return if x >= 0
			and y >= 0
			and x < self.width
			and y < self.height
		then getInt(self.pixels, (x + y * self.width) * 4)
		else 0
end

-- Returns the pixel color in RGBA8888 format, clamped to image bounds.
function Pixmap.getClamp(self: Pixmap, x: number, y: number): number
	return self:getRaw(math.max(math.min(x, self.width - 1), 0), math.max(math.min(y, self.height - 1), 0))
end

-- Returns the pixel color in RGBA8888 format. No bounds checks are done!
function Pixmap.getRaw(self: Pixmap, x: number, y: number): number
	return getInt(self.pixels, (x + y * self.width) * 4)
end

-- Returns the pixel alpha as a byte, 0-255. No bounds checks are done!
function Pixmap.getA(self: Pixmap, x: number, y: number): number
	return readu8(self.pixels, (x + y * self.width) * 4 + 3)
end

-- Returns whether the alpha at a position is 0. No bounds checks are done.
function Pixmap.empty(self: Pixmap, x: number, y: number): boolean
	return readu8(self.pixels, (x + y * self.width) * 4 + 3) == 0
end

-- Returns the width of the Pixmap in pixels.
function Pixmap.getWidth(self: Pixmap): number
	return self.width
end

-- Returns the height of the Pixmap in pixels.
function Pixmap.getHeight(self: Pixmap): number
	return self.height
end

-- Releases all resources associated with this Pixmap.
function Pixmap.dispose(self: Pixmap)
	if self.handle <= 0 then
		return
	end
	self.pixels = buffer.create(0)
	self.handle = 0
end

function Pixmap.isDisposed(self: Pixmap): boolean
	return self.handle == 0
end

-- Sets a pixel at the given location with the given color: one in RGBA8888 format, or a Color.
function Pixmap.set(self: Pixmap, x: number, y: number, color: any)
	if x >= 0 and y >= 0 and x < self.width and y < self.height then
		putInt(self.pixels, (x + y * self.width) * 4, rgba(color))
	end
end

-- Sets a pixel at the given location with the given color. No bounds checks are done!
function Pixmap.setRaw(self: Pixmap, x: number, y: number, color: number)
	putInt(self.pixels, (x + y * self.width) * 4, color)
end

-- Returns the buffer holding the pixel data.
function Pixmap.getPixels(self: Pixmap): buffer
	if self.handle == 0 then
		error("ArcRuntimeException: Pixmap already disposed", 0)
	end
	return self.pixels
end

-- Returns the blended result of the input colors.
function Pixmap.blend(src: number, dst: number): number
	local srcA = band(src, 0xff)
	if srcA == 0 then
		return dst
	end

	local dstA = band(dst, 0xff)
	if dstA == 0 then
		return src
	end
	local dstB = band(rshift(dst, 8), 0xff)
	local dstG = band(rshift(dst, 16), 0xff)
	local dstR = rshift(dst, 24)

	-- None of these is below zero, so // is Java's /.
	dstA -= (dstA * srcA) // 255
	local a = dstA + srcA
	dstR = (dstR * dstA + rshift(src, 24) * srcA) // a
	dstG = (dstG * dstA + band(rshift(src, 16), 0xff) * srcA) // a
	dstB = (dstB * dstA + band(rshift(src, 8), 0xff) * srcA) // a
	return int32(bor(lshift(dstR, 24), lshift(dstG, 16), lshift(dstB, 8), a))
end

-- Java's static empty(int): whether a color's alpha is 0.
function Pixmap.emptyInt(i: number): boolean
	return band(i, 0x000000ff) == 0
end

function Pixmap.toString(self: Pixmap): string
	return `Pixmap:{self.width}x{self.height}`
end

return Pixmap
