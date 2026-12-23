--!strict
-- Rodustry: derived from Arc arc-core/src/arc/Graphics.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-23. Changes: all but OpenGL.

-- This interface encapsulates communication with the graphics processor: the screen's size and density, the frame's number
-- and time, and the cursor.
-- @author mzechner
--
-- A host makes a class whose metatable is this one, defines the abstract methods, and puts an instance in Core.graphics.
--
-- Abstract, as upstream's:
--   getWidth(), getHeight()                      the size of the client area in logical pixels
--   getBackBufferWidth(), getBackBufferHeight()  the size of the framebuffer in physical pixels
--   getFrameId()           the id of the current frame, from 0, one more each frame
--   getDeltaTime()         the time span between the current frame and the last frame in seconds
--   getFramesPerSecond()   the average number of frames per second
--   getPpiX(), getPpiY(), getPpcX(), getPpcY()   the pixels per inch, and per centimeter
--   getDensity()           the logical density of the display: 1 on a 160 dpi screen
--   setTitle(title), setVSync(vsync), getBufferFormat(), supportsExtension(extension)
--   isContinuousRendering(), setContinuousRendering(isContinuous), requestRendering(), isFullscreen()
--   newCursor(pixmap, xHotspot, yHotspot)        a Cursor, or nil if not supported
--   setCursor(cursor), setSystemCursor(systemCursor)   what cursor() calls
--   clearBuffer(r, g, b, a)                      not upstream's: what clear() does there with OpenGL
--   readPixels(framebuffer, x, y, width, height)   not upstream's: what ScreenUtils does there with OpenGL. It returns a
--                          buffer of width * height RGBA8888 pixels, the bottom row first, from what is drawn so far in the
--                          FrameBuffer, or on the screen for nil. (x, y) is the area's bottom left. What lies outside is 0. A
--                          host that has to draw first, or to wait for its pixels, does so in here: it may yield
--
-- OpenGL is the renderer's (docs/PLAN.md: gl-rendering), so getGL20, setGL20, getGL30, setGL30 and getGLVersion are left
-- out, and nothing supports instancing.
--
-- The other newCursors take their parameter's type: newCursorString(filename, scale?), and newCursorString(filename,
-- scaling, outlineColor, outlineScaling), and newCursorColor(pixmap, scaling, outlineColor, outlineThickness).
local Core = require("./Core")
local JavaEnum = require("../java/JavaEnum")
local Mathf = require("./math/Mathf")
local Num = require("../java/Num")
local OS = require("./util/OS")
local Pixmap = require("./graphics/Pixmap")
local Pixmaps = require("./graphics/Pixmaps")

local f32 = Num.f32

local Graphics = {}
Graphics.__index = Graphics

export type Graphics = any

-- Represents a mouse cursor. Create a cursor via newCursor(). To set the cursor use cursor(). A Cursor of a host's own has
-- a dispose().
--
-- The system's: a JavaEnum whose constants also have Java's methods, through their metatable, and a cursor field, so they
-- aren't frozen.
local SystemCursorMethods = {}
SystemCursorMethods.__index = SystemCursorMethods

local function systemCursor(name: string, ordinal: number): any
	-- cursor: the override cursor to use when setting this cursor.
	return setmetatable({ name = name, ordinal = ordinal, cursor = nil }, SystemCursorMethods)
end

local SystemCursor: { [string]: any } = table.freeze({
	arrow = systemCursor("arrow", 0),
	ibeam = systemCursor("ibeam", 1),
	crosshair = systemCursor("crosshair", 2),
	hand = systemCursor("hand", 3),
	horizontalResize = systemCursor("horizontalResize", 4),
	verticalResize = systemCursor("verticalResize", 5),
})

local function isSystemCursor(x: any): boolean
	return type(x) == "table" and getmetatable(x) == SystemCursorMethods
end

-- Sets the alias for this cursor.
function SystemCursorMethods.set(self: any, cursor: any?)
	self.cursor = cursor
end

function SystemCursorMethods.dispose(self: any)
	if self.cursor ~= nil and not isSystemCursor(self.cursor) then
		self.cursor:dispose()
		self.cursor = nil
	end
end

function SystemCursorMethods.toString(self: any): string
	return self.name
end

Graphics.Cursor = table.freeze({ SystemCursor = SystemCursor })

-- Class describing the bits per pixel, depth buffer precision, stencil precision and number of MSAA samples.
local BufferFormat = {}
BufferFormat.__index = BufferFormat

function BufferFormat.new(
	r: number,
	g: number,
	b: number,
	a: number,
	depth: number,
	stencil: number,
	samples: number,
	coverageSampling: boolean
): any
	return setmetatable({
		-- number of bits per color channel
		r = r,
		g = g,
		b = b,
		a = a,
		-- number of bits for depth and stencil buffer
		depth = depth,
		stencil = stencil,
		-- number of samples for multi-sample anti-aliasing (MSAA)
		samples = samples,
		-- whether coverage sampling anti-aliasing is used. in that case you have to clear the coverage buffer as well!
		coverageSampling = coverageSampling,
	}, BufferFormat)
