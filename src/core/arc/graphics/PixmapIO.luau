--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/PixmapIO.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: overloads named; a PNG's image data is deflated and inflated whole.

-- Writes Pixmaps to various formats.
-- @author mzechner
-- @author Nathan Sweet
--
-- The translation:
--   - readPNG(file) and readPNG(bytes) are one method: an Fi, or a buffer.
--   - PngWriter.write(file, pixmap) and write(stream, pixmap) are one method too. A PngWriter deflates an image in one go
--     (Zlib), where Java feeds its Deflater a row at a time, so its bytes are Java's but where Zlib's header says.
--     setCompression takes a level from 0 to 9, or -1 for Java's default, which is 6. The buffer sizes Java's
--     constructors take are hints it has no use for.
--   - PngReader.read returns the pixels in a buffer, as Pixmap keeps them.
local ByteArrayInputStream = require("../../java/ByteArrayInputStream")
local ByteArrayOutputStream = require("../../java/ByteArrayOutputStream")
local Color = require("./Color")
local CRC32 = require("../../java/CRC32")
local DataInputStream = require("../../java/DataInputStream")
local DataOutputStream = require("../../java/DataOutputStream")
local Fi = require("../files/Fi")
local Pack = require("../util/Pack")
local Pixmap = require("./Pixmap")
local Streams = require("../util/io/Streams")
local Throwable = require("../../java/Throwable")
local Zlib = require("../../java/Zlib")

local band, bor, byteswap = bit32.band, bit32.bor, bit32.byteswap
local readu8, writeu8 = buffer.readu8, buffer.writeu8

local PixmapIO = {}

-- PNG encoder with compression. An instance can be reused to encode multiple PNGs with minimal allocation.
-- @author Matthias Mann
-- @author Nathan Sweet
local PngWriter = {}
PngWriter.__index = PngWriter
PixmapIO.PngWriter = PngWriter

local SIGNATURE = buffer.fromstring("\137PNG\r\n\26\n")
local IHDR, IDAT, IEND = "IHDR", "IDAT", "IEND"
local COLOR_ARGB = 6
local COMPRESSION_DEFLATE = 0
local FILTER_NONE = 0
local INTERLACE_NONE = 0

export type PngWriter = typeof(setmetatable({} :: { flipY: boolean, level: number }, PngWriter))

function PngWriter.new(_initialBufferSize: number?): PngWriter
	return setmetatable({ flipY = true, level = -1 }, PngWriter)
end

-- If true, the resulting PNG is flipped vertically. Default is true.
function PngWriter.setFlipY(self: PngWriter, flipY: boolean)
	self.flipY = flipY
end

-- Sets the deflate compression level. Default is Deflater.DEFAULT_COMPRESSION, -1.
function PngWriter.setCompression(self: PngWriter, level: number)
	if level < -1 or level > 9 then
		error("IllegalArgumentException: invalid compression level", 2)
	end
	self.level = level
end

-- ChunkBuffer.endChunk: the chunk's length, its type and data, and their checksum.
local function writeChunk(target: any, type_: string, data: buffer)
	local length = buffer.len(data)
	local chunk = buffer.create(length + 4)
	buffer.writestring(chunk, 0, type_)
	buffer.copy(chunk, 4, data)
	target:writeInt(length)
	target:write(chunk, 0, length + 4)
	target:writeInt(CRC32.of(chunk))
end

-- write(file, pixmap): to an Fi, which it closes. write(stream, pixmap): to the stream, without closing it.
function PngWriter.write(self: PngWriter, to: any, pixmap: Pixmap.Pixmap)
	if Fi.instanceOf(to) then
		local output = to:write(false)
		local ok, why = pcall(function()
			self:write(output, pixmap)
		end)
		Streams.close(output)
		if not ok then
			error(why, 0)
		end
		return
	end

	local dataOutput = DataOutputStream.new(to)
	dataOutput:write(SIGNATURE, 0, 8)

	local width, height = pixmap.width, pixmap.height
	local header = buffer.create(13)
	buffer.writeu32(header, 0, byteswap(width))
	buffer.writeu32(header, 4, byteswap(height))
	writeu8(header, 8, 8) -- 8 bits per component.
	writeu8(header, 9, COLOR_ARGB)
	writeu8(header, 10, COMPRESSION_DEFLATE)
	writeu8(header, 11, FILTER_NONE)
	writeu8(header, 12, INTERLACE_NONE)
	writeChunk(dataOutput, IHDR, header)

	local lineLen = width * 4
	-- 1 extra byte for filter 0
	local lines = buffer.create((lineLen + 1) * height)
	for y = 0, height - 1 do
		local py = if self.flipY then height - y - 1 else y
		buffer.copy(lines, y * (lineLen + 1) + 1, pixmap.pixels, py * lineLen, lineLen)
	end
	writeChunk(dataOutput, IDAT, Zlib.deflate(lines, if self.level == -1 then nil else self.level))

	writeChunk(dataOutput, IEND, buffer.create(0))
	to:flush()
