--!strict
--!native
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Rect.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; overloads dispatch on arguments.

-- Encapsulates a 2D rectangle defined by its corner point in the bottom left and its extents in x (width) and y
-- (height).
-- @author badlogicgames@gmail.com
--
-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does, and the spec holds Rect to Java's bits.
-- - Overloads by class are one method that tells them apart as it runs: numbers by type(), and an object by its
--   fields, so a subclass passes as its class does: one with a width is a Rect, one with a radius a Circle, and any
--   other with an x a Vec2. contains with six or eight numbers is Java's static contains, and with a Rect first the
--   instance one. merge(Vec2[]) takes a Luau array of Vec2, which has none of those fields.
-- - toString() writes floats as Java's Float.toString() does (Num.floatToString), and fromString() reads them as
--   Float.parseFloat() does (Num.parseFloat).
-- - hashCode() and equals() read each float's raw bits, as Java's do. A NaN's payload is whatever Luau's arithmetic
--   gave it, where Java's depends on the processor.
-- - It implements Shape2D, which has no default methods to copy.
local Num = require("../../../java/Num")

local int32, imul = Num.int32, Num.imul
local floatToString = Num.floatToString

local Rect = {}
Rect.__index = Rect

type Fields = {
	x: number,
	y: number,
	width: number,
	height: number,
}

export type Rect = typeof(setmetatable({} :: Fields, Rect))

local scratch = buffer.create(4)

