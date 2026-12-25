--!strict
-- Rodustry: derived from Arc arc-core/src/arc/graphics/Color.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; overloads dispatch on arguments.

-- A color class, holding the r, g, b and alpha component as floats in the range [0,1]. All methods perform clamping on
-- the internal values after execution.
-- @author mzechner
--
-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does, and ints wrap and shift as Java's do
--   (bit32, Num.int32). tests/core/arc/graphics/Color.spec.luau holds every method to the results Arc's Color gave
--   (data/upstream/vectors/color.json), to the bit.
-- - Overloads by arity are optional arguments, and overloads by class are one method that tells them apart as it
--   runs: numbers by type(), a Color by its r field, a Vec3 by its x, an array (Color[] or float[]) as a table
--   without a metatable. So:
--   - new() is 0, 0, 0, 0; new(rgba8888) reads an int; new(r, g, b, a?) takes floats, a defaulting to 1; new(color)
--     copies.
--   - set(color), set(vec3), set(r, g, b) and set(r, g, b, a). Java's set(int rgba), an int overload of set(Color)'s
--     arity, is setInt.
--   - mul(color), mul(value) and mul(r, g, b, a); add and sub take a color, or r, g, b and an optional a.
--   - lerp(target, t), lerp(r, g, b, a, t), and lerp(colors, s) over a Luau array of Colors.
--   - The packers: Java's statics rgb565(r, g, b), rgba4444(r, g, b, a), rgb888(r, g, b), rgba8888(r, g, b, a),
--     argb8888(a, r, g, b) and abgr(r, g, b, a), called with numbers; c:rgb565() and its kin return the int, and
--     c:rgb565(value) and its kin set the color from one. toFloatBits(r, g, b, a) and toDoubleBits(r, g, b, a) take
--     floats, c:toFloatBits() and c:toDoubleBits() pack the color; their int overloads are toFloatBitsInt and
--     toDoubleBitsInt.
--   - hue(), saturation() and value() read; hue(amount) and its kin set.
--   - fromHsv(h, s, v) or fromHsv(hsv), a Luau array; toHsv fills one.
--   - HSVtoRGB(h, s, v), HSVtoRGB(h, s, v, alpha) and HSVtoRGB(h, s, v, targetColor), told apart by the fourth's
--     type. RGBtoHSV(color) or RGBtoHSV(r, g, b) returns a Luau array of three ints.
--   - muli(int rgba, float value) keeps its name; muli(int ca, int cb) is muliInt.
--   - valueOf(hex) and valueOf(color, hex).
-- - The setters r(float), g(float), b(float) and a(float) share their names with the fields, which hide them on an
--   instance: they take their parameter's type as a suffix, as a method named for a keyword does: rFloat, gFloat,
--   bFloat and aFloat.
-- - A hex string is read as Java's chars (UTF-16 code units, Obj.utf16), each digit by Character.digit, so a short
--   string errors where Java's charAt throws.
-- - toString(builder) appends to a StringBuilder in Java. The port has none: builder is a string, and the result,
--   the string Java's builder would hold, is returned. toString() is the hex alone.
-- - rand() and randHue() draw from Mathf.rand.
-- - Java's statics are made at the end, once the methods new() calls are in place.
local Character = require("../../java/Character")
local Mathf = require("../math/Mathf")
local Num = require("../../java/Num")
local Obj = require("../../java/Obj")
local Vec3 = require("../math/geom/Vec3")

local toInt, int32 = Num.toInt, Num.int32
local jmin, jmax = Num.min, Num.max

-- Num.f32, here so that the compiler puts it in place of each call.
local function f32(x: number): number
	return vector.create(x, 0).x
end

local band, bor, lshift, rshift = bit32.band, bit32.bor, bit32.lshift, bit32.rshift
local abs, floor, fmod = math.abs, math.floor, math.fmod
local readf32, writeu32 = buffer.readf32, buffer.writeu32

local Color = {}
Color.__index = Color

type Fields = {
	r: number,
	g: number,
	b: number,
	a: number,
}
export type Color = typeof(setmetatable({} :: Fields, Color))

-- 255f / 254f, rounded to a float as Java's constant is.
local ALPHA_EXPAND = f32(255 / 254)

-- Holds the HSV toHsv writes for hue(), saturation(), value() and their kin, shared as Java's static is.
local tmpHSV = { 0, 0, 0 }

-- For toDoubleBits and fromDouble: a double's bits.
local scratch = buffer.create(8)

