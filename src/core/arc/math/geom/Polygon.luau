--!strict
-- Rodustry: derived from Arc arc-core/src/arc/math/geom/Polygon.java at 7445105cd2 (Apache-2.0, Anuke and contributors).
-- Translated to Luau by Jlore Studios, 2026-12-10. Changes: floats rounded per step; the field dirty is dirtyField.

-- The translation:
-- - Each float operation rounds to a 32-bit float (Num.f32), as Java's does, and the spec holds Polygon to Java's
--   bits.
-- - A float[] is a Luau array, from 1: Java's vertices[i] is vertices[i + 1]. A polygon keeps the array it is given,
--   and getVertices() and getTransformedVertices() return its arrays themselves, as Java's do.
-- - The private field dirty shares its name with the method dirty(), so it is dirtyField. The other private fields
--   keep their names.
-- - contains(x, y) and contains(point) are one method that tells a Vec2 from x and y as it runs.
local Geometry = require("./Geometry")
local Mathf = require("../Mathf")
local Num = require("../../../java/Num")
local Rect = require("./Rect")

local f32 = Num.f32

local Polygon = {}
Polygon.__index = Polygon

type Fields = {
	localVertices: { number },
	worldVertices: { number }?,
	x: number,
	y: number,
	originX: number,
	originY: number,
	rotation: number,
	scaleX: number,
	scaleY: number,
	dirtyField: boolean,
	bounds: Rect.Rect?,
}
export type Polygon = typeof(setmetatable({} :: Fields, Polygon))

local function checkVertices(vertices: { number })
	if #vertices < 6 then
		error("polygons must contain at least 3 points.", 3)
	end
end

-- Polygon.new(): a polygon with no vertices. Polygon.new(vertices): a new polygon from the given vertices, a float[]
-- of x and y in turn (a Luau array). Errors on fewer than 3 points.
function Polygon.new(vertices: { number }?): Polygon
	if vertices ~= nil then
		checkVertices(vertices)
	end
	return setmetatable(
		{
			localVertices = vertices or {},
			worldVertices = nil,
			x = 0,
			y = 0,
			originX = 0,
			originY = 0,
			rotation = 0,
			scaleX = 1,
			scaleY = 1,
			dirtyField = true,
			bounds = nil,
		} :: Fields,
		Polygon
	)
end

-- Returns the polygon's local vertices without scaling or rotation and without being offset by the polygon position.
function Polygon.getVertices(self: Polygon): { number }
	return self.localVertices
end

-- Sets the polygon's local vertices relative to the origin point, without any scaling, rotating or translations
-- being applied.
-- @param vertices float array where every even element represents the x-coordinate of a vertex, and the proceeding
-- element representing the y-coordinate.
function Polygon.setVertices(self: Polygon, vertices: { number })
	checkVertices(vertices)
	self.localVertices = vertices
	self.dirtyField = true
end