-- Num.f32, which the compiler inlines only from its own module.
local function f32(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readf32(scratch, 0)
end

-- Float.floatToRawIntBits: a float's bits as a signed int, a NaN's payload included.
local function floatToRawIntBits(x: number): number
	buffer.writef32(scratch, 0, x)
	return buffer.readi32(scratch, 0)
end

-- new(): a rectangle with all values zero. new(x, y, width, height): with the given corner point in the bottom left
-- and dimensions. new(rect): a copy of another rectangle.
function Rect.new(a: any?, y: number?, width: number?, height: number?): Rect
	if type(a) == "table" then
		return setmetatable({ x = a.x, y = a.y, width = a.width, height = a.height } :: Fields, Rect)
	end
	return setmetatable(
		{ x = (a or 0) :: number, y = y or 0, width = width or 0, height = height or 0 } :: Fields,
		Rect
	)
end

-- Static temporary rectangles. Use with care! Use only when sure other code will not also use them.
Rect.tmp = Rect.new()
Rect.tmp2 = Rect.new()

-- setCentered(x, y, size): a size by size square centered on (x, y). setCentered(x, y, width, height): a width by
-- height rectangle centered there.
function Rect.setCentered(self: Rect, x: number, y: number, width: number, height: number?): Rect
	local h = if height == nil then width else height
	-- set, in place: every hitbox comes through here (bench/)
	self.x = f32(x - f32(width / 2))
	self.y = f32(y - f32(h / 2))
	self.width = width
	self.height = h
	return self
end

-- set(x, y, width, height): the bottom-left corner and the dimensions. set(rect): the values of another rectangle.
-- Returns this rectangle for chaining.
function Rect.set(self: Rect, a: any, y: number?, width: number?, height: number?): Rect
	if type(a) == "number" then
		self.x = a
		self.y = y :: number
		self.width = width :: number
		self.height = height :: number
	else
		self.x = a.x
		self.y = a.y
		self.width = a.width
		self.height = a.height
	end
	return self
end

-- The x-coordinate of the bottom left corner.
function Rect.getX(self: Rect): number
	return self.x
end

-- Sets the x-coordinate of the bottom left corner. Returns this rectangle for chaining.
function Rect.setX(self: Rect, x: number): Rect
	self.x = x
	return self
end

-- The y-coordinate of the bottom left corner.
function Rect.getY(self: Rect): number
	return self.y
end

-- Sets the y-coordinate of the bottom left corner. Returns this rectangle for chaining.
function Rect.setY(self: Rect, y: number): Rect
	self.y = y
	return self
end

function Rect.getWidth(self: Rect): number
	return self.width
end

-- Sets the width of this rectangle. Returns this rectangle for chaining.
function Rect.setWidth(self: Rect, width: number): Rect
	self.width = width
	return self
end

function Rect.getHeight(self: Rect): number
	return self.height
end

-- Sets the height of this rectangle. Returns this rectangle for chaining.
function Rect.setHeight(self: Rect, height: number): Rect
	self.height = height
	return self
end

-- Sets the Vec2 to the coordinates of this rectangle and returns it.
function Rect.getPosition(self: Rect, position: any): any
	return position:set(self.x, self.y)
end

-- setPosition(position): the bottom-left corner from a Vec2. setPosition(x, y): from x and y. Returns this rectangle
-- for chaining.
function Rect.setPosition(self: Rect, a: any, y: number?): Rect
	if y ~= nil then
		self.x = a
		self.y = y
	else
		self.x = a.x
		self.y = a.y
	end
	return self
end

function Rect.move(self: Rect, cx: number, cy: number): Rect
	self.x = f32(self.x + cx)
	self.y = f32(self.y + cy)
	return self
end

-- setSize(width, height): the width and height of this rectangle. setSize(sizeXY): both the same. Returns this
-- rectangle for chaining.
function Rect.setSize(self: Rect, width: number, height: number?): Rect
	self.width = width
	self.height = if height == nil then width else height
	return self
end

-- Sets the Vec2 to the size of this rectangle and returns it.
function Rect.getSize(self: Rect, size: any): any
	return size:set(self.width, self.height)
end

-- Whether the box (x, y, width, height) holds the box (rx, ry, rwidth, rheight) strictly inside it.
local function holds(
	x: number,
	y: number,
	w: number,
	h: number,
	rx: number,
	ry: number,
	rw: number,
	rh: number
): boolean
	local xmax = f32(rx + rw)
	local ymax = f32(ry + rh)
	local right = f32(x + w)
	local top = f32(y + h)
	return ((rx > x and rx < right) and (xmax > x and xmax < right))
		and ((ry > y and ry < top) and (ymax > y and ymax < top))
end

-- Rect.contains(x, y, width, height, px, py): whether the box holds the point (px, py).
-- Rect.contains(x, y, width, height, rx, ry, rwidth, rheight): whether the box holds the other box strictly inside.
-- rect:contains(x, y), rect:contains(point): whether the point, as x and y or a Vec2, is in the rectangle.
-- rect:contains(circle): whether the circle is in it. rect:contains(rect): whether the other rectangle is strictly
-- inside it.
function Rect.contains(a: any, b: any, c: number?, d: number?, e: number?, f: number?, g: number?, h: number?): boolean
	if type(a) == "number" then
		local x, y, w, ht, px, py = a, b :: number, c :: number, d :: number, e :: number, f :: number
		if g == nil then
			return x <= px and f32(x + w) >= px and y <= py and f32(y + ht) >= py
		end
		return holds(x, y, w, ht, px, py, g, h :: number)
	end
	local self = a :: Rect
	local px: number, py: number
	if type(b) == "number" then
		px, py = b, c :: number
	elseif b.width ~= nil then
		return holds(self.x, self.y, self.width, self.height, b.x, b.y, b.width, b.height)
	elseif b.radius ~= nil then
		local r = b.radius
		return (f32(b.x - r) >= self.x)
			and (f32(b.x + r) <= f32(self.x + self.width))
			and (f32(b.y - r) >= self.y)
			and (f32(b.y + r) <= f32(self.y + self.height))
	else
		px, py = b.x, b.y
	end
	return self.x <= px and f32(self.x + self.width) >= px and self.y <= py and f32(self.y + self.height) >= py
end

-- overlaps(r): whether this rectangle overlaps the other rectangle. overlaps(rx, ry, rwidth, rheight): the box.
function Rect.overlaps(self: Rect, a: any, ry: number?, rwidth: number?, rheight: number?): boolean
	local rx: number, rw: number, rh: number, y: number
	if type(a) == "number" then
		rx, y, rw, rh = a, ry :: number, rwidth :: number, rheight :: number
	else
		rx, y, rw, rh = a.x, a.y, a.width, a.height
	end
	return self.x < f32(rx + rw)
		and f32(self.x + self.width) > rx
		and self.y < f32(y + rh)
		and f32(self.y + self.height) > y
end

-- grow(amount): grows by amount on each axis, keeping the center. grow(amountX, amountY): by each on its axis.
function Rect.grow(self: Rect, amountX: number, amountY: number?): Rect
	local ay = if amountY == nil then amountX else amountY
	self.x = f32(self.x - f32(amountX / 2))
	self.y = f32(self.y - f32(ay / 2))
	self.width = f32(self.width + amountX)
	self.height = f32(self.height + ay)
	return self
end

-- merge(rect): merges this rectangle with the other rectangle. merge(x, y), merge(vec): with a point. merge(vecs):
-- with each point in a Luau array of Vec2. The rectangle should not have negative width or negative height. Returns
-- this rectangle for chaining.
function Rect.merge(self: Rect, a: any, b: number?): Rect
	local minX: number, maxX: number, minY: number, maxY: number
	if type(a) == "number" then
		local y = b :: number
		minX = Num.min(self.x, a)
		maxX = Num.max(f32(self.x + self.width), a)
		minY = Num.min(self.y, y)
		maxY = Num.max(f32(self.y + self.height), y)
	elseif a.width ~= nil then
		minX = Num.min(self.x, a.x)
		maxX = Num.max(f32(self.x + self.width), f32(a.x + a.width))
		minY = Num.min(self.y, a.y)
		maxY = Num.max(f32(self.y + self.height), f32(a.y + a.height))
	elseif a.x ~= nil then
		return self:merge(a.x, a.y)
	else
		minX = self.x
		maxX = f32(self.x + self.width)
		minY = self.y
		maxY = f32(self.y + self.height)
		for _, v in a do
			minX = Num.min(minX, v.x)
			maxX = Num.max(maxX, v.x)
			minY = Num.min(minY, v.y)
			maxY = Num.max(maxY, v.y)
		end
	end
	self.x = minX
	self.width = f32(maxX - minX)
	self.y = minY
	self.height = f32(maxY - minY)
	return self
end

-- "Fixes" negative size dimensions.
function Rect.normalize(self: Rect): Rect
	if self.width < 0 then
		self.x = f32(self.x + self.width)
		self.width = -self.width
	end
	if self.height < 0 then
		self.y = f32(self.y + self.height)
		self.height = -self.height
	end
	return self
end

-- The aspect ratio (width / height) of this rectangle: NaN if height is 0, to avoid ArithmeticException.
function Rect.getAspectRatio(self: Rect): number
	if self.height == 0 then
		return 0 / 0
	end
	return f32(self.width / self.height)
end

-- Sets the Vec2 to the center of the rectangle and returns it.
function Rect.getCenter(self: Rect, vector: any): any
	vector.x = f32(self.x + f32(self.width / 2))
	vector.y = f32(self.y + f32(self.height / 2))
	return vector
end

-- setCenter(x, y), setCenter(position): moves this rectangle so that its center point is at the position. Returns
-- this for chaining.
function Rect.setCenter(self: Rect, a: any, b: number?): Rect
	local x: number, y: number
	if b ~= nil then
		x, y = a, b
	else
		x, y = a.x, a.y
	end
	self:setPosition(f32(x - f32(self.width / 2)), f32(y - f32(self.height / 2)))
	return self
end

-- Sizes this rectangle to the other's height (when wider) or width at this rectangle's aspect ratio, then centers it
-- on the other rectangle.
local function fit(self: Rect, rect: Rect, toHeight: boolean, ratio: number): Rect
	if toHeight then
		self:setSize(f32(rect.height * ratio), rect.height)
	else
		self:setSize(rect.width, f32(rect.width / ratio))
	end
	self:setPosition(
		f32(f32(rect.x + f32(rect.width / 2)) - f32(self.width / 2)),
		f32(f32(rect.y + f32(rect.height / 2)) - f32(self.height / 2))
	)
	return self
end

-- Fits this rectangle around another rectangle while maintaining aspect ratio. This scales and centers the rectangle
-- to the other rectangle (e.g. Having a camera translate and scale to show a given area).
function Rect.fitOutside(self: Rect, rect: Rect): Rect
	local ratio = self:getAspectRatio()
	return fit(self, rect, ratio > rect:getAspectRatio(), ratio)
end

-- Fits this rectangle into another rectangle while maintaining aspect ratio. This scales and centers the rectangle to
-- the other rectangle (e.g. Scaling a texture within a arbitrary cell without squeezing).
function Rect.fitInside(self: Rect, rect: Rect): Rect
	local ratio = self:getAspectRatio()
	return fit(self, rect, ratio < rect:getAspectRatio(), ratio)
end

-- This rectangle as a string in the format [x,y,width,height].
function Rect.toString(self: Rect): string
	return `[{floatToString(self.x)},{floatToString(self.y)},{floatToString(self.width)},{floatToString(self.height)}]`
end

Rect.__tostring = function(self: Rect): string
	return self:toString()
end

-- Sets this rectangle to the value represented by the string in the format of toString(). Errors on a malformed
-- string. Returns this rectangle for chaining.
function Rect.fromString(self: Rect, v: string): Rect
	local s0 = string.find(v, ",", 2, true)
	local s1 = s0 and string.find(v, ",", s0 + 1, true)
	local s2 = s1 and string.find(v, ",", s1 + 1, true)
	if s0 and s1 and s2 and string.sub(v, 1, 1) == "[" and string.sub(v, -1) == "]" then
		local x = Num.parseFloat(string.sub(v, 2, s0 - 1))
		local y = Num.parseFloat(string.sub(v, s0 + 1, s1 - 1))
		local width = Num.parseFloat(string.sub(v, s1 + 1, s2 - 1))
		local height = Num.parseFloat(string.sub(v, s2 + 1, -2))
		if x ~= nil and y ~= nil and width ~= nil and height ~= nil then
			return self:set(x, y, width, height)
		end
	end
	error(`Malformed Rectangle: {v}`, 2)
end

function Rect.area(self: Rect): number
	return f32(self.width * self.height)
end

function Rect.perimeter(self: Rect): number
	return f32(2 * f32(self.width + self.height))
end

function Rect.hashCode(self: Rect): number
	local prime = 31
	local result = 1
	result = int32(imul(prime, result) + floatToRawIntBits(self.height))
	result = int32(imul(prime, result) + floatToRawIntBits(self.width))
	result = int32(imul(prime, result) + floatToRawIntBits(self.x))
	result = int32(imul(prime, result) + floatToRawIntBits(self.y))
	return result
end

-- Java's equals: an object of the same class whose values have the same raw bits.
function Rect.equals(self: Rect, obj: any): boolean
	if rawequal(self, obj) then
		return true
	elseif obj == nil or type(obj) ~= "table" or getmetatable(obj) ~= getmetatable(self) then
		return false
	end
	if floatToRawIntBits(self.height) ~= floatToRawIntBits(obj.height) then
		return false
	elseif floatToRawIntBits(self.width) ~= floatToRawIntBits(obj.width) then
		return false
	elseif floatToRawIntBits(self.x) ~= floatToRawIntBits(obj.x) then
		return false
	end
	return floatToRawIntBits(self.y) == floatToRawIntBits(obj.y)
end

return Rect