-- Java's (a << 24) | (b << 16) | (c << 8) | d on ints.
local function pack(a: number, b: number, c: number, d: number): number
	return int32(bor(lshift(a, 24), lshift(b, 16), lshift(c, 8), d))
end

-- Java's (int)(x * scale), x a float and scale an int.
local function scaled(x: number, scale: number): number
	return toInt(f32(x * scale))
end

local function rgb565(r: number, g: number, b: number): number
	return int32(bor(lshift(scaled(r, 31), 11), lshift(scaled(g, 63), 5), scaled(b, 31)))
end

local function rgba4444(r: number, g: number, b: number, a: number): number
	return int32(bor(lshift(scaled(r, 15), 12), lshift(scaled(g, 15), 8), lshift(scaled(b, 15), 4), scaled(a, 15)))
end

local function rgb888(r: number, g: number, b: number): number
	return int32(bor(lshift(scaled(r, 255), 16), lshift(scaled(g, 255), 8), scaled(b, 255)))
end

local function rgba8888(r: number, g: number, b: number, a: number): number
	return pack(scaled(r, 255), scaled(g, 255), scaled(b, 255), scaled(a, 255))
end

-- Color.new(): all 0. Color.new(rgba8888): an int's color. Color.new(r, g, b, a?): the given components, clamped, a
-- defaulting to 1. Color.new(color): a copy.
function Color.new(r: any?, g: number?, b: number?, a: number?): Color
	local self = setmetatable({ r = 0, g = 0, b = 0, a = 0 } :: Fields, Color)
	if type(r) == "number" then
		if g == nil then
			self:rgba8888(r)
		else
			self.r = r
			self.g = g
			self.b = b :: number
			self.a = if a == nil then 1 else a
			self:clamp()
		end
	elseif r ~= nil then
		self:set(r)
	end
	return self
end

-- A Java String's chars: its UTF-16 code units.
local function chars(s: string): { number }
	if Obj.isAscii(s) then
		return { string.byte(s, 1, -1) }
	end
	return Obj.utf16(s)
end

-- Java's s.charAt(i), which throws past either end.
local function charAt(units: { number }, i: number): number
	if i < 0 or i >= #units then
		error(`StringIndexOutOfBoundsException: Index {i} out of bounds for length {#units}`, 3)
	end
	return units[i + 1]
end

-- Java's private parseHex: the chars' hex digits, the first worth 16, each one past it 1. A char that isn't a hex
-- digit counts -1, as Java's does.
local function parseHex(units: { number }, from: number, to: number): number
	local total = 0
	for i = from, to - 1 do
		total += Character.digit(charAt(units, i), 16) * (if i == from then 16 else 1)
	end
	return total
end

-- valueOf(hex): a new color from a hex string, RRGGBB or RRGGBBAA, with an optional '#'. valueOf(color, hex): sets
-- color from it.
function Color.valueOf(a: any, b: string?): Color
	local color: Color, hex: string
	if type(a) == "string" then
		color, hex = Color.new(), a
	else
		color, hex = a, b :: string
	end
	local units = chars(hex)
	local offset = if charAt(units, 0) == 35 then 1 else 0 -- '#'
	local r = parseHex(units, offset, offset + 2)
	local g = parseHex(units, offset + 2, offset + 4)
	local bl = parseHex(units, offset + 4, offset + 6)
	local al = if #units - offset ~= 8 then 255 else parseHex(units, offset + 6, offset + 8)
	return color:set(f32(r / 255), f32(g / 255), f32(bl / 255), f32(al / 255))
end

-- Encodes the ABGR int color as a float. The alpha is compressed to 0-254 to avoid using bits in the NaN range.
function Color.intToFloatColor(value: number): number
	return Num.intBitsToFloat(band(value, 0xfeffffff))
end

-- Converts the color from a float ABGR encoding to an int ABGR encoding, expanding the alpha from 0-254 to 0-255.
function Color.floatToIntColor(value: number): number
	local intBits = Num.floatToRawIntBits(value)
	return int32(bor(intBits, lshift(toInt(f32(rshift(intBits, 24) * ALPHA_EXPAND)), 24)))
end