-- Calculates and returns the vertices of the polygon after scaling, rotation, and positional translations have been
-- applied, as they are position within the world.
function Polygon.getTransformedVertices(self: Polygon): { number }
	if not self.dirtyField then
		return self.worldVertices :: { number }
	end
	self.dirtyField = false

	local localVertices = self.localVertices
	if self.worldVertices == nil or #(self.worldVertices :: { number }) ~= #localVertices then
		self.worldVertices = table.create(#localVertices, 0)
	end
	local worldVertices = self.worldVertices :: { number }

	local positionX = self.x
	local positionY = self.y
	local originX = self.originX
	local originY = self.originY
	local scaleX = self.scaleX
	local scaleY = self.scaleY
	local scale = scaleX ~= 1 or scaleY ~= 1
	local rotation = self.rotation
	local cos = Mathf.cosDeg(rotation)
	local sin = Mathf.sinDeg(rotation)

	for i = 1, #localVertices, 2 do
		if localVertices[i + 1] == nil then
			-- An odd count: Java reads past the end on the last x.
			error(`Index {i} out of bounds for length {#localVertices}`, 2)
		end
		local x = f32(localVertices[i] - originX)
		local y = f32(localVertices[i + 1] - originY)

		-- scale if needed
		if scale then
			x = f32(x * scaleX)
			y = f32(y * scaleY)
		end

		-- rotate if needed
		if rotation ~= 0 then
			local oldX = x
			x = f32(f32(cos * x) - f32(sin * y))
			y = f32(f32(sin * oldX) + f32(cos * y))
		end

		worldVertices[i] = f32(f32(positionX + x) + originX)
		worldVertices[i + 1] = f32(f32(positionY + y) + originY)
	end
	return worldVertices
end

-- Sets the origin point to which all of the polygon's local vertices are relative to.
function Polygon.setOrigin(self: Polygon, originX: number, originY: number)
	self.originX = originX
	self.originY = originY
	self.dirtyField = true
end

-- Sets the polygon's position within the world.
function Polygon.setPosition(self: Polygon, x: number, y: number)
	self.x = x
	self.y = y
	self.dirtyField = true
end

-- Translates the polygon's position by the specified horizontal and vertical amounts.
function Polygon.translate(self: Polygon, x: number, y: number)
	self.x = f32(self.x + x)
	self.y = f32(self.y + y)
	self.dirtyField = true
end

-- Applies additional rotation to the polygon by the supplied degrees.
function Polygon.rotate(self: Polygon, degrees: number)
	self.rotation = f32(self.rotation + degrees)
	self.dirtyField = true
end

-- Sets the amount of scaling to be applied to the polygon.
function Polygon.setScale(self: Polygon, scaleX: number, scaleY: number)
	self.scaleX = scaleX
	self.scaleY = scaleY
	self.dirtyField = true
end

-- Applies additional scaling to the polygon by the supplied amount.
function Polygon.scale(self: Polygon, amount: number)
	self.scaleX = f32(self.scaleX + amount)
	self.scaleY = f32(self.scaleY + amount)
	self.dirtyField = true
end

-- Sets the polygon's world vertices to be recalculated when calling getTransformedVertices().
function Polygon.dirty(self: Polygon)
	self.dirtyField = true
end

-- Returns the area contained within the polygon.
function Polygon.area(self: Polygon): number
	local vertices = self:getTransformedVertices()
	return Geometry.polygonArea(vertices, 0, #vertices)
end

-- Returns an axis-aligned bounding box of this polygon, the same Rect each time.
--
-- Note the returned Rect is cached in this polygon, and will be reused if this Polygon is changed.
function Polygon.getBoundingRectangle(self: Polygon): Rect.Rect
	local vertices = self:getTransformedVertices()
	if #vertices == 0 then
		error("Index 0 out of bounds for length 0", 2)
	end

	local minX = vertices[1]
	local minY = vertices[2]
	local maxX = vertices[1]
	local maxY = vertices[2]

	local numFloats = #vertices
	for i = 3, numFloats, 2 do
		minX = if minX > vertices[i] then vertices[i] else minX
		minY = if minY > vertices[i + 1] then vertices[i + 1] else minY
		maxX = if maxX < vertices[i] then vertices[i] else maxX
		maxY = if maxY < vertices[i + 1] then vertices[i + 1] else maxY
	end

	if self.bounds == nil then
		self.bounds = Rect.new()
	end
	local bounds = self.bounds :: Rect.Rect
	bounds.x = minX
	bounds.y = minY
	bounds.width = f32(maxX - minX)
	bounds.height = f32(maxY - minY)

	return bounds
end

-- contains(x, y) and contains(point): returns whether an x, y pair is contained within the polygon.
function Polygon.contains(self: Polygon, a: any, b: number?): boolean
	local x, y
	if type(a) == "number" then
		x, y = a, b :: number
	else
		x, y = a.x, a.y
	end
	local vertices = self:getTransformedVertices()
	local numFloats = #vertices
	local intersects = 0

	for i = 0, numFloats - 1, 2 do
		local x1 = vertices[i + 1]
		local y1 = vertices[i + 2]
		local x2 = vertices[(i + 2) % numFloats + 1]
		local y2 = vertices[(i + 3) % numFloats + 1]
		if
			((y1 <= y and y < y2) or (y2 <= y and y < y1))
			and x < f32(f32(f32(f32(x2 - x1) / f32(y2 - y1)) * f32(y - y1)) + x1)
		then
			intersects += 1
		end
	end
	return bit32.band(intersects, 1) == 1
end

-- Returns the x-coordinate of the polygon's position within the world.
function Polygon.getX(self: Polygon): number
	return self.x
end

-- Returns the y-coordinate of the polygon's position within the world.
function Polygon.getY(self: Polygon): number
	return self.y
end

-- Returns the x-coordinate of the polygon's origin point.
function Polygon.getOriginX(self: Polygon): number
	return self.originX
end

-- Returns the y-coordinate of the polygon's origin point.
function Polygon.getOriginY(self: Polygon): number
	return self.originY
end

-- Returns the total rotation applied to the polygon.
function Polygon.getRotation(self: Polygon): number
	return self.rotation
end

-- Sets the polygon to be rotated by the supplied degrees.
function Polygon.setRotation(self: Polygon, degrees: number)
	self.rotation = degrees
	self.dirtyField = true
end

-- Returns the total horizontal scaling applied to the polygon.
function Polygon.getScaleX(self: Polygon): number
	return self.scaleX
end

-- Returns the total vertical scaling applied to the polygon.
function Polygon.getScaleY(self: Polygon): number
	return self.scaleY
end

return Polygon