end

function BufferFormat.toString(self: any): string
	return `r: {self.r}, g: {self.g}, b: {self.b}, a: {self.a}, depth: {self.depth}, stencil: {self.stencil}`
		.. `, num samples: {self.samples}, coverage sampling: {self.coverageSampling}`
end

Graphics.BufferFormat = BufferFormat

-- Returns whether OpenGL ES 3.0 is available.
function Graphics.isGL30Available(_self: Graphics): boolean
	return Core.gl30 ~= nil
end

-- Whether instancing with glVertexAttribDivisor and glDrawElementsInstanced is available on this platform.
function Graphics.supportsInstancing(self: Graphics): boolean
	return self:isGL30Available()
end

-- Clears the color buffer using the specified color: clear(r, g, b, a) or clear(color).
function Graphics.clear(self: Graphics, a: any, g: number?, b: number?, alpha: number?)
	if type(a) == "number" then
		self:clearBuffer(a, g, b, alpha)
	else
		self:clearBuffer(a.r, a.g, a.b, a.a)
	end
end

-- Returns whether this application is probably in portrait mode, e.g. if width < height.
function Graphics.isPortrait(self: Graphics): boolean
	return self:getWidth() < self:getHeight()
end

-- The aspect ratio, e.g. width/height
function Graphics.getAspect(self: Graphics): number
	return f32(f32(self:getWidth()) / f32(self:getHeight()))
end

-- Whether the window is 'hidden', e.g. whether width or height of the window is less than 2. This is due to Windows
-- reporting window size as 0 or 1 when minimized. This causes framebuffers to crash if resized.
function Graphics.isHidden(self: Graphics): boolean
	return self:getWidth() < 2 or self:getHeight() < 2
end

-- The safe area insets, in the order left-right-top-bottom.
function Graphics.getSafeInsets(_self: Graphics): { number }
	return { 0, 0, 0, 0 }
end

-- Sets the window to full-screen mode. Returns whether the operation succeeded.
function Graphics.setFullscreen(_self: Graphics, _fullscreen: boolean): boolean
	return false
end

-- Sets the window position on its current monitor.
function Graphics.setWindowPosition(_self: Graphics, _x: number, _y: number) end

-- Sets the window size in pixels.
function Graphics.setWindowSize(_self: Graphics, _width: number, _height: number) end

-- On iOS, sets the preferred frame rate. A value of 0 sets the maximum supported value for this device.
function Graphics.setPreferredFPS(_self: Graphics, _fps: number) end

-- Creates a new cursor by scaling a pixmap and adding an outline.
-- pixmap: The base pixmap. Unscaled. scaling: The factor by which to scale the base pixmap. outlineColor: The color of the
-- cursor's outline.
function Graphics.newCursorColor(
	self: Graphics,
	pixmap: any,
	scaling: number,
	outlineColor: any,
	outlineThickness: number
): any
	local out = pixmap:outline(outlineColor, outlineThickness)
	local out2 = Pixmaps.scale(out, scaling)

	if not Mathf.isPowerOfTwo(out2.width) then
		local old = out2
		out2 = Pixmaps.resize(out2, Mathf.nextPowerOfTwo(out2.width), Mathf.nextPowerOfTwo(out2.width))
		old:dispose()
	end

	out:dispose()
	pixmap:dispose()

	local cur = self:newCursor(out2, out2.width // 2, out2.height // 2)
	out2:dispose()
	return cur
end

-- Creates a new cursor by file name: the name of the cursor .png file, found in the internal file "cursors/{name}.png"
function Graphics.newCursorString(
	self: Graphics,
	filename: string,
	scale: number?,
	outlineColor: any?,
	outlineScaling: number?
): any
	local base = Pixmap.new(Core.files:internal("cursors/" .. filename .. ".png"))
	if outlineColor ~= nil then
		return self:newCursorColor(base, scale :: number, outlineColor, outlineScaling :: number)
	end
	local result = base
	if scale ~= nil and scale ~= 1 and not OS.isAndroid and not OS.isIos then
		result = Pixmaps.scale(base, base.width * scale, base.height * scale)
		base:dispose()
	end
	local cur = self:newCursor(result, result.width // 2, result.height // 2)
	result:dispose()
	return cur
end

-- Sets the cursor to the default value, e.g. SystemCursor.arrow.
function Graphics.restoreCursor(self: Graphics)
	self:cursor(SystemCursor.arrow)
end

-- Sets the display cursor.
function Graphics.cursor(self: Graphics, cursor: any)
	-- The last cursor used. Can be Cursor or SystemCursor.
	if self.lastCursor == cursor then
		return
	end
	if isSystemCursor(cursor) then
		if cursor.cursor ~= nil then
			self:setCursor(cursor.cursor)
		else
			self:setSystemCursor(cursor)
		end
	else
		self:setCursor(cursor)
	end
	self.lastCursor = cursor
end

function Graphics.dispose(_self: Graphics)
	for _, cursor in JavaEnum.values(SystemCursor :: any) do
		(cursor :: any):dispose()
	end
end

return Graphics