-- toFloatBits(r, g, b, a): floats from 0 to 1 packed as ABGR, then as a float (intToFloatColor). c:toFloatBits():
-- this color, the same way.
function Color.toFloatBits(r: any, g: number?, b: number?, a: number?): number
	if type(r) ~= "number" then
		local self = r :: Color
		r, g, b, a = self.r, self.g, self.b, self.a
	end
	local red, green, blue, alpha = r :: number, g :: number, b :: number, a :: number
	if
		red >= 0
		and red <= 1
		and green >= 0
		and green <= 1
		and blue >= 0
		and blue <= 1
		and alpha >= 0
		and alpha <= 1
	then
		-- What the rest comes to for a color in range, as nearly all are, in one step. The alpha loses its lowest bit.
		local top = floor(f32(alpha * 255))
		writeu32(
			scratch,
			0,
			(top - top % 2) * 0x1000000
				+ floor(f32(blue * 255)) * 0x10000
				+ floor(f32(green * 255)) * 0x100
				+ floor(f32(red * 255))
		)
		return readf32(scratch, 0)
	end
	return Color.intToFloatColor(
		pack(scaled(a :: number, 255), scaled(b :: number, 255), scaled(g :: number, 255), scaled(r, 255))
	)
end

-- Java's toFloatBits(int r, int g, int b, int a): components from 0 to 255, unchecked, packed as ABGR.
function Color.toFloatBitsInt(r: number, g: number, b: number, a: number): number
	return Color.intToFloatColor(pack(a, b, g, r))
end

-- toDoubleBits(r, g, b, a): the rgba8888 int as a double's low 32 bits. c:toDoubleBits(): this color's.
function Color.toDoubleBits(r: any, g: number?, b: number?, a: number?): number
	if type(r) ~= "number" then
		local self = r :: Color
		r, g, b, a = self.r, self.g, self.b, self.a
	end
	buffer.writei32(scratch, 0, rgba8888(r, g :: number, b :: number, a :: number))
	buffer.writeu32(scratch, 4, 0)
	return buffer.readf64(scratch, 0)
end

-- Java's toDoubleBits(int r, int g, int b, int a): components from 0 to 255.
function Color.toDoubleBitsInt(r: number, g: number, b: number, a: number): number
	return Color.toDoubleBits(f32(r / 255), f32(g / 255), f32(b / 255), f32(a / 255))
end

-- Sets this color from the rgba8888 int in a double's low 32 bits.
function Color.fromDouble(self: Color, value: number): Color
	buffer.writef64(scratch, 0, value)
	return self:rgba8888(buffer.readi32(scratch, 0))
end

-- abgr(r, g, b, a): components from 0 to 255, unchecked, packed as ABGR. c:abgr(): this color, the same way.
function Color.abgr(r: any, g: number?, b: number?, a: number?): number
	if type(r) == "number" then
		return pack(a :: number, b :: number, g :: number, r)
	end
	local self = r :: Color
	return pack(scaled(self.a, 255), scaled(self.b, 255), scaled(self.g, 255), scaled(self.r, 255))
end

function Color.alpha(alpha: number): number
	return scaled(alpha, 255)
end

function Color.luminanceAlpha(luminance: number, alpha: number): number
	return int32(bor(lshift(scaled(luminance, 255), 8), scaled(alpha, 255)))
end

-- 4 0-255 RGBA components packed into an int.
function Color.packRgba(r: number, g: number, b: number, a: number): number
	return pack(r, g, b, a)
end

-- rgb565(r, g, b): floats packed as RGB565. c:rgb565(): this color's. c:rgb565(value): sets this color from an
-- RGB565 int.
function Color.rgb565(r: any, g: number?, b: number?): any
	if type(r) == "number" then
		return rgb565(r, g :: number, b :: number)
	end
	local self = r :: Color
	if g == nil then
		return rgb565(self.r, self.g, self.b)
	end
	local value = g
	self.r = f32(rshift(band(value, 0x0000F800), 11) / 31)
	self.g = f32(rshift(band(value, 0x000007E0), 5) / 63)
	self.b = f32(band(value, 0x0000001F) / 31)
	return self
end

-- rgba4444(r, g, b, a), c:rgba4444() and c:rgba4444(value), as rgb565.
function Color.rgba4444(r: any, g: number?, b: number?, a: number?): any
	if type(r) == "number" then
		return rgba4444(r, g :: number, b :: number, a :: number)
	end
	local self = r :: Color
	if g == nil then
		return rgba4444(self.r, self.g, self.b, self.a)
	end
	local value = g
	self.r = f32(rshift(band(value, 0x0000f000), 12) / 15)
	self.g = f32(rshift(band(value, 0x00000f00), 8) / 15)
	self.b = f32(rshift(band(value, 0x000000f0), 4) / 15)
	self.a = f32(band(value, 0x0000000f) / 15)
	return self
end