end

function PngWriter.dispose(_self: PngWriter) end

-- Disposable's default.
function PngWriter.isDisposed(_self: PngWriter): boolean
	return false
end

-- Class based on https://github.com/Mike-C/lwjPNG, with many modifications
local PngReader = {}
PngReader.__index = PngReader
PixmapIO.PngReader = PngReader

local ctypeRgba = 6
local ctypePalette = 3
local ctypeRgb = 2

type PngReaderFields = {
	-- Size fields are set after reading.
	width: number,
	height: number,
	bitDepth: number,
	colorType: number,
	compression: number,
	filter: number,
	interlace: number,
	dataLen: number,
	cs: number,
	imgData: buffer?,
	palette: { number },
}
export type PngReader = typeof(setmetatable({} :: PngReaderFields, PngReader))

function PngReader.new(): PngReader
	return setmetatable(
		{
			width = 0,
			height = 0,
			bitDepth = 0,
			colorType = 0,
			compression = 0,
			filter = 0,
			interlace = 0,
			dataLen = 0,
			cs = 0,
			imgData = nil :: buffer?,
			palette = {},
		} :: PngReaderFields,
		PngReader
	)
end

local function ioError(message: string): never
	return error(`IOException: {message}`, 0)
end

local function readChunks(self: PngReader, input: any)
	if input:available() > 4 then
		local hi, lo = input:readLong() -- PNG signature
		if hi ~= 0x89504e47 or lo ~= 0x0d0a1a0a then
			-- Long.toHexString
			local headerString = if hi == 0 then string.format("%x", lo) else string.format("%x%08x", hi, lo)
			ioError(
				if string.sub(headerString, 1, 6) == "ffd8ff"
					then "This is a JPEG, not a PNG."
					else `This isn't a PNG. Header: 0x{headerString}`
			)
		end
	else
		self.width = 0
		return
	end
	self.dataLen = 0
	while true do
		local chunkLen = input:readInt() -- Read the chunk length.
		if chunkLen <= 0 or chunkLen > 99998192 then
			break
		end

		local chunkType = input:readInt()
		if chunkType == 0x49454e44 then -- IEND
			break -- last chunk reached..
		end
		if chunkType == 0x49444154 then -- IDAT
			input:readFully(self.imgData, self.dataLen, chunkLen)
			self.dataLen += chunkLen
		elseif chunkType == 0x49484452 then -- IHDR
			self.width = input:readInt()
			self.height = input:readInt()
			self.bitDepth = input:readByte()
			self.colorType = input:readByte()
			self.compression = input:readByte()
			self.filter = input:readByte()
			self.interlace = input:readByte()

			self.cs = 4 * self.width * self.height
			self.imgData = buffer.create(input:available()) -- initialize image array

			-- validation
			local bitDepth, colorType = self.bitDepth, self.colorType
			if bitDepth == 16 then
				ioError("16-bit depth is not supported.")
			end
			if colorType == ctypePalette and bitDepth < 4 then
				ioError(`Only PNG palettes with 4 or 8-bit depth are supported. Depth given: {bitDepth}`)
			end
			if colorType ~= ctypePalette and colorType ~= ctypeRgb and colorType ~= ctypeRgba then
				ioError(`Unsupported color type: {colorType} (Note that grayscale is not supported)`)
			end
			if self.interlace ~= 0 then
				ioError("PNG interlacing is not supported.")
			end
		elseif self.colorType == ctypePalette and chunkType == 0x504c5445 then -- PLTE
			local colors = chunkLen // 3
			self.palette = table.create(colors, 0)
			for i = 1, colors do
				local r, g, b = input:readUnsignedByte(), input:readUnsignedByte(), input:readUnsignedByte()
				self.palette[i] = Color.packRgba(r, g, b, 255)
			end
		elseif self.colorType == ctypePalette and chunkType == 0x74524e53 then -- tRNS
			for i = 1, chunkLen do
				self.palette[i] = bor(band(self.palette[i], 0xffffff00), input:readUnsignedByte())
			end
		else
			input:skipBytes(chunkLen)
		end
		input:readInt() -- checksum skip
	end
end

local function ab(a: number): number
	return math.abs(a)
end

local function paeth(a: number, b: number, c: number): number
	local pa, pb = b - c, a - c
	local pc = ab(pa + pb)
	pa = ab(pa)
	pb = ab(pb)
	return if pa <= pb and pa <= pc then a elseif pb <= pc then b else c
end

