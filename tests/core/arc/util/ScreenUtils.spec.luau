--!strict
-- Rodustry: original file (GPL-3.0).
-- ScreenUtils against Java's, by "screens" of liquids-previews.json (tools/extract/VectorsLiquidsPreviews.java, whose
-- pattern() the pixels here follow), and which framebuffer it reads.
local fs = require("@lune/fs")
local assert = require("../../../assert")
local Core: any = require("../../../../src/core/arc/Core")
local drawn = require("../../../drawn")
local Fi = require("../../../../src/core/arc/files/Fi")
local FileSystem = require("../../../../src/core/java/FileSystem")
local FrameBuffer = require("../../../../src/core/arc/graphics/gl/FrameBuffer")
local json = require("../../../../tools/json")
local keep = require("../../../keep")
local MockGraphics = require("../../../../src/core/arc/mock/MockGraphics")
local ScreenUtils: any = require("../../../../src/core/arc/util/ScreenUtils")

local java: any = json.decode(fs.readFile("data/upstream/vectors/liquids-previews.json"))

local function hex(bytes: buffer): string
	local out = table.create(buffer.len(bytes))
	for i = 0, buffer.len(bytes) - 1 do
		out[i + 1] = string.format("%02x", buffer.readu8(bytes, i))
	end
	return table.concat(out)
end

-- A screen of 5 by 3 pixels, 4 by 2 logical ones. What it returns lists what was read, and of which framebuffer.
local function screen(): { any }
	local reads: { any } = {}
	local graphics: any = MockGraphics.new()
	local function size(name: string, value: number)
		graphics[name] = function(): number
			return value
		end
	end
	size("getWidth", 4)
	size("getHeight", 2)
	size("getBackBufferWidth", 5)
	size("getBackBufferHeight", 3)
	function graphics.readPixels(_: any, from: any, x: number, y: number, w: number, h: number): buffer
		table.insert(reads, { from or "screen", x, y, w, h })
		local pixels = buffer.create(w * h * 4)
		for j = 0, h - 1 do
			for i = 0, w - 1 do
				local px, py, at = x + i, y + j, (j * w + i) * 4
				buffer.writeu8(pixels, at, (px * 7 + py * 3) % 256)
				buffer.writeu8(pixels, at + 1, py * 11 % 256)
				buffer.writeu8(pixels, at + 2, bit32.bxor(px, py) % 256)
				buffer.writeu8(pixels, at + 3, 255 - px % 16)
			end
		end
		return pixels
	end
	Core.graphics = graphics
	return reads
end

return keep({ Core, FileSystem }, {
	["it reads the screen as Java's does"] = function()
		local reads = screen()
		FileSystem.current = FileSystem.memory()
		for n, case in java.screens do
			local method, arguments, want = case[1], case[2], case[4]
			table.clear(reads)
			local got: any
			if method == "saveScreenshot" then
				local file = Fi.new("/screen.png")
				ScreenUtils.saveScreenshot(file, table.unpack(arguments))
				got = hex(file:readBytes())
			else
				got = ScreenUtils[method](table.unpack(arguments))
				if method == "getFrameBufferPixels" then
					got = hex(got)
				elseif method == "getFrameBufferPixmap" then
					got = { got.width, got.height, hex(got.pixels) }
				else
					local image = got.texture.image
					got = {
						got.u,
						got.v,
						got.u2,
						got.v2,
						got.width,
						got.height,
						image.width,
						image.height,
						hex(image.pixels),
					}
					want = table.clone(want)
					for i = 1, 4 do
						-- Java's text of a float
						assert.near(got[i], want[i], 1e-7)
						want[i] = got[i]
					end
				end
			end
			assert.equal(got, want, `{n}: {method}`)
			assert.equal(table.clone(reads), case[3], `{n}: {method} reads`)
		end
	end,

	["it reads the framebuffer that is begun, and the screen after its end"] = function()
		drawn.setupRenderer()
		local reads = screen()
		local outer, inner = FrameBuffer.new(8, 8), FrameBuffer.new(4, 4)
		local function reader(): any
			table.clear(reads)
			ScreenUtils.getFrameBufferPixels(0, 0, 1, 1, false)
			return reads[1][1]
		end
		outer:begin()
		assert.truthy(rawequal(reader(), outer))
		inner:begin()
		assert.truthy(rawequal(reader(), inner))
		inner:end_()
		assert.truthy(rawequal(reader(), outer))
		outer:end_()
		assert.equal(reader(), "screen")
		drawn.teardownRenderer()
	end,

	["a headless host's pixels are all 0"] = function()
		Core.graphics = MockGraphics.new()
		assert.equal(hex(ScreenUtils.getFrameBufferPixels(0, 0, 2, 1, true)), "0000000000000000")
		assert.equal(buffer.len(ScreenUtils.getFrameBufferPixels(false)), 0)
	end,
})