-- rgb888(r, g, b), c:rgb888() and c:rgb888(value), as rgb565.
function Color.rgb888(r: any, g: number?, b: number?): any
	if type(r) == "number" then
		return rgb888(r, g :: number, b :: number)
	end
	local self = r :: Color
	if g == nil then
		return rgb888(self.r, self.g, self.b)
	end
	local value = g
	self.r = f32(rshift(band(value, 0x00ff0000), 16) / 255)
	self.g = f32(rshift(band(value, 0x0000ff00), 8) / 255)
	self.b = f32(band(value, 0x000000ff) / 255)
	return self
end

-- rgba8888(r, g, b, a), c:rgba8888() and c:rgba8888(value), as rgb565.
function Color.rgba8888(r: any, g: number?, b: number?, a: number?): any
	if type(r) == "number" then
		return rgba8888(r, g :: number, b :: number, a :: number)
	end
	local self = r :: Color
	if g == nil then
		return rgba8888(self.r, self.g, self.b, self.a)
	end
	local value = g
	self.r = f32(rshift(band(value, 0xff000000), 24) / 255)
	self.g = f32(rshift(band(value, 0x00ff0000), 16) / 255)
	self.b = f32(rshift(band(value, 0x0000ff00), 8) / 255)
	self.a = f32(band(value, 0x000000ff) / 255)
	return self
end

-- argb8888(a, r, g, b), c:argb8888() and c:argb8888(value), as rgb565.
function Color.argb8888(a: any, r: number?, g: number?, b: number?): any
	if type(a) == "number" then
		return pack(scaled(a, 255), scaled(r :: number, 255), scaled(g :: number, 255), scaled(b :: number, 255))
	end
	local self = a :: Color
	if r == nil then
		return pack(scaled(self.a, 255), scaled(self.r, 255), scaled(self.g, 255), scaled(self.b, 255))
	end
	local value = r
	self.a = f32(rshift(band(value, 0xff000000), 24) / 255)
	self.r = f32(rshift(band(value, 0x00ff0000), 16) / 255)
	self.g = f32(rshift(band(value, 0x0000ff00), 8) / 255)
	self.b = f32(band(value, 0x000000ff) / 255)
	return self
end

-- Sets the Color components using the specified float value in the format ABGR8888.
function Color.abgr8888(self: Color, value: number): Color
	local c = Color.floatToIntColor(value)
	self.a = f32(rshift(band(c, 0xff000000), 24) / 255)
	self.b = f32(rshift(band(c, 0x00ff0000), 16) / 255)
	self.g = f32(rshift(band(c, 0x0000ff00), 8) / 255)
	self.r = f32(band(c, 0x000000ff) / 255)
	return self
end

-- Creates a grayscale color.
function Color.grays(value: number): Color
	return Color.new(value, value, value)
end

-- Creates a color from 0-255 scaled RGB values.
function Color.rgb(r: number, g: number, b: number): Color
	return Color.new(f32(r / 255), f32(g / 255), f32(b / 255))
end

function Color.rand(self: Color): Color
	return self:set(Mathf.random(), Mathf.random(), Mathf.random(), 1)
end

function Color.randHue(self: Color): Color
	self:fromHsv(Mathf.random(360), 1, 1)
	self.a = 1
	return self
end

-- Returns the difference of all the HSV components combined.
function Color.diff(self: Color, other: Color): number
	local hue = f32(abs(f32(self:hue() - other:hue())) / 360)
	local value = abs(f32(self:value() - other:value()))
	return f32(f32(hue + value) + abs(f32(self:saturation() - other:saturation())))
end

-- Shorthand for rgba8888().
function Color.rgba(self: Color): number
	return rgba8888(self.r, self.g, self.b, self.a)
end

-- set(color): copies a Color. set(vec3): r, g and b from a Vec3's x, y and z, clamped. set(r, g, b) and
-- set(r, g, b, a): the given components, clamped.
function Color.set(self: Color, r: any, g: number?, b: number?, a: number?): Color
	if type(r) == "number" then
		if g == nil then
			error("Color.set(int rgba) is setInt", 2)
		end
		self.r = r
		self.g = g
		self.b = b :: number
		if a ~= nil then
			self.a = a
		end
		return self:clamp()
	elseif r.r ~= nil then
		local color = r :: Color
		self.r = color.r
		self.g = color.g
		self.b = color.b
		self.a = color.a
		return self
	end
	return self:set(r.x, r.y, r.z)
end

-- Java's set(int rgba): this color from an rgba8888 int.
function Color.setInt(self: Color, rgba: number): Color
	return self:rgba8888(rgba)
end