local function getImage(self: PngReader, bb: buffer)
	if self.imgData == nil then
		-- No IHDR chunk made it: Inflater.setInput's exception.
		error('NullPointerException: Cannot read the array length because "input" is null', 0)
	end
	local width, height, bitDepth, colorType = self.width, self.height, self.bitDepth, self.colorType
	-- bpx bytes per pixel, wT total output width, v scanline width
	local bpx = if colorType == ctypePalette then 1 elseif colorType == ctypeRgb then 3 else 4
	local wT = width * 4
	local v = (if bitDepth == 4 then width // 2 else width) * bpx + 1 -- scanLine width

	-- Java inflates a line at a time, and nothing after the last: what is wrong further on it never sees, and here a small
	-- file can't grow without end. A block of bytes as they are is up to 65535 long and comes whole. The data of an image
	-- that is cut short leaves the lines it has none for as they were, two lines before.
	local lines, problem = Zlib.inflatePrefix(self.imgData :: buffer, 0, self.dataLen, height * v + 65535)
	if
		problem ~= nil
		and buffer.len(lines) <= height * v
		and string.find(problem, "unexpected end", 1, true) == nil
		and problem ~= "missing checksum"
	then
		local cause = Throwable.new("java.util.zip.DataFormatException", problem)
		error(Throwable.new("java.io.IOException", cause:toString(), cause), 0)
	end
	local length = buffer.len(lines)

	local prev, row = buffer.create(wT + 1), buffer.create(wT + 1) -- every row contains filter byte
	local at = 0

	for s = 0, height - 1 do -- scanLine
		local from = math.min(s * v, length)
		buffer.copy(row, 0, lines, from, math.min(v, length - from))
		local first = readu8(row, 0)

		if first ~= 0 then -- apply filters
			if first == 1 then
				for i = 1 + bpx, v - 1 do
					writeu8(row, i, readu8(row, i) + readu8(row, i - bpx))
				end
			elseif first == 2 then
				for i = 1, v - 1 do
					writeu8(row, i, readu8(row, i) + readu8(prev, i))
				end
			elseif first == 3 then
				for i = 1, bpx do
					writeu8(row, i, readu8(row, i) + readu8(prev, i) // 2)
				end
				for i = bpx + 1, v - 1 do
					writeu8(row, i, readu8(row, i) + (readu8(prev, i) + readu8(row, i - bpx)) // 2)
				end
			else
				for i = 1, bpx do
					writeu8(row, i, readu8(row, i) + readu8(prev, i))
				end
				for i = bpx + 1, v - 1 do
					writeu8(
						row,
						i,
						readu8(row, i) + paeth(readu8(row, i - bpx), readu8(prev, i), readu8(prev, i - bpx))
					)
				end
			end
		end

		-- format output, normal mode
		if bpx == 3 then
			for i = 1, v - 1, bpx do
				buffer.copy(bb, at, row, i, 3)
				writeu8(bb, at + 3, 0xff)
				at += 4
			end
		elseif bpx == 1 then -- palette
			local palette = self.palette
			-- when bitDepth is 4, split every byte in two
			if bitDepth == 4 then
				for i = 1, v - 1 do
					local value = readu8(row, i)
					buffer.writeu32(bb, at, byteswap(palette[Pack.leftByte(value) + 1]))
					buffer.writeu32(bb, at + 4, byteswap(palette[Pack.rightByte(value) + 1]))
					at += 8
				end
			else
				for i = 1, v - 1 do
					buffer.writeu32(bb, at, byteswap(palette[readu8(row, i) + 1]))
					at += 4
				end
			end
		else
			buffer.copy(bb, at, row, 1, v - 1)
			at += v - 1
		end
		prev, row = row, prev
	end
	self.imgData = nil
end

function PngReader.read(self: PngReader, input: any): buffer
	readChunks(self, DataInputStream.new(input))

	local buf = buffer.create(self.cs)
	getImage(self, buf)
	return buf
end

-- Writes the pixmap as a PNG with compression. See PngWriter to configure the compression level, more efficiently flip
-- the pixmap vertically, and to write out multiple PNGs with minimal allocation.
function PixmapIO.writePng(file: any, pixmap: Pixmap.Pixmap)
	local writer = PngWriter.new()
	writer:setFlipY(false)
	local ok, why = pcall(function()
		writer:write(file, pixmap)
	end)
	if not ok then
		if not Throwable.isIOException(why) then
			error(why, 0)
		end
		error(`ArcRuntimeException: Error writing PNG: {file:toString()}: {why}`, 0)
	end
end

-- As writePng, but returns the PNG.
function PixmapIO.writePngBytes(pixmap: Pixmap.Pixmap): buffer
	local writer = PngWriter.new()
	writer:setFlipY(false)
	local stream = ByteArrayOutputStream.new()
	writer:write(stream, pixmap)
	return stream:toByteArray()
end

-- Reads a PNG file, an Fi or a buffer of its bytes, using a pure-Java PNG decoder.
function PixmapIO.readPNG(from: any): Pixmap.Pixmap
	local where = if type(from) == "buffer" then "" else `: {from:toString()}`
	local reader = PngReader.new()
	local ok, result = pcall(function()
		return reader:read(ByteArrayInputStream.new(if type(from) == "buffer" then from else from:readBytes()))
	end)
	if not ok then
		error(`ArcRuntimeException: Error reading PNG{where}: {result}`, 0)
	end
	return Pixmap.newByteBuffer(result, reader.width, reader.height)
end

return PixmapIO
