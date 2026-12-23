--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/gl/FrameBuffer.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: no Gl: a texture that steps of the draw list draw into.

-- Something to draw into in place of the screen. The pixels are the host's: what comes between two steps of the draw
-- list, { name = "bufferBegin", buffer, clear } and { name = "bufferEnd", buffer }, goes into the buffer, which is first
-- filled with the color clear, if there is one. What was in it stays otherwise, from frame to frame, until resize() gives
-- it another size, and with it a new, empty texture. A draw whose source is that texture shows it.
--
-- A buffer that is begun within another goes back to that one at its end. (0, 0) is a buffer's bottom left, and the
-- projection set after its begin says what it shows, as on the screen.
--
-- GLFrameBuffer's part that isn't Gl (begin, end, getWidth, dispose, ...) is here too. end is end_ (a Luau keyword).
-- Depth buffers and formats are Gl's.
local Core = require("../../Core")
local Draw = require("../g2d/Draw")
local Texture = require("../Texture")

local FrameBuffer = {}
FrameBuffer.__index = FrameBuffer

export type FrameBuffer = typeof(setmetatable(
	{} :: {
		texture: any,
		lastBoundFramebuffer: any,
	},
	FrameBuffer
))

local currentBoundFramebuffer: any = nil

-- the amount of nested buffers right now
FrameBuffer.bufferNesting = 0

-- Creates a new buffer, 2x2 without a size. Resize before use.
function FrameBuffer.new(width: number?, height: number?): FrameBuffer
	local texture: any = Texture.new("framebuffer", math.max(width or 2, 2), math.max(height or 2, 2))
	texture:setFilter(Texture.TextureFilter.linear)
	return setmetatable({
		texture = texture,
		lastBoundFramebuffer = nil :: any,
	}, FrameBuffer)
end

-- resize(), and whether that changed the size.
function FrameBuffer.resizeCheck(self: FrameBuffer, width: number, height: number): boolean
	local lastWidth, lastHeight = self:getWidth(), self:getHeight()
	self:resize(width, height)
	return lastWidth ~= self:getWidth() or lastHeight ~= self:getHeight()
end

-- Note that this does nothing if the width and height are correct.
function FrameBuffer.resize(self: FrameBuffer, width: number, height: number)
	width = math.max(width, 2)
	height = math.max(height, 2)

	-- ignore pointless resizing
	if width == self:getWidth() and height == self:getHeight() then
		return
	end

	local min, mag = self.texture:getMinFilter(), self.texture:getMagFilter()
	self:dispose()
	self.texture = Texture.new("framebuffer", width, height)
	self.texture:setFilter(min, mag)
end

function FrameBuffer.blit(self: FrameBuffer, shader: any)
	Draw.blit(self, shader)
end

-- begin(): flushes the batch and draws into this buffer from here on. begin(clearColor): fills it first.
function FrameBuffer.begin(self: FrameBuffer, clearColor: any?)
	Draw.flush()
	if currentBoundFramebuffer == self then
		error("IllegalArgumentException: Do not begin() twice.", 2)
	end
	-- save last buffer
	self.lastBoundFramebuffer = currentBoundFramebuffer
	currentBoundFramebuffer = self
	FrameBuffer.bufferNesting += 1
	Core.batch:call({
		name = "bufferBegin",
		buffer = self,
		clear = if clearColor == nil then nil else clearColor:cpy(),
	})
end

-- Flushes the batch and draws into what was drawn into before.
function FrameBuffer.end_(self: FrameBuffer)
	Draw.flush()
	FrameBuffer.bufferNesting -= 1
	-- set last bound framebuffer as current
	currentBoundFramebuffer = self.lastBoundFramebuffer
	-- no longer bound, so nothing came last
	self.lastBoundFramebuffer = nil
	Core.batch:call({ name = "bufferEnd", buffer = self })
end

-- The buffer that is drawn into, or nil for the screen: Gl's, for ScreenUtils.
function FrameBuffer.getBound(): any?
	return currentBoundFramebuffer
end

function FrameBuffer.isBound(self: FrameBuffer): boolean
	return currentBoundFramebuffer == self
end

function FrameBuffer.getTexture(self: FrameBuffer): any
	return self.texture
end

function FrameBuffer.getWidth(self: FrameBuffer): number
	return self.texture.width
end

function FrameBuffer.getHeight(self: FrameBuffer): number
	return self.texture.height
end

-- Disposable's default, which upstream's buffers keep: never, even of one that is.
function FrameBuffer.isDisposed(_self: FrameBuffer): boolean
	return false
end

function FrameBuffer.dispose(self: FrameBuffer)
	self.texture:dispose()
end

return FrameBuffer