-- mul(color): multiplies each component by the color's. mul(value): r, g and b by value. mul(r, g, b, a): each by
-- the given one. Clamped.
function Color.mul(self: Color, r: any, g: number?, b: number?, a: number?): Color
	if type(r) == "number" then
		if g == nil then
			self.r = f32(self.r * r)
			self.g = f32(self.g * r)
			self.b = f32(self.b * r)
		else
			self.r = f32(self.r * r)
			self.g = f32(self.g * g)
			self.b = f32(self.b * (b :: number))
			self.a = f32(self.a * (a :: number))
		end
	else
		local color = r :: Color
		self.r = f32(self.r * color.r)
		self.g = f32(self.g * color.g)
		self.b = f32(self.b * color.b)
		self.a = f32(self.a * color.a)
	end
	return self:clamp()
end

-- Multiplies RGBA components of this Color with the given value.
function Color.mula(self: Color, value: number): Color
	self.r = f32(self.r * value)
	self.g = f32(self.g * value)
	self.b = f32(self.b * value)
	self.a = f32(self.a * value)
	return self:clamp()
end

-- add(color): adds the color's r, g and b. add(r, g, b) and add(r, g, b, a): adds the given components. Clamped.
function Color.add(self: Color, r: any, g: number?, b: number?, a: number?): Color
	if type(r) == "number" then
		self.r = f32(self.r + r)
		self.g = f32(self.g + (g :: number))
		self.b = f32(self.b + (b :: number))
		if a ~= nil then
			self.a = f32(self.a + a)
		end
	else
		local color = r :: Color
		self.r = f32(self.r + color.r)
		self.g = f32(self.g + color.g)
		self.b = f32(self.b + color.b)
	end
	return self:clamp()
end

-- sub(color): subtracts the color's r, g and b. sub(r, g, b) and sub(r, g, b, a): subtracts the given components.
-- Clamped.
function Color.sub(self: Color, r: any, g: number?, b: number?, a: number?): Color
	if type(r) == "number" then
		self.r = f32(self.r - r)
		self.g = f32(self.g - (g :: number))
		self.b = f32(self.b - (b :: number))
		if a ~= nil then
			self.a = f32(self.a - a)
		end
	else
		local color = r :: Color
		self.r = f32(self.r - color.r)
		self.g = f32(self.g - color.g)
		self.b = f32(self.b - color.b)
	end
	return self:clamp()
end

-- Clamps this Color's components to a valid range [0 - 1]. NaN stays NaN, as Java's comparisons leave it.
function Color.clamp(self: Color): Color
	if self.r < 0 then
		self.r = 0
	elseif self.r > 1 then
		self.r = 1
	end
	if self.g < 0 then
		self.g = 0
	elseif self.g > 1 then
		self.g = 1
	end
	if self.b < 0 then
		self.b = 0
	elseif self.b > 1 then
		self.b = 1
	end
	if self.a < 0 then
		self.a = 0
	elseif self.a > 1 then
		self.a = 1
	end
	return self
end

-- Returns the sum of the RGB values of this color.
function Color.sum(self: Color): number
	return f32(f32(self.r + self.g) + self.b)
end

-- Inverts this color's RGB.
function Color.inv(self: Color): Color
	self.r = f32(1 - self.r)
	self.g = f32(1 - self.g)
	self.b = f32(1 - self.b)
	return self
end

-- Java's r(float r): sets r, unclamped.
function Color.rFloat(self: Color, r: number): Color
	self.r = r
	return self
end

-- Java's g(float g).
function Color.gFloat(self: Color, g: number): Color
	self.g = g
	return self
end

-- Java's b(float b).
function Color.bFloat(self: Color, b: number): Color
	self.b = b
	return self
end

-- Java's a(float a).
function Color.aFloat(self: Color, a: number): Color
	self.a = a
	return self
end

function Color.mulA(self: Color, a: number): Color
	self.a = f32(self.a * a)
	return self
end

-- Java's lerp(Color[] colors, float s): the color s of the way along colors, a Luau array, opaque.
local function lerpColors(self: Color, colors: { Color }, s: number): Color
	local l = #colors
	local along = f32(s * (l - 1))
	local a = colors[Mathf.clampInt(toInt(along), 0, l - 1) + 1]
	local b = colors[Mathf.clampInt(toInt(f32(along + 1)), 0, l - 1) + 1]
	local n = f32(along - f32(toInt(along)))
	local i = f32(1 - n)
	return self:set(
		f32(f32(a.r * i) + f32(b.r * n)),
		f32(f32(a.g * i) + f32(b.g * n)),
		f32(f32(a.b * i) + f32(b.b * n)),
		1
	)
