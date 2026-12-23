--!strict
-- Rodustry: original file (GPL-3.0).
-- PixmapIO against upstream's by pngs.json (tools/extract/VectorsView.java): what a PNG it writes holds, and what it
-- reads from PNGs of every kind upstream takes, each row filter included. A deflated stream's own bytes are the
-- library's choice, so those compare inflated.
local assert = require("../../../assert")
local CRC32 = require("../../../../src/core/java/CRC32")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileSystem = require("../../../../src/core/java/FileSystem")
local images = require("../../../images")
local json = require("../../../../tools/json")
local Pixmap = require("../../../../src/core/arc/graphics/Pixmap")
local PixmapIO = require("../../../../src/core/arc/graphics/PixmapIO")
local Zlib = require("../../../../src/core/java/Zlib")

local vectors = json.decode(require("@lune/fs").readFile("data/upstream/vectors/pngs.json"))

-- Runs body with files of its own, in memory.
local function withFiles(body: () -> ())
	local system = FileSystem.current
	FileSystem.current = FileSystem.memory()
	local ok, why = pcall(body)
	FileSystem.current = system
	if not ok then
		error(why, 0)
	end
end

return {
	["a PNG it writes holds what Java's does"] = function()
		for _, case in vectors.written do
			local image = images.image(case[1], case[2], case[3], case[4])
			local png = PixmapIO.writePngBytes(image)
			assert.equal(buffer.readstring(png, 0, 8), buffer.tostring(images.fromHex(case[5])))
			local at = 8
			for _, chunk in case[6] do
				local length = bit32.byteswap(buffer.readu32(png, at))
				local kind = buffer.readstring(png, at + 4, 4)
				assert.equal(kind, chunk[1])
				assert.equal(bit32.byteswap(buffer.readu32(png, at + 8 + length)), CRC32.of(png, at + 4, length + 4))
				local data = buffer.create(length)
				buffer.copy(data, 0, png, at + 8, length)
				if kind == "IDAT" then
					data = Zlib.inflate(data)
				end
				assert.equal(buffer.len(data), chunk[2])
				assert.equal(CRC32.of(data), chunk[3])
				at += length + 12
			end
			assert.equal(at, buffer.len(png))
			assert.equal(images.result(PixmapIO.readPNG(png)), images.result(image))
		end
	end,

	["it reads what Java reads, and refuses what Java refuses"] = function()
		for i, case in vectors.read do
			local png = images.fromHex(case[1])
			if case[2] == "error" then
				assert.errors(function()
					PixmapIO.readPNG(png)
				end)
				assert.errors(function()
					Pixmap.new(png)
				end, "Failed to load PNG data")
			else
				assert.equal(images.result(PixmapIO.readPNG(png)), `{case[2]}, {case[3]}, {case[4]}`, `image {i}`)
			end
		end
	end,

	["a file it writes reads back"] = function()
		withFiles(function()
			local file = Fi.new("/tmp/images/image.png")
			local image = images.image(7, 3, 11, 0)
			file:writePng(image)
			assert.equal(images.result(PixmapIO.readPNG(file)), images.result(image))
			assert.equal(images.result(Pixmap.new(file)), images.result(image))
		end)
	end,

	["a writer's compression level is -1 to 9"] = function()
		local writer = PixmapIO.PngWriter.new()
		writer:setCompression(-1)
		writer:setCompression(9)
		for _, level in { -2, 10 } do
			assert.errors(function()
				writer:setCompression(level)
			end, "invalid compression level")
		end
	end,

	["CRC-32 is java.util.zip's"] = function()
		assert.equal(CRC32.of(buffer.fromstring("123456789")), 0xCBF43926)
		assert.equal(CRC32.of(buffer.fromstring("xx123456789x"), 2, 9), 0xCBF43926)
		assert.equal(CRC32.of(buffer.create(0)), 0)
	end,
}
