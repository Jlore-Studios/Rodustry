--!strict
-- Rodustry: derived from Arc arc-core/src/arc/util/ScreenUtils.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: Gl.readPixels is Core.graphics:readPixels, the host's.

-- Class with static helper methods that provide access to what is drawn: the screen, or the FrameBuffer that is begun.
-- These methods can be used to get the entire screen content or a portion thereof.
-- @author espitz
--
-- The overloads are optional arguments: without x, y, w and h, the area is the whole screen. getFrameBufferPixels() of the
-- whole screen takes flipY alone. Java's byte[] is a buffer. Rows come bottom first, as OpenGL's do, unless they are flipped.
local Core = require("../Core")
local FrameBuffer = require("../graphics/gl/FrameBuffer")
local Mathf = require("../math/Mathf")
local Pixmap = require("../graphics/Pixmap")
local PixmapIO = require("../graphics/PixmapIO")
local Texture = require("../graphics/Texture")
local TextureRegion = require("../graphics/g2d/TextureRegion")

local ScreenUtils = {}

function ScreenUtils.saveScreenshot(file: any, x: number?, y: number?, width: number?, height: number?)
	if x == nil then
		ScreenUtils.saveScreenshot(file, 0, 0, Core.graphics:getWidth(), Core.graphics:getHeight())
		return
	end
	local pixmap = ScreenUtils.getFrameBufferPixmap(x :: number, y :: number, width :: number, height :: number, true)
	PixmapIO.writePng(file, pixmap)
	pixmap:dispose()
end

-- Returns a portion of what is drawn, or all of the screen, as a TextureRegion with the same dimensions. The base Texture
-- always has Mathf.nextPowerOfTwo dimensions. If the width and height specified are larger than the framebuffer's
-- dimensions, the Texture will be padded accordingly. The returned TextureRegion is flipped along the Y axis.
function ScreenUtils.getFrameBufferTexture(x: number?, y: number?, w: number?, h: number?): any
	if x == nil then
		return ScreenUtils.getFrameBufferTexture(
			0,
			0,
			Core.graphics:getBackBufferWidth(),
			Core.graphics:getBackBufferHeight()
		)
	end
	local width, height = w :: number, h :: number
	local potW = Mathf.nextPowerOfTwo(width)
	local potH = Mathf.nextPowerOfTwo(height)

	local pixmap = ScreenUtils.getFrameBufferPixmap(x :: number, y :: number, width, height)
	local potPixmap = Pixmap.new(potW, potH)
	potPixmap:draw(pixmap, 0, 0)
	local texture = Texture.new(potPixmap)
	local textureRegion = TextureRegion.newInt(texture, 0, height, width, -height)
	potPixmap:dispose()
	pixmap:dispose()

	return textureRegion
end

function ScreenUtils.getFrameBufferPixmap(x: number, y: number, w: number, h: number, flip: boolean?): Pixmap.Pixmap
	local pixmap = Pixmap.new(w, h)
	pixmap.pixels = ScreenUtils.getFrameBufferPixels(x, y, w, h, flip)
	return pixmap
end

-- Returns a portion of what is drawn, or all of the screen, as RGBA8888 bytes, w * h * 4 of them. Because of differences
-- in screen and image origins the contents should be flipped along the Y axis if you intend to save them to disk as a
-- bitmap.
function ScreenUtils.getFrameBufferPixels(x: any, y: number?, w: number?, h: number?, flipY: boolean?): buffer
	if y == nil then
		return ScreenUtils.getFrameBufferPixels(
			0,
			0,
			Core.graphics:getBackBufferWidth(),
			Core.graphics:getBackBufferHeight(),
			x
		)
	end
	local width, height = w :: number, h :: number
	local pixels: buffer = Core.graphics:readPixels(FrameBuffer.getBound(), x, y, width, height)
	if not flipY then
		return pixels
	end
	local lines = buffer.create(width * height * 4)
	local numBytesPerLine = width * 4
	for i = 0, height - 1 do
		buffer.copy(lines, i * numBytesPerLine, pixels, (height - i - 1) * numBytesPerLine, numBytesPerLine)
	end
	return lines
end

return ScreenUtils