end

-- lerp(target, t): moves this color t of the way to target. lerp(r, g, b, a, t): to the given components.
-- lerp(colors, s): see lerpColors. Clamped.
function Color.lerp(self: Color, r: any, g: any, b: number?, a: number?, t: number?): Color
	local tr, tg, tb, ta, by
	if type(r) == "number" then
		tr, tg, tb, ta, by = r, g :: number, b :: number, a :: number, t :: number
	elseif getmetatable(r) == nil then
		return lerpColors(self, r, g)
	else
		local target = r :: Color
		tr, tg, tb, ta, by = target.r, target.g, target.b, target.a, g :: number
	end
	self.r = f32(self.r + f32(by * f32(tr - self.r)))
	self.g = f32(self.g + f32(by * f32(tg - self.g)))
	self.b = f32(self.b + f32(by * f32(tb - self.b)))
	self.a = f32(self.a + f32(by * f32(ta - self.a)))
	return self:clamp()
end

-- Multiplies the RGB values by the alpha.
function Color.premultiplyAlpha(self: Color): Color
	self.r = f32(self.r * self.a)
	self.g = f32(self.g * self.a)
	self.b = f32(self.b * self.a)
	return self
end

-- Euclidean distance from the other color, based on RGB components.
function Color.dst(self: Color, other: Color): number
	return Vec3.dst(self.r, self.g, self.b, other.r, other.g, other.b)
end

function Color.write(self: Color, to: Color): Color
	return to:set(self)
end

-- hue(): this color's hue, in degrees. hue(amount): sets it.
function Color.hue(self: Color, amount: number?): any
	self:toHsv(tmpHSV)
	if amount == nil then
		return tmpHSV[1]
	end
	tmpHSV[1] = amount
	return self:fromHsv(tmpHSV)
end

-- saturation(): this color's saturation. saturation(amount): sets it.
function Color.saturation(self: Color, amount: number?): any
	self:toHsv(tmpHSV)
	if amount == nil then
		return tmpHSV[2]
	end
	tmpHSV[2] = amount
	return self:fromHsv(tmpHSV)
end

-- value(): this color's value (brightness). value(amount): sets it.
function Color.value(self: Color, amount: number?): any
	self:toHsv(tmpHSV)
	if amount == nil then
		return tmpHSV[3]
	end
	tmpHSV[3] = amount
	return self:fromHsv(tmpHSV)
end

function Color.shiftHue(self: Color, amount: number): Color
	self:toHsv(tmpHSV)
	tmpHSV[1] = f32(tmpHSV[1] + amount)
	return self:fromHsv(tmpHSV)
end

function Color.shiftSaturation(self: Color, amount: number): Color
	self:toHsv(tmpHSV)
	tmpHSV[2] = f32(tmpHSV[2] + amount)
	return self:fromHsv(tmpHSV)
end

function Color.shiftValue(self: Color, amount: number): Color
	self:toHsv(tmpHSV)
	tmpHSV[3] = f32(tmpHSV[3] + amount)
	return self:fromHsv(tmpHSV)
end

-- Equal to another Color (not a subclass's instance) that packs to the same ABGR int.
function Color.equals(self: Color, o: any): boolean
	if rawequal(self, o) then
		return true
	elseif type(o) ~= "table" or getmetatable(o) ~= getmetatable(self) then
		return false
	end
	return self:abgr() == (o :: Color):abgr()
end

-- Float.floatToIntBits of a component, or 0 for either zero.
local function componentHash(x: number): number
	return if x ~= 0 then Num.floatToIntBits(x) else 0
end

function Color.hashCode(self: Color): number
	local result = componentHash(self.r)
	result = int32(Num.imul(31, result) + componentHash(self.g))
	result = int32(Num.imul(31, result) + componentHash(self.b))
	result = int32(Num.imul(31, result) + componentHash(self.a))
	return result
end

-- The color as a hex string, RRGGBBAA. toString(builder): what Java's toString(StringBuilder) leaves in a builder
-- that held builder: the hex appended, then the whole padded with leading zeros to 8 chars.
function Color.toString(self: Color, builder: string?): string
	local hex = string.format("%x", rgba8888(self.r, self.g, self.b, self.a) % 4294967296)
	local out = (builder or "") .. hex
	local length = if Obj.isAscii(out) then #out else #Obj.utf16(out)
	if length < 8 then
		out = string.rep("0", 8 - length) .. out
	end
	return out
end

Color.__tostring = function(self: Color): string
	return self:toString()
end

-- Java's switch over the sextant i of an HSV conversion: r, g and b from v, p, q and t.
local function sextant(i: number, v: number, p: number, q: number, t: number): (number, number, number)
	if i == 0 then
		return v, t, p
	elseif i == 1 then
		return q, v, p
	elseif i == 2 then
		return p, v, t
	elseif i == 3 then
		return p, q, v
	elseif i == 4 then
		return t, p, v
	end
	return v, p, q
end

-- fromHsv(h, s, v): sets r, g and b from a hue in degrees (0 to 360), a saturation and a value (0 to 1), then
-- clamps. fromHsv(hsv): from a Luau array of the three.
function Color.fromHsv(self: Color, h: any, s: number?, v: number?): Color
	if type(h) == "table" then
		h, s, v = h[1], h[2], h[3]
	end
	local sat, value = s :: number, v :: number
	local x = fmod(f32(f32(h / 60) + 6), 6)
	local i = toInt(x)
	local f = f32(x - i)
	local p = f32(value * f32(1 - sat))
	local q = f32(value * f32(1 - f32(sat * f)))
	local t = f32(value * f32(1 - f32(sat * f32(1 - f))))
	self.r, self.g, self.b = sextant(i, value, p, q, t)
	return self:clamp()
end

-- Writes this color's hue, saturation and value into hsv, a Luau array, and returns it.
function Color.toHsv(self: Color, hsv: { number }): { number }
	local r, g, b = self.r, self.g, self.b
	local max = jmax(jmax(r, g), b)
	local min = jmin(jmin(r, g), b)
	local range = f32(max - min)
	if range == 0 then
		hsv[1] = 0
	elseif max == r then
		hsv[1] = fmod(f32(f32(f32(60 * f32(g - b)) / range) + 360), 360)
	elseif max == g then
		hsv[1] = f32(f32(f32(60 * f32(b - r)) / range) + 120)
	else
		hsv[1] = f32(f32(f32(60 * f32(r - g)) / range) + 240)
	end
	if max > 0 then
		hsv[2] = f32(1 - f32(min / max))
	else
		hsv[2] = 0
	end
	hsv[3] = max
	return hsv
end

-- Java's HSVtoRGB(h, s, v, targetColor): hue 0-360, saturation and value 0-100, clamped to those ranges, into the
-- target's r, g and b.
local function hsvToRgb(h: number, s: number, v: number, targetColor: Color): Color
	if h == 360 then
		h = 359
	end
	h = f32(jmax(0, jmin(360, h)))
	s = f32(jmax(0, jmin(100, s)))
	v = f32(jmax(0, jmin(100, v)))
	s = f32(s / 100)
	v = f32(v / 100)
	h = f32(h / 60)
	local i = Mathf.floor(h)
	local f = f32(h - i)
	local p = f32(v * f32(1 - s))
	local q = f32(v * f32(1 - f32(s * f)))
	local t = f32(v * f32(1 - f32(s * f32(1 - f))))
	local r, g, b = sextant(i, v, p, q, t)
	targetColor:set(r, g, b, targetColor.a)
	return targetColor
end

-- HSVtoRGB(h, s, v): a new opaque color from a hue (0-360), saturation and value (0-100). HSVtoRGB(h, s, v, alpha):
-- with that alpha, unclamped. HSVtoRGB(h, s, v, targetColor): into targetColor, keeping its alpha.
function Color.HSVtoRGB(h: number, s: number, v: number, last: any?): Color
	if type(last) == "number" then
		local c = Color.HSVtoRGB(h, s, v)
		c.a = last
		return c
	elseif last ~= nil then
		return hsvToRgb(h, s, v, last)
	end
	return hsvToRgb(h, s, v, Color.new(1, 1, 1, 1))
end

-- RGBtoHSV(color) or RGBtoHSV(r, g, b): a Luau array of the hue (0-360), saturation and value (0-100), as ints.
function Color.RGBtoHSV(r: any, g: number?, b: number?): { number }
	if type(r) ~= "number" then
		local c = r :: Color
		r, g, b = c.r, c.g, c.b
	end
	local red, green, blue = r :: number, g :: number, b :: number
	local min = jmin(jmin(red, green), blue)
	local max = jmax(jmax(red, green), blue)
	local v = max
	local delta = f32(max - min)
	local h, s
	if max ~= 0 then
		s = f32(delta / max)
	else
		return { Mathf.round(0), Mathf.round(0), Mathf.round(v) }
	end
	if delta == 0 then
		h = 0
	elseif red == max then
		h = f32(f32(green - blue) / delta)
	elseif green == max then
		h = f32(2 + f32(f32(blue - red) / delta))
	else
		h = f32(4 + f32(f32(red - green) / delta))
	end
	h = f32(h * 60)
	if h < 0 then
		h = f32(h + 360)
	end
	s = f32(s * 100)
	v = f32(v * 100)
	return { Mathf.round(h), Mathf.round(s), Mathf.round(v) }
end

-- A copy of this color.
function Color.cpy(self: Color): Color
	return Color.new(self)
end

-- Java's private clampf: (int)value clamped to 0-255.
local function clampf(value: number): number
	return math.min(math.max(toInt(value), 0), 255)
end

-- R value of a RGBA packed color.
function Color.ri(rgba: number): number
	return rshift(band(rgba, 0xff000000), 24)
end

-- G value of a RGBA packed color.
function Color.gi(rgba: number): number
	return rshift(band(rgba, 0x00ff0000), 16)
end

-- B value of a RGBA packed color.
function Color.bi(rgba: number): number
	return rshift(band(rgba, 0x0000ff00), 8)
end

-- A value of a RGBA packed color.
function Color.ai(rgba: number): number
	return band(rgba, 0x000000ff)
end

-- Java's muli(int ca, int cb): multiplies 2 RGBA colors together.
function Color.muliInt(ca: number, cb: number): number
	local r, g, b, a = Color.ri(ca), Color.gi(ca), Color.bi(ca), Color.ai(ca)
	local r2, g2, b2, a2 = Color.ri(cb), Color.gi(cb), Color.bi(cb), Color.ai(cb)
	return pack(
		clampf(f32(r * r2 / 255)),
		clampf(f32(g * g2 / 255)),
		clampf(f32(b * b2 / 255)),
		clampf(f32(a * a2 / 255))
	)
end

-- Multiplies a RGBA color by a float. Alpha channels are not multiplied.
function Color.muli(rgba: number, value: number): number
	local r, g, b, a = Color.ri(rgba), Color.gi(rgba), Color.bi(rgba), Color.ai(rgba)
	return pack(clampf(f32(r * value)), clampf(f32(g * value)), clampf(f32(b * value)), a)
end

-- Java's statics, made here once the methods new() calls are in place.
Color.white = Color.new(1, 1, 1, 1)
Color.lightGray = Color.new(0xbfbfbfff)
Color.gray = Color.new(0x7f7f7fff)
Color.darkGray = Color.new(0x3f3f3fff)
Color.black = Color.new(0, 0, 0, 1)
Color.clear = Color.new(0, 0, 0, 0)

-- Convenience for frequently used white:toFloatBits().
Color.whiteFloatBits = Color.white:toFloatBits()
Color.clearFloatBits = Color.clear:toFloatBits()
Color.blackFloatBits = Color.black:toFloatBits()

Color.whiteRgba = Color.white:rgba()
Color.clearRgba = Color.clear:rgba()
Color.blackRgba = Color.black:rgba()

Color.blue = Color.new(0, 0, 1, 1)
Color.navy = Color.new(0, 0, 0.5, 1)
Color.royal = Color.new(0x4169e1ff)
Color.slate = Color.new(0x708090ff)
Color.sky = Color.new(0x87ceebff)
Color.cyan = Color.new(0, 1, 1, 1)
Color.teal = Color.new(0, 0.5, 0.5, 1)

Color.green = Color.new(0x00ff00ff)
Color.acid = Color.new(0x7fff00ff)
Color.lime = Color.new(0x32cd32ff)
Color.forest = Color.new(0x228b22ff)
Color.olive = Color.new(0x6b8e23ff)

Color.yellow = Color.new(0xffff00ff)
Color.gold = Color.new(0xffd700ff)
Color.goldenrod = Color.new(0xdaa520ff)
Color.orange = Color.new(0xffa500ff)

Color.brown = Color.new(0x8b4513ff)
Color.tan = Color.new(0xd2b48cff)
Color.brick = Color.new(0xb22222ff)

Color.red = Color.new(0xff0000ff)
Color.scarlet = Color.new(0xff341cff)
Color.crimson = Color.new(0xdc143cff)
Color.coral = Color.new(0xff7f50ff)
Color.salmon = Color.new(0xfa8072ff)
Color.pink = Color.new(0xff69b4ff)
Color.magenta = Color.new(1, 0, 1, 1)

Color.purple = Color.new(0xa020f0ff)
Color.violet = Color.new(0xee82eeff)
Color.maroon = Color.new(0xb03060ff)

return Color
